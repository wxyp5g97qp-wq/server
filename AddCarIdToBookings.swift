import Fluent

struct AddCarIdToBookings: Migration {

    func prepare(on db: Database) -> EventLoopFuture<Void> {
        db.schema("bookings")
            .field("car_id", .uuid)
            .update()
    }

    func revert(on db: Database) -> EventLoopFuture<Void> {
        db.schema("bookings")
            .deleteField("car_id")
            .update()
    }
}
