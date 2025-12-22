import Fluent

struct CreateCar: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("cars")
            .id()
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("plate", .string, .required)
            .field("brand", .string)
            .field("model", .string)
            .field("year", .int)
            .field("body_type", .string)
            .unique(on: "user_id", "plate")
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema("cars").delete()
    }
}
