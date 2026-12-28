import Foundation
import SamanthaCore
import Testing

@testable import SamanthaRemote

@Suite struct PhoneSettingTests {
    @Test func aSettingTakesOnlyAValueItOffers() {
        let chimes = PhoneSetting(.general, "Chimes", .toggle, value: "On")
        #expect(chimes.takes("Off") && !chimes.takes("On") && !chimes.takes("Maybe"))
        let asks = PhoneSetting(.control, "Ask before", .choice, value: "Risky actions", options: ["Risky actions", "Every action"])
        #expect(asks.takes("Every action") && !asks.takes("Some actions"))
        #expect(asks.takes("Every action", with: [:], on: []) && !asks.takes("Risky actions", with: [:], on: []))
        #expect(!PhoneSetting(.general, "Version", .info, value: "1.6.0").takes("1.7.0"))
        #expect(!PhoneSetting(.general, "Size", .choice, value: "Large", options: ["Small", "Large"], until: "Menu bar only is off").takes("Small"))
    }

    private func page() -> [PhoneSetting] {
        var name = PhoneSetting(.profiles, "Name", .text, value: "Jarvis"), voice = PhoneSetting(.profiles, "Voice", .choice, value: "George", options: ["George", "Lewis"], buttons: [.init("Play", fields: ["Voice"])])
        var ends = PhoneSetting(.profiles, "", .info, key: "save", buttons: [.init("Cancel", page: ""), .init("Save", fields: ["Name", "Voice"]), .init("Export…", file: "Jarvis.json"), .init("Import…", picksFile: true)])
        (name.page, voice.page, ends.page) = ("edit/jarvis", "edit/jarvis", "edit/jarvis")
        return [name, voice, ends]
    }

    @Test func aButtonSendsExactlyTheFieldsItNames() {
        let page = page(), ends = page[2]
        #expect(ends.id == "Characters/edit/jarvis/save" && page[0].id == "Characters/edit/jarvis/Name")
        #expect(ends.takes("Save", with: ["Name": "Friday", "Voice": "George"], on: page))
        #expect(!ends.takes("Save", with: ["Name": "Friday"], on: page) && !ends.takes("Save", with: ["Name": "Friday", "Voice": "George", "Colour": "Blue"], on: page))
        #expect(!ends.takes("Save", with: ["Name": "Friday", "Voice": "Nobody"], on: page))
        #expect(!ends.takes("Save", with: ["Name": String(repeating: "a", count: PhoneSetting.longest + 1), "Voice": "George"], on: page))
        #expect(!ends.takes("Save", with: ["Name": "Friday", "Voice": "George"], on: []), "Its fields have to be on the same page")
        #expect(page[1].takes("Play", with: ["Voice": "Lewis"], on: page) && !page[1].takes("Pause", with: [:], on: page))
        #expect(!ends.takes("Cancel", with: [:], on: page) && !ends.takes("Export…", with: [:], on: page) && !ends.takes("Delete", with: [:], on: page))
        #expect(ends.takes("Import…", with: ["File": "{}"], on: page) && !ends.takes("Import…", with: [:], on: page))
        #expect(!ends.takes("Import…", with: ["File": String(repeating: "a", count: Profile.maxFileBytes + 1)], on: page))
    }

    @Test func theMacSendsEverySettingAndHearsAChange() {
        let settings = [PhoneSetting(.general, "Chimes", .toggle, value: "On")]
        var message = PhoneMessage(.settings)
        message.settings = settings
        #expect(message.settings?.first?.id == "General/Chimes")
        var visits = Visits(signIn: SignIn(origin: "https://example.github.io", site: "example.github.io"), version: "1.6.0", mac: "MacBook Pro")
        #expect(visits.heard("1", #"{"type":"setting","name":"General/Chimes","text":"Off"}"#) == [.close("1")], "Only a signed-in device changes a setting")
    }
}
