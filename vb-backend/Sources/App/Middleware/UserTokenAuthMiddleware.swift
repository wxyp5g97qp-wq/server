import Vapor
import Fluent

/// Простая авторизация по токену из User.authToken
/// Заголовок: Authorization: Bearer <token>
struct UserTokenAuthMiddleware: AsyncMiddleware {

    func respond(to req: Request, chainingTo next: AsyncResponder) async throws -> Response {
        // 1) Достаём Bearer token
        guard let bearer = req.headers.bearerAuthorization else {
            throw Abort(.unauthorized, reason: "Missing Authorization Bearer token")
        }

        let token = bearer.token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            throw Abort(.unauthorized, reason: "Empty token")
        }

        // 2) Ищем пользователя по authToken
        guard let user = try await User.query(on: req.db)
            .filter(\.$authToken == token)
            .first()
        else {
            throw Abort(.unauthorized, reason: "Invalid token")
        }

        // 3) Логиним пользователя в req.auth
        req.auth.login(user)

        return try await next.respond(to: req)
    }
}