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

    // 🔗 Пользователь
    @Parent(key: "user_id")
    var user: User

    // 🔗 Машина (может быть nil)
    @OptionalParent(key: "car_id")
    var car: Car?

    // 📋 Данные услуги
    @Field(key: "service_title")
    var serviceTitle: String

    @Field(key: "master_name")
    var masterName: String

    // 🗓 Дата записи (как пришла от клиента)
    @Field(key: "date")
    var date: Date

    // ✅ День без времени (для фильтрации и MasterSchedule)
    @Field(key: "day")
    var day: Date

    @Field(key: "time")
    var time: String

    // 📞 Клиент
    @OptionalField(key: "client_phone")
    var clientPhone: String?

    // 💰 Цена
    @OptionalField(key: "price")
    var price: Int?

    // 📌 Статус
    @Field(key: "status")
    var status: BookingStatus

    @Field(key: "is_confirmed")
    var isConfirmed: Bool

    // ⏱
    @Field(key: "created_at")
    var createdAt: Date

    init() {}

    init(
        userID: UUID,
        carID: UUID?,
        serviceTitle: String,
        masterName: String,
        date: Date,
        time: String,
        clientPhone: String?
    ) {
        self.$user.id = userID
        self.$car.id = carID

        self.serviceTitle = serviceTitle
        self.masterName = masterName

        self.date = date
        self.day = Booking.startOfDay(date)

        self.time = time
        self.clientPhone = clientPhone

        self.price = nil
        self.status = .active
        self.isConfirmed = false
        self.createdAt = Date()
    }

    // MARK: - Helpers

    private static func startOfDay(_ date: Date) -> Date {
        let cal = Calendar(identifier: .gregorian)
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return cal.date(from: comps) ?? date
    }
}
