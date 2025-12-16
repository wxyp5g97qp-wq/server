import Vapor
import Fluent

final class ServiceCategory: Model, Content {
    static let schema = "service_categories"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "title")
    var title: String

    @Children(for: \.$category)
    var services: [ServiceItem]

    init() {}

    init(id: UUID? = nil, title: String) {
        self.id = id
        self.title = title
    }
}