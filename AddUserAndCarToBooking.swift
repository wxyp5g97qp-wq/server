import Fluent

struct AddUserAndCarToBookings: Migration {

    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("bookings")
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("car_id", .uuid, .references("cars", "id", onDelete: .setNull))
            .update()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("bookings")
            .deleteField("user_id")
            .deleteField("car_id")
            .update()
    }
}
