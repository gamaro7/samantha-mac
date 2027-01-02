import AppKit
import SamanthaControl
import SamanthaCore
import SamanthaRemote
import SamanthaSpeech
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct GeneralPane: View {
    let model: AppModel
    @Bindable var preferences: Preferences
    private var profile: Profile { model.status.profile }
    private var she: String { profile.pronouns.subject }

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferences.values.shortcut) {
                    ForEach(Shortcut.Keys.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: {
                    let isTaken = model.problem == .shortcutTaken
                    rowTitle(.shortcut(preferences.values.shortcut, isTaken: isTaken), isProblem: isTaken)
                }
                LoginToggle(login: model.login)
                Toggle(isOn: $preferences.values.keepsMacAwake) { rowTitle(.keepAwake(preferences.values.keepsMacAwake, she)) }
                Toggle(isOn: $preferences.values.hasChimes) { rowTitle(.chimes(preferences.values.hasChimes, she)) }
            }
            Section {
                HStack(spacing: 12) {
                    FacePreview(profile: profile)
                    Toggle(isOn: $preferences.values.hasFace) { rowTitle(.faceToFace(preferences.values.hasFace, profile)) }
                }
                timePicker($preferences.values.faceAfter, .comesUpAfter(preferences.values))
                    .disabled(!preferences.values.hasFace)
                Toggle(isOn: $preferences.values.showsWork) { rowTitle(.showTheWork(preferences.values, profile)) }
                    .disabled(!preferences.values.hasFace)
            }
            Section("Pill") {
                ScreenPreview(profile: profile, layout: preferences.values).listRowInsets(.init(top: 7, leading: 7, bottom: 7, trailing: 7))
                Toggle(isOn: $preferences.values.isMenuBarOnly) { rowTitle(.menuBarOnly(preferences.values.isMenuBarOnly)) }
                Picker(selection: $preferences.values.pillPlace) {
                    ForEach(PillPlace.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: { rowTitle(.position(preferences.values, she)) }
                .disabled(preferences.values.isMenuBarOnly)
                Picker(PhoneSetting.size(preferences.values).label, selection: $preferences.values.pillSize) {
                    ForEach(PillSize.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .disabled(preferences.values.isMenuBarOnly)
            }
            Section {
                VersionRow(updates: model.updates, name: profile.name)
            }
        }
        .formStyle(.grouped)
    }
}

struct VersionRow: View {
    let updates: Updates
    let name: String

    var body: some View {
        let state = updates.state, row = state.row(name, checked: updates.checked)
        LabeledContent {
            HStack(spacing: 8) {
                if case .checking = state { ProgressView().controlSize(.small) }
                ForEach(row.acts, id: \.self) { act in Button(act.rawValue) { updates.press(act) } }.disabled(state == .looking)
            }
        } label: {
            Text("Version \(Updates.current)")
            let words = row.words.aSentencePerLine
            if row.isProblem { Text(words).foregroundStyle(.red) } else { Text(words) }
            if case .downloading = state { ProgressView(value: state.fraction).accessibilityLabel("Downloaded") }
        }
    }
}

@MainActor @Observable
final class OpenAtLogin {
    private var status = SMAppService.Status.notRegistered
    @ObservationIgnored private var changes = 0

    var isOn: Bool { status == .enabled }
    var waitsForYou: Bool { status == .requiresApproval }

    func look() async {
        let before = changes, now = await Self.now()
        if before == changes { status = now }
    }

    func set(_ on: Bool) async -> String? {
        changes += 1
        let isTaken = await Self.change(to: on)
        status = await Self.now()
        guard isTaken else { return "macOS didn’t allow this. Look under Login Items in System Settings." }
        return on && waitsForYou ? "Allow Samantha under Login Items in System Settings." : nil
    }

    @concurrent private static func now() async -> SMAppService.Status { SMAppService.mainApp.status }

    @concurrent private static func change(to on: Bool) async -> Bool {
        do { if on { try SMAppService.mainApp.register() } else { try await SMAppService.mainApp.unregister() } } catch { return false }
        return true
    }
}

struct LoginToggle: View {
    let login: OpenAtLogin
    @State private var problem: String?

    var body: some View {
        Toggle(isOn: Binding { login.isOn } set: { on in Task { await set(on) } }) {
            rowTitle(.openAtLogin(login.isOn, problem: problem), isProblem: problem != nil)
        }
        .task { await login.look() }
    }

    private func set(_ on: Bool) async {
        problem = await login.set(on)
        if on, login.waitsForYou { SMAppService.openSystemSettingsLoginItems() }
    }
}

struct VoicePane: View {
    let model: AppModel
    @Bindable var preferences: Preferences
    private var she: String { model.status.profile.pronouns.subject }
    private var her: String { model.status.profile.pronouns.object }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $preferences.values.wakesByName) { rowTitle(.wakePhrase(preferences.values.wakesByName, model.status.profile.wakePhrase)) }
                timePicker($preferences.values.minutesAwake, .stayAwake(preferences.values.minutesAwake, goodbye: model.status.profile.goodbye))
                Toggle(isOn: $preferences.values.mayBeInterrupted) { rowTitle(.interrupt(preferences.values.mayBeInterrupted, model.status.profile)) }
            }
            Section {
                ForEach(SoundUse.allCases, id: \.self) { soundPicker($0) }
                LabeledContent {
                    Button("Sound Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!) }
                } label: { Text("The Mac’s own are chosen in macOS").foregroundStyle(.secondary) }
            }
            speechFiles
        }
        .formStyle(.grouped)
    }

    private func soundPicker(_ use: SoundUse) -> some View {
        let choices = PhoneSetting.soundChoices(use, preferences.values, model.soundDevices)
        return Picker(selection: Binding { preferences.values[use]?.device.uid } set: { uid in model.choose(choices.first { $0.0?.uid == uid }?.0, as: use) }) {
            ForEach(choices.prefix(1), id: \.0) { Text($0.1).tag($0.0?.uid) }
            Divider()
            ForEach(choices.dropFirst(), id: \.0) { Text($0.1).tag($0.0?.uid) }
        } label: { rowTitle(.sound(use, preferences.values, model.soundDevices, she), isProblem: model.absent(use) != nil) }
    }

    private var speechFiles: some View {
        Section {
            ForEach(model.speechParts, id: \.name) { part($0) }
            if let problem = model.problem, problem.stopsHer { TryAgain(problem, model) }
        } header: {
            Text(SpeechPart.title)
        } footer: {
            Note(SpeechPart.about)
        }
    }

    private func part(_ part: SpeechPart) -> some View {
        LabeledContent {
            switch part.state {
            case .ready: Text("\(Image(systemName: "checkmark")) \(part.state.words)").foregroundStyle(.green)
            case .downloading(let done, let total):
                HStack {
                    ProgressView(value: Double(done), total: Double(total)).frame(width: 110).accessibilityLabel(part.name)
                    Text(part.state.words).monospacedDigit().foregroundStyle(.secondary)
                }
            case .notReady: Text(part.state.words).foregroundStyle(.secondary)
            case .gettingReady:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(part.state.words).foregroundStyle(.secondary)
                }
            }
        } label: {
            Text(part.name)
            Text(part.what)
        }
    }
}

struct SpeechPart {
    enum State: Equatable {
        case ready, notReady, gettingReady
        case downloading(Int, of: Int)

        var words: String {
            switch self {
            case .ready: "Ready"
            case .notReady: "Not ready"
            case .gettingReady: "Getting ready"
            case .downloading(let done, let total): "\(done / 1_000_000) of \(total / 1_000_000) MB"
            }
        }
    }

    static let title = "Ears and voice", about = "Both run on this Mac. They download once, then work without the internet, and your voice goes nowhere but this Mac."

    let name: String, what: String, state: State
}

extension AppModel {
    var speechParts: [SpeechPart] {
        let hearing = download?.hearing ?? 0, done = download?.done ?? 0, total = download?.total ?? 0
        func state(_ done: Int, of total: Int) -> SpeechPart.State {
            if isReady { return .ready }
            if download != nil, total > 0, done < total { return .downloading(done, of: total) }
            return problem?.stopsHer == true ? .notReady : .gettingReady
        }
        return [
            SpeechPart(name: "Listening", what: "Turns what you say into text", state: state(min(done, hearing), of: hearing)),
            SpeechPart(name: "Voice", what: "Speaks the replies", state: state(max(0, done - hearing), of: total - hearing)),
        ]
    }
}

struct ControlPane: View {
    @Bindable var preferences: Preferences
    let pronouns: Pronouns
    @State private var isAdding = false

    private var apps: [String] { Self.apps(preferences.values) }
    private var she: String { pronouns.subject }

    @concurrent static func apps(now values: Preferences.Values) async -> [String] { apps(values) }

    private nonisolated static func apps(_ values: Preferences.Values) -> [String] {
        let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap { $0.bundleURL?.deletingPathExtension().lastPathComponent }
        return Set(open + [values.rules.onlyApp, values.writesIn].compactMap { $0 }).sorted()
    }

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferences.values.rules.asksEveryTime) {
                    ForEach(PhoneSetting.asking, id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(.askBefore(preferences.values.rules.asksEveryTime)) }
                Picker(selection: $preferences.values.rules.onlyApp) {
                    Text(PhoneSetting.anyApp).tag(String?.none)
                    ForEach(apps, id: \.self) { Text($0).tag(String?.some($0)) }
                } label: { rowTitle(.workIn(preferences.values.rules.onlyApp, apps: apps, she)) }
                Picker(selection: $preferences.values.rules.isSlow) {
                    ForEach(PhoneSetting.paces, id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(.pace(preferences.values.rules.isSlow, she)) }
                Picker(selection: $preferences.values.writesIn) {
                    Text(PhoneSetting.namedApp).tag(String?.none)
                    ForEach(apps, id: \.self) { Text($0).tag(String?.some($0)) }
                } label: { rowTitle(.writeIn(preferences.values.writesIn, apps: apps)) }
                Toggle(isOn: $preferences.values.rules.goesBack) { rowTitle(.returnToApp(preferences.values.rules.goesBack, she)) }
                Toggle(isOn: $preferences.values.rules.mayRunCommands) { rowTitle(.terminal(preferences.values.rules.mayRunCommands, she)) }
            }
            Section(PhoneSetting.neverSeen(she)) {
                LabeledContent {
                    Text("Always").foregroundStyle(.secondary)
                } label: {
                    Text(PhoneSetting.passwordManagers.label)
                    Text(ScreenCapture.passwordManagerApps.map(\.name).formatted(.list(type: .and)))
                }
                ForEach(preferences.values.rules.neverSeen.sorted(), id: \.self) { bundle in
                    LabeledContent(Self.name(bundle)) { Button("Remove") { preferences.values.rules.neverSeen.remove(bundle) } }
                }
                Button("Add app…") { isAdding = true }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isAdding, allowedContentTypes: [.application]) { result in
            if let app = try? result.get(), let bundle = Bundle(url: app)?.bundleIdentifier { preferences.values.rules.neverSeen.insert(bundle) }
        }
        .fileDialogDefaultDirectory(URL(filePath: "/Applications"))
    }

    private nonisolated static let places = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", "/System/Cryptexes/App/System/Applications"]
        .map { URL(filePath: $0, directoryHint: .isDirectory) } + [URL.homeDirectory.appending(path: "Applications", directoryHint: .isDirectory)]

    @concurrent static func installed(matching search: String, besides known: Set<String>) async -> [(name: String, app: URL)] {
        let found = places.flatMap { (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }.filter { $0.pathExtension == "app" }
        let named = Dictionary(found.map { ($0.deletingPathExtension().lastPathComponent, $0) }) { first, _ in first }
        return named.filter { !known.contains($0.key) && (search.isEmpty || $0.key.localizedCaseInsensitiveContains(search)) }
            .map { (name: $0.key, app: $0.value) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func name(_ bundle: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)?.deletingPathExtension().lastPathComponent ?? bundle
    }
}

struct PrivacyPane: View {
    let model: AppModel
    @Bindable var preferences: Preferences
    @State private var isDeleting = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section("History") {
                Picker(selection: $preferences.values.historyDays) {
                    ForEach(PhoneSetting.histories.dropLast(), id: \.0) { Text($0.1).tag($0.0) }
                    Divider()
                    ForEach(PhoneSetting.histories.suffix(1), id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(.keepHistory(preferences.values.historyDays, model.status.profile.name)) }
                LabeledContent {
                    Button("Show History…") { model.openHistory(.conversations) }
                } label: {
                    Text(PhoneSetting.aboutHistory).foregroundStyle(.secondary)
                }
            }
            Section("Memory") {
                Toggle(isOn: $preferences.values.remembers) { rowTitle(.remembers(preferences.values.remembers, model.status.profile.name)) }
                LabeledContent {
                    Button("Show Memories…") { model.openHistory(.memories) }
                } label: {
                    Text(PhoneSetting.aboutMemories).foregroundStyle(.secondary)
                }
            }
            Section {
                SentList(to: AISettings.receiver(model.ai.connection)).padding(.vertical, 4)
            } header: {
                Text(SentList.title)
            } footer: {
                Note(SentList.throughRemote(model.status.profile.name))
            }
            BackupSection(model: model, keeper: model.backup)
            Section {
                LabeledContent {
                    Button("Delete…", role: .destructive) { isDeleting = true }
                } label: { rowTitle(.deleteMyData(problem: problem)) }
            }
        }
        .formStyle(.grouped)
        .alert(question.text, isPresented: $isDeleting) {
            Button(question.yes, role: .destructive) { Task { do { try await model.deleteEverything() } catch { problem = error.explained } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text(question.detail ?? "") }
    }

    private var question: Question { .deletingEverything(from: .mac) }
}

struct SentList: View {
    static let title = "What is sent", never = ["Your voice", "Password fields", "Password managers, and apps you exclude"]
    static let sent = [
        "What is heard while awake, as text, with the date and time, and when you last talked", "The character in use, and what it calls you", "Its settings, whether Face to Face is up, and the browser you use through Remote", "The name of the app and window in front, and in a task those of its other windows and tabs", "A picture of the screen, in a task or when you ask about it", "The control with the cursor, the ones looked up by name, and the items of a list or menu", "The names of the apps on this Mac",
        "The text of a page or box, when a task needs it read", "The answer of an AI tool, after a message was sent to it", "What a terminal command prints, if you turned those on", "The goal of a task in progress, and what is left",
        "Each conversation as it ends, and notes from past ones, when memory is on", "The part of your history looked up, when you ask about earlier", "What was learned that fits your request", "How many things are on your schedule, and what they are when you ask about it or add to it", "A reminder she just told you, and a routine when it starts",
    ]

    static func throughRemote(_ name: String) -> String { "With Remote on, the conversation with its history, \(name)’s voice, pictures of the screen, these settings, and the notes you open there also go to the browser you connect, encrypted." }

    let company: String
    init(to company: String) { self.company = company }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            list("Sent to \(company)", Self.sent)
            list("Never sent", Self.never)
        }
    }

    private func list(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).fontWeight(.semibold)
            ForEach(lines, id: \.self) { Text($0).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
