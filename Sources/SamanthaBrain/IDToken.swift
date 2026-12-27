import Foundation
import SamanthaCore
import Security

struct IDToken: Equatable, Sendable {
    enum Problem: Error, Equatable { case broken, wrongAlgorithm, unknownKey, badSignature, wrongIssuer, wrongAudience, wrongNonce, expired }

    struct Expected: Sendable { let issuer: String, client: String, nonce: String, now: Date }

    let subject: String, email: String?

    private static let clockDrift: TimeInterval = 60

    init(_ token: String, keys: Data, expecting expected: Expected) throws(Problem) {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, let head = Self.fields(parts[0]), let claims = Self.fields(parts[1]), let signature = Data(base64URL: parts[2]) else { throw .broken }
        guard head["alg"] as? String == "RS256" else { throw .wrongAlgorithm }
        guard let id = head["kid"] as? String, let key = Self.key(id, in: keys) else { throw .unknownKey }
        let signed = Data("\(parts[0]).\(parts[1])".utf8)
        guard SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, signed as CFData, signature as CFData, nil) else { throw .badSignature }
        guard claims["iss"] as? String == expected.issuer else { throw .wrongIssuer }
        let audience = claims["aud"] as? [String] ?? (claims["aud"] as? String).map { [$0] } ?? []
        guard audience.contains(expected.client), audience.count == 1 || claims["azp"] as? String == expected.client else { throw .wrongAudience }
        guard claims["nonce"] as? String == expected.nonce else { throw .wrongNonce }
        guard let end = (claims["exp"] as? NSNumber)?.doubleValue, Date(timeIntervalSince1970: end + Self.clockDrift) > expected.now else { throw .expired }
        guard let subject = claims["sub"] as? String, !subject.isEmpty else { throw .broken }
        (self.subject, email) = (subject, claims["email"] as? String)
    }

    private static func fields(_ part: String) -> [String: Any]? {
        Data(base64URL: part).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    private static func key(_ id: String, in keys: Data) -> SecKey? {
        let all = (try? JSONSerialization.jsonObject(with: keys) as? [String: Any])?["keys"] as? [[String: Any]] ?? []
        guard let found = all.first(where: { $0["kid"] as? String == id && $0["kty"] as? String == "RSA" }),
            let modulus = (found["n"] as? String).flatMap(Data.init(base64URL:)), let exponent = (found["e"] as? String).flatMap(Data.init(base64URL:))
        else { return nil }
        let encoded = tagged(0x30, tagged(0x02, positive(modulus)) + tagged(0x02, positive(exponent)))
        return SecKeyCreateWithData(encoded as CFData, [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary, nil)
    }

    private static func positive(_ number: Data) -> Data { (number.first ?? 0) < 0x80 ? number : Data([0]) + number }

    private static func tagged(_ tag: UInt8, _ content: Data) -> Data {
        let size = withUnsafeBytes(of: UInt32(content.count).bigEndian) { Data($0.drop { $0 == 0 }) }
        return Data([tag]) + (content.count < 0x80 ? Data([UInt8(content.count)]) : Data([0x80 | UInt8(size.count)]) + size) + content
    }
}
