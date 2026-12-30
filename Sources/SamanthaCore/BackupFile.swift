import CommonCrypto
import Compression
import CryptoKit
import Foundation

package struct BackupFile: Sendable {
    package enum Problem: LocalizedError, Equatable {
        case notABackup, damaged, newer, needsPassword, wrongPassword, tooBig

        package var errorDescription: String? {
            switch self {
            case .notABackup: "This isn’t a Samantha backup."
            case .damaged: "This backup is damaged, so nothing was changed."
            case .newer: "This backup is from a newer version. Update Samantha first."
            case .needsPassword: "This backup needs its password."
            case .wrongPassword: "That isn’t this backup’s password."
            case .tooBig: "There is too much for one backup."
            }
        }
    }

    package struct Lock: Codable, Equatable, Sendable { let salt: Data, rounds: UInt32 }

    package struct Cover: Codable, Equatable, Sendable {
        package let id: UUID, made: Date, version: String
        let lock: Lock?

        package var isLocked: Bool { lock != nil }
    }

    package static let ending = "samantha", mostBytes = 256 << 20
    static let mark = Data("Samantha backup 1\n".utf8), rounds: UInt32 = 2_400_000, mostContents = 512 << 20
    private static let allowedRounds: ClosedRange<UInt32> = 600_000...24_000_000, saltLength = 16, piece = 1 << 20

    package let cover: Cover
    private let head: Data, body: Data

    package init(_ file: Data, for version: String) throws(Problem) {
        guard file.starts(with: Self.mark.dropLast(2)) else { throw .notABackup }
        guard file.starts(with: Self.mark) else { throw .newer }
        let sum = file.suffix(SHA256.byteCount), rest = file.dropLast(SHA256.byteCount)
        guard file.count > Self.mark.count + SHA256.byteCount, SHA256.hash(data: rest) == sum, let end = rest.dropFirst(Self.mark.count).firstIndex(of: UInt8(ascii: "\n")),
            let cover = try? OwnFile.decoder.decode(Cover.self, from: rest[rest.startIndex + Self.mark.count..<end]), let made = AppVersion(cover.version)
        else { throw .damaged }
        if let mine = AppVersion(version), made > mine { throw .newer }
        (self.cover, head, body) = (cover, rest[...end], rest[(end + 1)...])
    }

    package static func made(of contents: Data, id: UUID = UUID(), at date: Date = .now, version: String, password: String?) throws -> Data {
        guard contents.count <= mostContents else { throw Problem.tooBig }
        let lock = password.map { _ in Lock(salt: Data((0..<saltLength).map { _ in UInt8.random(in: .min ... .max) }), rounds: rounds) }
        let head = try mark + OwnFile.encoder.encode(Cover(id: id, made: date, version: version, lock: lock)) + Data("\n".utf8)
        var body = try (contents as NSData).compressed(using: .lzfse) as Data
        if let lock, let password { body = try AES.GCM.seal(body, using: key(password, lock), authenticating: head).combined! }
        guard head.count + body.count + SHA256.byteCount <= mostBytes else { throw Problem.tooBig }
        return head + body + Data(SHA256.hash(data: head + body))
    }

    package func open(with password: String? = nil) throws(Problem) -> Data {
        guard let lock = cover.lock else { return try Self.unpacked(body) }
        guard let password else { throw .needsPassword }
        guard Self.allowedRounds.contains(lock.rounds), let box = try? AES.GCM.SealedBox(combined: body) else { throw .damaged }
        guard let opened = try? AES.GCM.open(box, using: Self.key(password, lock), authenticating: head) else { throw .wrongPassword }
        return try Self.unpacked(opened)
    }

    private static func unpacked(_ packed: Data) throws(Problem) -> Data {
        var left = packed, contents = Data()
        do {
            let filter = try InputFilter(.decompress, using: .lzfse) { (length: Int) -> Data? in
                let next = left.prefix(length)
                left = left.dropFirst(length)
                return next.isEmpty ? nil : Data(next)
            }
            while let more = try filter.readData(ofLength: piece) {
                contents += more
                if contents.count > mostContents { throw Problem.tooBig }
            }
        } catch { throw error as? Problem ?? .damaged }
        return contents
    }

    private static func key(_ password: String, _ lock: Lock) -> SymmetricKey {
        let password = Array(password.precomposedStringWithCanonicalMapping.utf8CString.dropLast())
        var key = [UInt8](repeating: 0, count: SHA256.byteCount)
        let status = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2), password, password.count, Array(lock.salt), lock.salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), lock.rounds, &key, key.count)
        precondition(status == kCCSuccess)
        return SymmetricKey(data: key)
    }
}
