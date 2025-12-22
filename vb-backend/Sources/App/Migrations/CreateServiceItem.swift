import Fluent

struct CreateServiceItem: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("service_items")
            .id()
            .field("category_id", .uuid, .required, .references("service_categories", "id"))
            .field("title", .string, .required)
            .field("area", .string, .required)
            .field("duration_minutes", .int, .required)
            .field("price_rubles", .int, .required)
            .field("image_url", .string)
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("service_items").delete()
    }
}
