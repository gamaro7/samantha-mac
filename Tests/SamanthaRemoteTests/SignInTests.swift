import CryptoKit
import Foundation
import SamanthaCore
import SamanthaTesting
import Testing

@testable import SamanthaRemote

private let site = "example.github.io", origin = "https://example.github.io"

@Suite final class SignInTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-devices-\(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: folder) }
    private var sealer: Sealer { Sealer(file: folder.appending(path: "Seal"), chip: .software) }
    private let link = Data((0..<32).map { _ in UInt8.random(in: 0...255) }), unlockKey = SoftPasskey(site: site, origin: origin).unlockKey

    private func paired(_ phone: SoftPasskey, to signIn: inout SignIn, now: Date = .now) throws -> PairedDevice {
        let invitation = signIn.invite(now: now)
        let made = phone.register(invitation.challenge)
        let offered = try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: phone.unlockKey, name: "Safari on iPhone", now: now)
        #expect(offered.name == "Safari on iPhone" && offered.code == SignIn.code(invitation.secret, phone.id) && offered.code.count == 4)
        return try signIn.pair(sealer: sealer, now: now)
    }

    private func open(_ signIn: inout SignIn, _ device: PairedDevice, _ phone: inout SoftPasskey, by browser: String? = nil, at now: Date = .now) throws {
        let signed = phone.sign(SoftPasskey.opening(at: now))
        try signIn.signIn(device.id, by: browser, passkey: phone.id, clientData: signed.clientData, authenticatorData: signed.authenticatorData, signature: signed.signature, now: now)
    }

    @Test func aPasskeyKeepsEachBrowserThatUsedItTheLatestFirst() throws {
        var signIn = SignIn(origin: origin, site: site), phone = SoftPasskey(site: site, origin: origin), stranger = SoftPasskey(site: site, origin: origin)
        let start = Date.now, device = try paired(phone, to: &signIn, now: start)
        try open(&signIn, device, &phone, by: "Safari on iPad", at: start + 10)
        try open(&signIn, device, &phone, at: start + 15)
        #expect(throws: SignIn.Problem.unknownDevice) { try open(&signIn, device, &stranger, by: "Edge on Windows", at: start + 16) }
        #expect(signIn.devices[0].browsers == [.init(name: "Safari on iPad", lastUsed: start + 15), .init(name: "Safari on iPhone", lastUsed: start)])
        try open(&signIn, device, &phone, by: "Safari on iPhone", at: start + 20)
        #expect(signIn.devices[0].browsers == [.init(name: "Safari on iPhone", lastUsed: start + 20), .init(name: "Safari on iPad", lastUsed: start + 15)])
        for number in 1...8 { try open(&signIn, device, &phone, by: "Browser \(number)", at: start + 20 + Double(number)) }
        #expect(signIn.devices[0].browsers.map(\.name) == ["Browser 8", "Browser 7", "Browser 6", "Browser 5", "Browser 4", "Browser 3"])
        let file = folder.appending(path: "Devices.json")
        try signIn.save(to: file)
        #expect(SignIn(from: file, origin: origin, site: site).devices[0].browsers.map(\.name) == signIn.devices[0].browsers.map(\.name))
    }

    @Test func aPasskeySaysHowFarItReachesAndWhoLosesAccessWithIt() throws {
        var signIn = SignIn(origin: origin, site: site), phone = SoftPasskey(site: site, origin: origin)
        let laptop = SoftPasskey(site: site, origin: origin)
        phone.syncs = true
        let first = try paired(phone, to: &signIn), second = try paired(laptop, to: &signIn)
        #expect(first.reach == "Syncs, so it also works in your other browsers" && second.reach == "Doesn’t sync")
        try open(&signIn, first, &phone, by: "Safari on iPad")
        #expect(signIn.devices[0].ifForgotten == "Safari on iPad and Safari on iPhone can’t connect any more.\nNeither can any other browser it syncs to.\nYou can add a passkey again at the Mac.")
        #expect(second.ifForgotten == "Safari on iPhone can’t connect any more.\nYou can add a passkey again at the Mac.")
    }

    @Test func aPasskeyPairedBeforeSaysHowFarItReachesFromItsNextSignIn() throws {
        var signIn = SignIn(origin: origin, site: site), phone = SoftPasskey(site: site, origin: origin)
        phone.syncs = true
        let device = try paired(phone, to: &signIn), file = folder.appending(path: "Devices.json")
        try signIn.save(to: file)
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]]), passkey = try #require(fields[0]["passkey"] as? [String: Any])
        #expect(passkey.removeValue(forKey: "syncs") != nil && fields[0]["earlier"] == nil)
        fields[0]["passkey"] = passkey
        try JSONSerialization.data(withJSONObject: fields).write(to: file)
        var older = SignIn(from: file, origin: origin, site: site)
        #expect(older.unread == nil && older.devices[0].browsers.map(\.name) == ["Safari on iPhone"] && older.devices[0].reach == nil)
        try open(&older, device, &phone)
        #expect(older.devices[0].reach == "Syncs, so it also works in your other browsers")
    }

    @Test func aPhoneIsPairedOnlyWithAFreshCodeAndAClickAtTheMac() throws {
        var signIn = SignIn(origin: origin, site: site)
        let phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(phone, to: &signIn)
        #expect(signIn.devices.map(\.id) == [device.id] && signIn.pending == nil)

        var other = SignIn(origin: origin, site: site)
        let made = phone.register(other.invite().challenge)
        #expect(throws: SignIn.Problem.nothingToPair) { try other.pair(sealer: sealer) }
        _ = try other.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Device")
        #expect(throws: SignIn.Problem.noInvitation) { try other.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Device") }
        other.decline()
        #expect(throws: SignIn.Problem.nothingToPair) { try other.pair(sealer: sealer) }

        let start = Date.now
        let late = phone.register(other.invite(now: start).challenge)
        #expect(throws: SignIn.Problem.expired) { try other.offer(clientData: late.clientData, attestation: late.attestation, link: link, unlockKey: unlockKey, name: "Device", now: start + 121) }
        let stale = phone.register(other.invite().challenge)
        _ = other.invite()
        #expect(throws: SignIn.Problem.passkey(.wrongChallenge)) { try other.offer(clientData: stale.clientData, attestation: stale.attestation, link: link, unlockKey: unlockKey, name: "Device") }

        let again = try paired(phone, to: &signIn)
        #expect(signIn.devices.map(\.id) == [again.id])
    }

    @Test func pairingRefusesAnotherSiteAPasskeyWithoutFaceIDABadKeyAndAStrangeName() throws {
        var signIn = SignIn(origin: origin, site: site)
        var made = SoftPasskey(site: "evil.github.io", origin: origin).register(signIn.invite().challenge)
        #expect(throws: SignIn.Problem.passkey(.wrongSite)) { try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Device") }
        made = SoftPasskey(site: site, origin: "https://evil.example").register(signIn.invite().challenge)
        #expect(throws: SignIn.Problem.passkey(.wrongOrigin)) { try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Device") }
        var noFace = SoftPasskey(site: site, origin: origin)
        noFace.hasFaceID = false
        made = noFace.register(signIn.invite().challenge)
        #expect(throws: SignIn.Problem.passkey(.noFaceID)) { try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Device") }
        let phone = SoftPasskey(site: site, origin: origin)
        made = phone.register(signIn.invite().challenge)
        #expect(throws: SignIn.Problem.badLink) { try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link.prefix(16), unlockKey: unlockKey, name: "Device") }
        made = phone.register(signIn.invite().challenge)
        #expect(throws: SignIn.Problem.badKey) { try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: Data(count: 32), name: "Device") }
        made = phone.register(signIn.invite().challenge)
        let offered = try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "<script>alert(1)</script>\nSafari on iPhone, really long name that goes on")
        #expect(offered.name == "script alert 1 script Safari on iPhone")
    }

    @Test func openingNeedsAFreshTimeThePairedPasskeyAndFaceID() throws {
        var signIn = SignIn(origin: origin, site: site)
        var phone = SoftPasskey(site: site, origin: origin), second = SoftPasskey(site: site, origin: origin)
        let device = try paired(phone, to: &signIn), secondDevice = try paired(second, to: &signIn)
        let signed = phone.sign(SoftPasskey.opening())
        func open(_ device: UUID, _ id: Data, _ answer: (clientData: Data, authenticatorData: Data, signature: Data), now: Date = .now) throws {
            try signIn.signIn(device, passkey: id, clientData: answer.clientData, authenticatorData: answer.authenticatorData, signature: answer.signature, now: now)
        }
        try open(device.id, phone.id, signed)
        #expect(signIn.isSignedIn(device.id) && !signIn.isSignedIn(secondDevice.id))
        #expect(throws: SignIn.Problem.unknownChallenge) { try open(device.id, phone.id, signed) }

        let start = Date.now
        #expect(throws: SignIn.Problem.unknownChallenge) { try open(device.id, phone.id, phone.sign(SoftPasskey.opening(at: start - 121)), now: start) }
        #expect(throws: SignIn.Problem.unknownChallenge) { try open(device.id, phone.id, phone.sign(SoftPasskey.opening(at: start + 121)), now: start) }
        #expect(throws: SignIn.Problem.unknownChallenge) { try open(device.id, phone.id, phone.sign(Data(repeating: 9, count: 32))) }
        #expect(throws: SignIn.Problem.unknownDevice) { try open(device.id, second.id, second.sign(SoftPasskey.opening())) }
        #expect(throws: SignIn.Problem.unknownDevice) { try open(UUID(), phone.id, phone.sign(SoftPasskey.opening())) }

        var stranger = SoftPasskey(site: site, origin: origin)
        #expect(throws: SignIn.Problem.passkey(.badSignature)) { try open(device.id, phone.id, stranger.sign(SoftPasskey.opening())) }
        #expect(throws: SignIn.Problem.passkey(.wrongOrigin)) { try open(device.id, phone.id, phone.sign(SoftPasskey.opening(), origin: "https://evil.example")) }
        phone.hasFaceID = false
        #expect(throws: SignIn.Problem.passkey(.noFaceID)) { try open(device.id, phone.id, phone.sign(SoftPasskey.opening())) }
    }

    @Test func aCounterThatGoesBackIsRefused() throws {
        var signIn = SignIn(origin: origin, site: site)
        var phone = SoftPasskey(site: site, origin: origin)
        phone.count = 5
        let device = try paired(phone, to: &signIn)
        try open(&signIn, device, &phone)
        phone.count = 3
        #expect(throws: SignIn.Problem.passkey(.replayed)) { try open(&signIn, device, &phone) }
    }

    @Test func tenMinutesWithoutUseSignsOutAndForgettingEndsTheVisit() throws {
        var signIn = SignIn(origin: origin, site: site)
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(phone, to: &signIn), start = Date.now
        try open(&signIn, device, &phone, at: start)
        #expect(signIn.isSignedIn(device.id, now: start + 599))
        try signIn.used(device.id, now: start + 500)
        #expect(signIn.isSignedIn(device.id, now: start + 1_099) && !signIn.isSignedIn(device.id, now: start + 1_100))
        #expect(throws: SignIn.Problem.signedOut) { try signIn.used(device.id, now: start + 1_100) }
        try open(&signIn, device, &phone, at: start + 1_200)
        signIn.signOut(device.id)
        #expect(!signIn.isSignedIn(device.id, now: start + 1_200))
        try open(&signIn, device, &phone, at: start + 1_300)
        signIn.forget(device.id)
        #expect(!signIn.isSignedIn(device.id, now: start + 1_300) && signIn.devices.isEmpty)
        #expect(throws: SignIn.Problem.unknownDevice) { try open(&signIn, device, &phone, at: start + 1_400) }
    }

    @Test func faceIDForAStepSignsOnlyThatStepOnThatPhone() throws {
        var signIn = SignIn(origin: origin, site: site)
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(phone, to: &signIn)
        let delete = Data(SHA256.hash(data: Data("Delete “Taxes”? picture 1".utf8))), other = Data(SHA256.hash(data: Data("Delete “Photos”? picture 2".utf8)))
        func approve(_ step: Data, by device: UUID, _ answer: (clientData: Data, authenticatorData: Data, signature: Data)) throws {
            try signIn.approve(step, by: device, passkey: phone.id, clientData: answer.clientData, authenticatorData: answer.authenticatorData, signature: answer.signature)
        }
        #expect(throws: SignIn.Problem.signedOut) { try approve(delete, by: device.id, phone.sign(signIn.challenge(forStep: delete, of: device.id))) }
        try open(&signIn, device, &phone)
        let signed = phone.sign(signIn.challenge(forStep: delete, of: device.id))
        try approve(delete, by: device.id, signed)
        #expect(throws: SignIn.Problem.unknownChallenge) { try approve(delete, by: device.id, signed) }
        #expect(throws: SignIn.Problem.unknownChallenge) { try approve(other, by: device.id, phone.sign(signIn.challenge(forStep: delete, of: device.id))) }
        #expect(throws: SignIn.Problem.unknownChallenge) { try approve(delete, by: UUID(), phone.sign(signIn.challenge(forStep: delete, of: device.id))) }
        let step = phone.sign(signIn.challenge(forStep: delete, of: device.id))
        #expect(throws: SignIn.Problem.unknownChallenge) {
            try signIn.signIn(device.id, passkey: phone.id, clientData: step.clientData, authenticatorData: step.authenticatorData, signature: step.signature)
        }
    }

    @Test func onlyTheOnePageOfThisMacPairsAndSignsInAlsoWhenAnotherWasUsedBefore() throws {
        let old = "someone.github.io", oldOrigin = "https://someone.github.io"
        var before = SignIn(origin: oldOrigin, site: old), phone = SoftPasskey(site: old, origin: oldOrigin)
        let device = try paired(phone, to: &before)
        #expect(before.devices == [device] && SignIn(devices: before.devices, origin: origin, site: site).devices.isEmpty)
        let forged = PairedDevice(id: device.id, name: device.name, passkey: device.passkey, sealedLink: device.sealedLink, site: site, lastUsed: device.lastUsed)
        var signIn = SignIn(devices: [forged], origin: origin, site: site)
        #expect(throws: SignIn.Problem.passkey(.wrongOrigin)) { try open(&signIn, forged, &phone) }
        #expect(throws: SignIn.Problem.passkey(.wrongSite)) {
            let signed = phone.sign(SoftPasskey.opening(), origin: origin)
            try signIn.signIn(forged.id, passkey: phone.id, clientData: signed.clientData, authenticatorData: signed.authenticatorData, signature: signed.signature)
        }
        #expect(!signIn.isSignedIn(forged.id))

        let challenge = signIn.invite().challenge
        for (stranger, problem) in [(SoftPasskey(site: old, origin: oldOrigin), Passkey.Problem.wrongOrigin), (SoftPasskey(site: old, origin: origin), .wrongSite), (SoftPasskey(site: site, origin: oldOrigin), .wrongOrigin)] {
            let made = stranger.register(challenge)
            #expect(throws: SignIn.Problem.passkey(problem)) { try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Device") }
        }
        var again = SoftPasskey(site: site, origin: origin)
        let made = again.register(challenge)
        _ = try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Safari on iPhone")
        let new = try signIn.pair(sealer: sealer)
        try open(&signIn, new, &again)
        #expect(signIn.isSignedIn(new.id) && signIn.devices.map(\.id) == [forged.id, new.id])
    }

    @Test func devicesOfAnotherPageAreDroppedWhenReadAndADamagedFileIsReportedAndKept() throws {
        var signIn = SignIn(origin: origin, site: site)
        _ = try paired(SoftPasskey(site: site, origin: origin), to: &signIn)
        let file = folder.appending(path: "Devices.json")
        func read(site: String = site) -> SignIn { SignIn(from: file, origin: "https://\(site)", site: site) }
        try signIn.save(to: file)
        #expect(read().devices.count == 1 && read(site: "someone.github.io").devices.isEmpty)

        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        #expect(fields[0].removeValue(forKey: "site") as? String == site)
        let beforeSites = try JSONSerialization.data(withJSONObject: fields)
        try beforeSites.write(to: file)
        #expect(read().devices.isEmpty && read().unread == nil)

        for damaged in [Data(beforeSites.dropLast()), Data("{}".utf8), Data()] {
            try damaged.write(to: file)
            #expect(read().devices.isEmpty && read().unread != nil)
            #expect(try Data(contentsOf: file) == damaged)
        }
    }

    @Test func pairedPhonesAreSavedWithTheirKeySealedByThisMacsChip() throws {
        var signIn = SignIn(origin: origin, site: site)
        let device = try paired(SoftPasskey(site: site, origin: origin), to: &signIn, now: Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down)))
        let file = folder.appending(path: "Devices.json")
        try signIn.save(to: file)
        let saved = try Data(contentsOf: file)
        #expect(saved.range(of: link) == nil && saved.range(of: Data(link.base64EncodedString().utf8)) == nil)
        let loaded = SignIn(from: file, origin: origin, site: site)
        #expect(loaded.devices == [device] && loaded.link(of: device.id, sealer: sealer) == link)
        #expect(loaded.link(of: device.id, sealer: Sealer(file: folder.appending(path: "other/Seal"), chip: .software)) == nil)
        #expect(throws: SignIn.Problem.self) {
            var refused = SignIn(origin: origin, site: site)
            let made = SoftPasskey(site: site, origin: origin).register(refused.invite().challenge)
            _ = try refused.offer(clientData: made.clientData, attestation: made.attestation, link: link, unlockKey: unlockKey, name: "Device")
            _ = try refused.pair(sealer: Sealer(file: folder.appending(path: "none/Seal"), chip: .missing))
        }
        let first = SignIn(from: folder.appending(path: "nothing.json"), origin: origin, site: site)
        #expect(first.devices.isEmpty && first.unread == nil && loaded.unread == nil)
    }

    private func opened(_ signIn: SignIn, _ device: PairedDevice, by phone: SoftPasskey) -> String? {
        signIn.lock(of: device.id, sealer: sealer).flatMap { signIn.password(of: device.id, opening: phone.opening($0), sealer: sealer) }
    }

    @Test func eachDeviceOpensItsOwnCopyOfThePasswordAndLosesItWhenItIsForgotten() throws {
        var signIn = SignIn(origin: origin, site: site)
        let phones = [SoftPasskey(site: site, origin: origin), SoftPasskey(site: site, origin: origin)]
        let devices = try phones.map { try paired($0, to: &signIn) }
        #expect(signIn.devices.allSatisfy { !$0.hasPassword } && signIn.lock(of: devices[0].id, sealer: sealer) == nil)
        try signIn.keep("right one", sealer: sealer)
        #expect(signIn.devices.allSatisfy { $0.hasPassword })
        for (device, phone) in zip(devices, phones) { #expect(opened(signIn, device, by: phone) == "right one") }
        #expect(opened(signIn, devices[0], by: phones[1]) == nil && opened(signIn, devices[1], by: phones[0]) == nil)

        let file = folder.appending(path: "Devices.json")
        try signIn.save(to: file)
        #expect(try Data(contentsOf: file).range(of: Data("right one".utf8)) == nil)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
        #expect(opened(SignIn(from: file, origin: origin, site: site), devices[1], by: phones[1]) == "right one")

        let before = signIn.lock(of: devices[0].id, sealer: sealer), other = signIn.lock(of: devices[1].id, sealer: sealer)
        try signIn.keep("new one", for: devices[0].id, sealer: sealer)
        #expect(signIn.lock(of: devices[0].id, sealer: sealer) != before && signIn.lock(of: devices[1].id, sealer: sealer) == other)
        #expect(opened(signIn, devices[0], by: phones[0]) == "new one" && opened(signIn, devices[1], by: phones[1]) == "right one")

        signIn.forget(devices[0].id)
        #expect(signIn.lock(of: devices[0].id, sealer: sealer) == nil && opened(signIn, devices[1], by: phones[1]) == "right one")
        signIn.forgetPassword()
        #expect(signIn.devices.map(\.id) == [devices[1].id] && !signIn.devices[0].hasPassword)
    }

    @Test func aDevicePairedBeforeGivesItsKeyOnceAndHasNoCopyUntilThePasswordIsSavedAgain() throws {
        var signIn = SignIn(origin: origin, site: site)
        let phone = SoftPasskey(site: site, origin: origin), device = try paired(phone, to: &signIn), file = folder.appending(path: "Devices.json")
        try signIn.save(to: file)
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        #expect(fields[0].removeValue(forKey: "unlockKey") != nil)
        try JSONSerialization.data(withJSONObject: fields).write(to: file)

        var older = SignIn(from: file, origin: origin, site: site)
        #expect(older.devices.map(\.id) == [device.id] && older.unread == nil && !older.devices[0].canHavePassword)
        try older.keep("right one", sealer: sealer)
        #expect(!older.devices[0].hasPassword)
        #expect(throws: SignIn.Problem.badKey) { try older.learn(Data(count: 32), of: device.id) }
        #expect(!older.devices[0].canHavePassword)
        for _ in 1...2 { try older.learn(phone.unlockKey, of: device.id) }
        #expect(throws: SignIn.Problem.badKey) { try older.learn(unlockKey, of: device.id) }
        #expect(older.devices[0].canHavePassword)
        try older.keep("right one", sealer: sealer)
        #expect(opened(older, device, by: phone) == "right one")
    }

    @Test func aKeySwappedInTheDevicesFileOpensNothingAndGetsNoNewCopy() throws {
        var signIn = SignIn(origin: origin, site: site)
        let phone = SoftPasskey(site: site, origin: origin), thief = SoftPasskey(site: site, origin: origin), device = try paired(phone, to: &signIn), file = folder.appending(path: "Devices.json")
        try signIn.keep("right one", sealer: sealer)
        try signIn.save(to: file)
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        fields[0]["unlockKey"] = thief.unlockKey.base64EncodedString()
        try JSONSerialization.data(withJSONObject: fields).write(to: file)
        var swapped = SignIn(from: file, origin: origin, site: site)
        #expect(swapped.devices[0].hasPassword && opened(swapped, device, by: phone) == nil && opened(swapped, device, by: thief) == nil)
        #expect(throws: SignIn.Problem.badKey) { try swapped.learn(phone.unlockKey, of: device.id) }
    }

    @Test func aChipThatCantSealKeepsTheCopiesThereWere() throws {
        var signIn = SignIn(origin: origin, site: site)
        let phone = SoftPasskey(site: site, origin: origin), device = try paired(phone, to: &signIn)
        try signIn.keep("right one", sealer: sealer)
        #expect(throws: MacPassword.Problem.cantSeal) { try signIn.keep("new one", sealer: Sealer(file: folder.appending(path: "none/Seal"), chip: .missing)) }
        #expect(opened(signIn, device, by: phone) == "right one")
    }

    @Test func brokenBytesAreRefusedWithoutACrash() {
        var signIn = SignIn(origin: origin, site: site)
        let phone = SoftPasskey(site: site, origin: origin)
        for length in [0, 1, 37, 60, 200] {
            for _ in 0..<200 {
                let junk = Data((0..<length).map { _ in UInt8.random(in: 0...255) })
                let clientData = phone.clientData("webauthn.create", signIn.invite().challenge)
                #expect(throws: (any Error).self) { try signIn.offer(clientData: clientData, attestation: junk, link: link, unlockKey: unlockKey, name: "Device") }
            }
        }
        let made = phone.register(signIn.invite().challenge)
        for cut in stride(from: 0, to: made.attestation.count, by: 7) {
            _ = try? CBOR.decode(made.attestation.prefix(cut))
        }
    }
}
