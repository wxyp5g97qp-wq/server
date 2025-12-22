import Fluent

struct CreatePost: Migration {
    func prepare(on database: Database) -> EventLoopFuture<Void> {
        database.schema("posts")
            .id()
            .field("type", .string, .required)
            .field("author_name", .string, .required)
            .field("car_name", .string, .required)
            .field("date_string", .string, .required)
            .field("text", .string, .required)
            .field("image_urls", .array(of: .string), .required)
            .create()
    }

    func revert(on database: Database) -> EventLoopFuture<Void> {
        database.schema("posts").delete()
    }
}
