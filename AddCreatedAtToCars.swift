import Fluent
import FluentSQL

struct AddCreatedAtToCars: Migration {

    func prepare(on database: Database) -> EventLoopFuture<Void> {

        // SQLite: безопаснее добавить через raw SQL (иначе часто "near '(' syntax error")
        if let sql = database as? SQLDatabase {
            return sql.raw("""
                ALTER TABLE cars
                ADD COLUMN created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP;
            """).run()
        }

        // fallback (если вдруг база не SQLDatabase)
        return database.schema("cars")
            .field("created_at", .datetime, .required)
            .update()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        // SQLite не умеет нормально DROP COLUMN, но для dev можно попытаться
        return database.schema("cars")
            .deleteField("created_at")
            .update()
    }
}
