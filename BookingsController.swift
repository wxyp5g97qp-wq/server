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

    // GET /api/bookings
    func listBookings(req: Request) async throws -> [Booking] {
        try await Booking.query(on: req.db)
            .sort(\.$createdAt, .descending)
            .all()
    }

    struct CreateBookingInput: Content {
        let serviceTitle: String
        let masterName: String
        let date: Date
        let time: String
        let carPlate: String
        let clientPhone: String?
        let price: Int?
        let isConfirmed: Bool
    }

    // POST /api/bookings
    func createBooking(req: Request) async throws -> Booking {
        let input = try req.content.decode(CreateBookingInput.self)

        let booking = Booking(
            serviceTitle: input.serviceTitle,
            masterName: input.masterName,
            date: input.date,
            time: input.time,
            carPlate: input.carPlate,
            createdAt: Date(),
            status: .active,
            price: input.price,
            clientPhone: input.clientPhone,
            isConfirmed: input.isConfirmed
        )

        try await booking.save(on: req.db)
        return booking
    }

    // POST /api/bookings/:id/cancel
    func cancelBooking(req: Request) async throws -> Booking {
        let booking = try await findBooking(req: req)
        booking.status = .cancelled
        try await booking.save(on: req.db)
        return booking
    }

    // POST /api/bookings/:id/confirm
    func confirmBooking(req: Request) async throws -> Booking {
        let booking = try await findBooking(req: req)
        booking.isConfirmed = true
        try await booking.save(on: req.db)
        return booking
    }

    // POST /api/bookings/:id/unconfirm
    func unconfirmBooking(req: Request) async throws -> Booking {
        let booking = try await findBooking(req: req)
        booking.isConfirmed = false
        try await booking.save(on: req.db)
        return booking
    }

    struct SetPriceInput: Content {
        let price: Int?
    }

    // POST /api/bookings/:id/set_price
    func setPrice(req: Request) async throws -> Booking {
        let booking = try await findBooking(req: req)
        let input = try req.content.decode(SetPriceInput.self)

        booking.price = input.price
        try await booking.save(on: req.db)
        return booking
    }

    private func findBooking(req: Request) async throws -> Booking {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }
        guard let booking = try await Booking.find(id, on: req.db) else {
            throw Abort(.notFound)
        }
        return booking
    }
}
