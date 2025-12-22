import SwiftUI

// MARK: - Календарные модели и утилиты (общие для всего проекта)

public struct BookingCalendarMonth: Codable, Equatable {
    public let year: Int
    public let month: Int
    public let title: String
    public let closedDays: Set<Int>   // для совместимости, в админке не используется

    public init(year: Int, month: Int, title: String, closedDays: Set<Int> = []) {
        self.year = year
        self.month = month
        self.title = title
        self.closedDays = closedDays
    }
}

public enum BookingCalendarMock {
    public static let calendar: Calendar = {
        var c = Calendar.current
        c.locale = Locale(identifier: "ru_RU")
        c.firstWeekday = 2 // недели с понедельника
        return c
    }()

    // Месяцы, которые показываем (пример)
    public static let months: [BookingCalendarMonth] = [
        BookingCalendarMonth(
            year: 2025,
            month: 11,
            title: "Ноябрь"
        ),
        BookingCalendarMonth(
            year: 2025,
            month: 12,
            title: "Декабрь"
        )
    ]

    public static func numberOfDays(in month: BookingCalendarMonth) -> Int {
        let comps = DateComponents(year: month.year, month: month.month)
        let date = calendar.date(from: comps)!
        return calendar.range(of: .day, in: .month, for: date)!.count
    }

    public static func firstWeekdayOffset(in month: BookingCalendarMonth) -> Int {
        let comps = DateComponents(year: month.year, month: month.month, day: 1)
        let date = calendar.date(from: comps)!
        let weekday = calendar.component(.weekday, from: date)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        return offset
    }
}
