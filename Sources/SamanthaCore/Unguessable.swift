import CryptoKit
import Foundation

extension Data {
    package static func unguessable() -> Data { Data(SymmetricKey(size: .bits256).withUnsafeBytes(Array.init)) }

    public init?(base64URL text: String) {
        var plain = text.replacing("-", with: "+").replacing("_", with: "/")
        plain += String(repeating: "=", count: (4 - plain.count % 4) % 4)
        self.init(base64Encoded: plain)
    }

    public var base64URL: String { base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "") }
}
