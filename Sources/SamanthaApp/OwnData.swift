import Foundation
import SamanthaCore
import SamanthaSession
import SamanthaSpeech
import ServiceManagement

extension Date {
    var day: String { formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) }
}

package struct OwnData: Sendable {
    package let folder: URL

    package init(folder: URL) { self.folder = folder }

    var profiles: URL { folder.appending(path: "Profiles", directoryHint: .isDirectory) }
    var history: URL { folder.appending(path: "History", directoryHint: .isDirectory) }
    var memories: URL { folder.appending(path: "Memories.json") }
    var lessons: URL { folder.appending(path: "Lessons.json") }
    var goal: URL { Lessons.goalFile(beside: lessons) }
    var schedule: URL { folder.appending(path: "Schedule.json") }
    var devices: URL { folder.appending(path: "Devices.json") }
    var passwordOfTheChipAlone: URL { folder.appending(path: "MacPassword") }
    var stores: [String] { [profiles, history, memories, lessons, goal, schedule].map(\.lastPathComponent) }
    private var caches: [URL] {
        [Bundle.main.bundleIdentifier, VoiceHelper.executable].compactMap { $0 }.map { URL.cachesDirectory.appending(path: $0, directoryHint: .isDirectory) }
    }

    @MainActor
    func deleteAll() async throws {
        if SMAppService.mainApp.status == .enabled { try? await SMAppService.mainApp.unregister() }
        if let domain = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: domain) }
        for place in [folder] + caches where FileManager.default.fileExists(atPath: place.path(percentEncoded: false)) { try FileManager.default.removeItem(at: place) }
    }
}
