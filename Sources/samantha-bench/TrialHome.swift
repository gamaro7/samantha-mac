import AppKit
import SamanthaApp
import SamanthaBrain
import SamanthaCore

struct TrialHome {
    static let identifier = "app.samantha.bench"

    let home: URL, data: URL, settings: UserDefaults

    init(in folder: URL) throws {
        guard let settings = Bundle.main.bundleIdentifier == Self.identifier ? .standard : UserDefaults(suiteName: Self.identifier) else { throw BenchError("no settings for \(Self.identifier)") }
        self.settings = settings
        home = folder.appending(path: "home")
        data = home.appending(path: "Library/Application Support/Samantha")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: data.appending(path: "Models"), withDestinationURL: Samantha.folder.appending(path: "Models"))
    }

    func use(_ preferences: String) {
        settings.set(Data(preferences.utf8), forKey: "preferences")
        for key in ["isSetUp", "greeted"] { settings.set(true, forKey: key) }
    }

    func forgetSettings() { settings.removePersistentDomain(forName: Self.identifier) }

    private func link(_ file: URL, as name: String) throws {
        let place = home.appending(path: name)
        try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: place, withDestinationURL: file)
    }

    func use(_ connection: Connection) async throws {
        settings.set(try JSONEncoder().encode(connection), forKey: "connection")
        switch connection.provider {
        case .local: break
        case .claudePlan, .grokPlan:
            let program = try await Connections.signedIn(connection.provider).file
            try link(program, as: ".local/bin/\(program.lastPathComponent)")
            if connection.provider == .grokPlan { try link(.homeDirectory.appending(path: ".grok/auth.json"), as: ".grok/auth.json") }
        default: try SavedKeys(settings: settings, folder: data).save(try Connections.savedKey(connection.provider), for: connection)
        }
    }

    nonisolated(nonsending) func launch(_ app: URL, _ arguments: [String] = []) async throws -> NSRunningApplication {
        let how = NSWorkspace.OpenConfiguration()
        (how.environment, how.arguments) = (["CFFIXED_USER_HOME": home.path], arguments)
        (how.createsNewApplicationInstance, how.activates, how.addsToRecentItems) = (true, false, false)
        return try await NSWorkspace.shared.openApplication(at: app, configuration: how)
    }

    static func ended(_ app: NSRunningApplication, within seconds: Int) async -> Bool {
        let isOpen = { kill(app.processIdentifier, 0) == 0 }
        for _ in 0..<(seconds * 10) where isOpen() { try? await Task.sleep(for: .milliseconds(100)) }
        return !isOpen()
    }
}

extension AppModel {
    func whenReady() async throws {
        guard await !until(seconds: 240, every: .milliseconds(250), { isReady }) else { return }
        throw BenchError("she isn’t ready after 4 minutes: \(problem.map { "\($0)" } ?? "no problem told"), \(download.map { "\($0.done) of \($0.total) bytes here" } ?? "not downloading")")
    }
}
