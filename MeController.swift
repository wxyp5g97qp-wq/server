import Vapor
import Fluent

struct MeController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let me = routes.grouped("me")
        me.get(use: getMe)
        me.put("profile", use: updateProfile)
    }

    // MARK: - DTO

    struct UpdateProfileInputDTO: Content {
        var firstName: String?
        var lastName: String?
        var email: String?
        var companyName: String?
        var avatarURL: String?
    }

    // MARK: - Helpers

    private func bearerToken(from req: Request) -> String? {
        guard let auth = req.headers.bearerAuthorization else { return nil }
        return auth.token
    }

    private func requireUser(from req: Request) async throws -> User {
        guard let token = bearerToken(from: req), !token.isEmpty else {
            throw Abort(.unauthorized, reason: "Missing Bearer token")
        }

        guard let user = try await User.query(on: req.db)
            .filter(\.$authToken == token)
            .first()
        else {
            throw Abort(.unauthorized, reason: "Invalid token")
        }

        return user
    }

    // MARK: - Handlers

    func getMe(req: Request) async throws -> User.Public {
        let user = try await requireUser(from: req)
        return user.asPublic()
    }

    func updateProfile(req: Request) async throws -> User.Public {
        let user = try await requireUser(from: req)
        let input = try req.content.decode(UpdateProfileInputDTO.self)

        // Обновляем только то, что пришло
        if let firstName = input.firstName { user.firstName = firstName }
        if let lastName  = input.lastName  { user.lastName = lastName }
        if let email     = input.email     { user.email = email }
        if let company   = input.companyName { user.companyName = company }
        if let avatarURL = input.avatarURL { user.avatarURL = avatarURL }

        try await user.save(on: req.db)
        return user.asPublic()
    }
}