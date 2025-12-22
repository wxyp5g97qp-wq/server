import Vapor
import Fluent

enum PostType: String, Codable, Content {
    case news
    case promo
}

final class Post: Model, Content {
    static let schema = "posts"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "type")
    var type: PostType        // .news / .promo

    @Field(key: "author_name")
    var authorName: String

    @Field(key: "car_name")
    var carName: String

    @Field(key: "date_string")
    var dateString: String

    @Field(key: "text")
    var text: String

    /// Ссылки на картинки (когда сделаем upload, сюда пойдут URL’ы)
    @Field(key: "image_urls")
    var imageURLs: [String]

    init() {}

    init(
        id: UUID? = nil,
        type: PostType,
        authorName: String,
        carName: String,
        dateString: String,
        text: String,
        imageURLs: [String] = []
    ) {
        self.id = id
        self.type = type
        self.authorName = authorName
        self.carName = carName
        self.dateString = dateString
        self.text = text
        self.imageURLs = imageURLs
    }
}