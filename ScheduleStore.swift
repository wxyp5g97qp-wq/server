import SwiftUI
import Combine

// MARK: - Простые модели расписания

/// Шаблон часов работы (для будней/выходных)
struct WorkingHours: Equatable, Codable {
    var isActive: Bool = true
    var startHour: Int = 9
    var startMinute: Int = 0
    var endHour: Int = 19
    var endMinute: Int = 0

    var slotStepMinutes: Int = 30

    var hasLunch: Bool = false
    var lunchStartHour: Int = 13
    var lunchStartMinute: Int = 0
    var lunchEndHour: Int = 14
    var lunchEndMinute: Int = 0
}

/// Шаблон расписания мастера
struct MasterSchedule: Equatable, Codable {
    var weekday: WorkingHours = WorkingHours()
    var weekend: WorkingHours = {
        var w = WorkingHours()
        w.isActive = false
        return w
    }()

    /// Закрытые даты (без времени) — ручное закрытие админом.
    /// Сохраняем как yyyy-MM-dd string для простоты.
    var closedDateKeys: Set<String> = []

    /// Даты, занятые целиком из‑за all‑day брони (durationMinutes == 0).
    /// Это не ручное закрытие, а следствие записи “весь день”.
    var busyAllDayDateKeys: Set<String> = []
}

// MARK: - Хранилище расписаний и слотов

final class ScheduleStore: ObservableObject {
    @Published private(set) var schedules: [String: MasterSchedule] = [:]
    @Published private(set) var slots: [String: [String: [String]]] = [:]

    // Дополнительно открытые месяцы админом (поверх BookingCalendarMock.months)
    @Published var openedMonths: [BookingCalendarMonth] = [] {
        didSet { persistOpenedMonths() }
    }

    private let openedMonthsKey = "openedMonths_v1"

    init() {
        loadOpenedMonths()
    }

    private func persistOpenedMonths() {
        do {
            let data = try JSONEncoder().encode(openedMonths)
            UserDefaults.standard.set(data, forKey: openedMonthsKey)
        } catch {
            // Можно логировать ошибку кодирования
        }
    }

    private func loadOpenedMonths() {
        guard let data = UserDefaults.standard.data(forKey: openedMonthsKey) else { return }
        do {
            let decoded = try JSONDecoder().decode([BookingCalendarMonth].self, from: data)
            openedMonths = decoded
        } catch {
            // Можно логировать ошибку декодирования
        }
    }

    static func key(for date: Date) -> String {
        let cal = BookingCalendarMock.calendar
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 0
        let m = comps.month ?? 0
        let d = comps.day ?? 0
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    private static func dates(in month: BookingCalendarMonth, fromDay: Int, toDay: Int) -> [Date] {
        let cal = BookingCalendarMock.calendar
        let start = min(fromDay, toDay)
        let end = max(fromDay, toDay)
        var result: [Date] = []
        for day in start...end {
            let comps = DateComponents(year: month.year, month: month.month, day: day)
            if let date = cal.date(from: comps) {
                result.append(date)
            }
        }
        return result
    }

    func schedule(for masterName: String) -> MasterSchedule {
        schedules[masterName] ?? MasterSchedule()
    }

    func updateSchedule(for masterName: String, _ schedule: MasterSchedule) {
        schedules[masterName] = schedule
    }

    // MARK: - Закрытие дат (ручное)

    func setClosed(_ dates: [Date], for masterName: String) {
        var s = schedule(for: masterName)
        dates.forEach { s.closedDateKeys.insert(Self.key(for: $0)) }
        updateSchedule(for: masterName, s)
    }

    func openDates(_ dates: [Date], for masterName: String) {
        var s = schedule(for: masterName)
        dates.forEach { s.closedDateKeys.remove(Self.key(for: $0)) }
        updateSchedule(for: masterName, s)
    }

    func setClosed(in month: BookingCalendarMonth, fromDay: Int, toDay: Int, for masterName: String) {
        let dates = Self.dates(in: month, fromDay: fromDay, toDay: toDay)
        setClosed(dates, for: masterName)
    }

    func openDates(in month: BookingCalendarMonth, fromDay: Int, toDay: Int, for masterName: String) {
        let dates = Self.dates(in: month, fromDay: fromDay, toDay: toDay)
        openDates(dates, for: masterName)
    }

    func isClosed(_ date: Date, for masterName: String) -> Bool {
        let key = Self.key(for: date)
        return schedule(for: masterName).closedDateKeys.contains(key)
    }

    // MARK: - “Весь день занят” (автоматически, от all‑day брони)

    /// Пометить конкретный день занятым "целиком" для мастера (не ручное закрытие)
    func markWholeDayBusy(_ date: Date, for masterName: String) {
        var s = schedule(for: masterName)
        s.busyAllDayDateKeys.insert(Self.key(for: date))
        updateSchedule(for: masterName, s)
    }

    /// Снять пометку "занят целиком" (если отменили бронь и т.п.)
    func unmarkWholeDayBusy(_ date: Date, for masterName: String) {
        var s = schedule(for: masterName)
        s.busyAllDayDateKeys.remove(Self.key(for: date))
        updateSchedule(for: masterName, s)
    }

    func isBusyAllDay(_ date: Date, for masterName: String) -> Bool {
        let key = Self.key(for: date)
        return schedule(for: masterName).busyAllDayDateKeys.contains(key)
    }

    /// Композитная проверка доступности (для UI выбора даты)
    func isDateUnavailable(_ date: Date, for masterName: String) -> Bool {
        return isClosed(date, for: masterName) || isBusyAllDay(date, for: masterName)
    }

    // MARK: - Слоты

    func slots(for date: Date, masterName: String) -> [String] {
        let key = Self.key(for: date)
        return slots[masterName]?[key] ?? []
    }

    func slotsExist(for date: Date, masterName: String) -> Bool {
        !slots(for: date, masterName: masterName).isEmpty
    }

    func saveSlots(_ times: [String], for date: Date, masterName: String) {
        let key = Self.key(for: date)
        var map = slots[masterName] ?? [:]
        map[key] = times.sorted()
        slots[masterName] = map
    }

    func deleteSlots(for date: Date, masterName: String) {
        let key = Self.key(for: date)
        guard var map = slots[masterName] else { return }
        map[key] = nil
        slots[masterName] = map
    }

    // Генерация слотов по шаблону
    func generateSlots(for date: Date, masterName: String) -> [String] {
        let cal = BookingCalendarMock.calendar
        let weekdayIdx = cal.component(.weekday, from: date)
        let isWeekend = weekdayIdx == 1 || weekdayIdx == 7

        let tpl = schedule(for: masterName)
        let wh = isWeekend ? tpl.weekend : tpl.weekday
        guard wh.isActive else { return [] }

        func minutes(_ h: Int, _ m: Int) -> Int { h * 60 + m }

        let start = minutes(wh.startHour, wh.startMinute)
        let end = minutes(wh.endHour, wh.endMinute)
        let step = max(5, wh.slotStepMinutes)

        let lunchStart = minutes(wh.lunchStartHour, wh.lunchStartMinute)
        let lunchEnd = minutes(wh.lunchEndHour, wh.lunchEndMinute)

        var result: [String] = []
        var cur = start
        while cur + step <= end {
            let inLunch = wh.hasLunch && cur >= lunchStart && cur < lunchEnd
            if !inLunch {
                let hh = cur / 60
                let mm = cur % 60
                result.append(String(format: "%02d:%02d", hh, mm))
            }
            cur += step
        }

        // Фильтрация для сегодняшней даты
        let calToday = cal.startOfDay(for: Date())
        if cal.isDate(date, inSameDayAs: calToday) {
            let now = Date()
            let comps = cal.dateComponents([.hour, .minute], from: now)
            let nowMinutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
            result = result.filter { s in
                let p = s.split(separator: ":")
                guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return false }
                return (h * 60 + m) >= nowMinutes
            }
        }

        return result
    }

    // MARK: - Открытие следующего месяца

    func nextMonth(after month: BookingCalendarMonth) -> BookingCalendarMonth? {
        let cal = BookingCalendarMock.calendar
        let comps = DateComponents(year: month.year, month: month.month, day: 1)
        guard let date = cal.date(from: comps),
              let next = cal.date(byAdding: .month, value: 1, to: date) else { return nil }

        let y = cal.component(.year, from: next)
        let m = cal.component(.month, from: next)

        // Локализованный тайтл “MMMM”
        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.dateFormat = "LLLL"
        let titleMonth = df.string(from: next).capitalized

        return BookingCalendarMonth(year: y, month: m, title: titleMonth)
    }

    func openMonth(_ month: BookingCalendarMonth) {
        // добавляем, если ещё нет
        if !openedMonths.contains(where: { $0.year == month.year && $0.month == month.month }) {
            openedMonths.append(month)
        }
    }
}
