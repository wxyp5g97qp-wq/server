import Vapor
import Fluent

struct MasterSchedulesController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let schedules = routes.grouped("master_schedules")

        // Пользовательское: получить доступные слоты
        // GET /api/master_schedules/available?master=NAME&day=YYYY-MM-DD
        schedules.get("available", use: availableSlots)

        // Админское:
        // GET /api/master_schedules/range?master=NAME&from=YYYY-MM-DD&to=YYYY-MM-DD
        schedules.get("range", use: adminGetRange)

        // PUT /api/master_schedules/day  (upsert по master+day)
        schedules.put("day", use: adminUpsertDay)

        // POST /api/master_schedules/day/close
        schedules.post("day", "close", use: adminCloseDay)

        // POST /api/master_schedules/day/open
        schedules.post("day", "open", use: adminOpenDay)

        // DELETE /api/master_schedules/day?master=NAME&day=YYYY-MM-DD
        schedules.delete("day", use: adminDeleteDay)
    }

    // MARK: - DTO

    struct AvailableResponse: Content {
        let masterName: String
        let day: Date              // startOfDay UTC
        let isClosed: Bool
        let slots: [String]        // итоговые доступные слоты
    }

    struct UpsertDayInput: Content {
        let masterName: String
        let day: String            // "YYYY-MM-DD"
        let slots: [String]
        let isClosed: Bool
    }

    struct DayActionInput: Content {
        let masterName: String
        let day: String            // "YYYY-MM-DD"
    }

    // MARK: - USER: GET available

    func availableSlots(req: Request) async throws -> AvailableResponse {
        let user = try req.auth.require(User.self)
        _ = try user.requireID()

        guard let master = req.query[String.self, at: "master"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !master.isEmpty
        else { throw Abort(.badRequest, reason: "master query is required") }

        guard let dayStr = req.query[String.self, at: "day"] else {
            throw Abort(.badRequest, reason: "day query is required (YYYY-MM-DD)")
        }

        let day = try parseDayYYYYMMDD(dayStr)

        // 1) расписание на день (если есть)
        let schedule = try await MasterSchedule.query(on: req.db)
            .filter(\.$masterName == master)
            .filter(\.$day == day)
            .first()

        if let schedule, schedule.isClosed {
            return .init(masterName: master, day: day, isClosed: true, slots: [])
        }

        // 2) базовые слоты (из schedule или дефолт)
        let baseSlots: [String]
        if let schedule, !schedule.slots.isEmpty {
            baseSlots = schedule.slots
        } else {
            baseSlots = defaultSlots()
        }

        // 3) занятые слоты из bookings (active)
        // ВАЖНО: корректно работает, если в Booking есть поле `day` (startOfDay UTC).
        // Если `day` нет — нужно добавить (следующий шаг).
        let booked = try await Booking.query(on: req.db)
            .filter(\.$masterName == master)
            .filter(\.$status == .active)
            .filter(\.$day == day)              // ✅ требует Booking.day
            .all()

        let busy = Set(booked.map { $0.time })
        let free = baseSlots.filter { !busy.contains($0) }

        return .init(
            masterName: master,
            day: day,
            isClosed: schedule?.isClosed ?? false,
            slots: free
        )
    }

    // MARK: - ADMIN guard

    private func requireAdmin(_ req: Request) throws -> User {
        let user = try req.auth.require(User.self)
        guard user.role == "admin" else { throw Abort(.forbidden) }
        return user
    }

    // MARK: - ADMIN: GET range

    func adminGetRange(req: Request) async throws -> [MasterSchedule] {
        _ = try requireAdmin(req)

        guard let master = req.query[String.self, at: "master"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !master.isEmpty
        else { throw Abort(.badRequest, reason: "master query is required") }

        guard let fromStr = req.query[String.self, at: "from"],
              let toStr = req.query[String.self, at: "to"]
        else { throw Abort(.badRequest, reason: "from/to query is required (YYYY-MM-DD)") }

        let from = try parseDayYYYYMMDD(fromStr)
        let to = try parseDayYYYYMMDD(toStr)

        return try await MasterSchedule.query(on: req.db)
            .filter(\.$masterName == master)
            .filter(\.$day >= from)
            .filter(\.$day <= to)
            .sort(\.$day, .ascending)
            .all()
    }

    // MARK: - ADMIN: PUT upsert day

    func adminUpsertDay(req: Request) async throws -> MasterSchedule {
        _ = try requireAdmin(req)
        let input = try req.content.decode(UpsertDayInput.self)

        let master = input.masterName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !master.isEmpty else { throw Abort(.badRequest, reason: "masterName is required") }

        let day = try parseDayYYYYMMDD(input.day)

        if let existing = try await MasterSchedule.query(on: req.db)
            .filter(\.$masterName == master)
            .filter(\.$day == day)
            .first()
        {
            existing.slots = input.slots
            existing.isClosed = input.isClosed
            existing.updatedAt = Date()
            try await existing.save(on: req.db)
            return existing
        }

        let created = MasterSchedule(
            masterName: master,
            day: day,
            slots: input.slots,
            isClosed: input.isClosed
        )
        created.updatedAt = Date()
        try await created.save(on: req.db)
        return created
    }

    // MARK: - ADMIN: close/open day

    func adminCloseDay(req: Request) async throws -> MasterSchedule {
        _ = try requireAdmin(req)
        let input = try req.content.decode(DayActionInput.self)

        let master = input.masterName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !master.isEmpty else { throw Abort(.badRequest, reason: "masterName is required") }
        let day = try parseDayYYYYMMDD(input.day)

        let schedule = try await upsertIfMissing(req, master: master, day: day)
        schedule.isClosed = true
        schedule.updatedAt = Date()
        try await schedule.save(on: req.db)
        return schedule
    }

    func adminOpenDay(req: Request) async throws -> MasterSchedule {
        _ = try requireAdmin(req)
        let input = try req.content.decode(DayActionInput.self)

        let master = input.masterName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !master.isEmpty else { throw Abort(.badRequest, reason: "masterName is required") }
        let day = try parseDayYYYYMMDD(input.day)

        let schedule = try await upsertIfMissing(req, master: master, day: day)
        schedule.isClosed = false
        schedule.updatedAt = Date()
        try await schedule.save(on: req.db)
        return schedule
    }

    // MARK: - ADMIN: delete day

    func adminDeleteDay(req: Request) async throws -> HTTPStatus {
        _ = try requireAdmin(req)

        guard let master = req.query[String.self, at: "master"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !master.isEmpty
        else { throw Abort(.badRequest, reason: "master query is required") }

        guard let dayStr = req.query[String.self, at: "day"] else {
            throw Abort(.badRequest, reason: "day query is required (YYYY-MM-DD)")
        }
        let day = try parseDayYYYYMMDD(dayStr)

        if let existing = try await MasterSchedule.query(on: req.db)
            .filter(\.$masterName == master)
            .filter(\.$day == day)
            .first()
        {
            try await existing.delete(on: req.db)
        }

        return .noContent
    }

    // MARK: - Helpers

    private func upsertIfMissing(_ req: Request, master: String, day: Date) async throws -> MasterSchedule {
        if let existing = try await MasterSchedule.query(on: req.db)
            .filter(\.$masterName == master)
            .filter(\.$day == day)
            .first()
        {
            return existing
        }

        let created = MasterSchedule(masterName: master, day: day, slots: [], isClosed: false)
        created.updatedAt = Date()
        try await created.save(on: req.db)
        return created
    }

    /// "YYYY-MM-DD" -> startOfDay UTC Date
    private func parseDayYYYYMMDD(_ s: String) throws -> Date {
        let str = s.trimmingCharacters(in: .whitespacesAndNewlines)

        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd"

        guard let date = fmt.date(from: str) else {
            throw Abort(.badRequest, reason: "Invalid day format. Use YYYY-MM-DD")
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal.startOfDay(for: date)
    }

    private func defaultSlots() -> [String] {
        ["10:00","11:00","12:00","13:00","14:00","15:00","16:00","17:00","18:00","19:00"]
    }
}
