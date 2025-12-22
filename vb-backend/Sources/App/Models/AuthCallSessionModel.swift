import Vapor
import Fluent

final class AuthCallSession: Model, Content {
    static let schema = "auth_call_sessions"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "phone")
    var phone: String
    
    @OptionalField(key: "expires_at")
    var expiresAt: Date?

    @Field(key: "status")
    var status: String   // created / confirmed / expired

    @OptionalField(key: "call_id")
    var callId: String?

    @OptionalField(key: "token")
    var token: String?

    // created_at может быть NULL → Date?
    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    init() {}

    init(
        phone: String,
        status: String = "created",
        callId: String? = nil,
        token: String? = nil
    ) {
        self.phone = phone
        self.status = status
        self.callId = callId
        self.token = token
    }
}
