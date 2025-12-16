import Vapor
import Fluent

final class User: Model, Content {
    static let schema = "users"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "phone")
    var phone: String

    @Field(key: "first_name")
    var firstName: String?

    @Field(key: "last_name")
    var lastName: String?

    @Field(key: "email")
    var email: String?

    @Field(key: "role")
    var role: String // "user" / "admin"

    @Field(key: "company_name")
    var companyName: String?

    init() {}

    init(
        id: UUID? = nil,
        phone: String,
        firstName: String? = nil,
        lastName: String? = nil,
        email: String? = nil,
        role: String = "user",
        companyName: String? = nil
    ) {
        self.id = id
        self.phone = phone
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.role = role
        self.companyName = companyName
    }
}

struct UserPublic: Content {
    let id: UUID?
    let phone: String
    let firstName: String?
    let lastName: String?
    let email: String?
    let role: String
    let companyName: String?
}

extension User {
    func asPublic() -> UserPublic {
        .init(
            id: id,
            phone: phone,
            firstName: firstName,
            lastName: lastName,
            email: email,
            role: role,
            companyName: companyName
        )
    }
}