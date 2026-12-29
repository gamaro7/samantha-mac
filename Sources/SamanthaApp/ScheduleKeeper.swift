import Foundation
import SamanthaCore
import SamanthaSession

@MainActor @Observable
package final class ScheduleKeeper {
    package let schedule: Schedule
    let alerts: Alerts
    private(set) var entries: [Entry] = []
    private(set) var isDamaged = false
    @ObservationIgnored private var changes: [Schedule.Change] = []
    @ObservationIgnored private var ringing: Set<Int> = []

    init(_ schedule: Schedule, _ alerts: Alerts) { (self.schedule, self.alerts) = (schedule, alerts) }

    func start() {
        Task {
            await alerts.recheck()
            for await entries in schedule.updates { await show(entries) }
        }
    }

    private func show(_ entries: [Entry]) async {
        (self.entries, isDamaged) = (entries, await schedule.isDamaged)
        await alerts.plan(entries)
    }

    func next(after now: Date = .now) -> (entry: Entry, at: Date)? {
        entries.compactMap { entry in entry.next(after: now).flatMap { $0 > now ? (entry, $0) : nil } }.min { ($0.1, $0.0.id) < ($1.1, $1.0.id) }
    }

    func follow(_ reminders: [Due]) {
        let now = Set(reminders.map(\.id)), answered = ringing.subtracting(now)
        guard now != ringing else { return }
        ringing = now
        Task { await alerts.ring(reminders, answered: answered) }
    }

    func add(_ change: Schedule.Change, isFirst: Bool) -> Pill {
        changes = (isFirst ? [] : changes) + [change]
        return Pill(changes: changes)
    }

    func save(_ draft: EntryDraft) async throws -> Entry {
        let maySend = draft.maySend ? draft.sending : nil, name = draft.errand == .act ? draft.name : ""
        guard let timing = draft.timing() else { throw Problem("Choose a day first.") }
        guard let old = draft.entry else {
            if draft.errand == .remind { alerts.askOnce() }
            return try await schedule.add(draft.errand, draft.text, name: name, timing, maySend: maySend)
        }
        return try await schedule.change(old.id) { entry in
            if entry.text != draft.text { entry.said = draft.text }
            (entry.errand, entry.text, entry.name, entry.timing, entry.maySend) = (draft.errand, draft.text, name, timing, maySend)
        }
    }

    func undo() async throws { try await schedule.undo(changes) }
}
