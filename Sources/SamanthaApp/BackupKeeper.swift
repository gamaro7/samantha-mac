import AppKit
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import UniformTypeIdentifiers

@MainActor @Observable
final class BackupKeeper {
    struct Last: Codable, Equatable { let at: Date, place: URL }

    struct Found: Identifiable {
        let file: BackupFile
        var contents: Backup?, mac: Backup.Mac?
        var id: UUID { file.cover.id }
    }

    static let type = UTType(filenameExtension: BackupFile.ending) ?? .data
    private static let lastKey = "lastBackup", importedKey = "importedBackups"

    var last: Last?
    var undoable: Changeover.Note?
    private(set) var isBusy = false
    var going: Backup?
    var found: Found?
    var importProblem: String?
    private(set) var exportProblem: String?
    private(set) var undoProblem: String?
    var isTooNew = false

    @ObservationIgnored var restart: () async throws -> Void = {}
    private let own: OwnData, keys: SavedKeys, login: OpenAtLogin

    init(_ own: OwnData, _ keys: SavedKeys, _ login: OpenAtLogin) {
        (self.own, self.keys, self.login) = (own, keys, login)
        last = keys.settings.data(forKey: Self.lastKey).flatMap { try? JSONDecoder().decode(Last.self, from: $0) }
        undoable = own.changeover.kept().first
    }

    static func finish(_ own: OwnData, _ settings: UserDefaults, afterTheLast wait: () throws -> Void) throws -> Changeover.Note? {
        let changeover = own.changeover
        if changeover.isWaiting { try wait() }
        guard let note = try changeover.finish(settings) else { return nil }
        if !note.isUndo { settings.set(imported(in: settings).merging([note.backup.uuidString: note.at]) { $1 }, forKey: importedKey) }
        return note
    }

    static func waitForTheLast() throws {
        let last = pid_t(UserDefaults.standard.integer(forKey: Updates.followsKey))
        guard last > 0, let app = NSRunningApplication(processIdentifier: last), app.bundleIdentifier == Bundle.main.bundleIdentifier else { return }
        func hasEnded(within seconds: Int) -> Bool {
            for _ in 0..<seconds * 20 {
                if kill(last, 0) != 0 { return true }
                usleep(50_000)
            }
            return false
        }
        if hasEnded(within: 15) { return }
        app.forceTerminate()
        guard hasEnded(within: 5) else { throw Problem("Samantha is still open from before.") }
    }

    private static func imported(in settings: UserDefaults) -> [String: Date] { settings.object(forKey: importedKey) as? [String: Date] ?? [:] }

    var importedBefore: Date? { found.flatMap { Self.imported(in: keys.settings)[$0.id.uuidString] } }

    func forgetOld() {
        do { try own.changeover.forgetOld() } catch { log.error("An old copy stayed: \(error.explained, privacy: .public)") }
        undoable = own.changeover.kept().first
    }

    func forgetReplaced(_ store: URL) throws { try own.changeover.forget(store.lastPathComponent) }

    func startExport() async {
        await working {
            do { (going, exportProblem) = (try await Self.gathered(own, into: settings(withKeys: true)), nil) } catch { exportProblem = Self.why(error) }
        }
    }

    func export(to place: URL, password: String?) async {
        await working {
            do {
                try await Self.save(own, settings(withKeys: password != nil), password, to: place)
                let last = Last(at: .now, place: place)
                (self.last, exportProblem) = (last, nil)
                keys.settings.set(try JSONEncoder().encode(last), forKey: Self.lastKey)
            } catch { exportProblem = Self.why(error) }
        }
    }

    func showLast() {
        guard let last else { return }
        guard FileManager.default.fileExists(atPath: last.place.path(percentEncoded: false)) else { return exportProblem = "The last backup isn’t where it was saved." }
        NSWorkspace.shared.activateFileViewerSelecting([last.place])
    }

    func open(_ place: URL) async {
        await working {
            (found, importProblem, isTooNew) = (nil, nil, false)
            do {
                let file = try await Self.load(place)
                if file.cover.isLocked { found = Found(file: file) } else { try await show(file, with: nil) }
            } catch { (importProblem, isTooNew) = (Self.why(error), error as? BackupFile.Problem == .newer) }
        }
    }

    func unlock(with password: String) async -> String? {
        guard let file = found?.file else { return nil }
        return await working {
            do {
                try await show(file, with: password)
                return nil
            } catch { return Self.why(error) }
        }
    }

    private func show(_ file: BackupFile, with password: String?) async throws {
        found = Found(file: file, contents: try await Self.contents(of: file, password), mac: await mac())
    }

    private func mac() async -> Backup.Mac { await Self.mac(own, settings(withKeys: true), keys.connected) }

    private func settings(withKeys: Bool) -> Backup { keys.gathered(withKeys: withKeys, opensAtLogin: login.isOn) }

    func replace(allowing allowed: Set<Backup.Freedom>) async {
        guard let found, let new = found.contents else { return }
        await working {
            do {
                let now = Date.now, fitted = new.fitted(to: await mac(), allowing: allowed, at: now)
                let again = fitted.connection == nil ? new.connection?.provider.maker : nil
                let note = Changeover.Note(backup: found.id, made: found.file.cover.made, at: now, connectAgain: again, opensAtLogin: new.opensAtLogin == login.isOn ? nil : new.opensAtLogin)
                try await Self.prepare(own, fitted, note, settings: keys.stored(fitted))
                try await leave()
            } catch { importProblem = "\(Self.why(error)) Nothing was changed." }
            self.found = nil
        }
    }

    func undo() async {
        guard let undoable else { return }
        await working {
            do {
                try own.changeover.undo(undoable)
                try await leave()
            } catch { undoProblem = Self.why(error) }
        }
    }

    private func leave() async throws {
        do { try await restart() } catch {
            try own.changeover.takeBack()
            throw error
        }
    }

    private func working<Value>(_ work: () async -> Value) async -> Value {
        isBusy = true
        defer { isBusy = false }
        return await work()
    }

    private static func why(_ error: any Error) -> String {
        (error as? CocoaError)?.code == .fileWriteOutOfSpace || (error as? POSIXError)?.code == .ENOSPC ? "Not enough free space." : error.explained
    }

    @concurrent private static func gathered(_ own: OwnData, into settings: Backup) async throws -> Backup { try own.gathered(into: settings) }

    @concurrent private static func mac(_ own: OwnData, _ settings: Backup, _ connected: Set<Connection.Provider>) async -> Backup.Mac {
        Backup.Mac(backup: (try? own.gathered(into: settings) { _ in }) ?? settings, connected: connected)
    }

    @concurrent private static func save(_ own: OwnData, _ settings: Backup, _ password: String?, to place: URL) async throws {
        let file = try BackupFile.made(of: own.gathered(into: settings).written(), version: Updates.current, password: password)
        try file.write(to: place, options: .atomic)
        guard try Data(contentsOf: place) == file else { throw Problem("The file isn’t the same after saving. Save it somewhere else.") }
    }

    @concurrent private static func load(_ place: URL) async throws -> BackupFile {
        let isOpen = place.startAccessingSecurityScopedResource()
        defer { if isOpen { place.stopAccessingSecurityScopedResource() } }
        guard let size = try place.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= BackupFile.mostBytes else { throw BackupFile.Problem.notABackup }
        return try BackupFile(Data(contentsOf: place), for: Updates.current)
    }

    @concurrent private static func contents(of file: BackupFile, _ password: String?) async throws -> Backup { try Backup.read(file.open(with: password)) }

    @concurrent private static func prepare(_ own: OwnData, _ backup: Backup, _ note: Changeover.Note, settings: [String: any Sendable]) async throws {
        try own.changeover.prepare(note, settings: settings) { try OwnData(folder: $0).write(backup) }
    }
}

extension Connection.Provider {
    var maker: String { plan?.rawValue ?? (self == .local ? "your own model" : name) }
}
