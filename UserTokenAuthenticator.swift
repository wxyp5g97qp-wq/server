import Vapor
import Fluent

struct UserTokenAuthenticator: AsyncBearerAuthenticator {
    typealias User = App.User

    func authenticate(bearer: BearerAuthorization, for request: Request) async throws {
        let token = bearer.token

        if let user = try await App.User.query(on: request.db)
            .filter(\.$authToken == token)
            .first()
        {
            request.auth.login(user)
        }
    }
}