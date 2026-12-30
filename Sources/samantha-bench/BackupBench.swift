import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import SamanthaSession

enum BackupBench {
    static func run(_ options: Options) async throws {
        let app = options.string("app", ""), folder = URL.temporaryDirectory.appending(path: "samantha-backup-\(getpid())", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        if app.isEmpty { return try speed(runs: options.int("runs", 3), in: folder) }
        try await WholeApp(folder).run(URL(filePath: app))
    }

    private static let password = BackupPassword.suggested()

    private static func history(days: Int, each: Int) throws -> History.Archive {
        let texts = ["Order my usual coffee, and tell Amy I’m ten minutes late", "Opened Messages", "Pressed Send in Messages", "Done. Amy has it, and the coffee is on its way."], kinds: [Moment.Kind] = [.you, .did, .did, .reply]
        return try .init(lines: (0..<days).reversed().flatMap { day in
            try (0..<each).map { try .init(Moment(kinds[$0 % 4], "\(texts[$0 % 4]) \(day) \($0)", detail: $0 % 4 == 1 ? "In \($0) steps" : nil, at: .now.addingTimeInterval(-86_400 * Double(day) - Double(each - $0)))) }
        })
    }

    private static func speed(runs: Int, in folder: URL) throws {
        for (name, days, each) in [("a usual month", 30, 200), ("a heavy year", 365, 600)] {
            var took: [String: [Double]] = [:], size = 0, isSame = true
            let all = try history(days: days, each: each), steps = ["export", "open", "prepare", "change over", "undo"]
            for run in 0..<runs {
                let old = OwnData(folder: folder.appending(path: "\(days)-\(run)-old", directoryHint: .isDirectory)), new = OwnData(folder: folder.appending(path: "\(days)-\(run)-new", directoryHint: .isDirectory))
                guard let settings = UserDefaults(suiteName: "app.samantha.bench.backup") else { throw BenchError("no settings of its own") }
                defer { settings.removePersistentDomain(forName: "app.samantha.bench.backup") }
                try History(folder: old.folder.appending(path: "History", directoryHint: .isDirectory)).add(all)
                func timed<Value>(_ step: String, _ work: () throws -> Value) rethrows -> Value {
                    let start = ContinuousClock.now
                    defer { took[step, default: []].append(start.millisecondsToNow) }
                    return try work()
                }
                let file = try timed("export") { try BackupFile.made(of: old.gathered().written(), version: "1.0.0", password: password) }
                size = file.count
                let contents = try timed("open") { try Backup.read(BackupFile(file, for: "1.0.0").open(with: password)) }
                let note = Changeover.Note(backup: UUID(), made: .now)
                try timed("prepare") { try new.changeover.prepare(note, settings: [:]) { try OwnData(folder: $0).write(contents) } }
                _ = try timed("change over") { try new.changeover.finish(settings) }
                isSame = try isSame && new.gathered().history == old.gathered().history
                try timed("undo") {
                    try new.changeover.undo(note)
                    _ = try new.changeover.finish(settings)
                }
                isSame = try isSame && new.gathered().history.lines.isEmpty
            }
            let shown = steps.map { step in "\(step) \((took[step] ?? []).map { "\(Int($0.rounded()))" }.joined(separator: ", ")) ms" }
            report("\(name), \(all.lines.count) moments", isSame, "\(size / 1_000) KB, \(shown.joined(separator: "; "))")
        }
    }

    @MainActor private struct WholeApp {
        let own: TrialHome, folder: URL
        private var lessons: URL { own.data.appending(path: "Lessons.json") }

        init(_ folder: URL) throws { (own, self.folder) = (try TrialHome(in: folder), folder) }

        private struct Seen: Equatable { let moments: Int, lessons: [String], entries: [String], paused: [String] }

        private func seen() async -> Seen {
            let entries = await Schedule(file: own.data.appending(path: "Schedule.json")).entries
            return await Seen(
                moments: History(folder: own.data.appending(path: "History", directoryHint: .isDirectory)).days().flatMap(\.moments).count, lessons: Lessons(file: lessons).all.map(\.when),
                entries: entries.map(\.title), paused: entries.filter { !$0.isOn }.map(\.title))
        }

        private func fill() async throws {
            own.use(#"{"wakesByName":false,"hasFace":false,"shortcut":"optionShiftCommand","hasChimes":false,"keepsMacAwake":false,"rules":{"mayRunCommands":true}}"#)
            own.settings.set(folder.path, forKey: "NSNavLastRootDirectory")
            try History(folder: own.data.appending(path: "History", directoryHint: .isDirectory)).add(BackupBench.history(days: 5, each: 8))
            await Lessons(file: lessons).teach(when: "my list", how: "the Shopping note in Notes")
            let schedule = Schedule(file: own.data.appending(path: "Schedule.json"))
            try await schedule.add(.remind, "Stretch", Timing(from: .now.addingTimeInterval(-3_600), .daily))
            try await schedule.add(.act, "Empty the Trash", Timing(from: .now.addingTimeInterval(-3_600), .daily))
        }

        func run(_ built: URL) async throws {
            try EndToEnd.needAccessibility()
            guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
            defer { own.forgetSettings() }
            try await fill()
            let trial = try RemoteAppBench.copy(of: built)
            defer { endAll(in: trial) }
            let before = await seen()
            var app = try await own.launch(trial)
            var window = try await privacy(of: app)

            try await press("Export a backup…", in: window)
            try type(password, into: try await found("Password for the backup", in: window))
            try type(password, into: try await found("Password for the backup, again", in: window))
            try await press("Export the backup…", in: window)
            try await press("Save", of: app)
            let file = try await until("the file", 20) { try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first { $0.pathExtension == BackupFile.ending } }
            _ = try await until("Last one", 10) { texts(in: window).first { $0.hasPrefix("Last one today") } }
            report("whole app: Export… saves a locked file", try BackupFile(Data(contentsOf: file), for: version(of: built)).cover.isLocked, file.lastPathComponent)

            try OwnFile.save(OwnFile.encoder.encode([Lesson(when: "after the backup", how: "something else", isTaught: true)]), to: lessons)
            let between = await seen()
            try await press("Import a backup…", in: window)
            let row = try await until("the file in the panel", 20) { AXElement.app(app.processIdentifier).firstDescendant { [$0.text, $0.label].contains(file.lastPathComponent) } }
            try choose(row)
            try await press("Open", of: app)
            try type(password, into: try await found("Password of the backup", in: window))
            try await press("Open the backup", in: window)
            _ = try await found("Replace everything with the backup and restart", in: window)
            let words = texts(in: window)
            report("whole app: the import says what it replaces", words.contains("5 days") && words.contains("This Mac has 5 days") && words.contains("Only if you turn them on"), words.sorted().joined(separator: " | "))
            app = try await restarted(app) { try await press("Replace everything with the backup and restart", in: window) }
            var now = await seen()
            report("whole app: she opens again with the backup's data", now == Seen(moments: before.moments, lessons: before.lessons, entries: before.entries, paused: ["Empty the Trash"]), "\(now)")
            await says("Your backup is in", app)

            window = try await privacy(of: app)
            try await press("Undo the import of the backup…", in: window)
            app = try await restarted(app) { try await press("Undo the backup and restart", of: app) }
            now = await seen()
            report("whole app: Undo brings back what was there", now == between, "\(now)")
            await says("Everything is back as it was", app)
        }

        private func version(of app: URL) -> String { Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

        private func privacy(of app: NSRunningApplication) async throws -> AXElement {
            let icon = try await until("her icon in the menu bar", 30) { extras(of: app)?.firstDescendant { $0.role == kAXMenuBarItemRole } }
            _ = icon.perform(kAXPressAction)
            _ = try await until("Settings… in her menu", 10) { icon.firstDescendant { $0.label == "Settings…" } }.perform(kAXPressAction)
            let seen = { AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute) }
            guard let window = try? await until("the Settings window", 20, { seen().first { $0.firstDescendant { $0.role == kAXRowRole } != nil } }) else {
                throw BenchError("no Settings window, isTerminated \(app.isTerminated), windows \(seen().map { "\($0.label): \(Set($0.descendants().map(\.role)).sorted())" })")
            }
            let pane = try await until("Privacy in the sidebar", 5) { window.firstDescendant { $0.role == kAXRowRole && $0.firstDescendant { [$0.text, $0.label].contains("Privacy") } != nil } }
            _ = pane.set(kAXSelectedAttribute, kCFBooleanTrue)
            return window
        }

        private func restarted(_ old: NSRunningApplication, _ press: () async throws -> Void) async throws -> NSRunningApplication {
            let start = ContinuousClock.now
            try await press()
            guard await TrialHome.ended(old, within: 20) else { throw BenchError("the old copy is still open") }
            let new = try await until("the new copy", 20) { NSRunningApplication.runningApplications(withBundleIdentifier: TrialHome.identifier).first { $0.processIdentifier != old.processIdentifier && $0.processIdentifier != getpid() && !$0.isTerminated } }
            let waiting = own.data.appending(path: "Incoming")
            _ = try await until("the changeover", 20) { FileManager.default.fileExists(atPath: waiting.path) ? nil : true }
            let took = start.millisecondsToNow
            report("whole app: she restarts within 5 s", took < 5_000, "\(Int(took)) ms")
            return new
        }

        private func says(_ text: String, _ app: NSRunningApplication) async {
            let isShown = (try? await until(text, 8) { AXElement.app(app.processIdentifier).firstDescendant { ($0.text ?? $0.label).contains(text) || $0.label.contains(text) } ?? extras(of: app)?.firstDescendant { ($0.text ?? "").contains(text) || $0.label.contains(text) } }) != nil
            report("whole app: she says “\(text)”", isShown, isShown ? "" : "\(AXElement.app(app.processIdentifier).descendants().compactMap(\.text)), \(extras(of: app)?.descendants().map(\.label) ?? [])")
        }

        private func extras(of app: NSRunningApplication) -> AXElement? { AXElement.app(app.processIdentifier).element("AXExtrasMenuBar") }

        private func texts(in window: AXElement) -> Set<String> { Set(window.descendants().filter { [kAXStaticTextRole, "AXHeading"].contains($0.role) }.compactMap { $0.text ?? $0.label }) }

        private func found(_ label: String, in window: AXElement) async throws -> AXElement {
            try await until(label, 15) { window.firstDescendant { $0.label == label && $0.bool(kAXEnabledAttribute) != false } }
        }

        private func press(_ label: String, in window: AXElement) async throws { _ = try await found(label, in: window).perform(kAXPressAction) }

        private func press(_ label: String, of app: NSRunningApplication) async throws {
            let whole = AXElement.app(app.processIdentifier)
            guard let button = try? await until(label, 15, { whole.firstDescendant { $0.role == kAXButtonRole && $0.label == label && $0.bool(kAXEnabledAttribute) != false } }) else {
                throw BenchError("no \(label) among \(whole.descendants().filter { [kAXWindowRole, kAXSheetRole, kAXButtonRole].contains($0.role) }.map { "\($0.role) \($0.label) \($0.bool(kAXEnabledAttribute).map { $0 ? "" : "off" } ?? "")" })")
            }
            _ = button.perform(kAXPressAction)
        }

        private func type(_ text: String, into field: AXElement) throws {
            _ = field.set(kAXFocusedAttribute, kCFBooleanTrue)
            guard field.set(kAXValueAttribute, text as CFString) == .success else { throw BenchError("\(field.label) takes no text") }
        }

        private func choose(_ file: AXElement) throws {
            var row: AXElement? = file
            for _ in 0..<6 {
                if let row, row.role == kAXRowRole || row.role == "AXGroup" || row.role == "AXImage", row.set(kAXSelectedAttribute, kCFBooleanTrue) == .success { return }
                row = row?.element(kAXParentAttribute)
            }
            throw BenchError("the file can’t be chosen in the panel")
        }

        private func until<Value>(_ what: String, _ seconds: Int, _ look: () -> Value?) async throws -> Value {
            for _ in 0..<seconds * 10 {
                if let found = look() { return found }
                try await Task.sleep(for: .milliseconds(100))
            }
            throw BenchError("\(what) didn’t come within \(seconds) seconds")
        }
    }
}
