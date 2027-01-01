import Foundation
import Testing

@testable import SamanthaCore

private final class StoppingFiles: FileManager {
    struct Stopped: Error {}
    var left: Int

    init(after steps: Int) {
        left = steps
        super.init()
    }

    private func step() throws {
        guard left > 0 else { throw Stopped() }
        left -= 1
    }

    override func moveItem(at source: URL, to place: URL) throws {
        try step()
        try super.moveItem(at: source, to: place)
    }

    override func removeItem(at place: URL) throws {
        try step()
        try super.removeItem(at: place)
    }
}

@Suite final class ChangeoverTests {
    private static let stores = ["History", "Memories.json", "Goal.json", "Schedule.json"], keys = ["preferences", "profile", "dailyLimit"]
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-changeover-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let suite = "samantha.changeover.\(UUID().uuidString)", settings: UserDefaults

    init() { settings = UserDefaults(suiteName: suite)! }

    deinit {
        try? FileManager.default.removeItem(at: folder)
        settings.removePersistentDomain(forName: suite)
        CFPreferencesAppSynchronize(suite as CFString)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
    }

    private func change(_ files: FileManager = .default) -> Changeover { Changeover(folder: folder, stores: Self.stores, keys: Self.keys, files: files) }

    private func write(_ text: String, _ path: String, in place: URL? = nil) throws { try OwnFile.save(Data(text.utf8), to: (place ?? folder).appending(path: path)) }

    private func state() -> [String: String] {
        var all: [String: String] = [:]
        for path in ["History/2026-12-29.jsonl", "History/2026-12-30.jsonl", "Memories.json", "Goal.json", "Schedule.json", "Devices.json"] {
            all[path] = (try? Data(contentsOf: folder.appending(path: path))).map { String(decoding: $0, as: UTF8.self) }
        }
        for key in Self.keys + ["isSetUp"] { all[key] = settings.object(forKey: key).map { "\($0)" } }
        return all
    }

    private func begin() throws -> [String: String] {
        for place in ["Incoming", "Incoming.part", "Replaced", "History", "Memories.json", "Goal.json", "Schedule.json"] { try? FileManager.default.removeItem(at: folder.appending(path: place)) }
        for (path, text) in [("History/2026-12-29.jsonl", "old day"), ("Memories.json", "old notes"), ("Goal.json", "old goal"), ("Devices.json", "passkeys")] { try write(text, path) }
        settings.set("old", forKey: "preferences")
        settings.set(5, forKey: "dailyLimit")
        settings.removeObject(forKey: "profile")
        settings.set(true, forKey: "isSetUp")
        return state()
    }

    private static let arrived = ["History/2026-12-30.jsonl": "new day", "Memories.json": "new notes", "Schedule.json": "new schedule", "Devices.json": "passkeys", "preferences": "new", "profile": "jarvis", "isSetUp": "1"]

    private func prepare(_ note: Changeover.Note = .init(backup: UUID(), made: .now), _ change: Changeover? = nil) throws {
        try (change ?? self.change()).prepare(note, settings: ["preferences": "new", "profile": "jarvis", "isSetUp": false]) { place in
            for (path, text) in [("History/2026-12-30.jsonl", "new day"), ("Memories.json", "new notes"), ("Schedule.json", "new schedule")] { try write(text, path, in: place) }
        }
    }

    @Test func nothingChangesBeforeTheStartAndEverythingAtIt() throws {
        let before = try begin(), note = Changeover.Note(backup: UUID(), made: Date(timeIntervalSince1970: 1_798_640_400), at: Date(timeIntervalSince1970: 1_798_700_000), connectAgain: "Claude")
        try prepare(note)
        #expect(state() == before)
        #expect(try change().finish(settings) == note)
        #expect(state() == Self.arrived)
        #expect(try change().finish(settings) == nil && state() == Self.arrived, "Once is enough")
        #expect(change().kept(now: note.at) == [note])
    }

    @Test func undoBringsBackExactlyWhatWasThereOneImportAtATime() throws {
        let before = try begin(), start = Date.now
        try prepare(.init(backup: UUID(), made: start, at: start, opensAtLogin: true))
        _ = try change().finish(settings)
        try write("learned since", "Memories.json")
        let between = state()
        try prepare(.init(backup: UUID(), made: start, at: start.addingTimeInterval(60)))
        _ = try change().finish(settings)
        #expect(state() == Self.arrived)
        try change().undo(#require(change().kept().first))
        #expect(state() == Self.arrived)
        #expect(try change().finish(settings)?.isUndo == true && state() == between)
        try change().undo(#require(change().kept().first))
        #expect(try change().finish(settings)?.opensAtLogin == false && state() == before)
        #expect(change().kept().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Replaced").path).isEmpty)
    }

    @Test func aStopAtAnyStepIsFinishedAtTheNextStart() throws {
        var stops = 0
        for steps in 0... {
            let before = try begin(), note = Changeover.Note(backup: UUID(), made: .now)
            try prepare(note)
            let finished = (try? change(StoppingFiles(after: steps)).finish(settings)) != nil
            _ = try change().finish(settings)
            #expect(state() == Self.arrived, "stopped after \(steps) steps")
            try change().undo(#require(change().kept().first, "nothing kept after \(steps) steps"))
            let undone = (try? change(StoppingFiles(after: steps)).finish(settings)) != nil
            _ = try change().finish(settings)
            #expect(state() == before, "undo stopped after \(steps) steps")
            #expect(change().kept().isEmpty)
            if finished, undone { break }
            stops += 1
        }
        #expect(stops > 8)
    }

    @Test func aStopWhilePreparingOrUndoingChangesNothingOrIsUndone() throws {
        let before = try begin()
        #expect(throws: StoppingFiles.Stopped.self) { try prepare(.init(backup: UUID(), made: .now), change(StoppingFiles(after: 0))) }
        #expect(try change().finish(settings) == nil && state() == before)
        #expect(throws: CocoaError.self) { try change().prepare(.init(backup: UUID(), made: .now), settings: [:]) { _ in throw CocoaError(.fileWriteOutOfSpace) } }
        #expect(try change().finish(settings) == nil && state() == before)
        try prepare()
        try change().drop()
        #expect(try change().finish(settings) == nil && state() == before)
    }

    @Test func whatWasReplacedIsForgottenAfterAWeek() throws {
        _ = try begin()
        let note = Changeover.Note(backup: UUID(), made: .now)
        try prepare(note)
        _ = try change().finish(settings)
        let week = 7 * 86_400.0
        try change().forgetOld(now: note.at.addingTimeInterval(week - 60))
        #expect(change().kept(now: note.at.addingTimeInterval(week - 60)).count == 1 && change().kept(now: note.at.addingTimeInterval(week)).isEmpty)
        try change().forgetOld(now: note.at.addingTimeInterval(week))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Replaced").path).isEmpty && state() == Self.arrived)
    }
}
