import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaSession
import SamanthaSpeech
import SamanthaUpdate
import SwiftUI

@MainActor
package enum Pictures {
    package static func pills(_ profile: Profile, _ scheme: ColorScheme) -> NSImage? {
        let pills: [Pill] = [
            Pill(hearing: LiveText()),
            Pill(hearing: LiveText(settled: ["Search", "for", "trains", "to", "Florence"], changing: ["on", "fri"])),
            Pill(hearing: LiveText(final: "I would like to know whether there is any direct train from Rome to Florence on Friday morning, and if not, what the fastest way is to get there before noon")),
            Pill(.thinking, "Thinking"),
            Pill(.speaking, "You have two meetings left, Theodore. Nothing scary."),
            Pill(.muted, "Microphone off", button: .unmute),
            Pill(.problem, "No internet. Instant commands still work.", button: .dismiss),
            Pill(.acting, "Downloading my ears and voice", detail: "212 of 920 MB, once only", fraction: 0.23),
            AppModel.Problem.notAllowed(.microphone).pill,
            Pill(asking: Question("Send this to Amy in Messages?", detail: "Running ten minutes late. Start without me.", yes: "Send", no: "Don’t send")),
            Pill(asking: Question("Delete “Budget 2025.xlsx”?", yes: "Delete", no: "Keep it", isGrave: true)),
            Pill(asking: pressing("Confirm and send", .pay, in: "Bank").named("Send €480.00 to Amy Moore?")),
            Pill(asking: pressing("Continue", .pay, in: "Safari", on: "kiosk.example.com").named("End your Garden & Home subscription on 31 January, and get 12 euros back for the rest of the month?")),
            Pill(.acting, "Typing in Search"),
            Pill(.paused, "Paused. Say “continue”"),
            Pill(Session.limitReached),
            Pill(Session.Notice("Your AI didn’t accept the key.", .changeKey)),
            Pill(Session.notice(for: BrainError.planLimit(.chatGPT))),
            Pill(Session.notice(for: BrainError.signedOut(.chatGPT))),
            Pill(asking: Question(
                "Send this in Grok Build?", detail: (1...14).map { "\($0). Fix the failing test in part \($0) and explain what was wrong with it." }.joined(separator: "\n"),
                yes: "Send", no: "Don’t send")),
            .typing,
            Pill(reminder: Due(entry: schedule[1], at: at(17, 0)), at: at(17, 0)), Pill(waiting: Due(entry: schedule[3], at: at(9, 0))),
            Pill(changes: [.init(kind: .added, entry: schedule[1])], at: at(14, 20)),
        ]
        let icons = [MenuBarIcon.Look(nil), MenuBarIcon.Look(nil, isFilled: true), MenuBarIcon.Look(.muted), MenuBarIcon.Look(nil, count: 0.41)]
            + pills.map { MenuBarIcon.Look($0, isAwake: $0.form != .muted, isMuted: false, at: .now) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        let sheet = VStack(spacing: 14) {
            HStack(spacing: 12) {
                ForEach(icons.indices, id: \.self) { Image(nsImage: MenuBarIcon.image(icons[$0], Accent(profile.accentColor))) }
            }
            ForEach(pills.indices, id: \.self) { PillView(pill: pills[$0], profile: profile) }
        }
        .padding(24)
        .frame(width: 560)
        .background(scheme == .dark ? Color(white: 0.22) : Color(white: 0.8))
        .environment(\.colorScheme, scheme)
        .environment(\.isGlassAvailable, false)
        .environment(\.holdsStill, true)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        return renderer.nsImage
    }

    private static var ai: [(name: String, ai: AISettings)] {
        let levels = ["low", "medium", "high", "xhigh", "max"], own = LocalModel(name: "qwen3.5:27b", billions: 27, context: 32_768, levels: ["on"])
        let models = [("claude-haiku-5-5", "Haiku 5.5", false), ("claude-sonnet-5-6", "Sonnet 5.6", true), ("claude-opus-5-6", "Opus 5.6", true)].map { CloudModel(id: $0, name: $1, levels: levels, alwaysThinks: $2) }
        let sealed = CloudModel(id: "e2ee-glm-5-3-flash", name: "GLM 5.3 Flash", levels: levels, alwaysThinks: false, marks: [.isSealed])
        let offered = models.map(ModelChoice.cloud), opus = offered[2], inUse = Connection(.claudePlan), connected: Set = [Connection.Provider.claudePlan]
        return [
            ("busy", AISettings(picture: Connection(.deepSeek), connected: [.deepSeek], draft: Connection(.openAI), problem: AISettings.describe(BrainError.keyRejected))),
            ("plan", AISettings(picture: Connection(.chatGPT), connected: [.openAI, .chatGPT], planAccount: "amy@example.com")),
            ("claude", AISettings(picture: nil, connected: [], draft: Connection(.claude), programs: [.claude: .usesPlan])),
            ("local", AISettings(picture: Connection(.deepSeek), connected: [.deepSeek], draft: Connection(.local), localModels: ["qwen3.5:9b", "gemma4:e4b"])),
            ("own", AISettings(picture: Connection(.local, local: own), connected: [.local], offered: [.own(own.name)])),
            ("trying", AISettings(picture: inUse, connected: connected, offered: offered, trying: opus)),
            ("always", AISettings(picture: Connection(.claudePlan, model: models[2]), connected: connected, offered: offered)),
            ("venice", AISettings(picture: Connection(.venice, model: sealed), connected: [.venice], offered: [.cloud(sealed)])),
            ("refused", AISettings(picture: inUse, connected: connected, offered: offered, modelProblem: opus.refused(LocalTrial.Problem.toolsIgnored) + " Automatic is still in use.")),
        ]
    }

    package static func windows(_ store: ProfileStore, _ scheme: ColorScheme) -> [(name: String, image: NSImage)] {
        let model = AppModel(store, in: .temporaryDirectory.appending(path: "samantha pictures"))
        var pictures = SettingsPane.allCases.filter { $0 != .learned }.map { pane in
            let place = SettingsWindow.Place()
            place.pane = pane
            return ("settings-\(pane.rawValue.lowercased())", draw(SettingsView(model: model, place: place), scheme))
        }
        for (name, ai) in Self.ai { pictures.append(("settings-ai-\(name)", draw(AIPane(ai: ai, spent: Spent()).frame(width: 540, height: 860), scheme))) }
        pictures.append(("editor", draw(ProfileEditor(model: model, original: store.profiles[0]), scheme)))
        pictures.append(("editor-new", draw(ProfileEditor(model: model, original: store.copy(of: store.profiles[1]), isNew: true, wakePhrase: "Hey Friday"), scheme)))
        pictures.append(("settings-updates", draw(updates(store.profiles[0].name).frame(width: 540, height: 860), scheme)))
        let days = [
            History.Day(date: at(0, 0), moments: [
                Moment(.reply, "Done. Amy has it.", by: "Jarvis", at: at(9, 42)),
                Moment(.did, "Sent a message in Messages", by: "Jarvis", at: at(9, 42)),
                Moment(.question, "Send the message to Amy in Messages?", detail: "Yes", by: "Jarvis", at: at(9, 41)),
                Moment(.you, "Tell Amy I’m running ten minutes late", at: at(9, 41)),
                Moment(.did, "Opened Safari", at: at(9, 12)),
            ]),
            History.Day(date: at(0, 0, daysAgo: 1), moments: [
                Moment(.reply, "The shop is closed until eight, so I couldn’t order it.", by: "Samantha", at: at(18, 5, daysAgo: 1)),
                Moment(.failed, "Pressed Order", detail: "The shop is closed until eight.", by: "Samantha", at: at(18, 5, daysAgo: 1)),
                Moment(.you, "Order my usual coffee", detail: "Typed", at: at(18, 4, daysAgo: 1)),
            ]),
        ]
        let notes = [
            MemoryNote(from: at(14, 0, daysAgo: 6), to: at(14, 5, daysAgo: 6), text: "The user’s sister Amy lands at six on Friday. Added a reminder to leave at five."),
            MemoryNote(from: at(18, 4, daysAgo: 1), to: at(18, 5, daysAgo: 1), text: "The user’s usual coffee is a flat white with oat milk. The order failed because the shop was closed until eight."),
        ]
        let lessons = [
            Lesson(when: "text Amy", how: "use WhatsApp", isTaught: true, at: at(9, 40)),
            Lesson(when: "my list", how: "the Shopping note in Notes", isTaught: true, at: at(20, 10, daysAgo: 3)),
            Lesson(when: "Turn on dark mode", how: "Opened System Settings, Pressed Appearance in System Settings, Pressed Dark in System Settings", isTaught: false, at: at(19, 45, daysAgo: 1)),
        ]
        let troubles = [History.Trouble(at: at(18, 5, daysAgo: 1), said: "Order my usual coffee", step: "Pressed Order in Coffee Shop", problem: "The shop is closed until eight.")]
        let learned = LearnedPane(model: model, preferences: model.preferences, lessons: lessons, troubles: troubles)
        pictures.append(("settings-learned", draw(learned.frame(width: 550, height: 625), scheme)))
        for tab in HistoryTab.allCases {
            let place = HistoryWindow.Place()
            place.tab = tab
            pictures.append(("history-\(tab.rawValue.lowercased())", draw(HistoryView(model: model, place: place, days: days, notes: notes).frame(width: 640, height: 560), scheme)))
        }
        let places: [(String, [Entry], Bool, Entry.ID?)] = [("", schedule, false, 5), ("-reminder", schedule, false, 2), ("-empty", [], false, nil), ("-damaged", [], true, nil)]
        for (name, entries, isDamaged, picked) in places { pictures.append(("schedule" + name, draw(ScheduleView(model: model, shown: entries, isDamaged: isDamaged, picked: picked).frame(width: 860, height: 560), scheme))) }
        for (name, entry) in [("new", nil), ("routine", schedule[4])] as [(String, Entry?)] {
            pictures.append(("schedule-sheet-\(name)", draw(EntryEditor(draft: EntryDraft(entry), asksEveryTime: false) { _ in }, scheme)))
        }
        for (name, view) in backups(model) { pictures.append(("backup-\(name)", draw(view, scheme))) }
        let bytes = { (folders: [ModelFolder]) in folders.flatMap(\.files).reduce(0) { $0 + $1.bytes } }
        let total = bytes(ModelStore.folders), hearing = bytes(ModelStore.folders.filter { ModelStore.hearing.contains($0.name) })
        for step in 0..<6 {
            let place = SetupWindow.Place()
            place.step = step
            model.download = step == 2 ? .init(done: hearing + (total - hearing) / 3, total: total, hearing: hearing) : nil
            pictures.append(("setup-\(step + 1)", draw(SetupView(model: model, place: place), scheme)))
        }
        return pictures
    }

    static func backups(_ model: AppModel) -> [(name: String, view: AnyView)] {
        var here = Backup(), old = Backup(connection: Connection(.claudePlan), keys: ["deepSeek": "", "openAI": ""])
        (old.values.rules.mayRunCommands, old.values.isRemoteOn) = (true, true)
        here.history.lines = (0..<3).compactMap { try? .init(Moment(.you, "Hello", at: at(0, 5, daysAgo: $0))) }
        old.history.lines = (0..<30).compactMap { try? .init(Moment(.you, "Hello", at: at(0, 5, daysAgo: $0))) }
        old.lessons = (0..<7).map { Lesson(when: "list \($0)", how: "the Shopping note in Notes", isTaught: true) }
        old.schedule = schedule
        let fresh = Backup.Mac(backup: here, connected: [])
        func keeper(_ change: (BackupKeeper) -> Void = { _ in }) -> BackupKeeper {
            let folder = URL.temporaryDirectory.appending(path: "samantha pictures"), keeper = BackupKeeper(OwnData(folder: folder), SavedKeys(settings: UserDefaults(), folder: folder), OpenAtLogin())
            change(keeper)
            return keeper
        }
        func pane(_ change: (BackupKeeper) -> Void = { _ in }) -> AnyView { AnyView(Form { BackupSection(model: model, keeper: keeper(change)) }.formStyle(.grouped).frame(width: 540, height: 300)) }
        func found(_ password: String?, _ contents: Backup? = nil) -> BackupKeeper.Found? {
            guard let made = try? BackupFile.made(of: Data(), at: at(9, 0), version: Updates.current, password: password), let file = try? BackupFile(made, for: Updates.current) else { return nil }
            return .init(file: file, contents: contents, mac: fresh)
        }
        var all: [(String, AnyView)] = [
            ("pane", pane()),
            ("pane-after", pane { $0.last = .init(at: at(14, 20), place: .temporaryDirectory); $0.undoable = .init(backup: UUID(), made: at(9, 0), at: at(14, 31)) }),
            ("pane-problem", pane { ($0.importProblem, $0.isTooNew) = (BackupFile.Problem.newer.explained, true) }),
            ("export", AnyView(BackupExport(model: model, keeper: keeper(), contents: old))),
            ("export-suggested", AnyView(BackupExport(model: model, keeper: keeper(), contents: old, suggested: "kfw7-2mqx-9tbn-4hrd-v8pz"))),
            ("export-open", AnyView(BackupExport(model: model, keeper: keeper(), contents: old, isLocked: false))),
        ]
        if let locked = found("kfw7-2mqx-9tbn") { all.append(("unlock", AnyView(BackupUnlock(keeper: keeper(), found: locked, problem: BackupFile.Problem.wrongPassword.explained)))) }
        if let open = found(nil, old) { all.append(("replace", AnyView(BackupReplace(model: model, keeper: keeper(), found: open, contents: old, mac: fresh)))) }
        return all
    }

    private static func pressing(_ button: String, _ risk: Risk, in app: String, on site: String? = nil) -> Question {
        var c = ActionContext(.ai, said: "", app: app, site: site)
        c.target = .init("button", button)
        return Question(about: .press(control: 1), risk, c)
    }

    private static func at(_ hour: Int, _ minute: Int, daysAgo: Int = 0) -> Date { Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(((hour - daysAgo * 24) * 60 + minute) * 60)) }

    private static let schedule: [Entry] = {
        var plants = Entry(id: 1, .remind, "Water the plants", Timing(from: at(19, 0, daysAgo: 2), .daily)), day = Entry(id: 4, .act, "Tell me what’s on my calendar", name: "My day", Timing(from: at(9, 0, daysAgo: 1), .daily))
        var amy = Entry(id: 5, .act, "Look at next week in Calendar and tell Amy in Messages which evenings I’m free", name: "Plans with Amy", Timing(from: at(16, 0, daysAgo: 5), .weekly), maySend: Sending(people: ["Amy"], app: "Messages"))
        var downloads = Entry(id: 7, .act, "Sort my Downloads folder by kind", name: "Tidy Downloads", Timing(from: at(18, 0, daysAgo: 3), .weekly))
        plants.runs = [.init(at: at(19, 4, daysAgo: 1), went: true, "You said done")]
        day.runs = [.init(at: at(9, 0), went: true, "Two meetings, the first at ten.")]
        amy.runs = [
            .init(at: at(16, 0, daysAgo: 5), went: true, "Told Amy you’re free on Tuesday and Thursday."),
            .init(at: at(16, 12, daysAgo: 12), went: true, "Told Amy you’re free on Monday.", note: "12 minutes late, because this Mac was in use"),
            .init(at: at(16, 0, daysAgo: 19), went: false, "I couldn’t open Calendar."),
        ]
        downloads.isOn = false
        return [plants, Entry(id: 2, .remind, "Call Amy", Timing(from: at(17, 0, daysAgo: -1))), Entry(id: 3, .remind, "Pay the rent", Timing(from: at(10, 0, daysAgo: 20), .monthly)), day, amy, downloads]
    }()

    private static func updates(_ name: String) -> some View {
        let new = Release(version: "1.9.0", page: URL(string: "https://github.com")!, image: nil)
        let states: [Updates.State] = [
            .newer(new, byHand: nil), .downloading(new, 12_000_000, of: 30_000_000), .checking(new), .waiting(new), .failed(new, .stopped), .failed(new, .didNotStart("1.9.0", back: "1.8.3")),
            .failed(new, .notHers), .newer(new, byHand: .builtHere), .newer(new, byHand: .readOnlyPlace),
        ]
        return Form { ForEach(states.indices, id: \.self) { index in Section { VersionRow(updates: Updates(states[index]), name: name) } } }.formStyle(.grouped)
    }

    package static func marks(_ profile: Profile, _ scheme: ColorScheme) -> NSImage? {
        let marks: [Computer.Mark] = [
            .number(7, CGRect(x: 30, y: 30, width: 90, height: 26)), .target(CGRect(x: 180, y: 30, width: 110, height: 30)),
            .circle(CGPoint(x: 400, y: 80), radius: 40),
            .arrow(CGPoint(x: 250, y: 200), CGPoint(x: 380, y: 130)),
        ]
        let size = CGSize(width: 520, height: 240)
        let renderer = ImageRenderer(
            content: MarksView(marks: marks, area: CGRect(origin: .zero, size: size), profile: profile).frame(width: size.width, height: size.height)
                .background(scheme == .dark ? Color(white: 0.15) : Color(white: 0.95)).environment(\.colorScheme, scheme))
        renderer.scale = 2
        return renderer.nsImage
    }

    package static func faces(_ profile: Profile) -> [(name: String, picture: Data?)] {
        let shown: [(String, Pill?, CGFloat?, Bool)] = [
            ("waiting", nil, nil, false), ("listening", Pill(hearing: LiveText(settled: ["What’s", "on"], changing: ["tomorrow?"])), nil, false), ("speaking", Pill(.speaking, "Two meetings, then dinner with Amy at half past seven"), nil, false),
            ("asking", Pill(asking: Question("Send this to Amy in Messages?", yes: "Send", no: "Don’t send")), nil, false), ("strip", Pill(.acting, "Opening your calendar"), 90, false), ("black", nil, nil, true),
        ]
        return shown.map { name, pill, strip, isBlack in
            let scene = FaceScene()
            (scene.strip, scene.isBlack, scene.ground) = (strip, isBlack, Color(nsColor: Backdrop.color(profile.accentColor)))
            return (name, png(FaceView(scene, pill: { pill }).frame(width: 1_728, height: 1_117).background(scene.ground), scale: 1))
        }
    }

    package static func png(_ view: some View, scale: Double) -> Data? {
        let renderer = ImageRenderer(content: view.environment(\.holdsStill, true))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    private static func draw(_ view: some View, _ scheme: ColorScheme) -> NSImage {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme).environment(\.holdsStill, true))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.3)
        let drawn = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: drawn)
        let image = NSImage(size: host.bounds.size)
        image.addRepresentation(drawn)
        return image
    }
}
