import Foundation
import UIKit

// MARK: - API Errors

struct APIError: Error, Decodable {
    let message: String

    // Vapor-формат
    let reason: String?
    let error: Bool?

    init(message: String) {
        self.message = message
        self.reason = nil
        self.error = nil
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)

        // пытаемся разобрать оба формата
        if let msg = try? c.decode(String.self, forKey: .message) {
            self.message = msg
        } else if let rsn = try? c.decode(String.self, forKey: .reason) {
            self.message = rsn
        } else {
            self.message = "Unknown error"
        }

        self.reason = try? c.decode(String.self, forKey: .reason)
        self.error = try? c.decode(Bool.self, forKey: .error)
    }

    enum CodingKeys: String, CodingKey {
        case message
        case reason
        case error
    }
}

// MARK: - Empty response marker

struct EmptyResponse: Decodable {}

// MARK: - AnyEncodable

struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void
    init(_ wrapped: Encodable) { _encode = wrapped.encode }
    func encode(to encoder: Encoder) throws { try _encode(encoder) }
}

// MARK: - APIClient

final class APIClient {
    static let shared = APIClient()

    enum APIEnvironment {
        case local
        case ngrok
    }

    private let environment: APIEnvironment = .ngrok  // <-- переключай тут

    private var baseURL: URL {
        switch environment {
        case .local:
            return URL(string: "http://192.168.0.212:8080/api")!
        case .ngrok:
            return URL(string: "https://unviciously-phthalic-zena.ngrok-free.dev/api")!
        }
    }

    private let tokenKey = "vb_token"
    private(set) var token: String?

    private init() {}

    // MARK: Token

    func setToken(_ token: String) {
        self.token = token
        UserDefaults.standard.set(token, forKey: tokenKey)
    }

    func loadTokenFromStorage() {
        self.token = UserDefaults.standard.string(forKey: tokenKey)
    }

    func clearToken() {
        self.token = nil
        UserDefaults.standard.removeObject(forKey: tokenKey)
    }

    // MARK: JSON

    private lazy var encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private lazy var decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    // MARK: - Request core

    
    private func requestAbsolute<T: Decodable>(
        _ url: URL,
        method: String = "GET",
        body: Encodable? = nil
    ) async throws -> T {

        var req = URLRequest(url: url)
        req.httpMethod = method

        if let token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try encoder.encode(AnyEncodable(body))
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        print("[API] \(method) \(url.absoluteString) -> \(status), bytes=\(data.count)")

        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }

        if http.statusCode == 204 { return EmptyResponse() as! T }

        guard (200...299).contains(http.statusCode) else {
            if let apiError = try? decoder.decode(APIError.self, from: data) { throw apiError }
            if let text = String(data: data, encoding: .utf8), !text.isEmpty { throw APIError(message: text) }
            throw URLError(.badServerResponse)
        }

        if data.isEmpty, T.self == EmptyResponse.self { return EmptyResponse() as! T }

        return try decoder.decode(T.self, from: data)
    }
    
    private func decodeAPIError(from data: Data) -> APIError? {
        // 1) JSON object {message/reason/error}
        if let apiError = try? decoder.decode(APIError.self, from: data) {
            return apiError
        }

        // 2) JSON string "..."
        if let str = try? decoder.decode(String.self, from: data) {
            return APIError(message: str)
        }

        // 3) JSON array ["...","..."]
        if let arr = try? decoder.decode([String].self, from: data) {
            return APIError(message: arr.joined(separator: "\n"))
        }

        return nil
    }
    
    private func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        body: Encodable? = nil
    ) async throws -> T {

        let url = baseURL.appendingPathComponent(path)
        var req = URLRequest(url: url)
        req.httpMethod = method

        if let token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try encoder.encode(AnyEncodable(body))
        }

        let (data, response) = try await URLSession.shared.data(for: req)

        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        print("[API] \(method) \(url.absoluteString) -> \(status), bytes=\(data.count)")

        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        if http.statusCode == 204 {
            return EmptyResponse() as! T
        }

        guard (200...299).contains(http.statusCode) else {

            if let apiError = decodeAPIError(from: data) {
                throw apiError
            }

            if let text = String(data: data, encoding: .utf8), !text.isEmpty {
                print("[API] error body: \(text)")
                throw APIError(message: text)
            }

            throw URLError(.badServerResponse)
        }
        
        if data.isEmpty, T.self == EmptyResponse.self {
            return EmptyResponse() as! T
        }

        return try decoder.decode(T.self, from: data)
    }
}

// MARK: - AUTH (Variant A: outgoing call)

extension APIClient {

    // серверный public user
    struct UserDTO: Decodable {
        let id: UUID?
        let phone: String
        let firstName: String?
        let lastName: String?
        let email: String?
        let role: String
        let companyName: String?
        let avatarURL: String?
    }

    struct CallStartResponse: Decodable {
        let callTo: String
        let sessionId: UUID
        let expiresAt: Date?
    }

    struct CallStatusResponse: Decodable {
        let status: String       // created / confirmed / expired
        let token: String?
        let user: UserDTO?
        let expiresAt: Date?
    }

    private struct CallStartInput: Encodable {
        let phone: String
    }

    // 1) start: получить номер куда звонить + sessionId
    func callAuthStart(phone: String) async throws -> CallStartResponse {
        let normalized = normalizePhone(phone)
        guard !normalized.isEmpty else { throw APIError(message: "Некорректный номер телефона") }

        let body = CallStartInput(phone: normalized)
        return try await request("auth/call/start", method: "POST", body: body)
    }

    // 2) status: проверка состояния сессии
    func callAuthStatus(sessionId: UUID) async throws -> CallStatusResponse {
        var comps = URLComponents(url: baseURL.appendingPathComponent("auth/call/status"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "sessionId", value: sessionId.uuidString)]
        let url = comps.url!

        return try await requestAbsolute(url)
    }
    
    private func normalizePhone(_ s: String) -> String {
        let digits = s.filter(\.isNumber)

        if digits.count == 11, digits.first == "8" {
            return "+7" + digits.dropFirst()
        }
        if digits.count == 11, digits.first == "7" {
            return "+" + digits
        }
        if digits.count == 10 {
            return "+7" + digits
        }
        if s.hasPrefix("+"), digits.count >= 10 {
            return "+" + digits
        }
        return ""
    }

    // 3) polling: ждём пока придёт token
    func waitForCallAuthToken(
        sessionId: UUID,
        timeoutSeconds: TimeInterval = 90,
        pollIntervalSeconds: TimeInterval = 2
    ) async throws -> CallStatusResponse {

        let deadline = Date().addingTimeInterval(timeoutSeconds)

        while Date() < deadline {
            let st = try await callAuthStatus(sessionId: sessionId)

            if st.status == "confirmed", let token = st.token, !token.isEmpty {
                setToken(token)
                return st
            }

            if st.status == "expired" {
                throw APIError(message: "Сессия подтверждения истекла. Запусти вход заново.")
            }

            try await Task.sleep(nanoseconds: UInt64(pollIntervalSeconds * 1_000_000_000))
        }

        throw APIError(message: "Время ожидания подтверждения истекло")
    }
}

// MARK: - Requests models (used by app)

extension APIClient {

    struct CreateBookingRequest {
        let serviceTitle: String
        let masterName: String
        let date: Date
        let time: String
        let carPlate: String
        let clientPhone: String?
        let price: Int?
        let isConfirmed: Bool
    }

    struct CreateServiceRequest {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageData: Data?
    }

    struct UpdateServiceRequest {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageData: Data?
        let existingImageURL: String?
    }

    struct CreateMasterRequest {
        let name: String
        let categories: Set<String>
        let imageData: Data?
    }

    struct UpdateMasterRequest {
        let name: String
        let categories: Set<String>
        let imageData: Data?
        let existingImageURL: String?
    }

    struct CreateNewsPostRequest {
        let authorName: String
        let carName: String
        let text: String
        let imagesData: [Data]
    }

    struct CreatePromoPostRequest {
        let authorName: String
        let text: String
        let imagesData: [Data]
    }

    struct CreateReviewRequest {
        let bookingId: UUID
        let text: String
        let createdAt: Date
        let carBrand: String?
        let carModel: String?
        let imageData: Data?
    }
}

// MARK: - SERVICES

extension APIClient {

    struct ServiceItemResponseDTO: Decodable {
        let id: UUID?
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let priceText: String
        let imageURL: String?
    }

    struct ServiceCategoryResponseDTO: Decodable {
        let id: UUID?
        let title: String
        let services: [ServiceItemResponseDTO]
    }

    struct ServiceCreateInputDTO: Encodable {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageURL: String?
    }

    struct ServiceUpdateInputDTO: Encodable {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageURL: String?
    }

    func fetchServicesCatalog() async throws -> [ServiceCategory] {
        let cats: [ServiceCategoryResponseDTO] = try await request("services/catalog")
        return cats.map { c in
            ServiceCategory(
                id: c.id ?? UUID(),
                title: c.title,
                services: c.services.map { s in
                    ServiceItem(
                        id: s.id ?? UUID(),
                        title: s.title,
                        area: s.area,
                        durationMinutes: s.durationMinutes,
                        priceText: s.priceText,
                        imageData: nil,
                        imageURL: s.imageURL
                    )
                }
            )
        }
    }

    func createService(_ local: CreateServiceRequest) async throws -> ServiceItem {
        var uploadedURL: String? = nil

        if let data = local.imageData {
            let compressed = jpegDataForUpload(from: data, quality: 0.7)
            uploadedURL = try await uploadImage(data: compressed, fileName: "service.jpg")
        }

        let body = ServiceCreateInputDTO(
            categoryTitle: local.categoryTitle,
            title: local.title,
            area: local.area,
            durationMinutes: local.durationMinutes,
            priceRubles: local.priceRubles,
            imageURL: uploadedURL
        )

        let created: ServiceItemResponseDTO = try await request("services", method: "POST", body: body)

        return ServiceItem(
            id: created.id ?? UUID(),
            title: created.title,
            area: created.area,
            durationMinutes: created.durationMinutes,
            priceText: created.priceText,
            imageData: nil,
            imageURL: created.imageURL
        )
    }

    func updateService(id: UUID, _ local: UpdateServiceRequest) async throws -> ServiceItem {
        var uploadedURL: String? = nil

        if let data = local.imageData {
            let compressed = jpegDataForUpload(from: data, quality: 0.7)
            uploadedURL = try await uploadImage(data: compressed, fileName: "service.jpg")
        }

        let body = ServiceUpdateInputDTO(
            categoryTitle: local.categoryTitle,
            title: local.title,
            area: local.area,
            durationMinutes: local.durationMinutes,
            priceRubles: local.priceRubles,
            imageURL: uploadedURL ?? local.existingImageURL
        )

        let updated: ServiceItemResponseDTO = try await request("services/\(id.uuidString)", method: "PUT", body: body)

        return ServiceItem(
            id: updated.id ?? id,
            title: updated.title,
            area: updated.area,
            durationMinutes: updated.durationMinutes,
            priceText: updated.priceText,
            imageData: nil,
            imageURL: updated.imageURL
        )
    }

    func deleteService(id: UUID) async throws {
        let _: EmptyResponse = try await request("services/\(id.uuidString)", method: "DELETE")
    }
}

// MARK: - MASTERS

extension APIClient {

    struct MasterDTO: Decodable {
        let id: UUID?
        let name: String
        let categories: [String]
        let imageURL: String?
    }

    struct MasterInputDTO: Encodable {
        let name: String
        let categories: [String]
        let imageURL: String?
    }

    func fetchMasters() async throws -> [AdminMaster] {
        let list: [MasterDTO] = try await request("masters")
        return list.map { m in
            AdminMaster(
                id: m.id ?? UUID(),
                name: m.name,
                categories: Set(m.categories),
                imageData: nil,
                imageURL: m.imageURL
            )
        }
    }

    func createMaster(_ local: CreateMasterRequest) async throws -> AdminMaster {
        var uploadedURL: String? = nil

        if let data = local.imageData {
            let compressed = jpegDataForUpload(from: data, quality: 0.7)
            uploadedURL = try await uploadImage(data: compressed, fileName: "master.jpg")
        }

        let body = MasterInputDTO(
            name: local.name,
            categories: Array(local.categories),
            imageURL: uploadedURL
        )

        let created: MasterDTO = try await request("masters", method: "POST", body: body)

        return AdminMaster(
            id: created.id ?? UUID(),
            name: created.name,
            categories: Set(created.categories),
            imageData: nil,
            imageURL: created.imageURL
        )
    }

    func updateMaster(id: UUID, _ local: UpdateMasterRequest) async throws -> AdminMaster {
        var uploadedURL: String? = nil

        if let data = local.imageData {
            let compressed = jpegDataForUpload(from: data, quality: 0.7)
            uploadedURL = try await uploadImage(data: compressed, fileName: "master.jpg")
        }

        let body = MasterInputDTO(
            name: local.name,
            categories: Array(local.categories),
            imageURL: uploadedURL ?? local.existingImageURL
        )

        let updated: MasterDTO = try await request("masters/\(id.uuidString)", method: "PUT", body: body)

        return AdminMaster(
            id: updated.id ?? id,
            name: updated.name,
            categories: Set(updated.categories),
            imageData: nil,
            imageURL: updated.imageURL
        )
    }

    func deleteMaster(id: UUID) async throws {
        let _: EmptyResponse = try await request("masters/\(id.uuidString)", method: "DELETE")
    }
}

// MARK: - BOOKINGS

extension APIClient {

    private struct BookingCreateInputDTO: Encodable {
        let serviceTitle: String
        let masterName: String
        let date: Date
        let time: String
        let carPlate: String
        let clientPhone: String?
        let price: Int?
        let isConfirmed: Bool
    }

    private struct SetPriceInputDTO: Encodable {
        let price: Int?
    }

    func fetchBookings() async throws -> [Booking] {
        let list: [Booking] = try await request("bookings")
        return list
    }

    func createBooking(_ local: CreateBookingRequest) async throws -> Booking {
        let body = BookingCreateInputDTO(
            serviceTitle: local.serviceTitle,
            masterName: local.masterName,
            date: local.date,
            time: local.time,
            carPlate: local.carPlate,
            clientPhone: local.clientPhone,
            price: local.price,
            isConfirmed: local.isConfirmed
        )

        let created: Booking = try await request("bookings", method: "POST", body: body)
        return created
    }

    func cancelBooking(_ booking: Booking) async throws -> Booking {
        let updated: Booking = try await request("bookings/\(booking.id.uuidString)/cancel", method: "POST")
        return updated
    }

    func setBookingConfirmation(_ booking: Booking, isConfirmed: Bool) async throws -> Booking {
        let action = isConfirmed ? "confirm" : "unconfirm"
        let updated: Booking = try await request("bookings/\(booking.id.uuidString)/\(action)", method: "POST")
        return updated
    }

    func setBookingPrice(_ booking: Booking, price: Int?) async throws -> Booking {
        let body = SetPriceInputDTO(price: price)
        let updated: Booking = try await request("bookings/\(booking.id.uuidString)/set_price", method: "POST", body: body)
        return updated
    }
}

// MARK: - POSTS

extension APIClient {

    struct PostDTO: Decodable {
        let id: UUID?
        let type: String
        let authorName: String
        let carName: String?
        let dateString: String
        let text: String
        let imageURLs: [String]
    }

    struct CreatePostInputDTO: Encodable {
        let authorName: String
        let carName: String?
        let text: String
        let dateString: String
        let imageURLs: [String]
    }

    private static let ruPostDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd MMMM yyyy года"
        return f
    }()

    private func parseRuDate(_ s: String) -> Date {
        if let d = APIClient.ruPostDateFormatter.date(from: s) { return d }
        return Date.distantPast
    }

    func fetchNewsPosts() async throws -> [Post] {
        let list: [PostDTO] = try await request("posts/news")
        return list.map { dto in
            Post(
                id: dto.id ?? UUID(),
                source: .admin,
                authorName: dto.authorName,
                authorAvatarName: "user_admin",
                carName: dto.carName ?? "Работа",
                dateString: dto.dateString,
                images: dto.imageURLs,
                text: dto.text,
                createdAt: parseRuDate(dto.dateString)
            )
        }
    }

    func fetchPromoPosts() async throws -> [Post] {
        let list: [PostDTO] = try await request("posts/promo")
        return list.map { dto in
            Post(
                id: dto.id ?? UUID(),
                source: .admin,
                authorName: dto.authorName,
                authorAvatarName: "user_admin",
                carName: dto.carName ?? "Акция",
                dateString: dto.dateString,
                images: dto.imageURLs,
                text: dto.text,
                createdAt: parseRuDate(dto.dateString)
            )
        }
    }

    func createNewsPost(_ local: CreateNewsPostRequest, dateString: String) async throws -> Post {
        var imageURLs: [String] = []
        for (index, data) in local.imagesData.enumerated() {
            let compressed = jpegDataForUpload(from: data, quality: 0.7)
            let url = try await uploadImage(data: compressed, fileName: "news_\(index).jpg")
            imageURLs.append(url)
        }

        let body = CreatePostInputDTO(
            authorName: local.authorName,
            carName: local.carName,
            text: local.text,
            dateString: dateString,
            imageURLs: imageURLs
        )

        let created: PostDTO = try await request("posts/news", method: "POST", body: body)

        return Post(
            id: created.id ?? UUID(),
            source: .admin,
            authorName: created.authorName,
            authorAvatarName: "user_admin",
            carName: created.carName ?? "Работа",
            dateString: created.dateString,
            images: created.imageURLs,
            text: created.text,
            createdAt: parseRuDate(created.dateString)
        )
    }

    func createPromoPost(_ local: CreatePromoPostRequest, dateString: String) async throws -> Post {
        var imageURLs: [String] = []
        for (index, data) in local.imagesData.enumerated() {
            let compressed = jpegDataForUpload(from: data, quality: 0.7)
            let url = try await uploadImage(data: compressed, fileName: "promo_\(index).jpg")
            imageURLs.append(url)
        }

        let body = CreatePostInputDTO(
            authorName: local.authorName,
            carName: "Акция",
            text: local.text,
            dateString: dateString,
            imageURLs: imageURLs
        )

        let created: PostDTO = try await request("posts/promo", method: "POST", body: body)

        return Post(
            id: created.id ?? UUID(),
            source: .admin,
            authorName: created.authorName,
            authorAvatarName: "user_admin",
            carName: created.carName ?? "Акция",
            dateString: created.dateString,
            images: created.imageURLs,
            text: created.text,
            createdAt: parseRuDate(created.dateString)
        )
    }

    func deletePost(_ post: Post) async throws {
        let _: EmptyResponse = try await request("posts/\(post.id.uuidString)", method: "DELETE")
    }
}

// MARK: - MEDIA UPLOAD + JPEG helper

extension APIClient {

    func uploadImage(data: Data, fileName: String = "image.jpg") async throws -> String {

        let boundary = UUID().uuidString
        var request = URLRequest(url: baseURL.appendingPathComponent("media/upload"))
        request.httpMethod = "POST"

        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n")
        body.appendString("Content-Type: application/octet-stream\r\n\r\n")
        body.append(data)
        body.appendString("\r\n")
        body.appendString("--\(boundary)--\r\n")

        request.httpBody = body

        let (responseData, response) = try await URLSession.shared.data(for: request)

        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        print("[UPLOAD] \(request.url?.absoluteString ?? "") -> \(status), bytes=\(responseData.count)")

        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            if let text = String(data: responseData, encoding: .utf8), !text.isEmpty {
                print("[UPLOAD] server body: \(text)")
            }
            throw URLError(.badServerResponse)
        }

        struct UploadResponse: Decodable { let url: String }
        return try decoder.decode(UploadResponse.self, from: responseData).url
    }

    func jpegDataForUpload(from data: Data, quality: CGFloat = 0.7) -> Data {
        guard let image = UIImage(data: data) else { return data }
        return image.jpegData(compressionQuality: quality) ?? data
    }
}

// MARK: - REVIEWS

extension APIClient {

    struct ReviewDTO: Decodable {
        let id: UUID?
        let bookingId: UUID
        let text: String
        let createdAt: Date
        let carBrand: String?
        let carModel: String?
        let imageURL: String?
        let isApproved: Bool
    }

    struct CreateReviewInputDTO: Encodable {
        let bookingId: UUID
        let text: String
        let createdAt: Date
        let carBrand: String?
        let carModel: String?
        let imageURL: String?
    }

    func fetchReviews() async throws -> [UserReview] {
        let list: [ReviewDTO] = try await request("reviews")
        return list.map { dto in
            UserReview(
                id: dto.id ?? UUID(),
                bookingId: dto.bookingId,
                text: dto.text,
                createdAt: dto.createdAt,
                carBrand: dto.carBrand,
                carModel: dto.carModel,
                imageURL: dto.imageURL,
                isApproved: dto.isApproved
            )
        }
    }

    func createReview(_ local: CreateReviewRequest) async throws -> UserReview {
        var uploaded: String? = nil
        if let data = local.imageData {
            let compressed = jpegDataForUpload(from: data, quality: 0.7)
            uploaded = try await uploadImage(data: compressed, fileName: "review.jpg")
        }

        let body = CreateReviewInputDTO(
            bookingId: local.bookingId,
            text: local.text,
            createdAt: local.createdAt,
            carBrand: local.carBrand,
            carModel: local.carModel,
            imageURL: uploaded
        )

        let created: ReviewDTO = try await request("reviews", method: "POST", body: body)

        return UserReview(
            id: created.id ?? UUID(),
            bookingId: created.bookingId,
            text: created.text,
            createdAt: created.createdAt,
            carBrand: created.carBrand,
            carModel: created.carModel,
            imageURL: created.imageURL,
            isApproved: created.isApproved
        )
    }

    func approveReview(_ review: UserReview) async throws -> UserReview {
        let updated: ReviewDTO = try await request("reviews/\(review.id.uuidString)/approve", method: "POST")

        return UserReview(
            id: updated.id ?? review.id,
            bookingId: updated.bookingId,
            text: updated.text,
            createdAt: updated.createdAt,
            carBrand: updated.carBrand,
            carModel: updated.carModel,
            imageURL: updated.imageURL,
            isApproved: updated.isApproved
        )
    }

    func deleteReview(_ review: UserReview) async throws {
        let _: EmptyResponse = try await request("reviews/\(review.id.uuidString)", method: "DELETE")
    }
}

// MARK: - URL helper

extension APIClient {
    func absoluteURL(from maybePath: String) -> URL? {
        if maybePath.hasPrefix("http://") || maybePath.hasPrefix("https://") {
            return URL(string: maybePath)
        }

        var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        comps?.path = ""
        guard let hostBase = comps?.url else { return nil }

        let trimmed = maybePath.hasPrefix("/") ? String(maybePath.dropFirst()) : maybePath
        return hostBase.appendingPathComponent(trimmed)
    }
}

// MARK: - PROFILE

extension APIClient {

    struct UpdateProfileInputDTO: Encodable {
        let firstName: String?
        let lastName: String?
        let email: String?
        let companyName: String?
        let avatarURL: String?
    }

    func fetchMe() async throws -> UserDTO {
        return try await request("me")
    }

    func updateProfile(_ body: UpdateProfileInputDTO) async throws -> UserDTO {
        return try await request("me/profile", method: "PUT", body: body)
    }

    func updateProfileWithAvatar(
        firstName: String?,
        lastName: String?,
        email: String?,
        companyName: String?,
        avatarData: Data?
    ) async throws -> UserDTO {

        var uploaded: String? = nil
        if let avatarData {
            let compressed = jpegDataForUpload(from: avatarData, quality: 0.7)
            uploaded = try await uploadImage(data: compressed, fileName: "avatar.jpg")
        }

        let body = UpdateProfileInputDTO(
            firstName: firstName,
            lastName: lastName,
            email: email,
            companyName: companyName,
            avatarURL: uploaded
        )

        return try await updateProfile(body)
    }
}

// MARK: - Data helper

extension Data {
    mutating func appendString(_ string: String) {
        self.append(string.data(using: .utf8)!)
    }
}
