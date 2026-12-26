import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaTesting
import SamanthaUpdate
import Testing

@testable import SamanthaApp

private let page = URL(string: "https://example.github.io/remote/")!, origin = "https://example.github.io", site = "example.github.io"

@MainActor @Suite final class RemoteServiceTests {
    private let own = OwnData.temporary
    deinit { try? FileManager.default.removeItem(at: own.folder) }
    private var sealer: Sealer { Sealer(folder: own.folder) }

    private func paired(_ names: [String]) throws -> SignIn {
        var signIn = SignIn(origin: origin, site: site)
        for name in names {
            let phone = SoftPasskey(site: site, origin: origin), made = phone.register(signIn.invite().challenge)
            _ = try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: Data(count: 32), unlockKey: phone.unlockKey, name: name)
            _ = try signIn.pair(sealer: Sealer(file: own.folder.appending(path: "Test seal"), chip: .software))
        }
        return signIn
    }

    private func note(_ service: RemoteService) -> String? { PhoneSetting.macPassword(service.devices).note }

    @Test func turningRemoteOffDeletesEveryCopyOfThePasswordAndKeepsTheDevices() throws {
        var signIn = try paired(["Safari on iPhone", "Chrome on Windows"])
        try signIn.keep("right one", sealer: Sealer(file: own.folder.appending(path: "Test seal"), chip: .software))
        try signIn.save(to: own.devices)
        let service = RemoteService(own, page: page), preferences = Preferences(PaperDefaults())
        #expect(service.devices.allSatisfy { $0.hasPassword } && service.devices.count == 2)
        #expect(note(service) == "Locked by each paired device. Opens only when it confirms it’s you")
        preferences.values.isRemoteOn = true
        let model = AppModel(try ProfileStore(builtIn: BuiltInProfiles.folder), preferences, own: own, remote: service, cover: PaperMac().keeper), before = preferences.values
        preferences.values.isRemoteOn = false
        model.preferencesChanged(from: before)
        for devices in [service.devices, SignIn(from: own.devices, origin: origin, site: site).devices] { #expect(devices.count == 2 && !devices.contains { $0.hasPassword }) }
        #expect(note(service) == "Not saved for Safari on iPhone and Chrome on Windows, which can’t unlock this Mac")
    }

    @Test func aPasswordTheChipOpensAloneIsDeletedAtTheStart() throws {
        try OwnFile.save(Data("sealed".utf8), to: own.passwordOfTheChipAlone)
        _ = RemoteService(own, page: page)
        #expect(!FileManager.default.fileExists(atPath: own.passwordOfTheChipAlone.path(percentEncoded: false)))
    }

    @Test func aDevicePairedBeforeHasToConnectOnceBeforeThePasswordIsSaved() throws {
        try paired(["Safari on iPhone"]).save(to: own.devices)
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: own.devices)) as? [[String: Any]])
        fields[0]["unlockKey"] = nil
        try JSONSerialization.data(withJSONObject: fields).write(to: own.devices)
        let service = RemoteService(own, page: page)
        #expect(!service.canSavePassword && note(service) == "Connect Safari on iPhone once, then save it here")
        service.forget(service.devices[0].id)
        #expect(service.devices.isEmpty && note(service) == "Asked when you pair a device")
    }

    @MainActor private final class Device {
        private(set) var passkey = SoftPasskey(site: site, origin: origin)
        private let service: RemoteService, pipe = Pipe()
        private var lines: AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator, number = 0

        init(_ service: RemoteService, sealer: Sealer) throws {
            self.service = service
            lines = pipe.fileHandleForReading.bytes.lines.makeAsyncIterator()
            var signIn = SignIn(origin: origin, site: site)
            let made = passkey.register(signIn.invite().challenge)
            _ = try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: Data(count: 32), unlockKey: passkey.unlockKey, name: "Safari on iPhone")
            let device = try signIn.pair(sealer: sealer)
            service.begin(signIn, through: pipe.fileHandleForWriting)
            var event = HelperWire.Event()
            event.open = .init(link: "1", room: device.id.uuidString)
            service.received(event)
            send(PhoneMessage(.open), signing: SoftPasskey.opening())
        }

        func send(_ message: PhoneMessage, signing challenge: Data? = nil) {
            var message = message, event = HelperWire.Event()
            number += 1
            message.number = number
            if let challenge {
                let answer = passkey.sign(challenge)
                (message.passkey, message.clientData, message.authenticatorData, message.signature) = (passkey.id.base64URL, answer.clientData.base64URL, answer.authenticatorData.base64URL, answer.signature.base64URL)
            }
            event.heard = .init(link: "1", text: message.json)
            service.received(event)
        }

        func next(_ type: PhoneMessage.Kind) async throws -> PhoneMessage {
            var reading = lines
            defer { lines = reading }
            while let line = try await reading.next() {
                guard let text = try JSONDecoder().decode(HelperWire.Command.self, from: Data(line.utf8)).send?.text else { continue }
                let message = try JSONDecoder().decode(PhoneMessage.self, from: Data(text.utf8))
                if message.type == type { return message }
            }
            throw CancellationError()
        }

        func approve(_ question: PhoneMessage) throws {
            send(.init(.answer, id: question.id, yes: true), signing: try #require(question.challenge.flatMap(Data.init(base64URL:))))
        }
    }

    @Test(.timeLimit(.minutes(1))) func aDeviceUpdatesHerOnlyAfterFaceIDAndFollowsIt() async throws {
        let service = RemoteService(own, page: page), device = try Device(service, sealer: sealer), release = Release(version: "9.0.0", page: page, image: nil)
        var orders = 0, problem: String?
        service.update = {
            orders += 1
            return problem
        }
        device.send(.init(.update))
        let first = try await device.next(.question)
        #expect(first.text == "Update Samantha now?" && first.faceID == true && first.detail == nil && orders == 0)
        device.send(.init(.answer, id: first.id, yes: true))
        let unchecked = try await device.next(.update)
        #expect(unchecked.text == "Your device couldn’t be checked." && unchecked.on == false && orders == 0)

        service.locksToUpdate = { true }
        device.send(.init(.update))
        let second = try await device.next(.question)
        #expect(second.detail == "The Mac locks first, and its password isn’t saved for this device, so it has to be unlocked there.")
        problem = "GitHub couldn’t be reached."
        try device.approve(second)
        let failed = try await device.next(.update)
        #expect(failed.text == problem && failed.on == false && orders == 1)

        for (state, words, isGoing) in [
            (Updates.State.downloading(release, 1_000_000, of: 30_000_000), "Downloading 9.0.0, 1 of 30 MB", true), (.downloading(release, 1_000_001, of: 30_000_000), nil, true),
            (.checking(release), "Checking 9.0.0", true), (.failed(release, .stopped), "The download stopped. Check the internet", false),
            (.waiting(release), "9.0.0 is ready, and goes in once Samantha is free", true), (.newer(release, byHand: nil), "The update was cancelled at the Mac", false),
        ] as [(Updates.State, String?, Bool)] {
            service.follow(state)
            guard let words else { continue }
            let told = try await device.next(.update)
            #expect(told.text == words && told.on == isGoing)
        }
    }

    @Test func anAnswerWithoutAVisitOpensNothing() async {
        let service = RemoteService(own, page: page)
        await #expect(throws: MacPassword.Problem.cantOpen) { try await service.openPassword(with: Data(count: 32)) }
    }
}
