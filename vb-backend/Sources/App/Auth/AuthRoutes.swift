import Vapor

extension RoutesBuilder {
    func protected() -> RoutesBuilder {
        self
            .grouped(BearerTokenAuthenticator())
            .grouped(User.guardMiddleware())
    }
}