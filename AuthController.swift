import Vapor
import Fluent

struct AuthController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let auth = routes.grouped("auth")

        auth.post("request_code", use: requestCode)
        auth.post("verify_code", use: verifyCode)

        // ⚠️ Этот эндпоинт сейчас не нужен, т.к. у тебя в iOS используется /api/me
        // auth.get("me", use: me)
    }

    struct RequestCodeInput: Content {
        let phone: String
    }

    struct VerifyCodeInput: Content {
        let phone: String
        let code: String
    }

    struct VerifyCodeResponse: Content {
        let token: String
        let user: User.Public
    }

    // Заглушка: просто принимаем телефон, код никуда не отправляем
    func requestCode(req: Request) async throws -> HTTPStatus {
        _ = try req.content.decode(RequestCodeInput.self)
        return .ok
    }

    // Заглушка: любой код считается верным, создаём/находим пользователя
    func verifyCode(req: Request) async throws -> VerifyCodeResponse {
        let input = try req.content.decode(VerifyCodeInput.self)
        let phone = input.phone.trimmingCharacters(in: .whitespacesAndNewlines)

        // Генерим новый токен при каждом логине (проще всего)
        let newToken = UUID().uuidString

        if let existing = try await User.query(on: req.db)
            .filter(\.$phone == phone)
            .first()
        {
            existing.authToken = newToken
            try await existing.save(on: req.db)
            return VerifyCodeResponse(token: newToken, user: existing.asPublic())
        }

        let user = User(phone: phone, role: "user", companyName: nil)
        user.authToken = newToken
        try await user.save(on: req.db)

        return VerifyCodeResponse(token: newToken, user: user.asPublic())
    }
}
