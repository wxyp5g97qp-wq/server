import Vapor
import Fluent

struct AuthCallSessionsController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let auth = routes.grouped("auth", "call")
        auth.post("start", use: start)
        auth.get("status", use: status)
        auth.get("postback", use: postback)
    }

    // MARK: - DTO

    struct StartInput: Content {
        let phone: String
    }

    struct StartResponse: Content {
        let callTo: String
        let sessionId: UUID
        // если на бэке не возвращаешь expiresAt — удали это поле
        // let expiresAt: Date
    }

    struct StatusResponse: Content {
        let status: String            // created / confirmed / expired
        let token: String?
        let user: User.Public?
    }

    // MARK: - Routes

    // POST /api/auth/call/start
    // POST /api/auth/call/start
    func start(req: Request) async throws -> StartResponse {
        let input = try req.content.decode(StartInput.self)

        let phone = normalizePhone(input.phone)
        guard !phone.isEmpty else {
            throw Abort(.badRequest, reason: "Invalid phone")
        }

        // Генерируем pincode (если нужен) — обычно 4 цифры
        let pincode = String(Int.random(in: 1000...9999))

        // 1) Создаём ожидание в zvonok
        let zvonok = ZvonokService(req: req)
        let confirm = try await zvonok.createConfirmCall(phone: phone, pincode: pincode)

        // 2) Сохраняем сессию у себя
        let expiresAt = Date().addingTimeInterval(90) // 90 сек
        let session = AuthCallSession(phone: phone, status: "created")
        session.expiresAt = expiresAt
        try await session.save(on: req.db)

        return .init(callTo: "+78005558607", sessionId: try session.requireID())

    // GET /api/auth/call/status?sessionId=UUID
    func status(req: Request) async throws -> StatusResponse {
        guard let sid = req.query[UUID.self, at: "sessionId"] else {
            throw Abort(.badRequest, reason: "sessionId is required")
        }

        guard let session = try await AuthCallSession.find(sid, on: req.db) else {
            throw Abort(.notFound, reason: "session not found")
        }

        // если не подтверждено — возвращаем только статус
        guard session.status == "confirmed", let token = session.token, !token.isEmpty else {
            return .init(status: session.status, token: nil, user: nil)
        }

        let user = try await User.query(on: req.db)
            .filter(\.$phone == session.phone)
            .first()

        return .init(status: session.status, token: token, user: user?.asPublic())
    }

    // GET /api/auth/call/postback?secret=...&ct_phone=...&ct_call_id=...&ct_status=...
    func postback(req: Request) async throws -> HTTPStatus {
        // DEBUG: покажет все параметры, которые реально прислал zvonok (GET query)
        req.logger.info("📩 POSTBACK RAW QUERY: \(req.url.query ?? "<nil>")")
        req.logger.info("POSTBACK HEADERS: \(req.headers)")

        // 1) secret
        guard req.query[String.self, at: "secret"] == "ac0d034b768611fd8ac964fdd045c0cf" else {
            req.logger.warning("Invalid secret in call postback")
            return .unauthorized
        }

        // 2) params
        guard
            let phoneRaw = req.query[String.self, at: "ct_phone"],
            let callId = req.query[String.self, at: "ct_call_id"],
            let status = req.query[String.self, at: "ct_status"]
        else {
            req.logger.warning("Missing postback params")
            return .badRequest
        }

        let phone = normalizePhone(phoneRaw)
        req.logger.info("📞 Call postback: phone=\(phone), status=\(status), callId=\(callId)")

        // 3) подтверждаем только успешные статусы
        guard status == "ANSWER" || status == "SUCCESS" else {
            return .ok
        }

        // 4) находим последнюю сессию по номеру
        // 4) находим сессию по callId (самый надёжный способ)
        guard let session = try await AuthCallSession.query(on: req.db)
            .filter(\.$callId == callId)
            .first()
        else {
            req.logger.warning("AuthCallSession not found for callId=\(callId) phone=\(phone)")
            return .notFound
        }

        // 5) confirmed + token
        session.status = "confirmed"
        session.callId = callId

        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        session.token = token
        try await session.save(on: req.db)

        // 6) create/find user
        let user: User
        if let existing = try await User.query(on: req.db)
            .filter(\.$phone == phone)
            .first()
        {
            user = existing
        } else {
            let newUser = User(phone: phone, role: "user")
            try await newUser.save(on: req.db)
            user = newUser
        }

        // 7) save token to user.authToken
        user.authToken = token
        try await user.save(on: req.db)

        req.logger.info("✅ Auth confirmed for \(phone) token=\(token)")
        return .ok
    }

    // MARK: - Helpers

    /// Нормализация номера к формату +7XXXXXXXXXX
    private func normalizePhone(_ s: String) -> String {
        let digits = s.filter(\.isNumber)

        if digits.count == 11, digits.first == "8" {
            return "+7" + digits.dropFirst()
        }

        if digits.count == 11, digits.first == "7" {
            return "+" + digits
        }

        if digits.count == 10 {
            return "+7" + digits
        }

        if s.hasPrefix("+") && digits.count >= 10 {
            return "+" + digits
        }

        return ""
    }
}
