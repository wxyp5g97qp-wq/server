import Vapor
import Fluent

final class User: Model, Content {
    static let schema = "users"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "phone")
    var phone: String

    @OptionalField(key: "first_name")
    var firstName: String?

    @OptionalField(key: "last_name")
    var lastName: String?

    @OptionalField(key: "email")
    var email: String?

    @Field(key: "role")
    var role: String

    @OptionalField(key: "company_name")
    var companyName: String?

    // ✅ Аватар URL (то, что присылает iOS после media/upload)
    @OptionalField(key: "avatar_url")
    var avatarURL: String?

    // ✅ Токен для авторизации (Bearer)
    @OptionalField(key: "auth_token")
    var authToken: String?

    init() { }

    init(
        id: UUID? = nil,
        phone: String,
        firstName: String? = nil,
        lastName: String? = nil,
        email: String? = nil,
        role: String,
        companyName: String? = nil,
        avatarURL: String? = nil,
        authToken: String? = nil
    ) {
        self.id = id
        self.phone = phone
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.role = role
        self.companyName = companyName
        self.avatarURL = avatarURL
        self.authToken = authToken
    }
}

// MARK: - Public DTO (что отдаём в API)

extension User {
    struct Public: Content {
        var id: UUID?
        var phone: String
        var firstName: String?
        var lastName: String?
        var email: String?
        var role: String
        var companyName: String?
        var avatarURL: String?
    }

    func asPublic() -> Public {
        .init(
            id: id,
            phone: phone,
            firstName: firstName,
            lastName: lastName,
            email: email,
            role: role,
            companyName: companyName,
            avatarURL: avatarURL
        )
    }
}

// MARK: - 🔐 AUTH SUPPORT (ВАЖНО)

extension User: Authenticatable {}
