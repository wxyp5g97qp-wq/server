import Fluent

struct CreateAdminMaster: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("admin_masters")
            .id()
            .field("name", .string, .required)
            .field("categories", .array(of: .string), .required)
            .field("image_url", .string)
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("admin_masters").delete()
    }
}
