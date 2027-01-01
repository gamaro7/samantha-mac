import AppKit
import SamanthaBrain
import SamanthaCore
import SamanthaRemote
import SamanthaSession
import SamanthaTesting
import SwiftUI
import Testing

@testable import SamanthaApp

private let builtIn = BuiltInProfiles.folder

@MainActor private final class TestMac {
    let own = OwnData.temporary, settings = MemorySettings(), keys: SavedKeys

    init() {
        keys = SavedKeys(settings: settings, folder: own.folder, sealer: Sealer(file: own.folder.appending(path: "Seal"), chip: .software))
        try? OwnFile.makeFolder(own.folder)
    }
    deinit { try? FileManager.default.removeItem(at: own.folder) }

    var keeper: BackupKeeper { BackupKeeper(own, keys, OpenAtLogin()) }
    var everything: Backup { get throws { try own.gathered(into: keys.gathered(withKeys: true, opensAtLogin: false)) } }
    var asMac: Backup.Mac { get throws { Backup.Mac(backup: try everything, connected: keys.connected) } }

    func fill(at now: Date = .now) async throws {
        let preferences = Preferences(settings)
        preferences.values.historyDays = 365
        (preferences.values.isRemoteOn, preferences.values.rules.mayRunCommands, preferences.values.rules.neverSeen) = (true, true, ["com.apple.Notes"])
        settings.set("nova", forKey: "profile")
        settings.set(250_000, forKey: "dailyLimit")
        settings.set(try JSONEncoder().encode(Connection(.deepSeek)), forKey: "connection")
        settings.set(try JSONEncoder().encode(LocalModel(name: "qwen3.5:9b", context: 40_000)), forKey: "local-model")
        let haiku = CloudModel(id: "claude-haiku-5-5", name: "Haiku 5.5", levels: ["low"], alwaysThinks: false)
        settings.set(try JSONEncoder().encode(["claude": haiku]), forKey: "cloud-models")
        settings.set(try JSONEncoder().encode(["claudePlan": Lineup(haiku)]), forKey: "lineups")
        try keys.save("deep-key", for: Connection(.deepSeek))
        try keys.save("open-key", for: Connection(.openAI))
        var store = try ProfileStore(builtIn: builtIn, own: own.profiles), nova = store.copy(of: store.profiles[0])
        (nova.id, nova.name) = ("nova", "Nova")
        try store.save(nova)
        let history = History(folder: own.history), recall = Recall(file: own.memories), lessons = Lessons(file: own.lessons)
        for day in 0..<40 {
            for (kind, text) in [(Moment.Kind.you, "Order my usual coffee"), (.failed, "Pressed Order"), (.reply, "It’s on its way")] {
                let moment = Moment(kind, text, detail: "Step \(day)", at: now.addingTimeInterval(-86_400 * Double(day) - 60))
                try await history.add(moment)
                if day < 3 { await recall.add(moment) }
            }
        }
        let week = now.addingTimeInterval(-7 * 86_400)..<now
        await history.setAside(history.troubles(in: week).first?.id, in: week)
        await lessons.teach(when: "my list", how: "the Shopping note in Notes")
        await lessons.learn(from: "order a coffee", steps: ["Opened Safari", "Pressed Order"])
        await lessons.keep(goal: "Book a table", left: "Choose the time")
        let schedule = Schedule(file: own.schedule)
        try await schedule.add(.remind, "Stretch", Timing(from: .now.addingTimeInterval(-90 * 86_400 + 3_600), .daily))
        try await schedule.add(.act, "Tell Amy which evenings I’m free", name: "Plans with Amy", Timing(from: .now.addingTimeInterval(-3_600), .weekly, on: [.fri]), maySend: Sending(people: ["Amy"], app: "Messages"))
    }

    func finish() throws -> Changeover.Note? { try BackupKeeper.finish(own, settings) {} }

    func move(to other: TestMac, password: String?, allowing: Set<Backup.Freedom> = []) async throws {
        let place = own.folder.appending(path: "moved.samantha"), from = keeper, to = other.keeper
        await from.export(to: place, password: password)
        #expect(from.exportProblem == nil && from.last?.place == place)
        await to.open(place)
        if let password { #expect(to.found?.contents == nil); #expect(await to.unlock(with: password) == nil) }
        #expect(to.importProblem == nil && to.found?.contents != nil)
        await to.replace(allowing: allowing)
        #expect(to.importProblem == nil && to.found == nil)
        #expect(try other.finish()?.isUndo == false)
    }
}

@MainActor @Suite struct BackupTests {
    private static let password = BackupPassword.suggested()
    private static let everyFreedom: Set<Backup.Freedom> = [.routines, .sending(Sending(people: ["Amy"], app: "Messages")), .commands, .remote]

    @Test func everythingArrivesOnAnotherMacAndTwiceIsTheSameAsOnce() async throws {
        let old = TestMac(), new = TestMac()
        try await old.fill()
        try await new.fill(at: .now.addingTimeInterval(-3_600))
        for round in 1...2 {
            try await old.move(to: new, password: Self.password, allowing: Self.everyFreedom)
            var came = try new.everything, left = try old.everything
            #expect(Set(came.schedule.map(\.id)).count == left.schedule.count && came.schedule.allSatisfy(\.isOn), "round \(round)")
            #expect(came.values == left.values, "round \(round)")
            #expect(came.history.lines.count == 120 && came.keys == ["deepSeek": "deep-key", "openAI": "open-key"], "round \(round)")
            (came.preferences, left.preferences) = (nil, nil)
            #expect(came.schedule.map(\.text) == left.schedule.map(\.text) && came.schedule.map(\.maySend) == left.schedule.map(\.maySend))
            (came.schedule, left.schedule) = ([], [])
            #expect(came == left, "round \(round)")
        }
        #expect(Preferences(new.settings).values.historyDays == 365)
        #expect(try ProfileStore(builtIn: builtIn, own: new.own.profiles)["nova"]?.name == "Nova")
        #expect(await History(folder: new.own.history).days().flatMap(\.moments).count == 120)
        #expect(await Recall(file: new.own.memories).hasWaiting)
        #expect(await Lessons(file: new.own.lessons).all.count == 2)
        #expect(await Lessons(file: new.own.lessons).goal?.goal == "Book a table")
        #expect(await Schedule(file: new.own.schedule).entries.count == 2)
        #expect(new.keeper.undoable != nil)
    }

    @Test func undoBringsBackWhatWasThereWithItsKeys() async throws {
        let old = TestMac(), new = TestMac()
        try await old.fill()
        try new.keys.save("mine", for: Connection(.venice))
        await Lessons(file: new.own.lessons).teach(when: "my bank", how: "the app, not the website")
        let before = try new.everything
        try await old.move(to: new, password: Self.password)
        #expect(try new.everything != before && new.keys.key(for: Connection(.venice)) == nil)
        let keeper = new.keeper
        await keeper.undo()
        #expect(keeper.undoProblem == nil)
        #expect(try new.finish()?.isUndo == true && new.everything == before && new.keys.key(for: Connection(.venice)) == "mine")
        #expect(new.keeper.undoable == nil)
    }

    @Test func aMacThatCannotRestartKeepsWhatItHasAndItsUndo() async throws {
        let old = TestMac(), new = TestMac()
        try await old.fill()
        let place = old.own.folder.appending(path: "moved.samantha")
        await old.keeper.export(to: place, password: nil)
        let before = try new.everything, stuck = new.keeper
        stuck.restart = { throw Problem("It didn’t open.") }
        await stuck.open(place)
        await stuck.replace(allowing: [])
        #expect(stuck.importProblem == "It didn’t open. Nothing was changed.")
        #expect(try new.finish() == nil && new.everything == before)
        try await old.move(to: new, password: nil)
        let after = try new.everything, again = new.keeper
        again.restart = { throw Problem("It didn’t open.") }
        await again.undo()
        #expect(again.undoProblem == "It didn’t open.")
        #expect(try new.finish() == nil && new.everything == after && new.keeper.undoable != nil)
        await new.keeper.undo()
        #expect(try new.finish()?.isUndo == true && new.everything == before)
    }

    @Test func keysGoOnlyIntoAFileWithAPasswordAndTheirsStayWithoutThem() async throws {
        let old = TestMac(), new = TestMac(), place = old.own.folder.appending(path: "open.samantha")
        try await old.fill()
        try new.keys.save("mine", for: Connection(.deepSeek))
        await old.keeper.export(to: place, password: nil)
        let contents = try Backup.read(BackupFile(Data(contentsOf: place), for: Updates.current).open())
        #expect(contents.keys == nil && contents.keyNames.isEmpty)
        #expect(try !contents.written().contains(Data("deep-key".utf8)))
        try await old.move(to: new, password: nil)
        #expect(new.keys.key(for: Connection(.deepSeek)) == "mine" && new.keys.key(for: Connection(.openAI)) == nil)
        #expect(try new.everything.connection == Connection(.deepSeek))
    }

    @Test func whatLetsHerDoMoreStartsOff() async throws {
        let old = TestMac(), new = TestMac(), amy = Sending(people: ["Amy"], app: "Messages")
        try await old.fill()
        let backup = try old.everything, fresh = try new.asMac
        #expect(backup.freedoms(beyond: fresh.backup) == [.routines, .sending(amy), .commands, .remote])
        let off = backup.fitted(to: fresh)
        #expect(!off.values.rules.mayRunCommands && !off.values.isRemoteOn && off.activeRoutines.isEmpty && off.schedule.allSatisfy { $0.maySend == nil })
        #expect(off.schedule.first { $0.errand == .remind }?.isOn == true && off.connection == backup.connection)
        for freedom in Self.everyFreedom {
            let one = backup.fitted(to: fresh, allowing: [freedom])
            #expect(one.values.rules.mayRunCommands == (freedom == .commands) && one.values.isRemoteOn == (freedom == .remote))
            #expect(one.activeRoutines.isEmpty == (freedom != .routines) && one.schedule.contains { $0.maySend == amy } == (freedom == .sending(amy)))
        }
        let same = try old.asMac
        #expect(backup.freedoms(beyond: same.backup) == [.routines])
        let back = backup.fitted(to: same)
        #expect(back.values == backup.values && back.schedule.contains { $0.maySend == amy } && back.activeRoutines.isEmpty)
    }

    @Test func aStricterMacStaysAsStrictUntilAsked() throws {
        let mac = TestMac(), strict = Preferences(mac.settings)
        (strict.values.rules.asksEveryTime, strict.values.rules.onlyApp, strict.values.rules.neverSeen) = (true, "Notes", ["com.apple.mail"])
        var loose = Backup()
        loose.values.rules.neverSeen = ["com.apple.Photos"]
        let here = try mac.asMac
        #expect(loose.freedoms(beyond: here.backup) == [.fewerQuestions, .moreApps])
        let off = loose.fitted(to: here).values.rules, on = loose.fitted(to: here, allowing: [.fewerQuestions, .moreApps]).values.rules
        #expect(off.asksEveryTime && off.onlyApp == "Notes" && !on.asksEveryTime && on.onlyApp == nil)
        #expect(off.neverSeen == ["com.apple.mail", "com.apple.Photos"] && on.neverSeen == off.neverSeen)
    }

    @Test func anAIThisMacCannotUseIsNotReplacedByAnother() throws {
        let mac = try TestMac().asMac, studio = LocalModel(server: URL(string: "http://studio.local:11434/v1")!, name: "qwen3.5:9b", context: 40_000)
        func fitted(_ connection: Connection, keys: [String: String]? = nil, connected: Set<Connection.Provider> = [], allowing: Set<Backup.Freedom> = []) -> Connection? {
            Backup(connection: connection, keys: keys).fitted(to: .init(backup: mac.backup, connected: connected), allowing: allowing).connection
        }
        #expect(fitted(Connection(.claudePlan)) == nil && fitted(Connection(.claudePlan), keys: [:], connected: [.claudePlan]) == Connection(.claudePlan))
        #expect(fitted(Connection(.openAI)) == nil && fitted(Connection(.openAI), keys: ["openAI": "key"]) != nil && fitted(Connection(.openAI), connected: [.openAI]) != nil)
        #expect(fitted(Connection(.openAI), keys: [:], connected: [.openAI]) == nil)
        #expect(fitted(Connection(.local, local: studio)) == nil && fitted(Connection(.local, local: studio), allowing: [.otherAI])?.local == studio)
        #expect(fitted(Connection(.local, local: LocalModel(name: "qwen3.5:9b", context: 40_000))) != nil)
        #expect(fitted(Connection(.local, local: LocalModel(name: "glm:cloud", context: 40_000))) == nil)
        #expect(Backup(connection: Connection(.local, local: studio)).freedoms(beyond: Backup(connection: Connection(.local, local: studio))).isEmpty)
    }

    @Test func anOldBackupRingsNothingAndSaysWhatStaysOut() async throws {
        let now = Date.now, mac = TestMac(), schedule = Schedule(file: mac.own.schedule, date: { now.addingTimeInterval(-26 * 86_400) })
        try await schedule.add(.remind, "Call Amy", Timing(from: now.addingTimeInterval(-86_400)))
        try await schedule.add(.remind, "Stretch", Timing(from: .now.addingTimeInterval(-90 * 86_400 + 3_600), .daily))
        for day in 0..<30 { try await History(folder: mac.own.history).add(Moment(.you, "Hello", at: now.addingTimeInterval(-86_400 * Double(26 + day)))) }
        let backup = try mac.everything, fitted = backup.fitted(to: try TestMac().asMac, at: now)
        #expect(fitted.schedule.map(\.text) == ["Stretch"] && fitted.schedule.allSatisfy { $0.next(after: now) != nil })
        #expect(backup.days().count == 30 && fitted.days().count == 4)
        #expect(backup.leftOut(by: fitted) == ["History is kept for a month, so older days are left out.", "Call Amy is left out, as its time has passed."])
        #expect(backup.leftOut(by: backup).isEmpty)
    }

    @Test func aPausedRoutineWithOneTimeAheadCanBeTurnedOnAgain() async throws {
        let mac = TestMac()
        try await Schedule(file: mac.own.schedule).add(.act, "Empty the Trash", Timing(from: .now.addingTimeInterval(3 * 86_400)))
        let entry = try #require(try mac.everything.fitted(to: try TestMac().asMac).schedule.first)
        #expect(!entry.isOn && !entry.isOver(at: .now) && entry.planned() == "Paused")
        #expect(ScheduleGroup.all([entry], due: [], at: .now).map(\.title) == ["Paused"])
    }

    @Test func aFileThatCannotBeReadStopsTheExportButNotAnImport() async throws {
        let old = TestMac(), broken = TestMac(), place = broken.own.folder.appending(path: "never.samantha")
        try await old.fill()
        try OwnFile.save(Data("{".utf8), to: broken.own.schedule)
        let keeper = broken.keeper
        await keeper.startExport()
        #expect(keeper.going == nil && keeper.exportProblem == "Schedule.json can’t be read, so it can’t go in a backup.")
        await keeper.export(to: place, password: nil)
        #expect(!FileManager.default.fileExists(atPath: place.path(percentEncoded: false)) && keeper.last == nil)
        try await old.move(to: broken, password: nil)
        #expect(await Schedule(file: broken.own.schedule).entries.count == 2)
    }

    @Test func filesThatAreNotBackupsAndWrongPasswordsSaySo() async throws {
        let mac = TestMac(), place = mac.own.folder.appending(path: "some.samantha"), keeper = mac.keeper
        try OwnFile.save(Data("Hello".utf8), to: place)
        await keeper.open(place)
        #expect(keeper.importProblem == "This isn’t a Samantha backup." && keeper.found == nil && !keeper.isTooNew)
        try BackupFile.made(of: Backup().written(), version: "99.0.0", password: nil).write(to: place)
        await keeper.open(place)
        #expect(keeper.isTooNew && keeper.found == nil)
        try BackupFile.made(of: Data("{\"schedule\":3}".utf8), version: Updates.current, password: nil).write(to: place)
        await keeper.open(place)
        #expect(keeper.importProblem == "This backup is damaged, so nothing was changed.")
        await keeper.export(to: place, password: Self.password)
        await keeper.open(place)
        #expect(await keeper.unlock(with: Self.password.uppercased()) == "That isn’t this backup’s password." && keeper.found?.contents == nil && keeper.importedBefore == nil)
        #expect(await keeper.unlock(with: Self.password) == nil && keeper.found?.contents != nil)
    }

    @Test func aBackupImportedBeforeIsRecognised() async throws {
        let mac = TestMac(), place = mac.own.folder.appending(path: "some.samantha")
        await mac.keeper.export(to: place, password: nil)
        for isKnown in [false, true] {
            let keeper = mac.keeper
            await keeper.open(place)
            #expect(keeper.found?.contents != nil && (keeper.importedBefore != nil) == isKnown)
            await keeper.replace(allowing: [])
            _ = try mac.finish()
        }
    }

    @Test func clearingAlsoClearsWhatAnImportKept() async throws {
        let old = TestMac(), new = TestMac()
        try await old.fill()
        try await new.fill()
        try await old.move(to: new, password: nil)
        let keeper = new.keeper
        for store in [new.own.history, new.own.memories, new.own.lessons] {
            try keeper.forgetReplaced(store)
            try FileManager.default.removeItem(at: store)
        }
        await keeper.undo()
        _ = try new.finish()
        let after = try new.everything
        #expect(after.history.lines.isEmpty && after.memories.waiting.isEmpty && after.lessons.isEmpty && after.schedule.count == 2)
    }

    @Test func everySettingAndFileIsInOrStaysOnPurpose() throws {
        let sources = URL(filePath: #filePath).appending(path: "../../../Sources").standardizedFileURL
        let code = try ["SamanthaApp", "SamanthaBrain", "SamanthaSession", "SamanthaSpeech", "SamanthaControl", "SamanthaRemote", "SamanthaCore", "SamanthaUpdate"].flatMap { target in
            try FileManager.default.contentsOfDirectory(at: sources.appending(path: target), includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }.map { try String(contentsOf: $0, encoding: .utf8) }
        }.joined()
        let names = Set(code.matches(of: try Regex(#"(?:forKey: |[a-z]+Key = )"([a-z][A-Za-z-]+)"#, as: (Substring, Substring).self)).map { String($0.1) }), accounts = Set(Connection.Provider.allCases.map { Connection($0).keyAccount })
        let settingsThatStay: Set = [
            "asked", "checkedForUpdates", "greeted", "isMuted", "isSetUp", "setupStep", "spentDay", "spentTokens", "knows-plan", "lastBackup", "importedBackups", "follows", "claude-plan", "grok-plan", "chatgpt-plan", "local-api-key",
        ]
        #expect(names.count > 12 && names.union(accounts) == Set(OwnData.settings).union(settingsThatStay), "\(names.union(accounts).symmetricDifference(Set(OwnData.settings).union(settingsThatStay)))")
        let files = Set(code.matches(of: try Regex(#"(?:folder|root|Directory|deletingLastPathComponent\(\))\.appending\(path: "([A-Z][A-Za-z .]+)""#, as: (Substring, Substring).self)).map { String($0.1) })
        let filesThatStay: Set = ["Models", "Seal", "Devices.json", "MacPassword", "ChatGPT plan", "Grok Build", "Samantha", "Applications"], within: Set = ["SetAside.json"]
        #expect(files.isSuperset(of: OwnData.temporary.stores) && files.subtracting(OwnData.temporary.stores).subtracting(within).isSubset(of: filesThatStay), "\(files.sorted())")
    }

    @Test func herOwnStepsAndADevicePressNothingOnTheBackupScreens() throws {
        let model = AppModel(try ProfileStore(builtIn: builtIn), Preferences(MemorySettings()), own: .temporary), free: Set = ["Cancel", "Show in Finder", "Update"]
        func controls(_ element: Any, _ found: inout [(role: String, label: String)]) {
            guard let element = element as? any NSAccessibilityProtocol else { return }
            if let role = element.accessibilityRole(), [.button, .checkBox, .textField, .popUpButton].contains(role) || element.accessibilitySubrole() == .switch {
                found.append((role.rawValue, [element.accessibilityTitle(), element.accessibilityLabel(), element.accessibilityPlaceholderValue(), element.accessibilityHelp()].compactMap(\.self).first { !$0.isEmpty } ?? ""))
            }
            for child in element.accessibilityChildren() ?? [] { controls(child, &found) }
        }
        var total = 0
        for (name, view) in Pictures.backups(model) {
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.layoutIfNeeded()
            RunLoop.main.run(until: .now.addingTimeInterval(0.2))
            var found: [(role: String, label: String)] = []
            controls(window, &found)
            total += found.count
            #expect(found.contains { !free.contains($0.label) }, "\(name) has no controls to read")
            for control in found where !free.contains(control.label) && !control.label.isEmpty {
                var context = ActionContext(.ai, said: "Back up my data", app: "Samantha")
                (context.isOwn, context.window, context.target) = (true, "Samantha Settings", .init(control.role == "AXCheckBox" ? "switch" : "button", control.label, isWeb: false))
                for place in [UserRequest.Place.mac, .phone] {
                    context.place = place
                    guard case .refuse = SafetyGate().decide(.press(control: 1), context) else { Issue.record("\(name): \(control) isn’t refused"); continue }
                }
            }
            window.close()
        }
        #expect(total > 20)
    }

    @Test func theSheetsStayOutOfPicturesAndNeverKeepHerFromQuitting() throws {
        let model = AppModel(try ProfileStore(builtIn: builtIn), Preferences(MemorySettings()), own: .temporary), sheets = Pictures.backups(model).filter { !$0.name.hasPrefix("pane") }
        #expect(sheets.count == 5)
        for (name, view) in sheets {
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.layoutIfNeeded()
            #expect(window.sharingType == .none && !window.preventsApplicationTerminationWhenModal, "\(name)")
            window.close()
        }
    }

    @Test func whatIsSaidAboutEachFreedomNamesTheBackup() async throws {
        let mac = TestMac()
        try await mac.fill()
        var backup = try mac.everything
        backup.connection = Connection(.local, local: LocalModel(server: URL(string: "http://studio.local:11434/v1")!, name: "qwen3.5:9b"))
        var strict = Backup()
        (strict.values.rules.asksEveryTime, strict.values.rules.onlyApp) = (true, "Notes")
        let all = backup.freedoms(beyond: strict), profile = try #require(Preferences(MemorySettings()).values.hasFace ? ProfileStore(builtIn: builtIn).profiles.first : nil)
        #expect(all.count == 7)
        for freedom in all {
            let words = backup.words(for: freedom, profile.pronouns, now: strict)
            #expect(words.spoken.contains("backup") && !words.title.isEmpty && words.about.hasSuffix("."), "\(words)")
        }
        #expect(backup.words(for: .routines, profile.pronouns, now: strict).about == "Plans with Amy. Off, it comes back paused.")
    }
}
