import CryptoKit
import Foundation
import SamanthaCore

enum DeviceSeal {
    private static let lockLength = 32, block = 256

    static func label(_ device: UUID) -> String { "Mac password \(device.uuidString)" }

    static func accepts(_ key: Data) -> Bool { (try? Curve25519.KeyAgreement.PrivateKey().shared(with: key)) != nil }

    static func seal(_ password: String, for device: UUID, key: Data, chip: Sealer) throws -> Data {
        let once = Curve25519.KeyAgreement.PrivateKey(), lock = once.publicKey.rawRepresentation
        let box = try AES.GCM.seal(padded(password), using: opener(once.shared(with: key), lock, key), authenticating: Data(label(device).utf8))
        return try chip.seal(lock + box.combined!, for: label(device))
    }

    static func lock(of sealed: Data, for device: UUID, chip: Sealer) -> Data? { parts(of: sealed, for: device, chip: chip)?.lock }

    static func open(_ sealed: Data, with answer: Data, for device: UUID, key: Data, chip: Sealer) -> String? {
        guard answer.count == lockLength, let (lock, box) = parts(of: sealed, for: device, chip: chip),
            let opened = try? AES.GCM.open(box, using: opener(answer, lock, key), authenticating: Data(label(device).utf8))
        else { return nil }
        return String(data: opened.prefix { $0 != 0 }, encoding: .utf8)
    }

    private static func parts(of sealed: Data, for device: UUID, chip: Sealer) -> (lock: Data, box: AES.GCM.SealedBox)? {
        guard let opened = chip.open(sealed, for: label(device)), let box = try? AES.GCM.SealedBox(combined: opened.dropFirst(lockLength)) else { return nil }
        return (opened.prefix(lockLength), box)
    }

    private static func opener(_ shared: Data, _ lock: Data, _ key: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: shared), info: Data("Samantha password".utf8) + lock + key, outputByteCount: 32)
    }

    private static func padded(_ password: String) -> Data {
        let bytes = Data(password.utf8)
        return bytes + Data(count: max(1, (bytes.count + block - 1) / block) * block - bytes.count)
    }
}

extension Curve25519.KeyAgreement.PrivateKey {
    fileprivate func shared(with key: Data) throws -> Data {
        try sharedSecretFromKeyAgreement(with: .init(rawRepresentation: key)).withUnsafeBytes { Data($0) }
    }
}
