import AppKit
import SamanthaCore
import SamanthaRemote
import SwiftUI

struct BackupSection: View {
    let model: AppModel
    @Bindable var keeper: BackupKeeper
    @State private var undoing: Question?

    private var name: String { model.status.profile.name }

    var body: some View {
        Section("Backup") {
            LabeledContent {
                Button("Export…") { Task { await keeper.startExport() } }.accessibilityLabel("Export a backup…")
            } label: { BackupRowTitle("Export a backup", "Everything \(name) keeps, in one file", problem: keeper.exportProblem) }
            if let last = keeper.last {
                LabeledContent {
                    Button("Show in Finder") { keeper.showLast() }
                } label: { Text("Last one \(Timing.moment(last.at))").foregroundStyle(.secondary) }
            }
            BackupImportRow(model: model, keeper: keeper, title: "Import a backup", about: "Replaces everything \(name) keeps on this Mac", button: "Import…")
            if let note = keeper.undoable {
                LabeledContent {
                    Button("Undo…") { undoing = .undoingAnImport(at: note.at) }.accessibilityLabel("Undo the import of the backup…")
                } label: {
                    let end = Changeover.end(of: note).formatted(.dateTime.day().month(.wide))
                    BackupRowTitle("Undo the import", "Imported \(Timing.moment(note.at)). What it replaced is kept until \(end)", problem: keeper.undoProblem)
                }
            }
        }
        .disabled(keeper.isBusy)
        .sheet(isPresented: Binding { keeper.going != nil } set: { if !$0 { keeper.going = nil } }) {
            if let going = keeper.going { BackupExport(model: model, keeper: keeper, contents: going) }
        }
        .alert(undoing?.text ?? "", isPresented: Binding { undoing != nil } set: { if !$0 { undoing = nil } }, presenting: undoing) { question in
            Button(question.yes, role: .destructive) { Task { await keeper.undo() } }.accessibilityLabel("Undo the backup and restart")
            Button("Cancel", role: .cancel) {}
        } message: { Text($0.detail ?? "") }
    }
}

private struct BackupRowTitle: View {
    let title: String, about: String, problem: String?
    init(_ title: String, _ about: String, problem: String?) { (self.title, self.about, self.problem) = (title, about, problem) }

    var body: some View {
        Text(title)
        if let problem { Text(problem.aSentencePerLine).foregroundStyle(.red) } else { Text(about.aSentencePerLine) }
    }
}

struct BackupImportRow: View {
    let model: AppModel
    @Bindable var keeper: BackupKeeper
    let title: String, about: String, button: String
    @State private var isChoosing = false

    var body: some View {
        LabeledContent {
            if keeper.isTooNew { Button("Update") { model.updates.press(.update) } }
            Button(keeper.importProblem == nil ? button : "Choose another…") { isChoosing = true }.accessibilityLabel("Import a backup…").disabled(keeper.isBusy)
        } label: { BackupRowTitle(title, about, problem: keeper.importProblem) }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [BackupKeeper.type]) { result in
            if let place = try? result.get() { Task { await keeper.open(place) } }
        }
        .sheet(isPresented: Binding { keeper.found != nil } set: { if !$0 { keeper.found = nil } }) {
            if let found = keeper.found {
                if let contents = found.contents, let mac = found.mac {
                    BackupReplace(model: model, keeper: keeper, found: found, contents: contents, mac: mac)
                } else {
                    BackupUnlock(keeper: keeper, found: found)
                }
            }
        }
    }
}

private struct BackupSheet<Content: View, Buttons: View>: View {
    let title: String
    var about: String?
    let isBusy: Bool
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if let about { Text(about).foregroundStyle(.secondary) }
            }
            .padding([.horizontal, .top], 20)
            Form { content }.formStyle(.grouped).fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                if isBusy { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                buttons
            }
            .disabled(isBusy)
            .padding(16)
        }
        .frame(width: 540)
        .background(PrivateAndQuittable())
    }
}

private struct PrivateAndQuittable: NSViewRepresentable {
    final class Watcher: NSView {
        override func viewDidMoveToWindow() {
            window?.sharingType = .none
            window?.preventsApplicationTerminationWhenModal = false
        }
    }
    func makeNSView(context: Context) -> Watcher { Watcher() }
    func updateNSView(_ view: Watcher, context: Context) {}
}

struct BackupExport: View {
    let model: AppModel, keeper: BackupKeeper, contents: Backup
    @State var suggested: String?
    @State var isLocked = true
    @State private var password = ""
    @State private var again = ""
    @State private var rules: BackupPassword?
    @Environment(\.dismiss) private var dismiss

    private static let forgotten = "Without this password nobody can open the backup, and nobody can bring the password back."
    private static let leftOut = "Not in the file: your passkeys, this Mac’s password, your Claude, Grok and ChatGPT plans, and what macOS allows."

    var body: some View {
        BackupSheet(title: "Export a backup", isBusy: keeper.isBusy) {
            Section {
                BackupLine("Settings and characters", value: "In")
                BackupLine("History", "\(Backup.days(contents.days().count)) of conversations and actions", value: "In")
                BackupLine("Memories, and what was learned", value: "In")
                BackupLine("Schedule", contents.planned.isEmpty ? "Nothing planned" : contents.planned.formatted(), value: "In")
                BackupLine("AI keys", isLocked ? contents.keyNames.isEmpty ? "None on this Mac" : contents.keyNames.formatted() : "Only with a password", value: isLocked && !contents.keyNames.isEmpty ? "In" : "Left out")
            }
            Section {
                Toggle(isOn: $isLocked) {
                    Text("Password")
                    Text("Locks the file")
                }
                .accessibilityLabel("Lock the backup with a password")
                if isLocked { if let suggested { shown(suggested) } else { typed } }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if isLocked { Note(Self.forgotten) } else { ProblemText("Anyone with this file can read your history and memories.") }
                    Note(Self.leftOut)
                }
            }
        } buttons: {
            Button("Export…", action: export).accessibilityLabel("Export the backup…").keyboardShortcut(.defaultAction).disabled(!isReady)
        }
        .task {
            let names = [model.status.profile.name, NSFullUserName(), NSUserName()] + model.status.profile.callsYou
            rules = await Self.rules(names)
        }
    }

    @ViewBuilder private var typed: some View {
        SecureField("Password", text: $password).accessibilityLabel("Password for the backup")
        SecureField("Password again", text: $again).accessibilityLabel("Password for the backup, again")
        LabeledContent {
            Button("Suggest a password") { suggested = BackupPassword.suggested() }.accessibilityLabel("Suggest a password for the backup")
        } label: { Text(advice).foregroundStyle(.secondary) }
    }

    @ViewBuilder private func shown(_ suggested: String) -> some View {
        LabeledContent("Password") {
            Text(suggested).font(.body.monospaced()).accessibilityLabel("The suggested password")
        }
        LabeledContent {
            Button("Type my own") { self.suggested = nil }.accessibilityLabel("Type my own password for the backup")
            Button("Copy") { copy(suggested) }.accessibilityLabel("Copy the backup’s password")
        } label: { Text("Save it in your password manager first").foregroundStyle(.secondary) }
    }

    private var verdict: BackupPassword.Verdict? { password.isEmpty ? nil : rules?.verdict(on: password) }

    private var advice: String {
        switch verdict {
        case nil, .tooShort: "At least \(BackupPassword.shortest) characters"
        case .easy: "This one is easy to guess"
        case .good: password == again ? "Both match" : again.isEmpty ? "Type it again" : "The two don’t match"
        }
    }

    private var isReady: Bool { !isLocked || suggested != nil || verdict == .good && password == again }

    private func copy(_ password: String) {
        let board = NSPasteboard.general, item = NSPasteboardItem()
        item.setString(password, forType: .string)
        item.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        board.clearContents()
        board.writeObjects([item])
    }

    private func export() {
        let panel = NSSavePanel()
        (panel.allowedContentTypes, panel.nameFieldStringValue) = ([BackupKeeper.type], "Samantha \(Date.now.day).\(BackupFile.ending)")
        guard panel.runModal() == .OK, let place = panel.url else { return }
        Task {
            await keeper.export(to: place, password: isLocked ? suggested ?? password : nil)
            dismiss()
        }
    }

    @concurrent private static func rules(_ names: [String]) async -> BackupPassword { .ofThisMac(own: names) }
}

struct BackupUnlock: View {
    let keeper: BackupKeeper, found: BackupKeeper.Found
    @State var problem: String?
    @State private var password = ""

    var body: some View {
        BackupSheet(title: "Open this backup", about: found.about, isBusy: keeper.isBusy) {
            Section { SecureField("Password", text: $password).accessibilityLabel("Password of the backup").onSubmit(open) } footer: { if let problem { ProblemText(problem) } }
        } buttons: {
            Button("Open", action: open).accessibilityLabel("Open the backup").keyboardShortcut(.defaultAction).disabled(password.isEmpty)
        }
    }

    private func open() { Task { problem = await keeper.unlock(with: password) } }
}

struct BackupReplace: View {
    let model: AppModel, keeper: BackupKeeper, found: BackupKeeper.Found, contents: Backup, mac: Backup.Mac
    @State private var allowed: Set<Backup.Freedom> = []

    var body: some View {
        let fitted = contents.fitted(to: mac, allowing: allowed), freedoms = contents.freedoms(beyond: mac.backup), old = mac.backup
        BackupSheet(title: "Replace what is on this Mac?", about: found.about, isBusy: keeper.isBusy) {
            if let before = keeper.importedBefore {
                Section { ProblemText("You imported this backup on \(before.formatted(.dateTime.day().month(.wide))).\nImporting it again replaces everything since then.") }
            }
            Section {
                BackupLine("Settings and characters", value: "In")
                BackupLine("History", "This Mac has \(old.days().isEmpty ? "none" : Backup.days(old.days().count))", value: history(fitted))
                BackupLine("Memories, and what was learned", "This Mac has \(old.learned == 0 ? "none" : "\(old.learned)")", value: "\(contents.learned)")
                BackupLine("Schedule", "This Mac has \(old.planned.isEmpty ? "nothing planned" : old.planned.formatted())", value: fitted.planned.isEmpty ? "Nothing planned" : fitted.planned.joined(separator: ", "))
                BackupLine("AI keys", contents.keys == nil ? "This Mac’s stay" : "This Mac has \(old.keyNames.isEmpty ? "none" : old.keyNames.formatted())", value: contents.keys == nil ? "Not in it" : contents.keyNames.isEmpty ? "None" : contents.keyNames.formatted())
            } header: { Text("In the backup") } footer: { Note((contents.leftOut(by: fitted) + [stays(fitted)]).joined(separator: " ")) }
            if !freedoms.isEmpty { Section("Only if you turn them on") { ForEach(freedoms, id: \.self, content: toggle) } }
        } buttons: {
            Button("Replace and restart") { Task { await keeper.replace(allowing: allowed) } }.accessibilityLabel("Replace everything with the backup and restart").keyboardShortcut(.defaultAction)
        }
    }

    private func history(_ fitted: Backup) -> String {
        let all = contents.days().count, kept = fitted.days().count
        return all == 0 ? "None" : kept == all ? Backup.days(all) : "\(kept) of \(Backup.days(all))"
    }

    private func stays(_ fitted: Backup) -> String {
        let again = fitted.connection == nil ? contents.connection?.provider.maker : nil
        return "Your passkeys and this Mac’s password stay as they are." + (again.map { " Connect \($0) again afterwards." } ?? "")
    }

    private func toggle(_ freedom: Backup.Freedom) -> some View {
        let words = contents.words(for: freedom, model.status.profile.pronouns, now: mac.backup)
        return Toggle(isOn: Binding { allowed.contains(freedom) } set: { if $0 { allowed.insert(freedom) } else { allowed.remove(freedom) } }) {
            Text(words.title)
            Text(words.about.aSentencePerLine)
        }
        .accessibilityLabel(words.spoken)
    }
}

private struct BackupLine: View {
    let title: String, about: String?, value: String
    init(_ title: String, _ about: String? = nil, value: String) { (self.title, self.about, self.value) = (title, about, value) }

    var body: some View {
        LabeledContent { Text(value).multilineTextAlignment(.trailing) } label: {
            Text(title)
            if let about { Text(about) }
        }
    }
}

extension BackupKeeper.Found {
    var about: String { "Made on \(file.cover.made.formatted(.dateTime.day().month(.wide).year())), with version \(file.cover.version)" }
}

extension Backup {
    static func days(_ count: Int) -> String { "\(count) \(count == 1 ? "day" : "days")" }

    var planned: [String] { [(reminders, "reminder"), (routines, "routine")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" } }

    func words(for freedom: Freedom, _ pronouns: Pronouns, now mac: Backup) -> (title: String, about: String, spoken: String) {
        let she = pronouns.subject
        switch freedom {
        case .routines:
            let all = activeRoutines, count = "\(all.count) routine\(all.count == 1 ? "" : "s")"
            return (count, "\(all.map { $0.title.cut(to: 60) }.formatted()). Off, \(all.count == 1 ? "it comes" : "they come") back paused.", "Turn on \(count) from the backup")
        case .sending(let sending):
            let send = "Send to \(sending.to)" + (sending.app.isEmpty ? "" : " in \(sending.app)")
            return (send, "Without asking you. Off, \(she) asks each time.", "\(send) without asking, from the backup")
        case .commands: return ("Terminal commands", "\(she.capitalizedFirst) shows each one and asks first.", "Allow Terminal commands from the backup")
        case .remote: return ("Remote", "Your passkeys on this Mac can use it from a browser.", "Turn on Remote from the backup")
        case .otherAI: return ("Your own model at \(connection?.receiver ?? "")", "What you say and pictures of the screen go there. Off, you connect an AI again.", "Use the AI of the backup on another computer")
        case .fewerQuestions: return ("Ask before risky actions only", "Off, \(she) asks before every action, as on this Mac now.", "Ask less, from the backup")
        case .moreApps:
            return ("Work in \(values.rules.onlyApp ?? "any app")", "Off, \(she) works only in \(mac.values.rules.onlyApp ?? ""), as on this Mac now.", "Work in \(values.rules.onlyApp ?? "any app"), from the backup")
        }
    }
}
