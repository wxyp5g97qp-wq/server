import SwiftUI

// MARK: - Модель мастера

struct Master: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let role: String
    let nextDayLabel: String
    let timeSlots: [String]
}

// MARK: - Экран выбора мастера

struct MasterSelectionView: View {

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var bookingFlow: BookingFlowState
    @EnvironmentObject var scheduleStore: ScheduleStore

    // Для админа: колбэк, чтобы закрыть экран и вернуться в Summary
    let onAdminFinished: (() -> Void)?

    // Флаг: если true — не фильтруем мастеров по категории услуги (нужно для AdminCallendarView)
    let disableCategoryFilter: Bool

    init(onAdminFinished: (() -> Void)? = nil, disableCategoryFilter: Bool = false) {
        self.onAdminFinished = onAdminFinished
        self.disableCategoryFilter = disableCategoryFilter
    }

    @State private var goToBookingTime: Bool = false

    // Категория выбранной услуги. По вашей модели это service.title.
    private var selectedCategory: String? {
        // Если фильтр отключён (календарь) — вернуть nil, чтобы показать всех
        guard !disableCategoryFilter else { return nil }
        guard let title = bookingFlow.selectedService?.title.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else { return nil }
        return title
    }

    // Фильтруем админских мастеров по категории выбранной услуги (если выбрана).
    private var filteredAdminMasters: [AdminMaster] {
        guard let cat = selectedCategory else {
            return bookingFlow.adminMasters
        }
        // Показываем только тех, у кого categories содержит выбранную категорию
        return bookingFlow.adminMasters.filter { $0.categories.contains(cat) }
    }

    // Реальные данные мастеров теперь берём из bookingFlow.adminMasters (после фильтра).
    // Для роли/описания используем список категорий мастера, объединённый в строку.
    private var mastersComputed: [Master] {
        filteredAdminMasters.map { admin in
            let roleText: String
            if admin.categories.isEmpty {
                roleText = "Мастер"
            } else {
                roleText = admin.categories.sorted().joined(separator: " • ")
            }

            let nearest = findNearestSlots(for: admin.name, maxDaysAhead: 30, maxSlots: 5)
            return Master(
                name: admin.name,
                role: roleText,
                nextDayLabel: nearest.label,
                timeSlots: nearest.slots
            )
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color("BackgroundPrimary")
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    header

                    ScrollView {
                        VStack(spacing: 0) {
                            if mastersComputed.isEmpty {
                                Text(emptyStateText)
                                    .typography(AppFont.text)
                                    .foregroundColor(Color("G3"))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 21)
                                    .padding(.top, 24)
                            } else {
                                ForEach(mastersComputed) { master in
                                    MasterRowView(
                                        master: master,
                                        isSelected: bookingFlow.selectedMaster?.name == master.name,
                                        onSelect: {
                                            withAnimation(.easeInOut(duration: 0.2)) {
                                                if bookingFlow.selectedMaster?.name == master.name {
                                                    bookingFlow.selectedMaster = nil
                                                    bookingFlow.resetDateTime()
                                                } else {
                                                    bookingFlow.selectedMaster = master
                                                    bookingFlow.resetDateTime()
                                                }
                                            }
                                        }
                                    )

                                    if master.name != mastersComputed.last?.name {
                                        Rectangle()
                                            .fill(Color("G4").opacity(0.35))
                                            .frame(height: 1)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 21)
                        .padding(.top, 24)
                        .padding(.bottom, 24)
                    }

                    Spacer(minLength: 0)

                    primaryButton
                        .padding(.horizontal, 21)
                        .padding(.bottom, 16)
                }
            }
            .navigationBarBackButtonHidden(true)
            .navigationDestination(isPresented: $goToBookingTime) {
                // Пользовательский сценарий — push на выбор времени
                BookingTimeView(source: .userFlowFromMaster)
                    .environmentObject(bookingFlow)
                    .navigationBarBackButtonHidden(true)
            }
        }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image("icon_back")
                    .renderingMode(.template)
                    .foregroundColor(Color("W2"))
            }

            Text("Выберите мастера")
                .typography(AppFont.lead1)
                .foregroundColor(Color("W2"))

            Spacer()
        }
        .padding(.horizontal, 21)
        .padding(.top, 24)
    }

    // MARK: - Кнопка «Далее»

    private var primaryButton: some View {
        let enabled = bookingFlow.selectedMaster != nil

        return Button {
            guard bookingFlow.selectedMaster != nil else { return }
            // При смене мастера дата/время уже сброшены в onSelect

            if bookingFlow.userRole == .user {
                // Пользователь — идём на выбор времени
                goToBookingTime = true
            } else {
                // Админ — закрываем экран и возвращаемся в Summary
                if let onAdminFinished {
                    onAdminFinished()
                } else {
                    dismiss()
                }
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(enabled ? Color("W2") : Color("G4"))

                Text("Далее")
                    .typography(AppFont.lead2)
                    .foregroundColor(enabled ? Color("B4") : Color("W2"))
            }
            .frame(height: 60)
        }
        .disabled(!enabled)
    }

    // MARK: - Пустое состояние

    private var emptyStateText: String {
        if let cat = selectedCategory {
            return "Нет мастеров для категории «\(cat)». Добавьте мастера в разделе Админ → Услуги → Мастера или назначьте категории существующим мастерам."
        } else {
            return "Мастеров пока нет. Добавьте их в разделе Админ → Услуги → Мастера."
        }
    }

    // MARK: - Поиск ближайших слотов

    private func findNearestSlots(for masterName: String, maxDaysAhead: Int, maxSlots: Int) -> (label: String, slots: [String]) {
        let cal = BookingCalendarMock.calendar
        let today = cal.startOfDay(for: Date())

        for offset in 0...maxDaysAhead {
            guard let date = cal.date(byAdding: .day, value: offset, to: today) else { continue }

            // Пропускаем недоступные даты (включая "закрыт вручную" и "занят целый день")
            if scheduleStore.isDateUnavailable(date, for: masterName) {
                continue
            }

            // Берём сохранённые слоты если есть, иначе генерируем по шаблону
            var daySlots = scheduleStore.slots(for: date, masterName: masterName)
            if daySlots.isEmpty {
                daySlots = scheduleStore.generateSlots(for: date, masterName: masterName)
            }

            // Если нашлись слоты — это ближайший день
            if !daySlots.isEmpty {
                let label: String
                if cal.isDate(date, inSameDayAs: today) {
                    label = "сегодня:"
                } else if let tomorrow = cal.date(byAdding: .day, value: 1, to: today),
                          cal.isDate(date, inSameDayAs: tomorrow) {
                    label = "завтра:"
                } else {
                    let df = DateFormatter()
                    df.locale = Locale(identifier: "ru_RU")
                    df.dateFormat = "dd MMMM"
                    label = df.string(from: date) + ":"
                }

                // Возвращаем первые maxSlots времени
                let limited = Array(daySlots.prefix(maxSlots))
                return (label, limited)
            }
        }

        // Нет доступных слотов в горизонте
        return ("нет ближайших окон", [])
    }
}

// MARK: - Строка мастера

struct MasterRowView: View {
    let master: Master
    let isSelected: Bool
    let onSelect: () -> Void

    private var rowBackground: Color {
        isSelected ? Color("B1") : Color("BackgroundPrimary")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {

                Circle()
                    .fill(Color("G4"))
                    .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 4) {
                    Text(master.name)
                        .typography(AppFont.lead3)
                        .foregroundColor(Color("W2"))

                    Text(master.role)
                        .typography(AppFont.roll2)
                        .foregroundColor(Color("G3"))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button(action: onSelect) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 26))
                        .foregroundColor(isSelected ? Color("W2") : Color("G3"))
                }
            }

            HStack(spacing: 4) {
                Text("Ближайшее время для записи")
                    .typography(AppFont.text)
                    .foregroundColor(Color("G3"))

                Text(master.nextDayLabel)
                    .typography(AppFont.text)
                    .foregroundColor(Color("W2"))
            }

            HStack(spacing: 12) {
                if master.timeSlots.isEmpty {
                    Text("Нет свободных слотов")
                        .typography(AppFont.subtitle)
                        .foregroundColor(Color("G3"))
                } else {
                    ForEach(master.timeSlots, id: \.self) { time in
                        Text(time)
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("W2"))
                            .frame(minWidth: 70)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color("G4"))
                            )
                    }
                }
            }
        }
        .padding(14)
        .background(rowBackground)
    }
}
