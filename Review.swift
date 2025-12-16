import Vapor
import Fluent

final class Review: Model, Content {
    static let schema = "reviews"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "booking_id")
    var booking: Booking

    @Field(key: "text")
    var text: String

    @Field(key: "created_at")
    var createdAt: Date

    @Field(key: "car_brand")
    var carBrand: String?

    @Field(key: "car_model")
    var carModel: String?

    @Field(key: "image_url")
    var imageURL: String?

    @Field(key: "is_approved")
    var isApproved: Bool

    init() {}

    init(
        id: UUID? = nil,
        bookingID: UUID,
        text: String,
        createdAt: Date = Date(),
        carBrand: String? = nil,
        carModel: String? = nil,
        imageURL: String? = nil,
        isApproved: Bool = false
    ) {
        self.id = id
        self.$booking.id = bookingID
        self.text = text
        self.createdAt = createdAt
        self.carBrand = carBrand
        self.carModel = carModel
        self.imageURL = imageURL
        self.isApproved = isApproved
    }
}