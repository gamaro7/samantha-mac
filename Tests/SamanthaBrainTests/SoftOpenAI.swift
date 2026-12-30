import CryptoKit
import Foundation
import SamanthaTesting
import Security
import Synchronization
@testable import SamanthaBrain
@testable import SamanthaCore

struct SoftSigner: @unchecked Sendable {
    let key: SecKey, id: String

    init(id: String = "key-1") {
        self.id = id
        key = SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2_048] as [CFString: Any] as CFDictionary, nil)!
    }

    var published: Data {
        let whole = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!, nil)! as Data
        let modulus = Data(whole.dropFirst(9).prefix(256)), exponent = Data(whole.suffix(3))
        return try! JSONSerialization.data(withJSONObject: ["keys": [["kty": "RSA", "kid": id, "use": "sig", "alg": "RS256", "n": modulus.base64URL, "e": exponent.base64URL]]])
    }

    func token(_ claims: [String: Any], alg: String = "RS256") -> String {
        func part(_ fields: [String: Any]) -> String { try! JSONSerialization.data(withJSONObject: fields).base64URL }
        let signed = "\(part(["alg": alg, "kid": id, "typ": "JWT"])).\(part(claims))"
        let signature = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data(signed.utf8) as CFData, nil)! as Data
        return "\(signed).\(signature.base64URL)"
    }
}

final class KeptAccount: Sendable {
    private let data = Mutex<Data?>(nil)
    var store: ChatGPTPlan.Store { .init(load: { [self] in data.withLock { $0 } }, save: { [self] new in data.withLock { $0 = new } }) }
}

final class SoftOpenAI: Sendable {
    struct Given: Sendable {
        var refreshes = 0, exchanges: [[String: String]] = [], revoked: [String] = [], asked: [[String: String]] = []
        var nonce = "", scope = "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct", subject = "user-1"
        var refusal: FakeServer.Reply?, whileRefreshing: (@Sendable () -> Void)?
        var models = [OpenAIBrain.start.quick.id, OpenAIBrain.start.thinking.id], refusals = 0, wayRefusal = SoftOpenAI.refused("invalid_request_error")
        var tried: [String] = []
    }

    let given = Mutex(Given()), signer = SoftSigner(), account = KeptAccount()
    static let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let time = Mutex(SoftOpenAI.start)

    func pass(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }

    var plan: ChatGPTPlan {
        ChatGPTPlan(store: account.store, events: EventStream(session: FakeServer.session { [self] in reply(to: $0) }), now: { [self] in time.withLock { $0 } })
    }

    static func refused(_ code: String, status: Int = 400) -> FakeServer.Reply { .init(status: status, chunks: [#"{"error":{"code":"\#(code)"}}"#]) }

    private func reply(to request: URLRequest) -> FakeServer.Reply {
        switch request.url {
        case ChatGPTPlan.signingKeys: return .init(chunks: [String(decoding: signer.published, as: UTF8.self)])
        case ChatGPTPlan.configuration: return .init(chunks: [#"{"revocation_endpoint":"https://auth.openai.com/revoke"}"#])
        case URL(string: "https://auth.openai.com/revoke"):
            given.withLock { $0.revoked.append(Self.fields(String(decoding: Self.body(request), as: UTF8.self))["token"] ?? "") }
            return .init()
        case ChatGPTPlan.exchange: return exchange(Self.fields(String(decoding: Self.body(request), as: UTF8.self)))
        case OpenAIBrain.base.appending(path: "models"):
            let listed = given.withLock { $0.models }.map { ["slug": $0, "visibility": "list"] } + [["slug": "hidden", "visibility": "none"]]
            return .init(chunks: [String(decoding: try! JSONSerialization.data(withJSONObject: ["models": listed]), as: UTF8.self)])
        case OpenAIBrain.base.appending(path: "responses"):
            return given.withLock { given in
                let body = try? JSONSerialization.jsonObject(with: Self.body(request)) as? [String: Any]
                given.tried.append(body?["model"] as? String ?? "")
                return given.tried.count <= given.refusals ? given.wayRefusal : .init(chunks: ["data: {\"type\":\"response.completed\",\"response\":{}}\n\n"])
            }
        default: return .init(status: 404)
        }
    }

    private func exchange(_ fields: [String: String]) -> FakeServer.Reply {
        guard fields["grant_type"] == "refresh_token" else {
            return given.withLock { given in
                given.exchanges.append(fields)
                let claims: [String: Any] = [
                    "iss": ChatGPTPlan.issuer, "aud": [fields["client_id"]], "sub": given.subject, "email": "amy@example.com", "nonce": given.nonce,
                    "exp": time.withLock { $0 }.timeIntervalSince1970 + 3_600,
                ]
                return Self.granted(["access_token": "access-0", "refresh_token": "refresh-0", "id_token": signer.token(claims), "scope": given.scope])
            }
        }
        usleep(20_000)
        let (refusal, meanwhile, count) = given.withLock { given in
            given.refreshes += 1
            return (given.refusal, given.whileRefreshing, given.refreshes)
        }
        meanwhile?()
        return refusal ?? Self.granted(["access_token": "access-\(count)", "refresh_token": "refresh-\(count)"])
    }

    private static func granted(_ fields: [String: String]) -> FakeServer.Reply {
        var all: [String: Any] = fields
        (all["token_type"], all["expires_in"]) = ("Bearer", 3_600)
        return .init(chunks: [String(decoding: try! JSONSerialization.data(withJSONObject: all), as: UTF8.self)])
    }

    static func body(_ request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var body = Data(), piece = [UInt8](repeating: 0, count: 4_096)
        while case let count = stream.read(&piece, maxLength: piece.count), count > 0 { body.append(contentsOf: piece.prefix(count)) }
        return body
    }

    static func fields(_ query: String) -> [String: String] {
        var parts = URLComponents()
        parts.percentEncodedQuery = query
        return Dictionary((parts.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { first, _ in first }
    }

    func browse(_ address: URL, answering answer: @escaping @Sendable ([String: String]) -> [[String: String]]) async throws -> [Int] {
        let asked = Self.fields(address.query(percentEncoded: true) ?? "")
        given.withLock { given in
            given.asked.append(asked)
            given.nonce = asked["nonce"] ?? ""
        }
        var statuses: [Int] = []
        for fields in answer(asked) {
            let back = URL(string: "\(asked["redirect_uri"] ?? "")?\(EventStream.encoded(fields))")!
            let (_, response) = try await URLSession.shared.data(from: back)
            statuses.append((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return statuses
    }

    static func agreed(_ asked: [String: String]) -> [String: String] { ["code": "code-1", "state": asked["state"] ?? "", "client_id": "client-1"] }

    func signedIn() async throws -> ChatGPTPlan {
        let plan = plan
        try await plan.signIn { [self] in _ = try await browse($0) { [Self.agreed($0)] } }
        return plan
    }
}
