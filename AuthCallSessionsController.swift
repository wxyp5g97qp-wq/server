import Vapor
import Fluent

struct AuthCallSessionsController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let auth = routes.grouped("auth", "call")
        auth.post("start", use: start)
        auth.get("status", use: status)       // ✅ добавили
        auth.get("postback", use: postback)
    }

    struct StartInput: Content {
        let phone: String
    }

    struct StartResponse: Content {
        let callTo: String
        let sessionId: UUID
    }

    // POST /api/auth/call/start
    func start(req: Request) async throws -> StartResponse {
        let input = try req.content.decode(StartInput.self)

        let phone = normalizePhone(input.phone)
        guard !phone.isEmpty else {
            throw Abort(.badRequest, reason: "Invalid phone")
        }

        let session = AuthCallSession(phone: phone, status: "created")
        try await session.save(on: req.db)

        // Пока возвращаем фиксированный номер “куда звонить”
        return .init(callTo: "+78005558607", sessionId: try session.requireID())
    }

    // GET /api/auth/call/postback?secret=...&ct_phone=...&ct_call_id=...&ct_status=...
    func postback(req: Request) async throws -> HTTPStatus {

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

        // 3) подтверждаем только успешные статусы (оставим твои варианты)
        guard status == "ANSWER" || status == "SUCCESS" else {
            return .ok
        }

        // 4) находим последнюю сессию по номеру
        guard let session = try await AuthCallSession.query(on: req.db)
            .filter(\.$phone == phone)
            .sort(\.$createdAt, .descending)
            .first()
        else {
            req.logger.warning("AuthCallSession not found for \(phone)")
            return .notFound
        }

        // 5) помечаем сессию confirmed + генерируем token
        session.status = "confirmed"
        session.callId = callId

        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        session.token = token
        try await session.save(on: req.db)

        // 6) создаём/находим пользователя
        let user: User
        if let existing = try await User.query(on: req.db)
            .filter(\.$phone == phone)
            .first()
        {
            user = existing
        } else {
            // ВАЖНО: у тебя User.init требует role
            let newUser = User(phone: phone, role: "user")
            try await newUser.save(on: req.db)
            user = newUser
        }

        // 7) записываем токен пользователю В ПРАВИЛЬНОЕ поле
        user.authToken = token
        try await user.save(on: req.db)

        req.logger.info("✅ Auth confirmed for \(phone) token=\(token)")
        return .ok
    }
    
    
    extension AuthCallSessionsController {

        struct StatusResponse: Content {
            let status: String            // created / confirmed / expired
            let token: String?
            let user: User.Public?
        }

        // GET /api/auth/call/status?sessionId=UUID
        func status(req: Request) async throws -> StatusResponse {
            guard let sid = req.query[UUID.self, at: "sessionId"] else {
                throw Abort(.badRequest, reason: "sessionId is required")
            }

            guard let session = try await AuthCallSession.find(sid, on: req.db) else {
                throw Abort(.notFound, reason: "session not found")
            }

            // Если ещё не подтверждено — возвращаем только статус
            guard session.status == "confirmed", let token = session.token else {
                return .init(status: session.status, token: nil, user: nil)
            }

            // Находим пользователя по телефону и отдаём public (не обязательно, но удобно)
            let user = try await User.query(on: req.db)
                .filter(\.$phone == session.phone)
                .first()

            return .init(status: session.status, token: token, user: user?.asPublic())
        }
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

        // fallback: если пришло уже +...
        if s.hasPrefix("+") && digits.count >= 10 {
            return "+" + digits
        }

        return ""
    }
}
