import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaSession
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
        #expect(note(service) == "Locked by each passkey. Opens only after Face ID or your screen lock")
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
        #expect(service.devices.isEmpty && note(service) == "Asked when you add a passkey")
    }

    @MainActor private final class Device {
        private(set) var passkey = SoftPasskey(site: site, origin: origin)
        private let service: RemoteService, pipe = Pipe()
        private var lines: AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator, number = 0, link = 0, room = ""

        init(_ service: RemoteService, sealer: Sealer) throws {
            self.service = service
            lines = pipe.fileHandleForReading.bytes.lines.makeAsyncIterator()
            var signIn = SignIn(origin: origin, site: site)
            let made = passkey.register(signIn.invite().challenge)
            _ = try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: Data(count: 32), unlockKey: passkey.unlockKey, name: "Safari on iPhone")
            room = try signIn.pair(sealer: sealer).id.uuidString
            service.begin(signIn, through: pipe.fileHandleForWriting)
            connect()
        }

        func connect() {
            var event = HelperWire.Event()
            (link, number) = (link + 1, 0)
            event.open = .init(link: "\(link)", room: room)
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
            event.heard = .init(link: "\(link)", text: message.json)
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

        func answer(to id: String) async throws -> PhoneMessage {
            while true {
                let message = try await next(.settings)
                if message.id == id { return message }
            }
        }

        func approve(_ question: PhoneMessage) throws {
            send(.init(.answer, id: question.id, yes: true), signing: try #require(question.challenge.flatMap(Data.init(base64URL:))))
        }
    }

    @Test(.timeLimit(.minutes(1))) func aDeviceSearchesHistoryOnItsPageAndClearsItOnlyAfterFaceID() async throws {
        let service = RemoteService(own, page: page)
        let model = AppModel(try ProfileStore(builtIn: BuiltInProfiles.folder), Preferences(PaperDefaults()), own: own, remote: service, cover: PaperMac().keeper)
        try await model.history.add(Moment(.you, "Find trains to Florence"))
        let device = try Device(service, sealer: sealer), panes = try await device.next(.settings)
        #expect(panes.name == nil && panes.settings?.contains { $0.id == "General/Chimes" } == true && !panes.json.contains("Florence"))
        device.send(PhoneMessage(.page, name: "Privacy/history"))
        let shown = try await device.next(.settings)
        #expect(shown.name == "Privacy/history" && shown.detail == "History" && shown.settings?.contains { $0.label == "Find trains to Florence" } == true)

        let clear = PhoneMessage(.setting, text: "Clear…", name: "Privacy/history/clear", id: "1")
        device.send(clear)
        let first = try await device.next(.question)
        #expect(first.text == "Clear all history?" && first.faceID == true && first.detail?.contains("deleted from your Mac") == true && first.choices == ["Keep it", "Clear"])
        device.send(.init(.answer, id: first.id, yes: true))
        #expect(try await device.answer(to: "1").yes == false)
        #expect(await model.history.days().count == 1)
        device.send(clear)
        try device.approve(try await device.next(.question))
        _ = try await device.next(.cleared)
        #expect(try await device.answer(to: "1").yes == true)
        #expect(await model.history.days().isEmpty)

        for (name, label) in [("Remote/Mac’s password", "Add a passkey…"), ("Permissions/Accessibility", "On"), ("Privacy/history/clear", "Clear…"), ("Nowhere", "On")] {
            device.send(PhoneMessage(.setting, text: label, name: name, id: name))
            #expect(try await device.answer(to: name).yes == false, "\(label) on \(name)")
        }
        device.send(PhoneMessage(.page, name: ""))
        #expect(try await device.next(.settings).name == nil)
        device.send(PhoneMessage(.setting, text: "Off", name: "General/Chimes", id: "2"))
        #expect(try await device.answer(to: "2").yes == true && !model.preferences.values.hasChimes)
    }

    private func visited(historyDays: Int) throws -> (RemoteService, AppModel, Device) {
        let service = RemoteService(own, page: page), preferences = Preferences(PaperDefaults())
        preferences.values.historyDays = historyDays
        let model = AppModel(try ProfileStore(builtIn: BuiltInProfiles.folder), preferences, own: own, remote: service, cover: PaperMac().keeper)
        return (service, model, try Device(service, sealer: sealer))
    }

    @Test(.timeLimit(.minutes(1))) func aDeviceGetsTheLatestMessagesEachTimeItConnectsAndOlderOnesWhenItAsks() async throws {
        let all = (0..<120).map { Moment($0 % 2 == 0 ? .you : .reply, "Line \($0)", at: .now - 600 + Double($0)) }, history = History(folder: own.history)
        for moment in all { try await history.add(moment) }
        try await history.add(Moment(.overheard, "Meant for someone else"))
        let (_, model, device) = try visited(historyDays: 30)
        let latest = try await device.next(.past)
        #expect(latest.lines?.map(\.text) == all.suffix(50).map(\.text) && latest.on == true)
        device.send(.init(.past))
        let older = try await device.next(.past)
        #expect(older.lines?.map(\.id) == all[20..<70].map(\.id.uuidString) && older.on == true)
        device.send(.init(.past))
        let oldest = try await device.next(.past)
        #expect(oldest.lines?.count == 20 && oldest.on == false)
        device.connect()
        #expect(try await device.next(.past).lines == latest.lines)
        withExtendedLifetime(model) {}
    }

    @Test(.timeLimit(.minutes(1))) func whatTheDeviceSentIsNotRepeatedAndWhatWasSaidAtTheMacShows() async throws {
        let (service, model, device) = try visited(historyDays: 30)
        _ = try await device.next(.past)
        for words in ["Find trains to Florence", "Hey Samantha, what’s the time?"] {
            service.echo(words)
            #expect(try await device.next(.said).text == words)
        }
        service.record(Moment(.you, "Find trains to Florence"))
        service.record(Moment(.you, "what’s the time?"))
        service.record(Moment(.overheard, "Meant for someone else"))
        service.record(Moment(.you, "Find trains to Florence"))
        service.record(Moment(.question, "Book it?", detail: "Yes"))
        let atTheMac = try await device.next(.said), question = try await device.next(.said)
        #expect(atTheMac.name == "you" && atTheMac.text == "Find trains to Florence" && question.detail == "Yes")
        withExtendedLifetime(model) {}
    }

    @Test(.timeLimit(.minutes(1))) func messagesClearedWhileTheyAreFetchedStayAway() async throws {
        let history = History(folder: own.history)
        for number in 0..<60 { try await history.add(Moment(.reply, "Line \(number)")) }
        let (service, model, device) = try visited(historyDays: 30)
        #expect(try await device.next(.past).on == true)
        let fetch = service.past, (fetched, hasFetched) = AsyncStream.makeStream(of: Void.self), (cleared, hasCleared) = AsyncStream.makeStream(of: Void.self)
        service.past = { place in
            let found = await fetch(place)
            hasFetched.yield()
            for await _ in cleared { break }
            return found
        }
        device.send(.init(.past))
        for await _ in fetched { break }
        try await model.clearHistory()
        service.past = fetch
        hasCleared.yield()
        _ = try await device.next(.cleared)
        device.connect()
        #expect(try await device.next(.past).lines == [])
    }

    @Test(.timeLimit(.minutes(1))) func withHistoryOffOnlyTheLastVisitComesBackUntilItIsCleared() async throws {
        let (service, model, device) = try visited(historyDays: 0)
        #expect(try await device.next(.past).lines == [])
        service.record(Moment(.you, "Find trains to Florence"))
        service.record(Moment(.reply, "Two on Friday"))
        device.connect()
        let again = try await device.next(.past)
        #expect(again.lines?.map(\.text) == ["Find trains to Florence", "Two on Friday"] && again.on == false)
        try await model.clearHistory()
        _ = try await device.next(.cleared)
        device.connect()
        #expect(try await device.next(.past).lines == [])
        #expect(await model.history.days().isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func aDeviceSavesTheMacsPasswordAfterFaceIDAndNeverGetsItBack() async throws {
        let service = RemoteService(own, page: page, password: MacPassword { $0 == "right one" ? .right : .wrong })
        let model = AppModel(try ProfileStore(builtIn: BuiltInProfiles.folder), Preferences(PaperDefaults()), own: own, remote: service, cover: PaperMac().keeper)
        let device = try Device(service, sealer: sealer)
        device.send(PhoneMessage(.page, name: "Remote/password"))
        for (typed, isRight) in [("wrong one", false), ("right one", true)] {
            var save = PhoneMessage(.setting, text: "Continue", name: "Remote/password/save", id: typed)
            save.fields = ["Your Mac’s password": typed]
            device.send(save)
            let question = try await device.next(.question)
            #expect(question.faceID == true && !question.json.contains(typed) && model.remote.devices.allSatisfy { !$0.hasPassword })
            try device.approve(question)
            let answer = try await device.answer(to: typed)
            #expect(answer.yes == isRight && answer.text == (isRight ? nil : "That isn’t your Mac’s password."))
        }
        #expect(service.devices.allSatisfy(\.hasPassword) && !service.devices.isEmpty)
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
        #expect(unchecked.text == "Your passkey couldn’t be checked." && unchecked.on == false && orders == 0)

        service.locksToUpdate = { true }
        device.send(.init(.update))
        let second = try await device.next(.question)
        #expect(second.detail == "The Mac locks first.\nYour passkey can’t unlock it afterwards.")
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
