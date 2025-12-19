import Fluent

struct CreateMasterSchedule: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("master_schedules")
            .id()
            .field("master_name", .string, .required)
            .field("day", .datetime, .required)
            .field("slots", .json, .required)              // [String] храним как JSON (норм для SQLite)
            .field("is_closed", .bool, .required, .sql(.default(false)))
            .field("updated_at", .datetime, .required)
            .unique(on: "master_name", "day")              // один мастер = одна запись на день
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("master_schedules").delete()
    }
}
