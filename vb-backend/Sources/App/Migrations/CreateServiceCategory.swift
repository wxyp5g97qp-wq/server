import Fluent

struct CreateServiceCategory: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("service_categories")
            .id()
            .field("title", .string, .required)
            .unique(on: "title")
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("service_categories").delete()
    }
}
