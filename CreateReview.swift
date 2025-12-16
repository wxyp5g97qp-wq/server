import Fluent

struct CreateReview: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("reviews")
            .id()
            .field("booking_id", .uuid, .required, .references("bookings", "id"))
            .field("text", .string, .required)
            .field("created_at", .datetime, .required)
            .field("car_brand", .string)
            .field("car_model", .string)
            .field("image_url", .string)
            .field("is_approved", .bool, .required, .sql(.default(false)))
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("reviews").delete()
    }
}
