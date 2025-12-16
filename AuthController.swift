import Vapor
import Fluent

struct AuthController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let auth = routes.grouped("auth")

        auth.post("request_code", use: requestCode)
        auth.post("verify_code", use: verifyCode)
        auth.get("me", use: me)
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
        let user: UserPublic
    }

    // Заглушка: просто принимаем телефон, код никуда не отправляем
    func requestCode(req: Request) async throws -> HTTPStatus {
        _ = try req.content.decode(RequestCodeInput.self)
        // Здесь позже можно будет подключить SMS-провайдера и кэш кода
        return .ok
    }

    // Заглушка: любой код считается верным, создаём/находим пользователя
    func verifyCode(req: Request) async throws -> VerifyCodeResponse {
        let input = try req.content.decode(VerifyCodeInput.self)

        let phone = input.phone.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = try await User.query(on: req.db)
            .filter(\.$phone == phone)
            .first() {

            let id = try existing.requireID()        // <-- добавили try
            let token = "TEST-\(id.uuidString)"
            return VerifyCodeResponse(token: token, user: existing.asPublic())
        }

        let user = User(phone: phone, role: "user", companyName: nil)
        try await user.save(on: req.db)

        let newId = try user.requireID()             // <-- добавили try
        let token = "TEST-\(newId.uuidString)"
        return VerifyCodeResponse(token: token, user: user.asPublic())
    }

    // Пока без настоящей JWT-авторизации, просто заглушка
    func me(req: Request) async throws -> UserPublic {
        throw Abort(.notImplemented, reason: "Auth middleware is not implemented yet")
    }
}