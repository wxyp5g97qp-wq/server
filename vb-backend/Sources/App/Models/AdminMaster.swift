import Vapor
import Fluent

final class AdminMaster: Model, Content {
    static let schema = "admin_masters"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "name")
    var name: String

    /// Категории, в которых работает мастер (например ["Тонировка", "Бронирование"])
    @Field(key: "categories")
    var categories: [String]

    @Field(key: "image_url")
    var imageURL: String?

    init() {}

    init(
        id: UUID? = nil,
        name: String,
        categories: [String],
        imageURL: String? = nil
    ) {
        self.id = id
        self.name = name
        self.categories = categories
        self.imageURL = imageURL
    }
}