import AppKit
import SamanthaCore
import SamanthaSession
import Synchronization
import UserNotifications

struct Alert: Equatable, Sendable {
    let entry: Int, at: Date, words: String
    var id: String { "\(entry) \(Int(at.timeIntervalSince1970))" }

    static func entry(of id: String) -> Int? { id.split(separator: " ").first.flatMap { Int($0) } }
}

protocol AlertCenter: Sendable {
    func listen(_ answered: @escaping @Sendable (Int, ReminderAnswer) -> Void)
    func permission() async -> Alerts.Permission
    func ask() async
    func waiting() async -> [String]
    func shown() async -> [String]
    func add(_ alert: Alert, title: String, hasSound: Bool) async throws
    func remove(waiting ids: [String])
    func remove(shown ids: [String])
}

@MainActor @Observable
final class Alerts {
    enum Permission: Sendable { case notAsked, refused, allowed }

    static let name = "Notifications", why = "Shows your reminders while this Mac is locked. Without it, they wait until you unlock it."
    nonisolated static let after = 3.0
    static let most = 60

    private(set) var permission = Permission.notAsked
    @ObservationIgnored var look: () -> (title: String, hasSound: Bool) = { ("Samantha", true) }
    @ObservationIgnored private let center: (any AlertCenter)?
    @ObservationIgnored private let date: @Sendable () -> Date
    @ObservationIgnored private var entries: [Entry] = []
    @ObservationIgnored private var rung: Set<String> = []
    @ObservationIgnored private var handed: [Alert] = []
    @ObservationIgnored private var handing: Task<Void, Never>?

    init(_ center: (any AlertCenter)?, date: @escaping @Sendable () -> Date = { .now }) { (self.center, self.date) = (center, date) }

    func listen(_ answered: @escaping @Sendable (Int, ReminderAnswer) -> Void) { center?.listen(answered) }

    func recheck() async {
        guard let center else { return }
        let now = await center.permission()
        guard now != permission else { return }
        permission = now
        await hand()
    }

    func ask() {
        guard permission != .refused else { return openSystemSettings() }
        Task {
            await center?.ask()
            await recheck()
        }
    }

    func askOnce() { if permission == .notAsked { ask() } }

    func openSystemSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(Bundle.main.bundleIdentifier ?? "")")!)
    }

    func plan(_ entries: [Entry]) async {
        self.entries = entries
        await hand()
    }

    func ring(_ reminders: [Due], answered: Set<Int>) async {
        rung = Set(reminders.map { Alert(entry: $0.id, at: $0.at, words: "").id })
        guard let center else { return }
        center.remove(waiting: Array(rung))
        handed.removeAll { rung.contains($0.id) }
        guard !answered.isEmpty else { return }
        center.remove(shown: await center.shown().filter { Alert.entry(of: $0).map(answered.contains) == true })
    }

    func hand() async {
        let before = handing
        let task = Task {
            await before?.value
            await handOver()
        }
        handing = task
        await task.value
    }

    static func coming(_ entries: [Entry], after now: Date) -> [Alert] {
        entries.filter { $0.errand == .remind }.flatMap { entry in entry.coming(most, after: now).map { Alert(entry: entry.id, at: $0, words: entry.text) } }
            .sorted { ($0.at, $0.entry) < ($1.at, $1.entry) }.prefix(most).map(\.self)
    }

    private func handOver() async {
        guard let center else { return }
        let wanted = permission == .allowed ? Self.coming(entries, after: date().addingTimeInterval(-Self.after)).filter { !rung.contains($0.id) } : [], ids = Set(wanted.map(\.id))
        center.remove(waiting: await center.waiting().filter { !ids.contains($0) })
        let look = look(), known = handed
        handed = wanted
        for alert in wanted where !known.contains(alert) {
            do { try await center.add(alert, title: look.title, hasSound: look.hasSound) } catch {
                log.error("A notification couldn’t be planned: \(error.localizedDescription, privacy: .public)")
                handed.removeAll { $0 == alert }
            }
        }
    }
}

final class MacAlertCenter: NSObject, AlertCenter, UNUserNotificationCenterDelegate {
    private static let category = "reminder", done = "done", later = "later"
    private let answered = Mutex<@Sendable (Int, ReminderAnswer) -> Void>({ _, _ in })
    private var center: UNUserNotificationCenter { .current() }

    static var ofThisApp: MacAlertCenter? { Bundle.main.bundleURL.pathExtension == "app" ? MacAlertCenter() : nil }

    func listen(_ answered: @escaping @Sendable (Int, ReminderAnswer) -> Void) {
        self.answered.withLock { $0 = answered }
        center.delegate = self
        let actions = [UNNotificationAction(identifier: Self.done, title: Pill.done), UNNotificationAction(identifier: Self.later, title: Pill.later)]
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.category, actions: actions, intentIdentifiers: [])])
    }

    func permission() async -> Alerts.Permission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .refused
        default: .allowed
        }
    }

    func ask() async { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
    func waiting() async -> [String] { await center.pendingNotificationRequests().map(\.identifier) }
    func shown() async -> [String] { await center.deliveredNotifications().map(\.request.identifier) }
    func remove(waiting ids: [String]) { center.removePendingNotificationRequests(withIdentifiers: ids) }
    func remove(shown ids: [String]) { center.removeDeliveredNotifications(withIdentifiers: ids) }

    func add(_ alert: Alert, title: String, hasSound: Bool) async throws {
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.categoryIdentifier) = (title, alert.words, Self.category)
        if hasSound { content.sound = .default }
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: alert.at.addingTimeInterval(Alerts.after))
        try await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let entry = Alert.entry(of: response.notification.request.identifier) else { return }
        switch response.actionIdentifier {
        case Self.done: answered.withLock(\.self)(entry, .done)
        case Self.later: answered.withLock(\.self)(entry, .usual)
        default: break
        }
    }
}
