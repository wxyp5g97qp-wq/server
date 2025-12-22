import Vapor

struct ZvonokService {
    let client: Client
    let publicKey: String
    let campaignId: String

    init(req: Request) {
        self.client = req.client
        self.publicKey = req.application.environment.get("ac0d034b768611fd8ac964fdd045c0cf") ?? ""
        self.campaignId = req.application.environment.get("1262653744") ?? ""
    }

    struct ConfirmResult {
        let callId: String
        let callTo: String?     // если zvonok вернёт “куда звонить”
        let pincode: String?    // если используешь/если вернёт
    }

    /// POST https://zvonok.com/.../phones/confirm/
    func createConfirmCall(phone: String, pincode: String) async throws -> ConfirmResult {
        guard !publicKey.isEmpty, !campaignId.isEmpty else {
            throw Abort(.internalServerError, reason: "ac0d034b768611fd8ac964fdd045c0cf / 1262653744")
        }

        let url = URI(string: "https://zvonok.com/manager/cabapi_external/api/v1/phones/confirm/")

        // Vapor умеет multipart через `FormDataEncoder` хуже, поэтому делаем вручную.
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = ByteBufferAllocator().buffer(capacity: 0)

        func append(_ s: String) {
            body.writeString(s)
        }

        func addField(_ name: String, _ value: String) {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            append("\(value)\r\n")
        }

        addField("public_key", publicKey)
        addField("phone", phone)
        addField("campaign_id", campaignId)
        addField("pincode", pincode)

        append("--\(boundary)--\r\n")

        var headers = HTTPHeaders()
        headers.add(name: "Content-Type", value: "multipart/form-data; boundary=\(boundary)")

        let resp = try await client.post(url, headers: headers) { req in
            req.body = .init(buffer: body)
        }

        guard (200...299).contains(resp.status.code) else {
            let text = resp.body.string ?? ""
            throw Abort(.badRequest, reason: "Zvonok confirm failed: \(resp.status.code) \(text)")
        }

        // ВАЖНО: точные поля ответа у zvonok могут отличаться.
        // Поэтому сначала парсим "как есть" в словарь и вытаскиваем call_id по нескольким ключам.
        let data = resp.body.data ?? Data()
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        // пробуем несколько вариантов названий
        let callId =
            (json["call_id"] as? String) ??
            (json["callId"] as? String) ??
            (json["data"] as? [String: Any])?["call_id"] as? String ??
            (json["result"] as? [String: Any])?["call_id"] as? String

        guard let callIdUnwrapped = callId, !callIdUnwrapped.isEmpty else {
            throw Abort(.badRequest, reason: "Zvonok confirm: cannot parse call_id. Response=\(String(data: data, encoding: .utf8) ?? "")")
        }

        // опционально (если в ответе есть номер “куда звонить”)
        let callTo =
            (json["call_to"] as? String) ??
            (json["callTo"] as? String) ??
            (json["data"] as? [String: Any])?["call_to"] as? String

        return ConfirmResult(callId: callIdUnwrapped, callTo: callTo, pincode: pincode)
    }
}

private extension Response.Body {
    var data: Data? {
        guard var buffer = self else { return nil }
        return buffer.readData(length: buffer.readableBytes)
    }
    var string: String? {
        guard let data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
