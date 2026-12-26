import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaTesting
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

    @Test func anAnswerWithoutAVisitOpensNothing() async {
        let service = RemoteService(own, page: page)
        await #expect(throws: MacPassword.Problem.cantOpen) { try await service.openPassword(with: Data(count: 32)) }
    }
}
