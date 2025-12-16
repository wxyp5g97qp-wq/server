import Fluent

struct CreateUser: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("users")
            .id()
            .field("phone", .string, .required)
            .field("first_name", .string)
            .field("last_name", .string)
            .field("email", .string)
            .field("role", .string, .required, .sql(.default("user")))
            .field("company_name", .string)
            .unique(on: "phone")
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("users").delete()
    }
}
