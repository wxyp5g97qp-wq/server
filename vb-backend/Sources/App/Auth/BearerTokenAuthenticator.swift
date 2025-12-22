import Vapor
import Fluent

struct BearerTokenAuthenticator: AsyncBearerAuthenticator {

    typealias User = App.User

    func authenticate(bearer: BearerAuthorization, for req: Request) async throws {
        let token = bearer.token

        guard let user = try await App.User.query(on: req.db)
            .filter(\.$authToken == token)
            .first()
        else {
            return
        }

        req.auth.login(user)
    }
}