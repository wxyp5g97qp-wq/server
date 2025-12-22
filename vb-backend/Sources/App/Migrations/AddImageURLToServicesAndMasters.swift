import Fluent

struct AddImageURLToServicesAndMasters: AsyncMigration {

    func prepare(on database: Database) async throws {
        try await addImageURLColumn(on: database, table: "service_items")
        try await addImageURLColumn(on: database, table: "admin_masters")
    }

    func revert(on database: Database) async throws {
        // Для SQLite часто проблемно/невозможно “нормально” откатывать добавление колонки.
        // Оставляем пустым.
    }

    private func addImageURLColumn(on database: Database, table: String) async throws {
        do {
            try await database.schema(table)
                .field("image_url", .string)   // "image_url" здесь — FieldKey через StringLiteral
                .update()
        } catch {
            // Если колонка уже есть — SQLite/Fluent могут упасть.
            // Делаем миграцию “безопасной”: игнорим duplicate column.
            let msg = String(describing: error).lowercased()
            if msg.contains("duplicate") && msg.contains("image_url") {
                return
            }
            throw error
        }
    }
}
