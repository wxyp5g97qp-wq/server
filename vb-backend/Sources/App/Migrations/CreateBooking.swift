import Fluent

struct CreateBooking: Migration {
    func prepare(on db: Database) -> EventLoopFuture<Void> {
        db.schema("bookings")
            .id()

            .field("user_id", .uuid, .required, .references("users", "id"))
            .field("car_id", .uuid, .references("cars", "id"))

            .field("service_title", .string, .required)
            .field("master_name", .string, .required)

            .field("date", .datetime, .required)
            .field("time", .string, .required)

            .field("client_phone", .string)
            .field("price", .int)

            .field("status", .string, .required)
            .field("is_confirmed", .bool, .required, .sql(.default(false)))

            .field("created_at", .datetime, .required)

            .create()
    }

    func revert(on db: Database) -> EventLoopFuture<Void> {
        db.schema("bookings").delete()
    }
}
