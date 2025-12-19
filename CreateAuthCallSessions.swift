import Fluent

struct CreateCallAuthSession: Migration {
    func prepare(on db: Database) -> EventLoopFuture<Void> {
        db.schema("auth_call_sessions")
            .id()
            .field("phone", .string, .required)
            .field("status", .string, .required)
            .field("call_id", .string)
            .field("token", .string)
            .field("created_at", .datetime)
            .create()
    }

    func revert(on db: Database) -> EventLoopFuture<Void> {
        db.schema("auth_call_sessions").delete()
    }
}
