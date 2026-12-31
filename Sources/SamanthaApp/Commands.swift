import SamanthaCore
import SwiftUI

package struct Commands: Identifiable, Sendable {
    package struct Row: Identifiable, Sendable {
        package let say: [String], does: String
        package var id: String { said }
        package var said: String { say.map { "“\($0)”" }.joined(separator: ", ") }

        init(_ say: String..., does: String) { (self.say, self.does) = (say, does) }
    }

    package let title: String, note: String, rows: [Row]
    package var id: String { title }

    private init(_ title: String, note: String = "", _ rows: [Row]) { (self.title, self.note, self.rows) = (title, note, rows) }

    package static func all(for profile: Profile, others: [Profile]) -> [Commands] {
        let she = profile.pronouns.subject, She = she.capitalized, her = profile.pronouns.object, names = others.filter { $0.id != profile.id }.map(\.name)
        return [
            Commands("Talking to \(her)", [
                Row(profile.wakePhrase, does: "\(She) chimes, and listens until you pause"),
                Row("Also …", "then …", "and then …", "after that …", "oh, and …", does: "Adds to the task in hand. Anything else replaces it"),
                Row("Look for hotels in Valencia", does: "\(She) asks once for what is missing, like the dates, then compares what is free and names the best, with the price"),
                Row("Stop", "never mind", does: "\(She) stops whatever \(she) is doing"),
                Row("Skip", does: "\(She) goes to \(profile.pronouns.possessive) next sentence"),
                Row("Continue", does: "\(She) goes on after you took over. Or say what to do instead"),
                Row("Yes", "no", "yes, but make it twenty minutes", does: "Answers \(her)"),
                Row(profile.goodbye, "thanks, bye", does: "\(She) goes to sleep"),
            ]),
            Commands("Reminders and routines", [
                Row("Remind me at five to call Amy", "remind me in ten minutes to take the bread out", does: "\(She) tells you then. Say every day, every Monday or every month, and it repeats"),
                Row("Every weekday at nine, tell me what’s on my calendar", does: "\(She) does it by \(her == "him" ? "himself" : "herself"), each time"),
                Row("Done", "in ten minutes", "tomorrow at nine", does: "Answers a reminder"),
                Row("What’s on my schedule?", "do I have any reminders today?", does: "\(She) tells you"),
                Row("Move the reminder to call Amy to six", does: "Changes the time, the days or the words"),
                Row("Pause my morning briefing", "turn the stretch reminder back on", does: "Pauses it, or starts it again"),
                Row("Delete the rent reminder", "cancel all my reminders", does: "Deletes them"),
            ]),
            Commands("Apps and memory", [
                Row("Add bread and coffee to my shopping list in Notes", does: "\(She) works out the steps in any app, and does them"),
                Row("What does the last email from Pedro say?", does: "\(She) finds it and tells you"),
                Row("Where do I click to share this note?", does: "\(She) shows you the spot"),
                Row("Ask Claude Code to run the tests, and tell me what it says", does: "\(She) writes to another AI, and tells you its answer"),
                Row("Remember that my list is the Shopping note in Notes", does: "\(She) does it that way from now on"),
                Row("What did I tell Amy yesterday?", does: "\(She) looks it up in your history"),
            ]),
            Commands("Characters and settings", [
                names.isEmpty ? nil : Row("Switch to \(names[0])", "let me talk to \(names[names.count > 1 ? 1 : 0])", does: "Changes the character"),
                Row("Open your settings", "open your privacy settings", does: "Opens \(profile.pronouns.possessive) Settings, at that pane"),
                Row("Turn off your chimes", "ask me before every action", does: "Changes a setting"),
                Row("Back up your data", does: "Opens Settings, Privacy, where you export or import a backup"),
                Row("Update yourself", does: "Looks for a new version, and installs it"),
            ].compactMap(\.self)),
            Commands("Face to Face, cover and lock", [
                Row("Show yourself", "can you go face to face?", does: "\(She) fills the screen"),
                Row("Show my screen", "hide", does: "Your screen is back, and \(she) keeps listening"),
                Row("Stop showing it", does: "Hides the window \(she) shows until \(she) is done"),
                Row("Go away", does: "Your screen is back, and \(she) sleeps"),
                Row("Good night", does: "\(She) sleeps, and Face to Face goes black. “\(profile.wakePhrase)” brings \(her) back"),
                Row("Cover the screen", "activate cover", does: "Hides every screen until someone touches the Mac, which locks it"),
                Row("Lock the Mac", "activate lock", does: "Locks it at once"),
                Row("I’m leaving", "I have to go", does: "\(She) asks whether to cover the screens"),
            ]),
            Commands("Instant commands", note: "At once, without your AI or the internet. Say only the command.", [
                Row("Open Safari", "open example.com", "open Downloads", "switch to Mail", does: "Opens the app, page or folder, or brings the app forward"),
                Row("Scroll down", "scroll up a bit", "scroll to the top", "page down", does: "Scrolls"),
                Row("More", "again", does: "The last scroll, or the last command, again"),
                Row("Show numbers", "hide numbers", does: "Puts a number on every button, field and link, or takes them away"),
                Row("Click 12", "double click 4", "right click 7", does: "Clicks the control with that number"),
                Row("Click Send", "click this", "right click here", does: "Clicks the control with that name, or at the pointer"),
                Row("Press enter", "press command shift T", "hit tab three times", does: "Presses keys, up to 20 times"),
                Row("Type hello world", does: "Types exactly what follows “type”"),
                Row("Find invoice on this page", does: "Searches the page"),
                Row("Copy", "paste", "cut", "undo", "redo", "select all", "save", "find", does: "⌘C, ⌘V, ⌘X, ⌘Z, ⇧⌘Z, ⌘A, ⌘S, ⌘F"),
                Row("New tab", "new window", "close tab", "reopen tab", "next tab", "previous tab", does: "⌘T, ⌘N, ⌘W, ⇧⌘T, ⌃Tab, ⌃⇧Tab"),
                Row("Go back", "go forward", "reload", does: "⌘[, ⌘], ⌘R"),
                Row("Zoom in", "zoom out a lot", "zoom in twice", "make the page bigger", "reset the zoom", does: "⌘+, ⌘− and ⌘0, once or more"),
                Row("Move Safari to the left", "full screen", "minimise this window", does: "Arranges the window"),
                Row("Put the video in full screen", "leave full screen", does: "Into macOS’s full screen and back. In a browser, your AI presses the player’s button"),
            ]),
            Commands("Scrolling as you read", note: "Also at once. \(She) glides at one steady pace, and you steer.", [
                Row("Scroll down slowly", "start scrolling", "scroll up quickly", does: "Glides to the end, or until you stop \(her)"),
                Row("Faster", "a bit faster", "slower", "smoother", "too fast", does: "Changes the speed as it goes"),
                Row("Stop", "wait", "hold on", does: "Stops right there, so you can read"),
                Row("Continue", "keep going", "resume", does: "Goes on from there, the same way and at the same speed"),
                Row("Scroll up", "the other way", "scroll right", does: "Turns, at the same speed"),
                Row("Scroll to the middle", "scroll to 30%", does: "Glides there and stops"),
            ]),
        ]
    }
}

struct CommandList: View {
    let groups: [Commands]

    var body: some View {
        ForEach(groups) { group in
            VStack(alignment: .leading, spacing: 10) {
                Text(group.title).font(.headline).accessibilityAddTraits(.isHeader)
                if !group.note.isEmpty { Note(group.note) }
                VStack(spacing: 0) {
                    ForEach(group.rows) { row in
                        if row.id != group.rows.first?.id { Divider() }
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text(row.said).frame(maxWidth: .infinity, alignment: .leading)
                            Note(row.does)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 12)
                .tile()
            }
        }
    }
}

extension View {
    func tile(_ border: some ShapeStyle = .separator, width: Double = 1) -> some View {
        background(.background.secondary, in: .rect(cornerRadius: 12)).overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(border, lineWidth: width) }
    }
}
