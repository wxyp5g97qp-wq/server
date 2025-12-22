import SwiftUI
import UIKit

// MARK: - Фильтр по дате

private enum AdminBookingDateFilter: String, CaseIterable {
    case today    = "Сегодня"
    case upcoming = "Ближайшие"
    case all      = "Все"
}

struct AdminBookingsView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState

    @State private var dateFilter: AdminBookingDateFilter = .all
    @State private var masterFilter: String? = nil

    @State private var contactedIds: Set<UUID> = []
    // Локально “открытые” записи (после нажатия кнопки «Открыть»)
    @State private var openedIds: Set<UUID> = []

    // Алерт звонка
    @State private var showCallAlert = false
    @State private var bookingForCall: Booking?

    // Алерт окончательной цены (для подтверждения)
    @State private var showPriceAlert = false
    @State private var priceInput: String = ""
    @State private var bookingForPrice: Booking?

    @State private var showCancelAlert = false
    @State private var bookingForCancel: Booking?

    @State private var showAddSheet = false
    @State private var showAdminSuccessAlert = false

    @State private var showCarDetailsSheet = false
    @State private var carForDetails: CarItem? = nil

    // Кэш найденных машин для записей, чтобы по тапу данные были сразу
    @State private var carCache: [UUID: CarItem?] = [:]

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 16) {
                header
                filtersBar
                    .padding(.horizontal, 21)

                if filteredBookings.isEmpty {
                    Text("Записей нет.")
                        .typography(AppFont.text)
                        .foregroundColor(Color("G3"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 21)
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 16) {
                            ForEach(filteredBookings) { booking in
                                AdminBookingCard(
                                    booking: booking,
                                    isContacted: contactedIds.contains(booking.id),
                                    isOpened: openedIds.contains(booking.id),
                                    onOpen: {
                                        openedIds.insert(booking.id)
                                    },
                                    onContact: {
                                        // Показать алерт для звонка
                                        bookingForCall = booking
                                        showCallAlert = true
                                    },
                                    onConfirm: {
                                        // Подтверждение — сначала ввод итоговой цены
                                        bookingForPrice = booking
                                        priceInput = booking.price.map { String($0) } ?? ""
                                        showPriceAlert = true
                                    },
                                    onRevoke: {
                                        bookingFlow.revokeConfirmation(booking)
                                        // Если сняли подтверждение — можно снова вернуться к открытому состоянию при желании
                                        openedIds.insert(booking.id)
                                    },
                                    onCancel: {
                                        bookingForCancel = booking
                                        showCancelAlert = true
                                    },
                                    onShowCarDetails: {
                                        presentCarDetailsCached(for: booking)
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 21)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        // Алерт звонка
        .alert("Позвонить клиенту?", isPresented: $showCallAlert) {
            Button("Позвонить") {
                if let booking = bookingForCall {
                    if callClientPhone(booking.clientPhone) {
                        contactedIds.insert(booking.id)
                    }
                    bookingForCall = nil
                }
            }
            Button("Отмена", role: .cancel) {
                bookingForCall = nil
            }
        } message: {
            let phone = bookingForCall?.clientPhone ?? "номер не указан"
            Text("Вы хотите выполнить звонок по номеру: \(phone)")
        }
        // Алерт окончательной цены (для подтверждения)
        .alert("Укажите окончательную сумму", isPresented: $showPriceAlert) {
            TextField("Например: 6000", text: $priceInput)
                .keyboardType(.numberPad)
            Button("Подтвердить") {
                guard let booking = bookingForPrice else { return }
                let digits = priceInput.filter { $0.isNumber }
                let value = Int(digits)
                bookingFlow.updateBookingPrice(value, for: booking)
                bookingFlow.confirmBooking(booking)
                openedIds.remove(booking.id)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Сумма может быть изменена при осмотре машины.")
        }
        // Алерт отмены записи
        .alert("Отменить запись?", isPresented: $showCancelAlert) {
            Button("Отменить запись", role: .destructive) {
                if let booking = bookingForCancel {
                    bookingFlow.cancelBooking(booking)
                    contactedIds.remove(booking.id)
                    openedIds.remove(booking.id)
                }
            }
            Button("Нет", role: .cancel) {}
        } message: {
            Text("Вы действительно хотите отменить запись?")
        }
        .fullScreenCover(isPresented: $showAddSheet) {
            NavigationStack {
                BookingSummaryView {
                    showAddSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showAdminSuccessAlert = true
                    }
                }
                .environmentObject(bookingFlow)
            }
        }
        .alert("Запись успешно создана", isPresented: $showAdminSuccessAlert) {
            Button("Ок") {}
        } message: {
            Text("Клиент добавлен в список записей.")
        }
        .sheet(isPresented: $showCarDetailsSheet) {
            CarDetailsSheet(car: carForDetails)
                .presentationDetents([.medium, .large])
        }
        // Каждый раз при открытии экрана — сбросим состояния и пересоберём кэш машин
        .onAppear {
            refreshOnAppear()
            rebuildCarCache()
            // Автоперезагрузка через 1 секунду после входа на экран
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                refreshData()
            }
        }
        // Любые изменения массива записей — обновляем фильтры и кэш
        .onReceive(bookingFlow.$bookings) { _ in
            refreshAfterBookingsChanged()
            rebuildCarCache()
            // Синхронизируем openedIds с существующими записями
            let existing = Set(bookingFlow.bookings.map { $0.id })
            openedIds = openedIds.intersection(existing)
        }
        // Если обновился гараж клиентов (например, после создания записи админом с номером авто)
        .onReceive(bookingFlow.$clientGarages) { _ in
            rebuildCarCache()
        }
        // Если обновился личный гараж (пользователь редактировал авто)
        .onReceive(bookingFlow.$cars) { _ in
            rebuildCarCache()
        }
    }

    // MARK: - Refresh hooks

    private func refreshOnAppear() {
        contactedIds = []
        openedIds = []
        if let mf = masterFilter {
            let masters = Set(bookingFlow.bookings.map { $0.masterName })
            if !masters.contains(mf) {
                masterFilter = nil
            }
        }
    }

    private func refreshAfterBookingsChanged() {
        if let mf = masterFilter {
            let masters = Set(bookingFlow.bookings.map { $0.masterName })
            if !masters.contains(mf) {
                masterFilter = nil
            }
        }
        let existing = Set(bookingFlow.bookings.map { $0.id })
        contactedIds = contactedIds.intersection(existing)
        openedIds = openedIds.intersection(existing)
    }

    // Универсальная «перезагрузка» экрана: сюда можно добавить backend-вызов позже
    private func refreshData() {
        refreshAfterBookingsChanged()
        rebuildCarCache()
    }

    // MARK: - Кэш машин

    private func rebuildCarCache() {
        var newCache: [UUID: CarItem?] = [:]
        for booking in filteredBookings {
            newCache[booking.id] = carItem(for: booking)
        }
        carCache = newCache
    }

    private func presentCarDetailsCached(for booking: Booking) {
        if let cached = carCache[booking.id] {
            self.carForDetails = cached
            self.showCarDetailsSheet = true
        } else {
            Task { await presentCarDetails(for: booking) }
        }
    }

    @discardableResult
    private func callClientPhone(_ phone: String?) -> Bool {
        guard var phone = phone?.trimmingCharacters(in: .whitespacesAndNewlines), !phone.isEmpty else { return false }
        phone = phone.filter { $0.isNumber || $0 == "+" }
        guard let url = URL(string: "tel://\(phone)"),
              UIApplication.shared.canOpenURL(url) else { return false }
        UIApplication.shared.open(url)
        return true
    }

    private func normalizePlate(_ s: String) -> String {
        s.uppercased().filter { $0.isNumber || ($0 >= "A" && $0 <= "Z") || ($0 >= "А" && $0 <= "Я") }
    }

    private func normalizePhoneKey(_ s: String) -> String {
        s.filter { $0.isNumber || $0 == "+" }
    }

    private func carItem(for booking: Booking) -> CarItem? {
        let plateRaw = booking.carPlate.trimmingCharacters(in: .whitespacesAndNewlines)
        let plate = normalizePlate(plateRaw)
        guard !plate.isEmpty, plate != normalizePlate("Не указан") else { return nil }

        if let rawPhone = booking.clientPhone?.trimmingCharacters(in: .whitespacesAndNewlines), !rawPhone.isEmpty {
            let phoneKey = normalizePhoneKey(rawPhone)

            if let clientList = bookingFlow.clientGarages[phoneKey] {
                if let found = clientList.first(where: { normalizePlate($0.number) == plate }) {
                    return found
                }
            }
            let byHelper = bookingFlow.carsFor(phone: phoneKey)
            if let found = byHelper.first(where: { normalizePlate($0.number) == plate }) {
                return found
            }
        }

        if let found = bookingFlow.cars.first(where: { normalizePlate($0.number) == plate }) {
            return found
        }

        if let temp = bookingFlow.tempCarForUnregistered, normalizePlate(temp.number) == plate {
            return temp
        }

        return nil
    }

    private func presentCarDetails(for booking: Booking) async {
        let found = carItem(for: booking)
        await MainActor.run {
            self.carForDetails = found
            self.showCarDetailsSheet = true
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {

            HStack(spacing: 12) {
                Text("Записи")
                    .typography(AppFont.lead1)
                    .foregroundColor(Color("W2"))

                Spacer()

                Button {
                    refreshData()
                } label: {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(Color("W2"))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 21)
            .padding(.top, 24)

            Button {
                bookingFlow.userRole = .admin
                bookingFlow.resetAll()
                showAddSheet = true
            } label: {
                HStack {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .medium))
                    Text("Добавить запись")
                        .typography(AppFont.roll1)
                }
                .foregroundColor(Color("B4"))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color("W2"))
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 21)
        }
    }

    private var filtersBar: some View {
        HStack(spacing: 8) {

            Menu {
                Picker("Дата", selection: $dateFilter) {
                    ForEach(AdminBookingDateFilter.allCases, id: \.self) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
            } label: {
                HStack {
                    Text(dateFilter.rawValue)
                        .typography(AppFont.roll1)
                    Image(systemName: "chevron.down")
                }
                .foregroundColor(Color("W2"))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color("B3"))
                )
            }

            Menu {
                Button("Все мастера") { masterFilter = nil }

                let masters = Set(bookingFlow.bookings.map { $0.masterName }).sorted()
                ForEach(masters, id: \.self) { m in
                    Button(m) { masterFilter = m }
                }
            } label: {
                HStack {
                    Text(masterFilter ?? "Все мастера")
                        .typography(AppFont.roll1)
                    Image(systemName: "chevron.down")
                }
                .foregroundColor(Color("W2"))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color("B3"))
                )
            }

            Spacer()
        }
    }

    private var filteredBookings: [Booking] {
        let calendar = Calendar.current
        let today = Date()

        return bookingFlow.bookings
            .filter { booking in
                switch dateFilter {
                case .today:
                    return calendar.isDate(booking.date, inSameDayAs: today)
                case .upcoming:
                    return booking.date >= calendar.startOfDay(for: today)
                case .all:
                    return true
                }
            }
            .filter { booking in
                if let masterFilter {
                    return booking.masterName == masterFilter
                }
                return true
            }
            .sorted { $0.date < $1.date }
    }
}

private struct AdminBookingCard: View {
    let booking: Booking
    let isContacted: Bool
    let isOpened: Bool
    let onOpen: () -> Void
    let onContact: () -> Void
    let onConfirm: () -> Void
    let onRevoke: () -> Void
    let onCancel: () -> Void
    let onShowCarDetails: () -> Void

    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.locale = .init(identifier: "ru_RU")
        f.dateFormat = "dd MMMM в HH:mm"
        return f
    }()

    private static let priceFormatter: NumberFormatter = {
        let nf = NumberFormatter()
        nf.locale = Locale(identifier: "ru_RU")
        nf.numberStyle = .decimal
        nf.groupingSeparator = " "
        nf.maximumFractionDigits = 0
        return nf
    }()

    private let sideButtonWidth: CGFloat = 118
    private let sideButtonHeight: CGFloat = 46

    var body: some View {
        HStack(spacing: 12) {
            leftCard
                .padding(.vertical, 2)

            VStack(spacing: 12) {
                if booking.status == .cancelled {
                    Text("Отменена")
                        .typography(AppFont.roll1)
                        .foregroundColor(Color("W2"))
                        .frame(width: sideButtonWidth, height: sideButtonHeight)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
                } else {
                    if booking.isConfirmed {
                        Button { onRevoke() } label: {
                            Text("Снять подтверждение")
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("W2"))
                                .frame(width: sideButtonWidth, height: sideButtonHeight)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
                        }
                        .buttonStyle(.plain)

                        Button { onContact() } label: {
                            Text("Связаться")
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("B4"))
                                .frame(width: sideButtonWidth, height: sideButtonHeight)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Color("W2")))
                        }
                        .buttonStyle(.plain)

                        Button { onCancel() } label: {
                            Text("Отменить")
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("W2"))
                                .frame(width: sideButtonWidth, height: sideButtonHeight)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
                        }
                        .buttonStyle(.plain)
                    } else {
                        if isOpened {
                            Button { onConfirm() } label: {
                                Text("Подтвердить")
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("B4"))
                                    .frame(width: sideButtonWidth, height: sideButtonHeight)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color("W2")))
                            }
                            .buttonStyle(.plain)

                            Button { onContact() } label: {
                                Text("Связаться")
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("B4"))
                                    .frame(width: sideButtonWidth, height: sideButtonHeight)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color("W2")))
                            }
                            .buttonStyle(.plain)

                            Button { onCancel() } label: {
                                Text("Отменить")
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("W2"))
                                    .frame(width: sideButtonWidth, height: sideButtonHeight)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button { onOpen() } label: {
                                Text("Открыть")
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("B4"))
                                    .frame(width: sideButtonWidth, height: sideButtonHeight)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color("W2")))
                            }
                            .buttonStyle(.plain)

                            Button { onCancel() } label: {
                                Text("Отменить")
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("W2"))
                                    .frame(width: sideButtonWidth, height: sideButtonHeight)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var leftCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(booking.serviceTitle)
                .typography(AppFont.lead3)
                .foregroundColor(Color("B4"))

            HStack(spacing: 6) {
                let plate = booking.carPlate.trimmingCharacters(in: .whitespacesAndNewlines)
                Group {
                    if !plate.isEmpty && plate != "Не указан" {
                        Text(plate)
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("B4"))
                    } else {
                        Text("Номер авто не указан")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("G3"))
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { onShowCarDetails() }

                Spacer()

                Text(Self.df.string(from: booking.date))
                    .typography(AppFont.text)
                    .foregroundColor(Color("G3"))
            }

            HStack {
                Text(statusTitle)
                    .typography(AppFont.roll1)
                    .foregroundColor(Color("B4"))

                Spacer()

                Text(priceText)
                    .typography(AppFont.roll1)
                    .foregroundColor(Color("B4"))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color("W2")))
    }

    private var statusTitle: String {
        switch booking.status {
        case .cancelled: return "Отменена"
        case .completed: return "Завершена"
        case .active:    return booking.isConfirmed ? "Подтверждена" : (isOpened ? "Открыта" : "Не подтверждена")
        }
    }

    private var priceText: String {
        if let price = booking.price {
            if let formatted = Self.priceFormatter.string(from: NSNumber(value: price)) {
                return "\(formatted) ₽"
            } else {
                return "\(price) ₽"
            }
        }
        return "Сумма не указана"
    }
}

private struct CarDetailsSheet: View {
    let car: CarItem?

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()
            VStack(spacing: 16) {
                HStack {
                    Text("Данные авто")
                        .typography(AppFont.lead1)
                        .foregroundColor(Color("W2"))
                    Spacer()
                }
                .padding(.horizontal, 21)
                .padding(.top, 24)

                VStack(alignment: .leading, spacing: 12) {
                    if let car {
                        row(title: "Госномер", value: car.number)
                        row(title: "Марка", value: car.brand ?? "—")
                        row(title: "Модель", value: car.model ?? "—")
                        row(title: "Год", value: car.year.map { String($0) } ?? "—")
                        row(title: "Кузов", value: car.bodyType ?? "—")
                    } else {
                        Text("Данных об авто нет")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("G3"))
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
                .padding(.horizontal, 21)

                Spacer(minLength: 0)
            }
        }
    }

    private func row(title: String, value: String) -> some View {
        HStack {
            Text(title).typography(AppFont.roll1).foregroundColor(Color("G3"))
            Spacer()
            Text(value).typography(AppFont.roll1).foregroundColor(Color("W2"))
        }
    }
}

#Preview {
    NavigationStack {
        AdminBookingsView()
            .environmentObject(BookingFlowState())
    }
    .preferredColorScheme(.dark)
}
