import Vapor
import Fluent

enum BookingStatus: String, Codable, Content {
    case active
    case cancelled
    case completed
}

final class Booking: Model, Content {
    static let schema = "bookings"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "service_title")
    var serviceTitle: String

    @Field(key: "master_name")
    var masterName: String

    @Field(key: "date")
    var date: Date

    @Field(key: "time")
    var time: String

    @Field(key: "car_plate")
    var carPlate: String

    @Field(key: "created_at")
    var createdAt: Date

    @Field(key: "status")
    var status: BookingStatus

    @Field(key: "price")
    var price: Int?

    @Field(key: "client_phone")
    var clientPhone: String?

    @Field(key: "is_confirmed")
    var isConfirmed: Bool

    init() {}

    init(
        id: UUID? = nil,
        serviceTitle: String,
        masterName: String,
        date: Date,
        time: String,
        carPlate: String,
        createdAt: Date = Date(),
        status: BookingStatus = .active,
        price: Int? = nil,
        clientPhone: String? = nil,
        isConfirmed: Bool = false
    ) {
        self.id = id
        self.serviceTitle = serviceTitle
        self.masterName = masterName
        self.date = date
        self.time = time
        self.carPlate = carPlate
        self.createdAt = createdAt
        self.status = status
        self.price = price
        self.clientPhone = clientPhone
        self.isConfirmed = isConfirmed
    }
}