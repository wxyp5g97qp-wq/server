import Foundation
import Combine

// MARK: - Модели

enum BookingStatus: String, Codable {
    case active
    case cancelled
    case completed
}

enum UserRole: String, Codable {
    case user
    case admin
}

struct CarItem: Identifiable, Equatable, Codable {
    let id: UUID
    var number: String
    var brand: String?
    var model: String?
    var year: Int?
    var bodyType: String?

    init(
        id: UUID = UUID(),
        number: String,
        brand: String? = nil,
        model: String? = nil,
        year: Int? = nil,
        bodyType: String? = nil
    ) {
        self.id = id
        self.number = number
        self.brand = brand
        self.model = model
        self.year = year
        self.bodyType = bodyType
    }
}

struct Booking: Identifiable, Codable {
    let id: UUID
    let serviceTitle: String
    let masterName: String
    let date: Date
    let time: String
    let carPlate: String
    let createdAt: Date
    var status: BookingStatus
    var price: Int?
    var clientPhone: String?
    var isConfirmed: Bool
}

struct UserReview: Identifiable, Codable, Equatable {
    let id: UUID
    let bookingId: UUID
    let text: String
    let createdAt: Date
    let carBrand: String?
    let carModel: String?
    let imageURL: String?
    let isApproved: Bool
}

// MARK: - BookingFlowState

@MainActor
final class BookingFlowState: ObservableObject {

    private let api = APIClient.shared

    // MARK: Profile/Auth

    @Published var isLoggedIn: Bool {
        didSet { UserDefaults.standard.set(isLoggedIn, forKey: "isLoggedIn") }
    }

    @Published var isProfileCompleted: Bool {
        didSet { UserDefaults.standard.set(isProfileCompleted, forKey: "isProfileCompleted") }
    }

    @Published var userPhone: String {
        didSet { UserDefaults.standard.set(userPhone, forKey: "userPhone") }
    }

    @Published var firstName: String {
        didSet { UserDefaults.standard.set(firstName, forKey: "firstName") }
    }

    @Published var lastName: String {
        didSet { UserDefaults.standard.set(lastName, forKey: "lastName") }
    }

    @Published var email: String {
        didSet { UserDefaults.standard.set(email, forKey: "email") }
    }

    /// ✅ Серверный URL аватара (и для пользователя, и для компании — один механизм)
    @Published var avatarURL: String? {
        didSet { UserDefaults.standard.set(avatarURL, forKey: "avatarURL") }
    }

    /// ❗️Локальный кэш/драфт (не сохраняем в UserDefaults — иначе снова будет >= 4MB проблема)
    @Published var avatarImageData: Data? {
        didSet { /* НЕ сохраняем в UserDefaults */ }
    }

    @Published var userRole: UserRole {
        didSet { UserDefaults.standard.set(userRole.rawValue, forKey: "userRole") }
    }

    @Published var companyName: String {
        didSet { UserDefaults.standard.set(companyName, forKey: "companyName") }
    }

    // MARK: Garage
    @Published var cars: [CarItem]
    @Published var clientGarages: [String: [CarItem]]

    // MARK: Catalog/Masters
    @Published var servicesCatalog: [ServiceCategory]
    @Published var adminMasters: [AdminMaster]

    // MARK: Booking flow
    @Published var selectedService: ServiceItem?
    @Published var selectedMaster: Master?
    @Published var selectedDate: Date?
    @Published var selectedTime: String?
    @Published var selectedCar: CarItem?

    // MARK: Data
    @Published var bookings: [Booking]
    @Published var newsPosts: [Post]
    @Published var promoPosts: [Post]
    @Published var reviews: [UserReview]

    // MARK: Pins (локально)
    @Published private(set) var pinnedNewsPostIDs: Set<UUID> = []
    @Published private(set) var pinnedPromoPostIDs: Set<UUID> = []
    @Published private(set) var pinnedPendingReviewIDs: Set<UUID> = []
    @Published private(set) var pinnedApprovedReviewIDs: Set<UUID> = []

    // Admin helper
    @Published var tempCarForUnregistered: CarItem? = nil

    // Navigation
    @Published var selectedTab: MainTab = .main

    // MARK: - Init

    init() {
        let defaults = UserDefaults.standard

        self.isLoggedIn = defaults.bool(forKey: "isLoggedIn")
        self.isProfileCompleted = defaults.bool(forKey: "isProfileCompleted")
        self.userPhone = defaults.string(forKey: "userPhone") ?? ""
        self.firstName = defaults.string(forKey: "firstName") ?? ""
        self.lastName = defaults.string(forKey: "lastName") ?? ""
        self.email = defaults.string(forKey: "email") ?? ""
        self.avatarURL = defaults.string(forKey: "avatarURL")
        self.avatarImageData = nil

        if let roleRaw = defaults.string(forKey: "userRole"),
           let savedRole = UserRole(rawValue: roleRaw) {
            self.userRole = savedRole
        } else {
            self.userRole = .user
        }

        self.companyName = defaults.string(forKey: "companyName") ?? "VBunker31"

        self.cars = []
        self.clientGarages = [:]
        self.servicesCatalog = []
        self.adminMasters = []
        self.bookings = []
        self.newsPosts = []
        self.promoPosts = []
        self.reviews = []

        api.loadTokenFromStorage()
        if api.token != nil {
            self.isLoggedIn = true
            Task { [weak self] in
                await self?.bootstrapAfterLogin()
            }
        }
    }

    private func bootstrapAfterLogin() async {
        do {
            // подтягиваем профиль (включая avatarURL)
            let me = try await api.fetchMe()
            applyUser(from: me)
        } catch {
            print("[BookingFlowState] fetchMe failed: \(error)")
        }

        await refreshFromServer()
    }
    
    func completeLoginAndBootstrap() async {
        isLoggedIn = true

        do {
            let me = try await APIClient.shared.fetchMe()
            applyUser(from: me)
        } catch {
            print("[BookingFlowState] fetchMe failed after login: \(error)")
        }

        await refreshFromServer()
    }

    // MARK: - Apply user

    func applyUser(from dto: APIClient.UserDTO) {
        userPhone = dto.phone
        firstName = dto.firstName ?? ""
        lastName = dto.lastName ?? ""
        email = dto.email ?? ""
        userRole = UserRole(rawValue: dto.role) ?? .user
        if let company = dto.companyName { companyName = company }

        avatarURL = dto.avatarURL
        // avatarImageData не трогаем: это локальный драфт/кэш для UI
    }

    // MARK: - Logout

    func logout() {
        api.clearToken()

        isLoggedIn = false
        isProfileCompleted = false
        userRole = .user

        userPhone = ""
        firstName = ""
        lastName = ""
        email = ""
        companyName = "VBunker31"
        avatarURL = nil
        avatarImageData = nil

        cars = []
        clientGarages = [:]
        servicesCatalog = []
        adminMasters = []
        bookings = []
        newsPosts = []
        promoPosts = []
        reviews = []

        resetAll()
    }

    // MARK: - Profile save (SERVER)

    /// ✅ пользовательский профиль (first/last/email + avatar)
    func saveUserProfileToServer(firstName: String, lastName: String, email: String, avatarData: Data?) async {
        do {
            let updated = try await api.updateProfileWithAvatar(
                firstName: firstName,
                lastName: lastName,
                email: email,
                companyName: nil,
                avatarData: avatarData
            )
            applyUser(from: updated)
        } catch {
            print("[BookingFlowState] saveUserProfileToServer failed: \(error)")
        }
    }

    /// ✅ профиль компании (companyName + avatar)
    func saveCompanyProfileToServer(companyName: String, avatarData: Data?) async {
        do {
            let updated = try await api.updateProfileWithAvatar(
                firstName: nil,
                lastName: nil,
                email: nil,
                companyName: companyName,
                avatarData: avatarData
            )
            applyUser(from: updated)
        } catch {
            print("[BookingFlowState] saveCompanyProfileToServer failed: \(error)")
        }
    }

    // MARK: - Сбросы выбора

    func resetService() { selectedService = nil; resetMaster() }
    func resetMaster() { selectedMaster = nil; resetDateTime() }
    func resetDateTime() { selectedDate = nil; selectedTime = nil }
    func resetAll() {
        selectedService = nil
        selectedMaster = nil
        selectedDate = nil
        selectedTime = nil
        selectedCar = nil
    }

    // MARK: - Работа с клиентами админа

    func saveTempCarForUnregistered(_ car: CarItem, for phone: String) {
        tempCarForUnregistered = car
    }

    func carsFor(phone: String) -> [CarItem] {
        let key = Self.normalizePhoneKey(phone)

        if key == Self.normalizePhoneKey(userPhone) { return cars }
        if let list = clientGarages[key], !list.isEmpty { return list }
        if let temp = tempCarForUnregistered { return [temp] }
        return []
    }

    // MARK: - Локальный update (UI), серверное сохранение делаем отдельными функциями выше

    func updateProfile(firstName: String, lastName: String, email: String, avatarData: Data?) {
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.avatarImageData = avatarData
    }

    func updateCompanyProfile(companyName: String, avatarData: Data?) {
        self.companyName = companyName
        self.avatarImageData = avatarData
    }

    // MARK: - Гараж

    func addCar(number: String, brand: String? = nil, model: String? = nil, year: Int? = nil, bodyType: String? = nil) {
        let trimmed = number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        cars.append(CarItem(number: trimmed, brand: brand, model: model, year: year, bodyType: bodyType))
    }

    func updateCar(_ car: CarItem, newNumber: String, newBrand: String? = nil, newModel: String? = nil, newYear: Int? = nil, newBodyType: String? = nil) {
        guard let index = cars.firstIndex(where: { $0.id == car.id }) else { return }
        cars[index].number = newNumber
        cars[index].brand = newBrand
        cars[index].model = newModel
        cars[index].year = newYear
        cars[index].bodyType = newBodyType
        if selectedCar?.id == car.id { selectedCar = cars[index] }
    }

    func deleteCar(_ car: CarItem) {
        cars.removeAll { $0.id == car.id }
        if selectedCar?.id == car.id { selectedCar = nil }
    }
    
    // MARK: - Booking create (server)

    /// Пользовательская запись (из BookingSummaryView для user)
    func confirmCurrentBooking() {
        guard
            let service = selectedService,
            let master = selectedMaster,
            let date = selectedDate,
            let time = selectedTime,
            let car = selectedCar
        else {
            return
        }

        let request = APIClient.CreateBookingRequest(
            serviceTitle: "\(service.title) \(service.area)",
            masterName: master.name,
            date: date,
            time: time,
            carPlate: car.number,
            clientPhone: userPhone,
            price: nil,
            isConfirmed: false
        )

        Task {
            do {
                _ = try await api.createBooking(request)
                resetAll()
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to create booking via API: \(error)")
            }
        }
    }

    /// Админская запись (из BookingSummaryView для admin)
    func createBookingAsAdmin(
        serviceTitle: String,
        masterName: String,
        date: Date,
        time: String,
        clientPhone: String,
        price: Int?,
        carNumber: String,
        brand: String? = nil,
        model: String? = nil,
        year: Int? = nil,
        bodyType: String? = nil
    ) {
        let phoneKey = Self.normalizePhoneKey(clientPhone.trimmingCharacters(in: .whitespacesAndNewlines))
        let trimmedNumber = carNumber.trimmingCharacters(in: .whitespacesAndNewlines)

        // Если админ указал авто — положим в clientGarages локально, чтобы карточки могли показать детали
        if !phoneKey.isEmpty, !trimmedNumber.isEmpty {
            ensureCarInClientGarage(
                phone: phoneKey,
                number: trimmedNumber,
                brand: brand,
                model: model,
                year: year,
                bodyType: bodyType
            )
        }

        let request = APIClient.CreateBookingRequest(
            serviceTitle: serviceTitle,
            masterName: masterName,
            date: date,
            time: time,
            carPlate: trimmedNumber.isEmpty ? "Не указан" : trimmedNumber,
            clientPhone: phoneKey.isEmpty ? nil : phoneKey,
            price: price,
            isConfirmed: true
        )

        Task {
            do {
                _ = try await api.createBooking(request)
                resetAll()
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to create admin booking via API: \(error)")
            }
        }
    }

    // MARK: - Admin: local client garage helper

    func ensureCarInClientGarage(
        phone: String,
        number: String,
        brand: String? = nil,
        model: String? = nil,
        year: Int? = nil,
        bodyType: String? = nil
    ) {
        let key = Self.normalizePhoneKey(phone.trimmingCharacters(in: .whitespacesAndNewlines))
        let trimmedNumber = number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !trimmedNumber.isEmpty else { return }

        var list = clientGarages[key] ?? []
        let targetPlate = Self.normalizePlate(trimmedNumber)

        if let idx = list.firstIndex(where: { Self.normalizePlate($0.number) == targetPlate }) {
            var item = list[idx]
            item.number = trimmedNumber
            item.brand = brand
            item.model = model
            item.year = year
            item.bodyType = bodyType
            list[idx] = item
        } else {
            list.append(CarItem(number: trimmedNumber, brand: brand, model: model, year: year, bodyType: bodyType))
        }

        clientGarages[key] = list
    }

    // MARK: - Refresh from server

    func refreshFromServer() async {
        guard api.token != nil else {
            print("[BookingFlowState] refreshFromServer: no token -> skip")
            return
        }

        print("[BookingFlowState] refreshFromServer: START")

        do {
            let catalog = try await api.fetchServicesCatalog()
            let masters = try await api.fetchMasters()
            let bookings = try await api.fetchBookings()
            let news = try await api.fetchNewsPosts()
            let promo = try await api.fetchPromoPosts()
            let reviews = try await api.fetchReviews()

            self.servicesCatalog = catalog
            self.adminMasters = masters
            self.bookings = bookings
            self.newsPosts = news
            self.promoPosts = promo
            self.reviews = reviews

            print("[BookingFlowState] refreshFromServer: DONE | catalog=\(catalog.count) masters=\(masters.count) news=\(news.count) promo=\(promo.count) reviews=\(reviews.count)")
        } catch {
            print("[BookingFlowState] refreshFromServer failed: \(error)")
        }
    }

    // MARK: - Admin Services helpers

    var allServiceCategories: [String] {
        Array(Set(servicesCatalog.map { $0.title })).sorted()
    }

    func addService(categoryTitle: String, title: String, area: String, durationMinutes: Int, priceRubles: Int, imageData: Data?) {
        let req = APIClient.CreateServiceRequest(
            categoryTitle: categoryTitle,
            title: title,
            area: area,
            durationMinutes: durationMinutes,
            priceRubles: priceRubles,
            imageData: imageData
        )

        Task {
            print("[BookingFlowState] addService: START category=\(categoryTitle) area=\(area) hasImage=\(imageData != nil)")
            do {
                _ = try await api.createService(req)
                await self.refreshFromServer()
            } catch {
                print("[BookingFlowState] addService failed: \(error)")
            }
        }
    }

    func updateService(serviceId: UUID, newCategory: String, newTitle: String, newArea: String, newDurationMinutes: Int, newPriceRubles: Int, newImageData: Data?) {
        let existingImageURL: String? = servicesCatalog
            .flatMap { $0.services }
            .first(where: { $0.id == serviceId })?
            .imageURL
        let req = APIClient.UpdateServiceRequest(
            categoryTitle: newCategory,
            title: newTitle,
            area: newArea,
            durationMinutes: newDurationMinutes,
            priceRubles: newPriceRubles,
            imageData: newImageData,
            existingImageURL: existingImageURL
        )

        Task {
            do {
                _ = try await api.updateService(id: serviceId, req)
                await self.refreshFromServer()
            } catch {
                print("[BookingFlowState] updateService failed: \(error)")
            }
        }
    }

    func deleteService(serviceId: UUID) {
        Task {
            do {
                try await api.deleteService(id: serviceId)
                await self.refreshFromServer()
            } catch {
                print("[BookingFlowState] deleteService failed: \(error)")
            }
        }
    }

    func addMaster(name: String, categories: Set<String>, imageData: Data?) {
        let req = APIClient.CreateMasterRequest(name: name, categories: categories, imageData: imageData)

        Task {
            print("[BookingFlowState] addMaster: START name=\(name) categories=\(categories.count) hasImage=\(imageData != nil)")
            do {
                _ = try await api.createMaster(req)
                await self.refreshFromServer()
            } catch {
                print("[BookingFlowState] addMaster failed: \(error)")
            }
        }
    }

    func updateMaster(updated: AdminMaster) {
        let req = APIClient.UpdateMasterRequest(
            name: updated.name,
            categories: updated.categories,
            imageData: updated.imageData,
            existingImageURL: updated.imageURL
        )
        Task {
            do {
                _ = try await api.updateMaster(id: updated.id, req)
                await self.refreshFromServer()
            } catch {
                print("[BookingFlowState] updateMaster failed: \(error)")
            }
        }
    }

    func deleteMaster(_ master: AdminMaster) { deleteMaster(id: master.id) }

    func deleteMaster(id: UUID) {
        Task {
            do {
                try await api.deleteMaster(id: id)
                await self.refreshFromServer()
            } catch {
                print("[BookingFlowState] deleteMaster failed: \(error)")
            }
        }
    }
    
    // MARK: - Bookings actions (server)

    func cancelBooking(_ booking: Booking) {
        Task {
            do {
                _ = try await api.cancelBooking(booking)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to cancel booking via API: \(error)")
            }
        }
    }
    
    func confirmBooking(_ booking: Booking) {
        Task {
            do {
                _ = try await api.setBookingConfirmation(booking, isConfirmed: true)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to confirm booking via API: \(error)")
            }
        }
    }

    func revokeConfirmation(_ booking: Booking) {
        Task {
            do {
                _ = try await api.setBookingConfirmation(booking, isConfirmed: false)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to revoke confirmation via API: \(error)")
            }
        }
    }

    func updateBookingPrice(_ price: Int?, for booking: Booking) {
        Task {
            do {
                _ = try await api.setBookingPrice(booking, price: price)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to update price via API: \(error)")
            }
        }
    }

    // MARK: - Sorting (pins first, then date desc)

    var sortedNewsPosts: [Post] {
        let pinned = newsPosts.filter { pinnedNewsPostIDs.contains($0.id) }
        let normal = newsPosts
            .filter { !pinnedNewsPostIDs.contains($0.id) }
            .sorted { $0.createdAt > $1.createdAt }
        return pinned + normal
    }

    var sortedPromoPosts: [Post] {
        let pinned = promoPosts.filter { pinnedPromoPostIDs.contains($0.id) }
        let normal = promoPosts
            .filter { !pinnedPromoPostIDs.contains($0.id) }
            .sorted { $0.createdAt > $1.createdAt }
        return pinned + normal
    }

    func togglePinNews(_ post: Post) {
        if pinnedNewsPostIDs.contains(post.id) {
            pinnedNewsPostIDs.remove(post.id)
        } else {
            pinnedNewsPostIDs.insert(post.id)
        }
    }

    func togglePinPromo(_ post: Post) {
        if pinnedPromoPostIDs.contains(post.id) {
            pinnedPromoPostIDs.remove(post.id)
        } else {
            pinnedPromoPostIDs.insert(post.id)
        }
    }
    
    // MARK: - Posts

    func addNewsPost(text: String, carName: String, imagesData: [Data]) {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCar  = carName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty, !trimmedCar.isEmpty else { return }

        let dateString = DateFormatter.localizedString(from: Date(), dateStyle: .long, timeStyle: .none)
        let cname = companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let authorName = cname.isEmpty ? "VBunker31" : cname

        let request = APIClient.CreateNewsPostRequest(authorName: authorName, carName: trimmedCar, text: trimmedText, imagesData: imagesData)

        Task {
            do {
                _ = try await api.createNewsPost(request, dateString: dateString)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to create news post via API: \(error)")
            }
        }
    }

    func addPromoPost(text: String, imagesData: [Data]) {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return }

        let dateString = DateFormatter.localizedString(from: Date(), dateStyle: .long, timeStyle: .none)
        let cname = companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let authorName = cname.isEmpty ? "VBunker31" : cname

        let request = APIClient.CreatePromoPostRequest(authorName: authorName, text: trimmedText, imagesData: imagesData)

        Task {
            do {
                _ = try await api.createPromoPost(request, dateString: dateString)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to create promo post via API: \(error)")
            }
        }
    }

    func deleteNewsPost(_ post: Post) {
        Task {
            do {
                try await api.deletePost(post)
                pinnedNewsPostIDs.remove(post.id)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to delete news post via API: \(error)")
            }
        }
    }

    func deletePromoPost(_ post: Post) {
        Task {
            do {
                try await api.deletePost(post)
                pinnedPromoPostIDs.remove(post.id)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to delete promo post via API: \(error)")
            }
        }
    }
    
    // MARK: - Reviews sorting (pins first, then date desc)

    var approvedReviews: [UserReview] {
        reviews
            .filter { $0.isApproved }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var pendingReviews: [UserReview] {
        reviews
            .filter { !$0.isApproved }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var sortedPendingReviews: [UserReview] {
        pendingReviews.sorted { a, b in
            let ap = pinnedPendingReviewIDs.contains(a.id)
            let bp = pinnedPendingReviewIDs.contains(b.id)
            if ap != bp { return ap && !bp }
            return a.createdAt > b.createdAt
        }
    }

    var sortedApprovedReviews: [UserReview] {
        approvedReviews.sorted { a, b in
            let ap = pinnedApprovedReviewIDs.contains(a.id)
            let bp = pinnedApprovedReviewIDs.contains(b.id)
            if ap != bp { return ap && !bp }
            return a.createdAt > b.createdAt
        }
    }

    func togglePinPendingReview(_ review: UserReview) {
        if pinnedPendingReviewIDs.contains(review.id) {
            pinnedPendingReviewIDs.remove(review.id)
        } else {
            pinnedPendingReviewIDs.insert(review.id)
        }
    }

    func togglePinApprovedReview(_ review: UserReview) {
        if pinnedApprovedReviewIDs.contains(review.id) {
            pinnedApprovedReviewIDs.remove(review.id)
        } else {
            pinnedApprovedReviewIDs.insert(review.id)
        }
    }

    // MARK: - Reviews

    func addReview(for booking: Booking, text: String, imageData: Data?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let car = cars.first { $0.number == booking.carPlate }

        let request = APIClient.CreateReviewRequest(
            bookingId: booking.id,
            text: trimmed,
            createdAt: Date(),
            carBrand: car?.brand,
            carModel: car?.model,
            imageData: imageData
        )

        Task {
            do {
                _ = try await api.createReview(request)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to create review via API: \(error)")
            }
        }
    }

    func approveReview(_ review: UserReview) {
        Task {
            do {
                _ = try await api.approveReview(review)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to approve review via API: \(error)")
            }
        }
    }

    func deleteReview(_ review: UserReview) {
        Task {
            do {
                try await api.deleteReview(review)
                await refreshFromServer()
            } catch {
                print("[BookingFlowState] Failed to delete review via API: \(error)")
            }
        }
    }
    
    // MARK: - Booking summary getters (для BookingSummaryView)

    var selectedServiceTitle: String? {
        guard let service = selectedService else { return nil }
        return "\(service.title) \(service.area)"
    }

    var selectedMasterName: String? {
        selectedMaster?.name
    }

    var selectedCarPlate: String? {
        selectedCar?.number
    }

    // MARK: - Normalize helpers

    static func normalizePlate(_ s: String) -> String {
        s.uppercased().filter {
            $0.isNumber || ($0 >= "A" && $0 <= "Z") || ($0 >= "А" && $0 <= "Я")
        }
    }

    static func normalizePhoneKey(_ s: String) -> String {
        s.filter { $0.isNumber || $0 == "+" }
    }
}
