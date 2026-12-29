import SamanthaCore
import SamanthaRemote
import SwiftUI

struct HowItWorks: View {
    let model: AppModel
    var open: ((SettingsPane) -> Void)?
    @State var part = Part.features

    enum Part: String, CaseIterable { case features = "Features", commands = "Commands" }

    var body: some View {
        VStack(spacing: 0) {
            if open != nil {
                Picker("Help with", selection: $part) { ForEach(Part.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize().padding(.top, 12)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if part == .features { features } else { CommandList(groups: Commands.all(for: model.status.profile, others: model.profiles)) }
                }
                .padding(20)
            }
            .id(part)
        }
    }

    @ViewBuilder private var features: some View {
        let profile = model.status.profile, keys = model.preferences.values.shortcut.name, wakes = model.preferences.values.wakesByName
        let awake = PhoneSetting.name(of: model.preferences.values.minutesAwake, in: PhoneSetting.times), she = profile.pronouns.subject, her = profile.pronouns.object
        let other = model.profiles.first { $0.id != profile.id }?.name ?? profile.name
        Cards("Talk to \(profile.name)", [
            wakes ? Card("waveform", "Say “\(profile.wakePhrase)”", "Then ask in English, in your own words. \(profile.name) listens until you pause.") : nil,
            Card("keyboard", wakes ? "Or press \(keys)" : "Press \(keys)", "Tap to talk, hold while you speak, or tap twice to type." + (wakes ? "" : " Ask in English, in your own words.")),
            Card("text.bubble", "Talk over \(her)", "\(she.capitalized) goes quiet and listens.", to(.voice)),
            Card("moon.zzz", "Say “\(profile.goodbye)”", "\(she.capitalized) goes back to sleep, and also sleeps after \(awake) of quiet.")
        ])
        if open != nil {
            Cards("Make \(her) yours", [
                Card("cpu", "Your AI", "A model on this Mac, your plan or a key. Switch any time.", to(.ai)),
                Card("person.2", "Characters", "Say “switch to \(other)”, or make your own.", to(.profiles)),
                Card("iphone", "Remote", "Use this Mac from your phone, tablet or another computer, in a browser.", to(.remote)),
                Card("calendar", "Reminders and routines", "Say “remind me at five to call Amy”, or “every weekday at nine, tell me what’s on my calendar”.", .init("Open Schedule", model.openSchedule))
            ])
            Cards("What \(she) can do", [
                Card("macwindow.on.rectangle", "Any app", "Say “add bread and coffee to my shopping list in Notes”. Or ask where to click, and \(she) shows you."),
                Card("sparkles", "Other AIs", "Say “ask Claude Code to run the tests, and tell me what it says”."),
                Card("display", "Face to Face", "Leave this Mac alone, or say “show yourself”, and \(she) fills the screen. Move the mouse to get it back.", to(.general)),
                Card("lightbulb", "Teach \(her)", "Say “Remember that my list is the Shopping note in Notes”.", to(.learned)),
                Card("clock", "\(she.capitalized) remembers", "Ask “What did I tell Amy yesterday?” and \(she) looks it up.", .init("Open History") { model.openHistory(.conversations) }),
                Card("lock.shield", "Cover or lock this Mac", "Say “cover the screen” or “lock the Mac”. A touch on the cover locks it. The microphone is off until you’re back."),
                Card("bolt", "Instant commands", "“Scroll down”, “open Safari” or “new tab” happen at once, without your AI."),
                Card("scroll", "Scroll as you read", "Say “scroll down slowly”, then “faster”, “slower”, “stop” or “continue”.")
            ])
        }
        Cards("You stay in control", [
            Card("hand.raised", "Say “Stop”, or press Esc twice", "\(she.capitalized) stops whatever \(she) is doing."),
            Card("computermouse", "Take over any time", "Use the mouse or keyboard and \(she) pauses. Say “continue” and \(she) goes on."),
            Card("checkmark.shield", "\(she.capitalized) asks first", "Deleting, paying and other risky steps wait for your yes.", to(.control)),
            Card("lock", "Your voice stays on this Mac", "Your AI gets your words as text, and the screen when a request needs it.", to(.privacy)),
            Card("menubar.rectangle", "Find \(her) in the menu bar", "The icon moves with what \(she) does. Click it for the words, or to mute \(her).", to(.general)),
            open == nil ? Card("questionmark.circle", "Help", "More of what \(she) can do is in \(profile.pronouns.possessive) menu, under Help.")
                : Card("checklist", "Permissions", "If \(she) can’t hear you or click, see what macOS still blocks.", to(.permissions))
        ])
        if open != nil, let repository = Updates.repository {
            Cards("More help", [
                Card("book", "README", "Setup, AI choices, safety and privacy, on GitHub.", page("Open the README", URL(string: "https://github.com/\(repository)#readme"))),
                Card("globe", "Website", "Everything \(she) can do, in moving pictures.", page("Open the website", RemoteService.website))
            ])
        }
    }

    private func to(_ pane: SettingsPane) -> Card.Way? { open.map { open in .init("Settings, \(pane.rawValue)") { open(pane) } } }

    private func page(_ name: String, _ address: URL?) -> Card.Way? { address.map { address in .init(name) { NSWorkspace.shared.open(address) } } }
}

private struct Card {
    struct Way {
        let name: String, go: () -> Void
        init(_ name: String, _ go: @escaping () -> Void) { (self.name, self.go) = (name, go) }
    }

    let symbol: String, title: String, detail: String, way: Way?
    init(_ symbol: String, _ title: String, _ detail: String, _ way: Way? = nil) { (self.symbol, self.title, self.detail, self.way) = (symbol, title, detail, way) }
}

private struct Cards: View {
    let title: String, cards: [Card]
    init(_ title: String, _ cards: [Card?]) { (self.title, self.cards) = (title, cards.compactMap(\.self)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Array(stride(from: 0, to: cards.count, by: 2)), id: \.self) { first in
                    GridRow {
                        tile(cards[first])
                        if first + 1 < cards.count { tile(cards[first + 1]) } else { Color.clear.gridCellUnsizedAxes(.vertical) }
                    }
                }
            }
        }
    }

    private func tile(_ card: Card) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: card.symbol).foregroundStyle(.tint).frame(width: 20)
                Text(card.title).fontWeight(.medium)
            }
            .accessibilityElement(children: .combine)
            Note(card.detail)
            if let way = card.way {
                Spacer(minLength: 0)
                Button(way.name, action: way.go).buttonStyle(.link)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(12)
        .tile()
    }
}
