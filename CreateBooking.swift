import Fluent

struct CreateBooking: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("bookings")
            .id()
            .field("service_title", .string, .required)
            .field("master_name", .string, .required)
            .field("date", .datetime, .required)
            .field("time", .string, .required)
            .field("car_plate", .string, .required)
            .field("created_at", .datetime, .required)
            .field("status", .string, .required)
            .field("price", .int)
            .field("client_phone", .string)
            .field("is_confirmed", .bool, .required, .sql(.default(false)))
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("bookings").delete()
    }
}
