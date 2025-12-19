import Vapor
import Fluent

final class MasterSchedule: Model, Content {
    static let schema = "master_schedules"

    @ID(key: .id)
    var id: UUID?

    // Имя мастера (как в Booking.masterName и AdminMaster.name)
    @Field(key: "master_name")
    var masterName: String

    // Дата (день) — храним Date, но используем как “начало дня”
    @Field(key: "day")
    var day: Date

    // Список доступных слотов (например ["10:00","11:00"])
    @Field(key: "slots")
    var slots: [String]

    // Быстро отключить день
    @Field(key: "is_closed")
    var isClosed: Bool

    // Авто-обновление времени изменения записи
    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    init() {}

    init(
        id: UUID? = nil,
        masterName: String,
        day: Date,
        slots: [String],
        isClosed: Bool = false
    ) {
        self.id = id
        self.masterName = masterName
        self.day = day
        self.slots = slots
        self.isClosed = isClosed
    }
}
