import CryptoKit
import Foundation
import SamanthaCore
import SamanthaTesting
import Testing

@testable import SamanthaRemote

@Suite final class DeviceSealTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-device-seal-\(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: folder) }
    private var chip: Sealer { Sealer(file: folder.appending(path: "Seal"), chip: .software) }
    private var otherChip: Sealer { Sealer(file: folder.appending(path: "Other"), chip: .software) }
    private let phone = SoftPasskey(site: "", origin: ""), device = UUID()

    private func sealed(_ password: String = "right one") throws -> Data { try DeviceSeal.seal(password, for: device, key: phone.unlockKey, chip: chip) }

    private func answer(_ sealed: Data) throws -> Data { try phone.opening(#require(DeviceSeal.lock(of: sealed, for: device, chip: chip))) }

    @Test func itOpensWithThisMacsChipAndTheDevicesAnswerTogether() throws {
        for password in ["right one", "", "pässwörd 🔐", String(repeating: "a", count: 255), String(repeating: "b", count: 256), String(repeating: "c", count: 900)] {
            let sealed = try sealed(password)
            #expect(try DeviceSeal.open(sealed, with: answer(sealed), for: device, key: phone.unlockKey, chip: chip) == password)
        }
    }

    @Test func theChipAloneShowsNeitherThePasswordNorItsLength() throws {
        let short = try sealed("a"), long = try sealed(String(repeating: "right one", count: 9))
        #expect(short.count == long.count)
        let bare = try #require(chip.open(long, for: DeviceSeal.label(device)))
        #expect(bare.range(of: Data("right one".utf8)) == nil)
        let lock = try #require(DeviceSeal.lock(of: long, for: device, chip: chip))
        for guess in [Data(), Data(count: 32), lock, phone.unlockKey, SoftPasskey(site: "", origin: "").opening(lock)] {
            #expect(DeviceSeal.open(long, with: guess, for: device, key: phone.unlockKey, chip: chip) == nil)
        }
    }

    @Test func theDevicesAnswerAloneOpensNothing() throws {
        let sealed = try sealed(), answer = try answer(sealed)
        _ = try otherChip.seal(Data(), for: "")
        #expect(DeviceSeal.lock(of: sealed, for: device, chip: otherChip) == nil)
        #expect(DeviceSeal.open(sealed, with: answer, for: device, key: phone.unlockKey, chip: otherChip) == nil)
    }

    @Test func aCopyOfAnotherDeviceOrAChangedOneDoesNotOpen() throws {
        let sealed = try sealed(), answer = try answer(sealed)
        #expect(DeviceSeal.open(sealed, with: answer, for: UUID(), key: phone.unlockKey, chip: chip) == nil)
        #expect(DeviceSeal.open(sealed, with: answer, for: device, key: SoftPasskey(site: "", origin: "").unlockKey, chip: chip) == nil)
        for index in sealed.indices {
            var changed = sealed
            changed[index] ^= 1
            #expect(DeviceSeal.open(changed, with: answer, for: device, key: phone.unlockKey, chip: chip) == nil)
        }
        for length in [0, 1, 64, 65, 97, sealed.count - 1] { #expect(DeviceSeal.open(sealed.prefix(length), with: answer, for: device, key: phone.unlockKey, chip: chip) == nil) }
        let bare = try #require(chip.open(sealed, for: DeviceSeal.label(device)))
        for index in bare.indices {
            var changed = bare
            changed[index] ^= 1
            #expect(try DeviceSeal.open(chip.seal(changed, for: DeviceSeal.label(device)), with: answer, for: device, key: phone.unlockKey, chip: chip) == nil)
        }
    }

    @Test func anAnswerOpensOneCopyOnly() throws {
        let first = try sealed(), used = try answer(first), second = try sealed()
        #expect(DeviceSeal.open(first, with: used, for: device, key: phone.unlockKey, chip: chip) == "right one")
        #expect(DeviceSeal.open(second, with: used, for: device, key: phone.unlockKey, chip: chip) == nil)
    }

    @Test func aKeyThatWouldMakeAnyAnswerRightIsRefused() throws {
        let weak = [
            "0000000000000000000000000000000000000000000000000000000000000000", "0100000000000000000000000000000000000000000000000000000000000000",
            "e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800", "5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157",
            "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
            "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
        ].map { hex in Data(stride(from: 0, to: hex.count, by: 2).map { UInt8(hex.dropFirst($0).prefix(2), radix: 16)! }) }
        for key in weak + [Data(), phone.unlockKey.prefix(31), phone.unlockKey + [0]] {
            #expect(!DeviceSeal.accepts(key))
            #expect(throws: (any Error).self) { try DeviceSeal.seal("right one", for: device, key: key, chip: chip) }
        }
        #expect(DeviceSeal.accepts(phone.unlockKey))
    }
}
