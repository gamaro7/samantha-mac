import Foundation
import SamanthaCore
import SamanthaTesting
import Synchronization
import Testing

@testable import SamanthaApp
@testable import SamanthaSession

final class PaperAlerts: AlertCenter {
    struct State {
        var permission = Alerts.Permission.allowed, asked = 0, refusals = 0
        var waiting: [Alert] = [], shown: [String] = [], added = 0
        var answered: @Sendable (Int, ReminderAnswer) -> Void = { _, _ in }
    }

    let state: Mutex<State>
    init(_ permission: Alerts.Permission) { state = Mutex(State(permission: permission)) }

    func read<Value: Sendable>(_ value: (State) -> Value) -> Value { state.withLock { value($0) } }
    func listen(_ answered: @escaping @Sendable (Int, ReminderAnswer) -> Void) { state.withLock { $0.answered = answered } }
    func permission() async -> Alerts.Permission { read(\.permission) }
    func ask() async { state.withLock { ($0.asked, $0.permission) = ($0.asked + 1, .allowed) } }
    func waiting() async -> [String] { read { $0.waiting.map(\.id) } }
    func shown() async -> [String] { read(\.shown) }
    func remove(waiting ids: [String]) { state.withLock { $0.waiting.removeAll { ids.contains($0.id) } } }
    func remove(shown ids: [String]) { state.withLock { $0.shown.removeAll { ids.contains($0) } } }

    func add(_ alert: Alert, title: String, hasSound: Bool) async throws {
        try state.withLock {
            guard $0.refusals == 0 else {
                $0.refusals -= 1
                throw CocoaError(.featureUnsupported)
            }
            $0.waiting.removeAll { $0.id == alert.id }
            $0.waiting.append(alert)
            $0.added += 1
        }
    }
}

private let now = Now.read("2026-12-29T14:20")

private func entry(_ id: Int, _ text: String, _ first: String, _ repeats: Timing.Repeat = .once, on days: Set<Timing.Day> = [], isRoutine: Bool = false, name: String = "", isOn: Bool = true) -> Entry {
    var entry = Entry(id: id, isRoutine ? .act : .remind, text, name: name, Timing(from: Now.read(first), repeats, on: days), from: now)
    entry.isOn = isOn
    return entry
}

@MainActor private func eventually(_ what: Comment, _ isSo: () async throws -> Bool) async rethrows {
    for _ in 0..<1_000 {
        if try await isSo() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
    Issue.record(what)
}

@MainActor @Suite struct AlertTests {
    private let amy = entry(1, "Call Amy", "2026-12-29T17:00"), plants = entry(2, "Water the plants", "2026-12-28T19:00", .daily), day = entry(3, "Tell me what’s on my calendar", "2026-12-28T09:00", .daily, isRoutine: true)

    private let time = Now("2026-12-29T14:20")

    private func made(_ permission: Alerts.Permission = .allowed) async -> (Alerts, PaperAlerts) {
        let center = PaperAlerts(permission), alerts = Alerts(center, date: time.date)
        await alerts.recheck()
        return (alerts, center)
    }

    @Test func onlyRemindersAreHandedToMacOSAheadOfTheirTimeAndTheNearestFirst() async {
        let (alerts, center) = await made()
        await alerts.plan([amy, plants, day])
        let waiting = center.read(\.waiting)
        #expect(waiting.count == Alerts.most && !waiting.contains { $0.entry == 3 })
        #expect(waiting.first == Alert(entry: 1, at: Now.read("2026-12-29T17:00"), words: "Call Amy"))
        #expect(waiting.dropFirst().prefix(2).map(\.at) == [Now.read("2026-12-29T19:00"), Now.read("2026-12-30T19:00")])
    }

    @Test func withoutThePermissionNothingIsHandedOverUntilItIsGiven() async {
        let (alerts, center) = await made(.notAsked)
        await alerts.plan([amy])
        #expect(center.read(\.waiting).isEmpty)
        alerts.askOnce()
        await eventually("It is handed over") { center.read(\.waiting).map(\.entry) == [1] }
        alerts.askOnce()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(center.read(\.asked) == 1)
        center.state.withLock { $0.permission = .refused }
        await alerts.recheck()
        #expect(center.read(\.waiting).isEmpty, "Turned off in System Settings")
    }

    @Test func whatChangesOnTheScheduleChangesTheNotification() async {
        let (alerts, center) = await made()
        await alerts.plan([amy])
        var moved = amy
        moved.timing = Timing(from: Now.read("2026-12-29T18:00"))
        await alerts.plan([moved])
        #expect(center.read(\.waiting).map(\.at) == [Now.read("2026-12-29T18:00")])
        let added = center.read(\.added)
        await alerts.hand()
        #expect(center.read(\.added) == added, "What macOS has already isn’t handed over again")
        moved.isOn = false
        await alerts.plan([moved])
        #expect(center.read(\.waiting).isEmpty)
    }

    @Test func oneThatRingsHereIsTakenBackAndLeavesOnceAnswered() async {
        let (alerts, center) = await made(), due = Due(entry: amy, at: Now.read("2026-12-29T17:00"))
        await alerts.plan([amy, plants])
        await alerts.ring([due], answered: [])
        #expect(!center.read(\.waiting).contains { $0.entry == 1 })
        time.move(to: "2026-12-29T17:00")
        await alerts.hand()
        #expect(!center.read(\.waiting).contains { $0.entry == 1 }, "It isn’t handed over again while it rings")
        center.state.withLock { $0.shown = ["1 5", "2 5"] }
        await alerts.ring([], answered: [1])
        #expect(center.read(\.shown) == ["2 5"])
    }

    @Test func aMomentAfterItsTimeItIsStillThere() async {
        let (alerts, center) = await made()
        await alerts.plan([amy])
        time.move(to: "2026-12-29T17:00")
        time.moveOn(1)
        await alerts.hand()
        #expect(center.read(\.waiting).map(\.entry) == [1], "macOS shows it if she never gets to ring")
    }

    @Test func aRefusalByMacOSIsTriedAgain() async {
        let (alerts, center) = await made()
        center.state.withLock { $0.refusals = 100 }
        await alerts.plan([amy])
        #expect(center.read(\.waiting).isEmpty)
        center.state.withLock { $0.refusals = 0 }
        await alerts.hand()
        #expect(center.read(\.waiting).map(\.entry) == [1])
    }

    @Test func theEntryIsReadFromTheNotification() {
        #expect(Alert.entry(of: Alert(entry: 12, at: now, words: "").id) == 12)
        #expect(Alert.entry(of: "something else") == nil && Alert.entry(of: "") == nil)
    }
}

@MainActor @Suite struct ScheduleWindowTests {
    @Test func whatNeedsYouIsFirstThenTheDaysAndWhatIsOverLast() {
        let entries = [
            entry(1, "Pay the rent", "2027-01-31T10:00", .monthly), entry(2, "Call Amy", "2026-12-29T17:00"), entry(3, "Look up the weather", "2026-12-30T07:30", .daily, isRoutine: true, isOn: false),
            entry(4, "Take the bread out", "2026-12-29T14:15"), entry(5, "Tell me what’s on my calendar", "2026-12-30T09:00", .weekdays, isRoutine: true, name: "My day"), entry(6, "Leave for the train", "2026-12-29T15:10"),
            entry(7, "Call the bank", "2027-01-01T11:00"), entry(8, "Old one", "2026-12-28T11:00"), entry(9, "Buy flowers", "2027-01-04T10:00"),
        ]
        let groups = ScheduleGroup.all(entries, due: [Due(entry: entries[3], at: Now.read("2026-12-29T14:15"))], at: now)
        #expect(groups.map(\.title) == ["Now", "Today", "Tomorrow", "Friday", "Later", "Over"] || groups.map(\.title) == ["Now", "Today", "Tomorrow", "Friday", "Later", "Paused", "Over"])
        #expect(groups.map { $0.rows.map(\.id) }.prefix(5) == [[4], [6, 2], [5], [7], [9, 1]])
        #expect(Set(groups.dropFirst(5).flatMap(\.rows).map(\.id)) == [3, 8])
        #expect(Set(groups.map(\.title)).count == groups.count, "Each group shows once")
        #expect(groups[1].rows.map(\.time) == ["2026-12-29T15:10", "2026-12-29T17:00"].map { Timing.shown(Now.read($0)) })
    }

    @Test func aNewOneStartsAtTheNextFullHour() {
        let draft = EntryDraft(at: now)
        #expect(draft.date == Now.read("2026-12-29T15:00") && draft.errand == .remind && draft.repeats == .once)
        #expect(!draft.isReady(at: now), "It has no words yet")
    }

    @Test func theLineBelowSaysWhenItComes() {
        var draft = EntryDraft(at: now)
        (draft.text, draft.date) = ("Call Amy", Now.read("2026-12-29T17:00"))
        #expect(draft.summary(at: now) == "Today at \(Timing.shown(draft.date)), in \(LocalTime.apart(now, draft.date))" && draft.isReady(at: now))
        draft.date = Now.read("2026-12-29T14:00")
        #expect(draft.summary(at: now) == "That time has passed" && !draft.isReady(at: now))
        draft.repeats = .daily
        #expect(draft.summary(at: now) == "Every day at \(Timing.shown(draft.date)), from tomorrow" && draft.isReady(at: now))
        draft.repeats = .weekly
        #expect(draft.summary(at: now) == "Choose a day" && !draft.isReady(at: now) && draft.timing(at: now) == nil)
        draft.days = Timing.Day.working
        #expect(draft.timing(at: now)?.repeats == .weekdays && draft.isReady(at: now))
    }

    @Test func openedAndSavedWithoutAChangeNothingMoves() {
        let inTwentyMinutes = Entry(id: 1, .remind, "Take the bread out", Timing(from: now.addingTimeInterval(1_225)))
        for old in [
            inTwentyMinutes, entry(2, "Stretch", "2026-12-28T15:30", .weekdays), entry(3, "Vitamins", "2026-12-29T08:00", .weekly, on: [.tue, .thu]), entry(4, "Pay the rent", "2026-10-31T10:00", .monthly),
        ] { #expect(EntryDraft(old, at: now).timing(at: now) == old.timing) }
        var draft = EntryDraft(entry(1, "Stretch", "2026-12-28T15:30", .weekdays), at: now)
        #expect(draft.repeats == .weekly && draft.days == Timing.Day.working)
        draft.days.insert(.sat)
        #expect(draft.timing(at: now)?.days.count == 6)
    }

    @Test func onlyARoutineThatSendsOffersToSendWithoutAsking() {
        var draft = EntryDraft(at: now)
        draft.text = "Tell Amy in Messages that I’m on my way"
        #expect(draft.sending == nil)
        draft.errand = .act
        #expect(draft.sending?.people == ["Amy"] && draft.sending?.app == "Messages")
        draft.text = "Tell me what’s on my calendar"
        #expect(draft.sending == nil)
    }
}

@MainActor @Suite struct ScheduleKeeperTests {
    private let file = FileManager.default.temporaryDirectory.appending(path: "schedule-\(UUID())/Schedule.json")

    private func made(_ center: PaperAlerts? = nil) -> ScheduleKeeper { ScheduleKeeper(Schedule(file: file, date: { now }), Alerts(center)) }

    private func draft(_ text: String, _ at: String, isRoutine: Bool = false) -> EntryDraft {
        var draft = EntryDraft(at: now)
        (draft.errand, draft.text, draft.date, draft.repeats) = (isRoutine ? .act : .remind, text, Now.read(at), .daily)
        return draft
    }

    @Test func theFirstReminderMadeHereAsksForNotificationsAndARoutineDoesNot() async throws {
        let center = PaperAlerts(.notAsked), keeper = made(center)
        await keeper.alerts.recheck()
        _ = try await keeper.save(draft("Tell me what’s on my calendar", "2026-12-30T09:00", isRoutine: true))
        try await Task.sleep(for: .milliseconds(30))
        #expect(center.read(\.asked) == 0)
        _ = try await keeper.save(draft("Call Amy", "2026-12-29T17:00"))
        await eventually("It asks") { center.read(\.asked) == 1 }
    }

    @Test func aChangeKeepsWhatItsEarlierTimesSaid() async throws {
        let keeper = made(), old = try await keeper.save(draft("Tell me what’s on my calendar", "2026-12-30T09:00", isRoutine: true))
        _ = try await keeper.schedule.change(old.id) { $0.runs = [.init(at: now, went: true, "Two meetings.")] }
        var draft = EntryDraft(try await keeper.schedule.entry(old.id), at: now)
        (draft.name, draft.text) = ("My day", "Tell me my meetings")
        let new = try await keeper.save(draft)
        #expect(new.id == old.id && new.title == "My day" && new.said == "Tell me my meetings" && new.runs.count == 1)
        draft = EntryDraft(new, at: now)
        draft.errand = .remind
        #expect(try await keeper.save(draft).name.isEmpty, "A reminder has no name of its own")
    }

    @Test func theNextOneIsTheNearestThatIsOn() async throws {
        let keeper = made()
        keeper.start()
        let later = try await keeper.save(draft("Water the plants", "2026-12-29T19:00")), first = try await keeper.save(draft("Call Amy", "2026-12-29T17:00"))
        await eventually("Both show") { keeper.entries.count == 2 }
        #expect(keeper.next(after: now)?.entry.id == first.id)
        _ = try await keeper.schedule.change(first.id) { $0.isOn = false }
        await eventually("It is off") { keeper.next(after: now)?.entry.id == later.id }
    }

    @Test func undoTakesBackAllOfOneRequest() async throws {
        let keeper = made()
        let one = try await keeper.schedule.add(.remind, "Call Amy", Timing(from: Now.read("2026-12-29T17:00"))), two = try await keeper.schedule.add(.remind, "Stretch", Timing(from: Now.read("2026-12-29T15:30")))
        let alone = keeper.add(.init(kind: .added, entry: one), isFirst: true), both = keeper.add(.init(kind: .added, entry: two), isFirst: false)
        #expect(alone.button == .undo && alone.text.text == "Call Amy")
        #expect(both.text.text == "2 added")
        try await keeper.undo()
        #expect(await keeper.schedule.entries.isEmpty)
    }

    @Test func aDamagedFileIsToldAndAnotherCanBeStarted() async throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("nonsense".utf8).write(to: file)
        let keeper = made()
        keeper.start()
        await eventually("It is told") { keeper.isDamaged }
        try await keeper.schedule.startOver()
        await eventually("It works again") { !keeper.isDamaged }
    }
}

@MainActor @Suite struct SchedulePillTests {
    private let due = Due(entry: entry(1, "Call Amy", "2026-12-29T14:20"), at: now), routine = Due(entry: entry(2, "Tell me what’s on my calendar", "2026-12-29T14:20", isRoutine: true, name: "My day"), at: now)

    @Test func aReminderComesOutAndStaysUntilItIsAnswered() throws {
        let pill = Pill(reminder: due, at: now)
        #expect(pill.text.text == "Call Amy" && pill.mustShow && !pill.leavesByItself && pill.waitsForYou)
        #expect(try #require(pill.choice) == ("In 10 minutes", "Done"))
        #expect(MenuBarIcon.Look(pill, isAwake: false, isMuted: false, at: .now) != MenuBarIcon.Look(nil), "The icon shows it")
        #expect(Pill(reminder: Due(entry: due.entry, at: now, why: "the Mac was off"), at: Now.read("2026-12-30T09:00")).text != pill.text || due.why.isEmpty)
    }

    @Test func aRoutineThatWaitsComesOutOnceAndLeavesTheIconAlone() throws {
        let pill = Pill(waiting: routine)
        #expect(pill.text.text == "My day" && pill.mustShow && pill.leavesByItself && pill.waitsForYou)
        #expect(try #require(pill.choice) == ("Skip", "Start now"))
        #expect(MenuBarIcon.Look(pill, isAwake: false, isMuted: false, at: .now) == MenuBarIcon.Look(nil))
    }

    @Test func aChangeSaysWhatCameOfItAndCanBeUndone() {
        let added = Pill(changes: [.init(kind: .added, entry: entry(1, "Call Amy", "2026-12-29T17:00"))], at: now), deleted = Pill(changes: [.init(kind: .deleted, entry: due.entry)], at: now)
        #expect(added.button == .undo && deleted.button == .undo && added != deleted)
        #expect(Pill(changes: [.init(kind: .deleted, entry: due.entry), .init(kind: .deleted, entry: routine.entry)], at: now).text.text == "2 deleted")
        #expect(Pill(changes: [.init(kind: .added, entry: due.entry), .init(kind: .deleted, entry: routine.entry)], at: now).text.text == "2 changed")
    }

    @Test func noLineOfThePillEndsInADot() {
        for pill in [Pill(reminder: due, at: now), Pill(waiting: routine), Pill(changes: [.init(kind: .added, entry: due.entry)], at: now)] { #expect(!pill.text.text.hasSuffix(".")) }
    }
}
