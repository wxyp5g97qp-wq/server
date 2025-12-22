//
//  AdminCallendarView.swift
//  VBunker31
//
//  Created by Владислав Калашников on 03.12.2025.
//

import SwiftUI
import Combine

// ВНИМАНИЕ:
// Определения WorkingHours / MasterSchedule / ScheduleStore вынесены
// в отдельный файл ScheduleStore.swift, чтобы не было дублей типов.

// MARK: - Главный экран "Календарь" (для админа)

struct AdminCallendarView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState
    @EnvironmentObject var scheduleStore: ScheduleStore

    @State private var currentMonthIndex: Int = 0
    @State private var selectedDates: Set<Date> = []

    @State private var showMasterSelector = false
    @State private var showTimeTemplateEditor = false
    @State private var showDayPlanner = false
    @State private var showRangeSheet = false

    // Alert для открытия следующего месяца
    @State private var showOpenNextMonthAlert = false
    @State private var pendingNextMonthTitle: String = ""
    @State private var pendingNextMonth: BookingCalendarMonth? = nil

    private var filteredMonths: [BookingCalendarMonth] {
        let cal = BookingCalendarMock.calendar
        let todayStart = cal.startOfDay(for: Date())
        return BookingCalendarMock.months.filter { month in
            let comps = DateComponents(year: month.year, month: month.month)
            guard
                let monthDate = cal.date(from: comps),
                let range = cal.range(of: .day, in: .month, for: monthDate),
                let lastDay = range.last,
                let lastDate = cal.date(from: DateComponents(year: month.year, month: month.month, day: lastDay))
            else { return false }
            return lastDate >= todayStart
        }
    }

    // months = системные (фильтрованные) + дополнительно открытые админом (поверх BookingCalendarMock.months)
    private var months: [BookingCalendarMonth] {
        let base = filteredMonths
        let extra = scheduleStore.openedMonths.filter { m in
            !base.contains(where: { $0.year == m.year && $0.month == m.month })
        }
        return base + extra
    }

    private var currentMonth: BookingCalendarMonth { months[safe: currentMonthIndex] ?? months.first! }

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 16) {
                header

                // Если мастер не выбран — показываем подсказку и кнопку выбора,
                // и не рендерим календарь и остальные элементы
                if bookingFlow.selectedMaster == nil {
                    VStack(spacing: 12) {
                        Text("Выберите мастера для просмотра календаря")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("G3"))
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button {
                            showMasterSelector = true
                        } label: {
                            Text("Выбрать мастера")
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("B4"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 21)

                    Spacer(minLength: 0)
                } else {
                    monthPickerRow
                    calendarGrid
                    legend
                    actions
                    Spacer(minLength: 0)
                }
            }
        }
        .onAppear {
            currentMonthIndex = 0
            // Больше не открываем селектор автоматически — вместо этого показываем подсказку (см. выше)
            // Оставим автопоказ селектора только если очень нужно:
            // if bookingFlow.selectedMaster == nil { showMasterSelector = true }
        }
        .fullScreenCover(isPresented: $showMasterSelector) {
            NavigationStack {
                MasterSelectionView(onAdminFinished: {
                    showMasterSelector = false
                }, disableCategoryFilter: true) // В календаре показываем всех мастеров, без фильтра по услуге
                .environmentObject(bookingFlow)
                .environmentObject(scheduleStore)
            }
        }
        .sheet(isPresented: $showTimeTemplateEditor) {
            if let name = bookingFlow.selectedMaster?.name {
                TimeTemplateEditorView(
                    masterName: name,
                    initial: scheduleStore.schedule(for: name),
                    onSave: { updated in
                        scheduleStore.updateSchedule(for: name, updated)
                    }
                )
                .presentationDetents([.large])
            }
        }
        .sheet(isPresented: $showDayPlanner) {
            if let name = bookingFlow.selectedMaster?.name,
               let date = selectedDates.first {
                DayPlannerView(
                    masterName: name,
                    date: date,
                    existing: scheduleStore.slots(for: date, masterName: name),
                    generate: { scheduleStore.generateSlots(for: date, masterName: name) },
                    onSave: { times in
                        scheduleStore.saveSlots(times, for: date, masterName: name)
                    },
                    onClear: {
                        scheduleStore.deleteSlots(for: date, masterName: name)
                    }
                )
                .presentationDetents([.large])
                .environmentObject(scheduleStore)
            }
        }
        .sheet(isPresented: $showRangeSheet) {
            if let name = bookingFlow.selectedMaster?.name {
                DateRangeSheet(
                    month: currentMonth,
                    onApply: { fromDay, toDay, action in
                        switch action {
                        case .close:
                            scheduleStore.setClosed(in: currentMonth, fromDay: fromDay, toDay: toDay, for: name)
                        case .open:
                            scheduleStore.openDates(in: currentMonth, fromDay: fromDay, toDay: toDay, for: name)
                        }
                    }
                )
                .presentationDetents([.medium])
            }
        }
        .alert("Открыть запись на \(pendingNextMonthTitle)?", isPresented: $showOpenNextMonthAlert) {
            Button("Отмена", role: .cancel) {}
            Button("Открыть", role: .none) {
                if let next = pendingNextMonth {
                    scheduleStore.openMonth(next)
                    // Обновляем индекс на этот месяц
                    if let idx = months.firstIndex(where: { $0.year == next.year && $0.month == next.month }) {
                        currentMonthIndex = idx
                        selectedDates.removeAll()
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            if let idx2 = months.firstIndex(where: { $0.year == next.year && $0.month == next.month }) {
                                currentMonthIndex = idx2
                                selectedDates.removeAll()
                            }
                        }
                    }
                }
            }
        } message: {
            Text("Вы действительно хотите открыть запись на следующий месяц?")
        }
    }

    // MARK: - UI

    private var header: some View {
        HStack(spacing: 12) {
            Text("Календарь" + (bookingFlow.selectedMaster?.name != nil ? "/\(bookingFlow.selectedMaster!.name)" : ""))
                .typography(AppFont.lead1)
                .foregroundColor(Color("W2"))

            Spacer()

            Button {
                showRangeSheet = true
            } label: {
                Image(systemName: "calendar.badge.gearshape")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Color("W2"))
            }
            .disabled(bookingFlow.selectedMaster == nil)

            Button {
                showMasterSelector = true
            } label: {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Color("W2"))
            }
        }
        .padding(.horizontal, 21)
        .padding(.top, 24)
    }

    private var monthPickerRow: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(months.indices, id: \.self) { index in
                    Button(months[index].title) {
                        currentMonthIndex = index
                        selectedDates.removeAll()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(currentMonth.title)
                        .typography(AppFont.roll1)
                        .foregroundColor(Color("B4"))

                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color("B4"))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color("W2")))
            }

            Button {
                handleRightArrowTap()
            } label: {
                Image(systemName: "chevron.right.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(canGoToNextMonth ? Color("W2") : Color("G4"))
            }
            .disabled(!canGoToNextMonth)

            Spacer()
        }
        .padding(.horizontal, 21)
    }

    private var canGoToNextMonth: Bool {
        if currentMonthIndex + 1 < months.count { return true }
        if let _ = scheduleStore.nextMonth(after: currentMonth) { return true }
        return false
    }

    private func handleRightArrowTap() {
        if currentMonthIndex + 1 < months.count {
            currentMonthIndex += 1
            selectedDates.removeAll()
            return
        }
        guard let next = scheduleStore.nextMonth(after: currentMonth) else { return }
        pendingNextMonth = next
        pendingNextMonthTitle = next.title
        showOpenNextMonthAlert = true
    }

    private var calendarGrid: some View {
        CalendarMonthAdminView(
            month: currentMonth,
            isManuallyClosed: { day -> Bool in
                let cal = BookingCalendarMock.calendar
                let comps = DateComponents(year: currentMonth.year, month: currentMonth.month, day: day)
                guard let date = cal.date(from: comps) else { return true }

                let todayStart = cal.startOfDay(for: Date())
                if date < todayStart { return true }

                guard let masterName = bookingFlow.selectedMaster?.name else { return true }
                return scheduleStore.isClosed(date, for: masterName)
            },
            isBusyAllDay: { day -> Bool in
                let cal = BookingCalendarMock.calendar
                let comps = DateComponents(year: currentMonth.year, month: currentMonth.month, day: day)
                guard let date = cal.date(from: comps) else { return false }

                let todayStart = cal.startOfDay(for: Date())
                if date < todayStart { return false }

                guard let masterName = bookingFlow.selectedMaster?.name else { return false }
                return scheduleStore.isBusyAllDay(date, for: masterName)
            },
            selectedDates: $selectedDates
        )
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 21)
    }

    private var legend: some View {
        HStack(spacing: 24) {
            HStack(spacing: 6) {
                Circle().fill(Color("R1")).frame(width: 10, height: 10)
                Text("Закрыт вручную").typography(AppFont.roll1).foregroundColor(Color("G3"))
            }
            HStack(spacing: 6) {
                Circle().fill(Color.orange).frame(width: 10, height: 10)
                Text("Занят целый день").typography(AppFont.roll1).foregroundColor(Color("G3"))
            }
            HStack(spacing: 6) {
                Circle().fill(Color("W2")).frame(width: 10, height: 10)
                Text("Дата выбрана").typography(AppFont.roll1).foregroundColor(Color("G3"))
            }
            Spacer()
        }
        .padding(.horizontal, 21)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    openSelectedDates()
                } label: {
                    actionButton(title: "Открыть запись")
                }
                .disabled(!canModifyDates)

                Button {
                    closeSelectedDates()
                } label: {
                    actionButton(title: "Закрыть даты")
                }
                .disabled(!canModifyDates)
            }

            Button {
                showTimeTemplateEditor = true
            } label: {
                actionButton(title: "Редактор дня")
            }
            .disabled(bookingFlow.selectedMaster == nil)

            Button {
                showDayPlanner = true
            } label: {
                actionButton(title: "Редактировать время")
            }
            .disabled(bookingFlow.selectedMaster == nil || selectedDates.count != 1)
        }
        .padding(.horizontal, 21)
    }

    private func actionButton(title: String) -> some View {
        Text(title)
            .typography(AppFont.roll1)
            .foregroundColor(Color("B4"))
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
    }

    private var canModifyDates: Bool {
        bookingFlow.selectedMaster != nil && !selectedDates.isEmpty
    }

    private func closeSelectedDates() {
        guard let masterName = bookingFlow.selectedMaster?.name else { return }
        scheduleStore.setClosed(Array(selectedDates), for: masterName)
        selectedDates.removeAll()
    }

    private func openSelectedDates() {
        guard let masterName = bookingFlow.selectedMaster?.name else { return }
        scheduleStore.openDates(Array(selectedDates), for: masterName)
        selectedDates.removeAll()
    }
}

// MARK: - Календарная сетка

private struct CalendarMonthAdminView: View {
    let month: BookingCalendarMonth
    let isManuallyClosed: (Int) -> Bool
    let isBusyAllDay: (Int) -> Bool
    @Binding var selectedDates: Set<Date>

    private let calendar = BookingCalendarMock.calendar
    private var daysCount: Int { BookingCalendarMock.numberOfDays(in: month) }
    private var firstDayOffset: Int { BookingCalendarMock.firstWeekdayOffset(in: month) }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .center), count: 7)
        let weekdaySymbols = weekdayShortSymbols()

        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(weekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .typography(AppFont.roll1)
                    .foregroundColor(Color("G3"))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 24)
            }

            ForEach(0..<firstDayOffset, id: \.self) { _ in
                Color.clear.frame(height: 32)
            }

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
        guard let date = calendar.date(from: comps) else { return AnyView(EmptyView()) }

        let selected = selectedDates.contains { calendar.isDate($0, inSameDayAs: date) }
        let manual = isManuallyClosed(day)
        let busyAllDay = isBusyAllDay(day)

        let textColor: Color
        let bgColor: Color?

        if manual {
            bgColor = Color("R1")
            textColor = .white
        } else if busyAllDay {
            bgColor = .orange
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
                if selected {
                    selectedDates.remove(dateMatching(date))
                } else {
                    selectedDates.insert(date)
                }
            } label: {
                ZStack {
                    if let bgColor { Circle().fill(bgColor) }
                    Text("\(day)").typography(AppFont.roll1).foregroundColor(textColor)
                }
                .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
        )
    }

    private func dateMatching(_ date: Date) -> Date {
        let cal = calendar
        if let match = selectedDates.first(where: { cal.isDate($0, inSameDayAs: date) }) { return match }
        return date
    }
}

// MARK: - Редактор шаблонов времени

private struct TimeTemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let masterName: String
    let initial: MasterSchedule
    let onSave: (MasterSchedule) -> Void

    @State private var weekday = WorkingHours()
    @State private var weekend = WorkingHours()

    @State private var slotStepOptions = [10, 15, 20, 30, 45, 60]

    private var validationError: String? {
        if weekday.isActive {
            if !isStartBeforeEnd(weekday.startHour, weekday.startMinute, weekday.endHour, weekday.endMinute) {
                return "В будние начало должно быть раньше конца."
            }
            if weekday.hasLunch {
                if !isStartBeforeEnd(weekday.lunchStartHour, weekday.lunchStartMinute, weekday.lunchEndHour, weekday.endMinute) {
                    return "В будние начало обеда должно быть раньше конца."
                }
                if !isInside(
                    startH: weekday.startHour, startM: weekday.startMinute,
                    endH: weekday.endHour, endM: weekday.endMinute,
                    innerStartH: weekday.lunchStartHour, innerStartM: weekday.lunchStartMinute,
                    innerEndH: weekday.lunchEndHour, innerEndM: weekday.endMinute
                ) { return "Обед в будние должен быть внутри рабочего дня." }
            }
        }
        if weekend.isActive {
            if !isStartBeforeEnd(weekend.startHour, weekend.startMinute, weekend.endHour, weekend.endMinute) {
                return "В выходные начало должно быть раньше конца."
            }
            if weekend.hasLunch {
                if !isStartBeforeEnd(weekend.lunchStartHour, weekend.lunchStartMinute, weekend.lunchEndHour, weekend.endMinute) {
                    return "В выходные начало обеда должно быть раньше конца."
                }
                if !isInside(
                    startH: weekend.startHour, startM: weekend.startMinute,
                    endH: weekend.endHour, endM: weekend.endMinute,
                    innerStartH: weekend.lunchStartHour, innerStartM: weekend.lunchStartMinute,
                    innerEndH: weekend.lunchEndHour, innerEndM: weekend.endMinute
                ) { return "Обед в выходные должен быть внутри рабочего дня." }
            }
        }
        return nil
    }

    init(masterName: String, initial: MasterSchedule, onSave: @escaping (MasterSchedule) -> Void) {
        self.masterName = masterName
        self.initial = initial
        self.onSave = onSave
        _weekday = State(initialValue: initial.weekday)
        _weekend = State(initialValue: initial.weekend)
    }

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 16) {
                header

                ScrollView {
                    VStack(spacing: 14) {

                        sectionCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Начало рабочего дня")
                                    .typography(AppFont.lead2)
                                    .foregroundColor(Color("W2"))

                                timeRow(labelLeft: "Будни", prefix: "с",
                                        hour: $weekday.startHour, minute: $weekday.startMinute, isEnabled: $weekday.isActive)

                                timeRow(labelLeft: "Выходные", prefix: "с",
                                        hour: $weekend.startHour, minute: $weekend.startMinute, isEnabled: $weekend.isActive)

                                toggleRow(title: "Рабочий день (Будни)", isOn: $weekday.isActive)
                                toggleRow(title: "Рабочий день (Выходные)", isOn: $weekend.isActive)
                            }
                        }

                        sectionCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Обед")
                                        .typography(AppFont.lead2)
                                        .foregroundColor(Color("W2"))
                                    Spacer()
                                    Toggle("", isOn: Binding(
                                        get: { weekday.hasLunch || weekend.hasLunch },
                                        set: { v in weekday.hasLunch = v; weekend.hasLunch = v }
                                    ))
                                    .labelsHidden().tint(Color("W2"))
                                }

                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Будни").typography(AppFont.text).foregroundColor(Color("G3"))
                                    timeRowSimple(prefix: "Начало", preposition: "в",
                                                  hour: $weekday.lunchStartHour, minute: $weekday.lunchStartMinute,
                                                  enabled: weekday.hasLunch && weekday.isActive)
                                    timeRowSimple(prefix: "Конец", preposition: "в",
                                                  hour: $weekday.lunchEndHour, minute: $weekday.lunchEndMinute,
                                                  enabled: weekday.hasLunch && weekday.isActive)
                                }

                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Выходные").typography(AppFont.text).foregroundColor(Color("G3"))
                                    timeRowSimple(prefix: "Начало", preposition: "в",
                                                  hour: $weekend.lunchStartHour, minute: $weekend.lunchStartMinute,
                                                  enabled: weekend.hasLunch && weekend.isActive)
                                    timeRowSimple(prefix: "Конец", preposition: "в",
                                                  hour: $weekend.lunchEndHour, minute: $weekend.endMinute,
                                                  enabled: weekend.hasLunch && weekend.isActive)
                                }
                            }
                        }

                        sectionCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Окна открыты каждые")
                                    .typography(AppFont.lead2)
                                    .foregroundColor(Color("W2"))

                                HStack(spacing: 8) {
                                    ForEach(slotStepOptions, id: \.self) { value in
                                        let selected = weekday.slotStepMinutes == value && weekend.slotStepMinutes == value
                                        Text("\(value) мин.")
                                            .typography(AppFont.icon)
                                            .foregroundColor(selected ? Color("B4") : Color("W2"))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Color("W2") : Color("B1")))
                                            .onTapGesture {
                                                weekday.slotStepMinutes = value
                                                weekend.slotStepMinutes = value
                                            }
                                    }
                                }
                            }
                        }

                        sectionCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Конец рабочего дня")
                                    .typography(AppFont.lead2)
                                    .foregroundColor(Color("W2"))

                                timeRow(labelLeft: "Будни", prefix: "в",
                                        hour: $weekday.endHour, minute: $weekday.endMinute, isEnabled: $weekday.isActive)

                                timeRow(labelLeft: "Выходные", prefix: "в",
                                        hour: $weekend.endHour, minute: $weekend.endMinute, isEnabled: $weekend.isActive)
                            }
                        }

                        if let validationError {
                            Text(validationError)
                                .typography(AppFont.subtitle)
                                .foregroundColor(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }

                Button {
                    let updated = MasterSchedule(
                        weekday: weekday,
                        weekend: weekend,
                        closedDateKeys: initial.closedDateKeys,
                        busyAllDayDateKeys: initial.busyAllDayDateKeys
                    )
                    onSave(updated)
                    dismiss()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16).fill(canSave ? Color("W2") : Color("G4"))
                        Text("Сохранить")
                            .typography(AppFont.lead2)
                            .foregroundColor(canSave ? Color("B4") : Color("W2"))
                    }
                }
                .frame(height: 60)
                .padding(.horizontal, 21)
                .padding(.bottom, 24)
                .disabled(!canSave)
            }
        }
    }

    // MARK: - UI helpers (Editor)

    private var canSave: Bool { validationError == nil }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image("icon_back").renderingMode(.template).foregroundColor(Color("W2"))
            }
            Text("Редактор дня/\(masterName)")
                .typography(AppFont.lead1)
                .foregroundColor(Color("W2"))
            Spacer()
        }
        .padding(.horizontal, 21)
        .padding(.top, 24)
    }

    private func sectionCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
    }

    // Новый чип-степпер с явным значением HH:MM
    private func timeStepperChip(hour: Binding<Int>, minute: Binding<Int>, enabled: Bool) -> some View {
        let bgColor = enabled ? Color("W2") : Color("B1")
        let signColor = enabled ? Color("W2") : Color("G3")
        let signBackground = enabled ? Color("B4") : Color.clear

        return HStack(spacing: 0) {
            Button {
                guard enabled else { return }
                if minute.wrappedValue >= 5 {
                    minute.wrappedValue -= 5
                } else {
                    minute.wrappedValue = 55
                    hour.wrappedValue = (hour.wrappedValue + 23) % 24
                }
            } label: {
                Text("–")
                    .typography(AppFont.lead3)
                    .foregroundColor(signColor)
                    .frame(width: 40, height: 36)
                    .background(signBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Text(String(format: "%02d:%02d", hour.wrappedValue, minute.wrappedValue))
                .typography(AppFont.roll1)
                .foregroundColor(enabled ? Color("B4") : Color("W2"))
                .frame(minWidth: 64)
                .padding(.horizontal, 8)

            Button {
                guard enabled else { return }
                if minute.wrappedValue <= 55 {
                    minute.wrappedValue += 5
                } else {
                    minute.wrappedValue = 0
                    hour.wrappedValue = (hour.wrappedValue + 1) % 24
                }
            } label: {
                Text("+")
                    .typography(AppFont.lead3)
                    .foregroundColor(signColor)
                    .frame(width: 40, height: 36)
                    .background(signBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(bgColor)
        )
    }

    private func timeRow(labelLeft: String, prefix: String, hour: Binding<Int>, minute: Binding<Int>, isEnabled: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(labelLeft)
                .typography(AppFont.roll1)
                .foregroundColor(Color("W2"))
                .frame(width: 100, alignment: .leading)

            Text(prefix)
                .typography(AppFont.text)
                .foregroundColor(Color("G3"))

            timeStepperChip(hour: hour, minute: minute, enabled: isEnabled.wrappedValue)

            Spacer()

            Toggle("", isOn: isEnabled)
                .labelsHidden()
                .tint(Color("W2"))
        }
    }

    private func timeRowSimple(prefix: String, preposition: String, hour: Binding<Int>, minute: Binding<Int>, enabled: Bool) -> some View {
        HStack(spacing: 12) {
            Text(prefix)
                .typography(AppFont.roll1)
                .foregroundColor(Color("W2"))
                .frame(width: 80, alignment: .leading)

            Text(preposition)
                .typography(AppFont.text)
                .foregroundColor(Color("G3"))

            timeStepperChip(hour: hour, minute: minute, enabled: enabled)

            Spacer()
        }
    }

    // Добавлено: универсальный ряд с Toggle и заголовком
    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .typography(AppFont.roll1)
                .foregroundColor(Color("W2"))
                .frame(maxWidth: .infinity, alignment: .leading)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Color("W2"))
        }
    }

    // Вспомогательные проверки
    private func toMinutes(_ h: Int, _ m: Int) -> Int { h * 60 + m }
    private func isStartBeforeEnd(_ sh: Int, _ sm: Int, _ eh: Int, _ em: Int) -> Bool { toMinutes(sh, sm) < toMinutes(eh, em) }
    private func isInside(startH: Int, startM: Int, endH: Int, endM: Int, innerStartH: Int, innerStartM: Int, innerEndH: Int, innerEndM: Int) -> Bool {
        let s = toMinutes(startH, startM), e = toMinutes(endH, endM)
        let isS = toMinutes(innerStartH, innerStartM), isE = toMinutes(innerEndH, innerEndM)
        return isS >= s && isE <= e
    }
}

// MARK: - Редактор времени (для конкретной даты)

private struct DayPlannerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var scheduleStore: ScheduleStore

    let masterName: String
    let date: Date
    let existing: [String]
    let generate: () -> [String]
    let onSave: ([String]) -> Void
    let onClear: () -> Void

    @State private var allSlots: [String] = []
    @State private var previewOpen: Set<String> = []
    @State private var selected: Set<String> = []

    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd MMMM yyyy"
        return f
    }()

    init(masterName: String,
         date: Date,
         existing: [String],
         generate: @escaping () -> [String],
         onSave: @escaping ([String]) -> Void,
         onClear: @escaping () -> Void) {
        self.masterName = masterName
               self.date = date
        self.existing = existing
        self.generate = generate
        self.onSave = onSave
        self.onClear = onClear
    }

    var body: some View {
        ZStack { Color("BackgroundPrimary").ignoresSafeArea()
            VStack(spacing: 16) {
                header

                HStack(spacing: 12) {
                    Button {
                        previewOpen.formUnion(selected)
                        selected.removeAll()
                    } label: {
                        Text("Открыть время")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("B4"))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
                    }
                    .buttonStyle(.plain)
                    .disabled(selected.isEmpty)

                    Button {
                        previewOpen.subtract(selected)
                        selected.removeAll()
                    } label: {
                        Text("Закрыть время")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("W2"))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color("B1")))
                    }
                    .buttonStyle(.plain)
                    .disabled(selected.isEmpty)
                }
                .padding(.horizontal, 21)

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        collapsibleSection(title: "Утро", slots: morningSlots)
                        collapsibleSection(title: "День", slots: daySlots)
                        collapsibleSection(title: "Вечер", slots: eveningSlots)
                    }
                    .padding(.horizontal, 21)
                    .padding(.vertical, 8)
                }

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    Button(role: .destructive) {
                        previewOpen.removeAll()
                        selected.removeAll()
                    } label: {
                        Text("Очистить день")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("W2"))
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color("B1")))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onSave(Array(previewOpen).sorted())
                        dismiss()
                    } label: {
                        Text("Сохранить")
                            .typography(AppFont.lead2)
                            .foregroundColor(previewOpen.isEmpty ? Color("W2") : Color("B4"))
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(RoundedRectangle(cornerRadius: 16).fill(previewOpen.isEmpty ? Color("G4") : Color("W2")))
                    }
                    .buttonStyle(.plain)
                    .disabled(previewOpen.isEmpty)
                }
                .padding(.horizontal, 21)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            let generated = generate()
            allSlots = generated

            if existing.isEmpty {
                previewOpen = Set(generated)
            } else {
                previewOpen = Set(existing).intersection(generated)
            }
            selected.removeAll()
        }
    }

    // MARK: - Раздел с возможностью сворачивания (ровная сетка)

    @State private var sectionExpanded: [String: Bool] = ["Утро": true, "День": true, "Вечер": true]

    private func collapsibleSection(title: String, slots: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .typography(AppFont.lead3)
                    .foregroundColor(Color("W2"))
                Spacer()
                Button {
                    let current = sectionExpanded[title] ?? true
                    withAnimation(.easeInOut(duration: 0.2)) {
                        sectionExpanded[title] = !current
                    }
                } label: {
                    Image(systemName: (sectionExpanded[title] ?? true) ? "chevron.down" : "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color("W2"))
                }
            }

            if sectionExpanded[title] ?? true {
                if slots.isEmpty {
                    Text("Нет слотов")
                        .typography(AppFont.subtitle)
                        .foregroundColor(Color("G3"))
                        .padding(.top, 4)
                } else {
                    let columns = [GridItem(.adaptive(minimum: 96, maximum: 140), spacing: 12, alignment: .top)]
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        ForEach(slots, id: \.self) { t in
                            timeChip(t)
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    // MARK: - Крупный “чип” времени

    private func timeChip(_ t: String) -> some View {
        let isOpen = previewOpen.contains(t)
        let isSelected = selected.contains(t)

        let bg = isSelected ? Color("B4")
              : (isOpen ? Color("W2") : Color("B1"))

        let fg = isSelected ? Color("W2")
              : (isOpen ? Color("B4") : Color("W2"))

        return Text(t)
            .typography(AppFont.roll1)
            .foregroundColor(fg)
            .frame(minWidth: 96)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 14).fill(bg))
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .onTapGesture {
                if isSelected { selected.remove(t) } else { selected.insert(t) }
            }
            .onLongPressGesture {
                if isOpen { previewOpen.remove(t) } else { previewOpen.insert(t) }
            }
    }

    // MARK: - Границы разделов

    private var morningSlots: [String] {
        allSlots.filter { minutes($0) <= 11 * 60 }
    }

    private var daySlots: [String] {
        allSlots.filter {
            let m = minutes($0)
            return m > 11 * 60 && m <= 17 * 60
        }
    }

    private var eveningSlots: [String] {
        allSlots.filter { minutes($0) > 17 * 60 }
    }

    private func minutes(_ time: String) -> Int {
        let p = time.split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return 0 }
        return h * 60 + m
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image("icon_back").renderingMode(.template).foregroundColor(Color("W2"))
            }
            Text("Редактор времени/\(masterName)")
                .typography(AppFont.lead1)
                .foregroundColor(Color("W2"))
            Spacer()
            Text(Self.df.string(from: date))
                .typography(AppFont.roll1)
                .foregroundColor(Color("G3"))
        }
        .padding(.horizontal, 21)
        .padding(.top, 24)
    }
}

// MARK: - Диалог диапазона дат

private enum RangeAction { case close, open }

private struct DateRangeSheet: View {
    let month: BookingCalendarMonth
    let onApply: (Int, Int, RangeAction) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var dayFrom: Int = 1
    @State private var dayTo: Int = 1
    @State private var action: RangeAction = .close

    private var maxDay: Int { BookingCalendarMock.numberOfDays(in: month) }

    var body: some View {
        ZStack { Color("BackgroundPrimary").ignoresSafeArea()
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Image("icon_back").renderingMode(.template).foregroundColor(Color("W2"))
                    }
                    Text("Диапазон дат — \(month.title)").typography(AppFont.lead1).foregroundColor(Color("W2"))
                    Spacer()
                }
                .padding(.horizontal, 21).padding(.top, 24)

                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("С какого").typography(AppFont.text).foregroundColor(Color("G3"))
                            Stepper(value: $dayFrom, in: 1...maxDay) {
                                Text("\(dayFrom)").typography(AppFont.roll1).foregroundColor(Color("W2"))
                                    .frame(width: 60).padding(8)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color("W2")))
                            }.labelsHidden()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("По какое").typography(AppFont.text).foregroundColor(Color("G3"))
                            Stepper(value: $dayTo, in: 1...maxDay) {
                                Text("\(dayTo)").typography(AppFont.roll1).foregroundColor(Color("W2"))
                                    .frame(width: 60).padding(8)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color("W2")))
                            }.labelsHidden()
                        }
                    }

                    HStack(spacing: 12) {
                        Button { action = .close } label: {
                            Text("Закрыть").typography(AppFont.roll1).foregroundColor(action == .close ? Color("B4") : Color("W2"))
                                .frame(maxWidth: .infinity)
                        }
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(action == .close ? Color("W2") : Color("B1")))

                        Button { action = .open } label: {
                            Text("Открыть").typography(AppFont.roll1).foregroundColor(action == .open ? Color("B4") : Color("W2"))
                                .frame(maxWidth: .infinity)
                        }
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(action == .open ? Color("W2") : Color("B1")))
                    }
                }
                .padding(.horizontal, 21)

                Spacer(minLength: 0)

                Button {
                    onApply(dayFrom, dayTo, action)
                    dismiss()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16).fill(Color("W2"))
                        Text("Применить").typography(AppFont.lead2).foregroundColor(Color("B4"))
                    }
                }
                .frame(height: 56).padding(.horizontal, 21).padding(.bottom, 24)
            }
        }
    }
}

// MARK: - Безопасный доступ по индексу
private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
