import Vapor
import Fluent

struct BookingsController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let bookings = routes.grouped("bookings")

        bookings.get(use: listBookings)
        bookings.post(use: createBooking)

        bookings.post(":id", "cancel", use: cancelBooking)
        bookings.post(":id", "confirm", use: confirmBooking)
        bookings.post(":id", "unconfirm", use: unconfirmBooking)
        bookings.post(":id", "set_price", use: setPrice)
    }

    // MARK: - GET /api/bookings
    // Админ — все записи
    // Пользователь — только свои
    func listBookings(req: Request) async throws -> [Booking] {
        let user = try req.auth.require(User.self)

        if user.role == "admin" {
            return try await Booking.query(on: req.db)
                .sort(\.$createdAt, .descending)
                .all()
        } else {
            let uid = try user.requireID()
            return try await Booking.query(on: req.db)
                .filter(\.$user.$id == uid)
                .sort(\.$createdAt, .descending)
                .all()
        }
    }

    // MARK: - CREATE

    struct CreateBookingInput: Content {
        let serviceTitle: String
        let masterName: String
        let date: Date
        let time: String
        let carId: UUID?
        let clientPhone: String?
    }

    // POST /api/bookings
    func createBooking(req: Request) async throws -> Booking {
        let user = try req.auth.require(User.self)
        let uid = try user.requireID()
        let input = try req.content.decode(CreateBookingInput.self)

        let masterName = input.masterName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !masterName.isEmpty else {
            throw Abort(.badRequest, reason: "masterName is required")
        }

        let time = input.time.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !time.isEmpty else {
            throw Abort(.badRequest, reason: "time is required")
        }

        // Нормализуем день (UTC) — именно его будем хранить в Booking.date
        let bookingDayUTC = startOfDayUTC(input.date)

        // 1) если передали carId — проверяем, что машина принадлежит пользователю
        if let carId = input.carId {
            guard let car = try await Car.find(carId, on: req.db) else {
                throw Abort(.badRequest, reason: "Car not found")
            }
            guard car.$user.id == uid else {
                throw Abort(.forbidden, reason: "Car does not belong to user")
            }
        }

        // 2) Проверка расписания мастера на этот день (если есть запись)
        //    - день может быть закрыт
        //    - если slots не пустые — time должен входить
        if let schedule = try await MasterSchedule.query(on: req.db)
            .filter(\.$masterName == masterName)
            .filter(\.$day == bookingDayUTC)
            .first()
        {
            if schedule.isClosed {
                throw Abort(.conflict, reason: "День закрыт для записи")
            }

            if !schedule.slots.isEmpty, !schedule.slots.contains(time) {
                throw Abort(.conflict, reason: "Этот слот недоступен")
            }
        }

        // 3) Запрет на двойную запись мастера в один слот (active)
        //    Сравниваем по Booking.date == bookingDayUTC (так как date у нас хранится как "день")
        if let _ = try await Booking.query(on: req.db)
            .filter(\.$masterName == masterName)
            .filter(\.$date == bookingDayUTC)
            .filter(\.$time == time)
            .filter(\.$status == BookingStatus.active)
            .first()
        {
            throw Abort(.conflict, reason: "Этот слот уже занят")
        }

        // 4) Создание (ВАЖНО: используем твой короткий init у Booking)
        //    date сохраняем как bookingDayUTC
        let booking = Booking(
            userID: uid,
            carID: input.carId,
            serviceTitle: input.serviceTitle,
            masterName: masterName,
            date: bookingDayUTC,
            time: time,
            clientPhone: input.clientPhone
        )

        try await booking.save(on: req.db)
        return booking
    }

    // MARK: - ACTIONS

    func cancelBooking(req: Request) async throws -> Booking {
        let user = try req.auth.require(User.self)
        let booking = try await find(req)

        // user может отменять только свою запись, admin — любую
        if user.role != "admin" {
            let uid = try user.requireID()
            guard booking.$user.id == uid else { throw Abort(.forbidden) }
        }

        booking.status = .cancelled
        try await booking.save(on: req.db)
        return booking
    }

    func confirmBooking(req: Request) async throws -> Booking {
        let user = try req.auth.require(User.self)
        guard user.role == "admin" else { throw Abort(.forbidden) }

        let booking = try await find(req)
        booking.isConfirmed = true
        try await booking.save(on: req.db)
        return booking
    }

    func unconfirmBooking(req: Request) async throws -> Booking {
        let user = try req.auth.require(User.self)
        guard user.role == "admin" else { throw Abort(.forbidden) }

        let booking = try await find(req)
        booking.isConfirmed = false
        try await booking.save(on: req.db)
        return booking
    }

    struct SetPriceInput: Content {
        let price: Int?
    }

    func setPrice(req: Request) async throws -> Booking {
        let user = try req.auth.require(User.self)
        guard user.role == "admin" else { throw Abort(.forbidden) }

        let booking = try await find(req)
        let input = try req.content.decode(SetPriceInput.self)

        booking.price = input.price
        try await booking.save(on: req.db)
        return booking
    }

    // MARK: - Helpers

    private func find(_ req: Request) async throws -> Booking {
        guard let id = req.parameters.get("id", as: UUID.self),
              let booking = try await Booking.find(id, on: req.db)
        else {
            throw Abort(.notFound)
        }
        return booking
    }

    private func startOfDayUTC(_ date: Date) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal.startOfDay(for: date)
    }
}
