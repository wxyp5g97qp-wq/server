import SwiftUI

// MARK: - Откуда открыт экран выбора даты/времени

enum BookingTimeSource {
    case userFlowFromMaster
    case userFromSummary
    case adminFromSummary
}

// MARK: - Экран «Выберите время»

struct BookingTimeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var bookingFlow: BookingFlowState
    @EnvironmentObject var scheduleStore: ScheduleStore

    let source: BookingTimeSource

    @State private var currentMonthIndex: Int = 0
    @State private var selectedDate: Date? = nil
    @State private var selectedTime: String? = nil
    @State private var expandedParts: Set<PartOfDay>

    @State private var goToUserCarSelection: Bool = false
    @State private var goToAdminSummary: Bool = false

    private let calendar = BookingCalendarMock.calendar

    // Базовые (из моков) и не прошедшие — как было
    private var filteredMockMonths: [BookingCalendarMonth] {
        let todayStart = calendar.startOfDay(for: Date())
        return BookingCalendarMock.months.filter { month in
            let comps = DateComponents(year: month.year, month: month.month)
            guard
                let monthDate = calendar.date(from: comps),
                let range = calendar.range(of: .day, in: .month, for: monthDate),
                let lastDay = range.last,
                let lastDate = calendar.date(from: DateComponents(year: month.year, month: month.month, day: lastDay))
            else { return false }
            return lastDate >= todayStart
        }
    }

    // Добавляем сюда открытые админом месяцы scheduleStore.openedMonths (без дублей)
    private var months: [BookingCalendarMonth] {
        let base = filteredMockMonths
        let extra = scheduleStore.openedMonths.filter { m in
            !base.contains(where: { $0.year == m.year && $0.month == m.month })
        }
        return base + extra
    }

    private var hasMonths: Bool { !months.isEmpty }

    private var currentMonth: BookingCalendarMonth? {
        guard hasMonths else { return nil }
        return months[min(currentMonthIndex, max(0, months.count - 1))]
    }

    // Режим "весь день"
    private var isWholeDayService: Bool {
        if let d = bookingFlow.selectedService?.durationMinutes { return d == 0 }
        return false
    }

    private var isFormValid: Bool {
        if isWholeDayService {
            return selectedDate != nil
        } else {
            return selectedDate != nil && selectedTime != nil
        }
    }

    // MARK: - Слоты для выбранной даты с учётом длительности услуги и занятых окон

    private var filteredSlotsForSelectedDate: [String] {
        guard
            let date = selectedDate,
            let masterName = bookingFlow.selectedMaster?.name
        else { return [] }

        // Для "весь день" слоты не нужны
        if isWholeDayService { return [] }

        // 1. Базовые открытые слоты (из расписания)
        let baseSlots = scheduleStore.slots(for: date, masterName: masterName).isEmpty
        ? scheduleStore.generateSlots(for: date, masterName: masterName)
        : scheduleStore.slots(for: date, masterName: masterName)

        // 2. Если нет выбранной услуги — показываем как есть
        guard let duration = bookingFlow.selectedService?.durationMinutes, duration > 0 else {
            return baseSlots
        }

        // 3. Преобразуем в минуты
        let openMinutes = Set(baseSlots.compactMap { timeStringToMinutes($0) })
        let step = scheduleStore.schedule(for: masterName).weekday.slotStepMinutes // используем шаг шаблона (в день может отличаться, но упрощаем)
        let bookingsOnDay = bookingsIntervals(on: date, for: masterName) // занятые интервалы в минутах

        // 4. Фильтрация: слот t годится, если [t, t+duration) покрыт открытыми и не пересекается с бронями
        let validStarts: [Int] = openMinutes.sorted().filter { start in
            guard isIntervalCoveredByOpenSlots(start: start, duration: duration, step: step, openMinutes: openMinutes) else { return false }
            return !isIntersectingWithBookings(start: start, duration: duration, bookings: bookingsOnDay)
        }

        // 5. Вернём отформатированные строки
        return validStarts.map { minutesToTimeString($0) }
    }

    // Разбивка по частям дня
    private var slotsByPart: [PartOfDay: [String]] {
        var map: [PartOfDay: [String]] = [.morning: [], .day: [], .evening: []]
        for t in filteredSlotsForSelectedDate {
            let comps = t.split(separator: ":")
            if comps.count == 2, let h = Int(comps[0]) {
                if (6...11).contains(h) {
                    map[.morning, default: []].append(t)
                } else if (12...17).contains(h) {
                    map[.day, default: []].append(t)
                } else if (18...23).contains(h) || (0...5).contains(h) {
                    map[.evening, default: []].append(t)
                }
            }
        }
        for key in map.keys {
            map[key]?.sort()
        }
        return map
    }

    init(source: BookingTimeSource) {
        self.source = source
        _expandedParts = State(initialValue: Set(PartOfDay.allCases))
    }

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            if let month = currentMonth {
                // Контент с дополнительным нижним отступом,
                // чтобы его не перекрывала закреплённая панель.
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        header

                        monthPickerRow(month: month)

                        // Календарь как в админке, но одиночный выбор даты
                        CalendarMonthUserView(
                            month: month,
                            isClosed: { day in
                                let comps = DateComponents(year: month.year, month: month.month, day: day)
                                guard let date = calendar.date(from: comps) else { return true }
                                // Закрываем прошедшие даты
                                let todayStart = calendar.startOfDay(for: Date())
                                if date < todayStart { return true }
                                // Закрыто или занят целый день по расписанию мастера
                                guard let masterName = bookingFlow.selectedMaster?.name else { return true }
                                return scheduleStore.isDateUnavailable(date, for: masterName)
                            },
                            selectedDate: $selectedDate
                        )
                        .padding(.horizontal, 21)

                        legend

                        // Раздел со слотами показываем только если услуга НЕ "весь день"
                        if !isWholeDayService {
                            VStack(spacing: 16) {
                                ForEach(PartOfDay.allCases, id: \.self) { part in
                                    TimeSectionView(
                                        part: part,
                                        times: slotsByPart[part] ?? [],
                                        isExpanded: expandedParts.contains(part),
                                        selectedTime: $selectedTime,
                                        toggleExpanded: {
                                            if expandedParts.contains(part) {
                                                expandedParts.remove(part)
                                            } else {
                                                expandedParts.insert(part)
                                            }
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 21)
                        }
                    }
                    .padding(.bottom, 120) // запас под закреплённую панель
                }
            } else {
                VStack(spacing: 16) {
                    header
                    Text("Нет доступных дат для записи")
                        .font(AppFont.roll1.font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundColor(Color("G3"))
                    Spacer()
                }
            }

            // Закреплённая нижняя панель с визуальной подложкой и кнопкой «Далее»
            VStack(spacing: 0) {
                Spacer()

                // Градиентная подложка
                LinearGradient(
                    colors: [
                        Color("BackgroundPrimary").opacity(0.0),
                        Color("BackgroundPrimary").opacity(0.95)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 60)
                .allowsHitTesting(false)

                // Сплошная подложка + кнопка
                ZStack {
                    Color("BackgroundPrimary").opacity(0.95)
                        .ignoresSafeArea(edges: .bottom)

                    HStack {
                        Button {
                            confirmTime()
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(isFormValid ? Color("W2") : Color("G4"))
                                Text("Далее")
                                    .font(AppFont.lead2.font)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .foregroundColor(isFormValid ? Color("B4") : Color("W2"))
                            }
                            .frame(height: 60)
                        }
                        .disabled(!isFormValid)
                    }
                    .padding(.horizontal, 21)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                }
            }
            .allowsHitTesting(true)
        }
        .navigationBarBackButtonHidden(true)
        .onChange(of: selectedDate) { _, _ in
            selectedTime = nil
        }
        .onAppear {
            selectedDate = bookingFlow.selectedDate
            selectedTime = bookingFlow.selectedTime
            if hasMonths {
                currentMonthIndex = min(currentMonthIndex, months.count - 1)
            }
        }
        .navigationDestination(isPresented: $goToUserCarSelection) {
            SelectCarView().environmentObject(bookingFlow)
        }
        .navigationDestination(isPresented: $goToAdminSummary) {
            BookingSummaryView().environmentObject(bookingFlow)
        }
    }

    private func confirmTime() {
        guard isFormValid,
              let date = selectedDate else { return }

        bookingFlow.selectedDate = date

        if isWholeDayService {
            // Помечаем день занятым для мастера (весь день)
            if let masterName = bookingFlow.selectedMaster?.name {
                scheduleStore.markWholeDayBusy(date, for: masterName)
            }
            // Сохраняем специальную метку времени для "весь день"
            bookingFlow.selectedTime = "весь день"
        } else {
            guard let time = selectedTime else { return }
            bookingFlow.selectedTime = time
        }

        switch source {
        case .userFlowFromMaster:
            if bookingFlow.userRole == .user {
                goToUserCarSelection = true
            } else {
                goToAdminSummary = true
            }
        case .userFromSummary, .adminFromSummary:
            dismiss()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image("icon_back").renderingMode(.template).foregroundColor(Color("W2"))
            }
            Text(isWholeDayService ? "Выберите дату" : "Выберите время")
                .font(AppFont.lead1.font)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundColor(Color("W2"))
            Spacer()
        }
        .padding(.horizontal, 21)
        .padding(.top, 24)
    }

    private func monthPickerRow(month: BookingCalendarMonth) -> some View {
        HStack {
            Menu {
                ForEach(months.indices, id: \.self) { index in
                    Button(months[index].title) {
                        currentMonthIndex = index
                        selectedDate = nil
                        selectedTime = nil
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(month.title)
                        .font(AppFont.roll1.font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundColor(Color("B4"))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color("B4"))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color("W2")))
            }
            Spacer()
        }
        .padding(.horizontal, 21)
    }

    private var legend: some View {
        HStack(spacing: 24) {
            HStack(spacing: 6) {
                Circle().fill(Color("R1")).frame(width: 10, height: 10)
                Text("Запись закрыта")
                    .font(AppFont.roll1.font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundColor(Color("G3"))
            }
            HStack(spacing: 6) {
                Circle().fill(Color("W2")).frame(width: 10, height: 10)
                Text("Дата выбрана")
                    .font(AppFont.roll1.font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundColor(Color("G3"))
            }
            Spacer()
        }
        .padding(.horizontal, 21)
    }

    // MARK: - Вспомогательные функции слотов/времени

    private func timeStringToMinutes(_ s: String) -> Int? {
        let p = s.split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        return h * 60 + m
    }

    private func minutesToTimeString(_ m: Int) -> String {
        let h = m / 60
        let mm = m % 60
        return String(format: "%02d:%02d", h, mm)
    }

    private func isIntervalCoveredByOpenSlots(start: Int, duration: Int, step: Int, openMinutes: Set<Int>) -> Bool {
        // Проверяем, что последовательные точки [start, start+step, start+2*step, ...] до конца интервала присутствуют в openMinutes
        let endExclusive = start + duration
        var cur = start
        while cur < endExclusive {
            if !openMinutes.contains(cur) { return false }
            cur += step
        }
        // Крайняя точка endExclusive не обязана быть слотом начала — важен последний стартовый слот внутри интервала
        return true
    }

    // Собираем интервалы занятых записей этого мастера на эту дату
    private func bookingsIntervals(on date: Date, for masterName: String) -> [(start: Int, end: Int)] {
        let cal = calendar
        let dayBookings = bookingFlow.bookings.filter {
            $0.masterName == masterName && cal.isDate($0.date, inSameDayAs: date) && $0.status == .active
        }
        var result: [(Int, Int)] = []
        for b in dayBookings {
            guard let start = timeStringToMinutes(b.time) else { continue }
            // ВНИМАНИЕ: у старых броней нет длительности — примем минимальный блок равным шагу
            let step = scheduleStore.schedule(for: masterName).weekday.slotStepMinutes
            let dur = bookingFlow.selectedService?.durationMinutes ?? step
            result.append((start, start + dur))
        }
        return result
    }

    private func isIntersectingWithBookings(start: Int, duration: Int, bookings: [(start: Int, end: Int)]) -> Bool {
        let s1 = start
        let e1 = start + duration
        for (s2, e2) in bookings {
            if max(s1, s2) < min(e1, e2) {
                return true
            }
        }
        return false
    }
}

// MARK: - Части дня

enum PartOfDay: String, CaseIterable {
    case morning = "Утро"
    case day     = "День"
    case evening = "Вечер"
}

struct TimeSectionView: View {
    let part: PartOfDay
    let times: [String]
    let isExpanded: Bool

    @Binding var selectedTime: String?
    let toggleExpanded: () -> Void

    // адаптивная сетка как в редакторе времени
    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 96, maximum: 140), spacing: 12, alignment: .top)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggleExpanded) {
                HStack {
                    Text(part.rawValue)
                        .font(AppFont.lead3.font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundColor(Color("W2"))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .foregroundColor(Color("W2"))
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                if times.isEmpty {
                    Text("Нет слотов")
                        .font(AppFont.subtitle.font)
                        .foregroundColor(Color("G3"))
                        .padding(.top, 4)
                } else {
                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                        ForEach(times, id: \.self) { time in
                            let isSelected = (time == selectedTime)
                            Button {
                                selectedTime = isSelected ? nil : time
                            } label: {
                                Text(time)
                                    .font(AppFont.roll1.font)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .foregroundColor(isSelected ? Color("B4") : Color("W2"))
                                    .frame(minWidth: 96)
                                    .frame(height: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(isSelected ? Color("W2") : Color("B1"))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 2)
                }
            }

            if !isExpanded {
                Rectangle()
                    .fill(Color("G4").opacity(0.35))
                    .frame(height: 1)
                    .padding(.top, 1)
            }
        }
        .padding(.bottom, isExpanded ? 12 : 24)
    }
}

// MARK: - Календарь (как у админа, но с одиночным выбором)

private struct CalendarMonthUserView: View {
    let month: BookingCalendarMonth
    let isClosed: (Int) -> Bool

    @Binding var selectedDate: Date?

    private let calendar = BookingCalendarMock.calendar

    private var daysCount: Int { BookingCalendarMock.numberOfDays(in: month) }
    private var firstDayOffset: Int { BookingCalendarMock.firstWeekdayOffset(in: month) }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .center), count: 7)
        let weekdaySymbols = weekdayShortSymbols()

        LazyVGrid(columns: columns, spacing: 6) {
            // заголовки дней недели
            ForEach(weekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(AppFont.roll1.font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundColor(Color("G3"))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 24)
            }

            // пустые ячейки до первого числа
            ForEach(0..<firstDayOffset, id: \.self) { _ in
                Color.clear.frame(height: 32)
            }

            // дни месяца
            ForEach(1...daysCount, id: \.self) { day in
                dayCell(day: day)
            }
        }
        .padding(.top, 4)
    }

    private func weekdayShortSymbols() -> [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let fromMonday = Array(symbols[1...]) + [symbols[0]]
        return fromMonday.map { String($0.prefix(2)) }
    }

    private func dayCell(day: Int) -> some View {
        let comps = DateComponents(year: month.year, month: month.month, day: day)
        guard let date = calendar.date(from: comps) else {
            return AnyView(EmptyView())
        }

        let selected = selectedDate.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let closed = isClosed(day)

        let textColor: Color
        let bgColor: Color?

        if closed {
            bgColor = Color("R1")
            textColor = .white
        } else if selected {
            bgColor = Color("W2")
            textColor = Color("B4")
        } else {
            bgColor = nil
            textColor = Color("W2")
        }

        return AnyView(
            Button {
                guard !closed else { return }
                if selected {
                    selectedDate = nil
                } else {
                    selectedDate = date
                }
            } label: {
                ZStack {
                    if let bgColor {
                        Circle().fill(bgColor)
                    }
                    Text("\(day)")
                        .font(AppFont.roll1.font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundColor(textColor)
                }
                .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
        )
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        BookingTimeView(source: .userFlowFromMaster)
            .environmentObject(BookingFlowState())
            .environmentObject(ScheduleStore())
            .preferredColorScheme(.dark)
    }
}
