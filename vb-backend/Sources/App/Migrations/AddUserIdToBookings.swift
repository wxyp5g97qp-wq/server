import Fluent

struct AddUserIdToBookings: Migration {

    func prepare(on db: Database) -> EventLoopFuture<Void> {
        db.schema("bookings")
            .field("user_id", .uuid)
            .update()
    }

    func revert(on db: Database) -> EventLoopFuture<Void> {
        db.schema("bookings")
            .deleteField("user_id")
            .update()
    }
}
