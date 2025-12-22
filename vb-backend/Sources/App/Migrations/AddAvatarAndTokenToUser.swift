import Fluent

struct AddAvatarAndTokenToUser: AsyncMigration {

    func prepare(on database: Database) async throws {
        // 1) avatar_url
        try await database.schema(User.schema)
            .field("avatar_url", .string)
            .update()

        // 2) auth_token
        try await database.schema(User.schema)
            .field("auth_token", .string)
            .update()
    }

    func revert(on database: Database) async throws {
        // Откат тоже отдельными update (SQLite ок)
        try await database.schema(User.schema)
            .deleteField("avatar_url")
            .update()

        try await database.schema(User.schema)
            .deleteField("auth_token")
            .update()
    }
}
