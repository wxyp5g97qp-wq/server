import Vapor
import Fluent

final class ServiceItem: Model, Content {
    static let schema = "service_items"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "category_id")
    var category: ServiceCategory

    @Field(key: "title")
    var title: String

    @Field(key: "area")
    var area: String

    @Field(key: "duration_minutes")
    var durationMinutes: Int

    @Field(key: "price_rubles")
    var priceRubles: Int

    @Field(key: "image_url")
    var imageURL: String?

    init() {}

    init(
        id: UUID? = nil,
        categoryID: UUID,
        title: String,
        area: String,
        durationMinutes: Int,
        priceRubles: Int,
        imageURL: String? = nil
    ) {
        self.id = id
        self.$category.id = categoryID
        self.title = title
        self.area = area
        self.durationMinutes = durationMinutes
        self.priceRubles = priceRubles
        self.imageURL = imageURL
    }
}

// DTO для ответа, ближе к твоему ServiceItem в iOS
struct ServiceItemResponse: Content {
    let id: UUID?
    let title: String
    let area: String
    let durationMinutes: Int
    let priceRubles: Int
    let priceText: String
    let imageURL: String?
}

struct ServiceCategoryResponse: Content {
    let id: UUID?
    let title: String
    let services: [ServiceItemResponse]
}

extension ServiceItem {
    func toResponse() -> ServiceItemResponse {
        ServiceItemResponse(
            id: id,
            title: title,
            area: area,
            durationMinutes: durationMinutes,
            priceRubles: priceRubles,
            priceText: "от \(priceRubles) ₽",
            imageURL: imageURL
        )
    }
}