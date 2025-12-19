import Vapor
import Fluent

final class Car: Model, Content {
    static let schema = "cars"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "user_id")
    var user: User

    @Field(key: "plate")
    var plate: String

    @Field(key: "brand")
    var brand: String

    @Field(key: "model")
    var model: String

    @OptionalField(key: "year")
    var year: Int?

    @OptionalField(key: "body_type")
    var bodyType: String?

    @Field(key: "created_at")
    var createdAt: Date

    init() {}

    init(
        id: UUID? = nil,
        userID: UUID,
        plate: String,
        brand: String,
        model: String,
        year: Int? = nil,
        bodyType: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.$user.id = userID
        self.plate = plate
        self.brand = brand
        self.model = model
        self.year = year
        self.bodyType = bodyType
        self.createdAt = createdAt
    }
}
