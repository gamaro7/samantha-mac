import Foundation
import SamanthaCore
import SamanthaTesting
import Testing
@testable import SamanthaSession

func timing(_ first: String, _ repeats: Timing.Repeat = .once, on days: Set<Timing.Day> = []) -> Timing { Timing(from: Now.read(first), repeats, on: days) }

extension Schedule {
    static let myDay = "Every weekday at nine, tell me what's on my calendar"

    @discardableResult func addAmy() throws -> Entry { try add(.remind, "Call Amy", timing("2026-12-29T17:00")) }
    func addMyDay() throws { try add(.act, "Tell me what’s on my calendar", timing("2026-12-30T09:00", .weekdays), said: Self.myDay) }
}

@Suite struct ScheduleTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "schedule-\(UUID())", directoryHint: .isDirectory)
    private var file: URL { folder.appending(path: "Schedule.json") }
    private let now = Now("2026-12-29T14:20")

    private func made() -> Schedule { Schedule(file: file, date: now.date) }

    private func comesAndIsDone(_ schedule: Schedule) async {
        #expect(await schedule.due(at: now.date()).map(\.at) == [now.date()])
        await schedule.finish(1, .init(at: now.date(), went: true, "You said done"))
    }

    @Test func whatIsAddedIsKeptOnThisMacOnly() async throws {
        let schedule = made(), sending = Sending(people: ["Amy"], app: "Messages")
        try await schedule.add(.remind, "Call Amy", timing("2026-12-29T17:00"), said: "Remind me at five to call Amy")
        try await schedule.add(.act, "Tell Amy in Messages which evenings I’m free", name: "Plans", timing("2027-01-01T16:00", .weekly), maySend: sending)
        let again = await made().entries
        #expect(again == (await schedule.entries))
        #expect(again.map(\.id) == [1, 2])
        #expect(again[1].maySend == sending)
        #expect(again.map(\.title) == ["Call Amy", "Plans"])
        #expect(try FileManager.default.attributesOfItem(atPath: file.path())[.posixPermissions] as? Int == 0o600)
    }

    @Test func whatABackupBringsNeverRingsForTimesGoneBy() throws {
        let start = Now.read("2026-12-01T08:00"), now = Now.read("2026-12-29T14:20"), calendar = Calendar.current
        var putOff = Entry(id: 4, .remind, "Take the parcel", timing("2026-12-28T09:00"), from: start), missed = putOff
        putOff.settle(at: start, until: Now.read("2026-12-29T18:00"))
        missed.settle(at: start, until: Now.read("2026-12-29T10:00"))
        var paused = Entry(id: 5, .remind, "Call Amy", timing("2026-12-20T09:00"), from: start)
        paused.isOn = false
        let daily = Entry(id: 1, .remind, "Stretch", timing("2026-12-01T09:00", .daily), from: start), ahead = Entry(id: 2, .act, "Tell Amy", timing("2027-01-01T16:00"), from: start)
        let gone = Entry(id: 3, .remind, "Call Amy", timing("2026-12-28T17:00"), from: start), all = [daily, ahead, gone, putOff, missed, paused]
        #expect(all.filter { $0.due(at: now, calendar) != nil } == [daily, gone, putOff, missed])
        let brought = all.map { $0.brought(at: now, calendar: calendar) }
        #expect(brought.map { $0 != nil } == [true, true, false, true, false, true])
        #expect(brought.compactMap(\.self).allSatisfy { $0.due(at: now, calendar) == nil })
        #expect(brought.map { $0?.next(after: now, calendar: calendar) } == ["2026-12-30T09:00", "2027-01-01T16:00", nil, "2026-12-29T18:00", nil, nil].map { $0.map(Now.read) })
    }

    @Test func fiftyIsTheMostAndTheSameThingIsKeptOnce() async throws {
        let schedule = made()
        for index in 1...Schedule.most { try await schedule.add(.remind, "Thing \(index)", timing("2026-12-29T17:00")) }
        await #expect(throws: Schedule.full) { try await schedule.add(.remind, "One more", timing("2026-12-29T17:00")) }
        try await schedule.delete(7)
        await #expect(throws: Schedule.twice(3)) { try await schedule.add(.remind, "thing 3", timing("2026-12-29T17:00")) }
        try await schedule.add(.act, "Thing 3", timing("2026-12-29T17:00"))
        #expect(await schedule.entries.count == Schedule.most)
    }

    @Test func aReminderIsDueFromItsTimeUntilItIsDone() async throws {
        let schedule = made()
        try await schedule.addAmy()
        now.move(to: "2026-12-29T16:59")
        #expect(await schedule.due(at: now.date()).isEmpty)
        for time in ["2026-12-29T17:00", "2026-12-29T17:01", "2027-02-03T09:00"] {
            now.move(to: time)
            #expect(await schedule.due(at: now.date()).map(\.at) == [Now.read("2026-12-29T17:00")])
        }
        await schedule.finish(1, .init(at: now.date(), went: true, "You said done"))
        #expect(await schedule.entries.isEmpty)
    }

    @Test(arguments: [(Timing.Repeat.daily, "2027-02-10T09:00"), (.weekdays, "2027-02-10T09:00"), (.weekly, "2027-02-09T09:00"), (.monthly, "2027-01-29T09:00"), (.yearly, "2026-12-29T09:00")])
    func afterAWhileAwayOnlyTheLatestOneIsDue(_ repeats: Timing.Repeat, _ latest: String) async throws {
        now.move(to: "2026-12-29T08:00")
        let schedule = made()
        try await schedule.add(.remind, "Stretch", timing("2026-12-29T09:00", repeats))
        now.move(to: "2027-02-10T10:00")
        #expect(await schedule.due(at: now.date()).map(\.at) == [Now.read(latest)])
        await schedule.finish(1, .init(at: now.date(), went: true, "You said done"))
        #expect(await schedule.due(at: now.date()).isEmpty)
        #expect(await schedule.entries[0].next(after: now.date())! > now.date())
    }

    @Test func aRoutineThatFailedOnceStaysToBeSeenForAWeek() async throws {
        let schedule = made()
        try await schedule.add(.act, "Close Safari", timing("2026-12-29T15:00"))
        now.move(to: "2026-12-29T15:00")
        try await schedule.begin(1)
        #expect(await schedule.due(at: now.date()).isEmpty)
        await schedule.finish(1, .init(at: now.date(), went: false, "Safari didn’t open."))
        let kept = await schedule.entries[0]
        #expect(!kept.isOn && kept.hasFailed && kept.next(after: now.date()) == nil)
        now.move(to: "2027-01-04T15:00")
        await schedule.tidy()
        #expect(await schedule.entries.count == 1)
        now.move(to: "2027-01-06T15:00")
        await schedule.tidy()
        #expect(await schedule.entries.isEmpty)
    }

    @Test func aRoutineCutOffByClosingHerIsNotDoneAgain() async throws {
        let schedule = made()
        try await schedule.add(.act, "Text Amy good night", timing("2026-12-29T15:00"))
        now.move(to: "2026-12-29T15:00")
        try await schedule.begin(1)
        let next = made()
        await next.tidy()
        #expect(await next.due(at: now.date()).isEmpty)
        #expect(await next.entries[0].runs.map(\.words) == [Schedule.cutOff])
    }

    @Test func tenTimesAreKeptAndTheSameTimeIsWrittenOnce() async throws {
        let schedule = made()
        try await schedule.add(.act, "My day", timing("2026-12-30T09:00", .daily))
        for day in 1...12 { await schedule.finish(1, .init(at: Now.read("2027-01-\(String(format: "%02d", day))T09:00"), went: true, "Day \(day)")) }
        await schedule.finish(1, .init(at: Now.read("2027-01-12T09:00"), went: false, "Stopped"))
        #expect(await schedule.entries[0].runs.map(\.words) == ["Stopped"] + (3...11).reversed().map { "Day \($0)" })
    }

    @Test func puttingOffKeepsTheUsualTimes() async throws {
        now.move(to: "2026-12-29T08:00")
        let schedule = made()
        try await schedule.add(.remind, "Stretch", timing("2026-12-29T09:00", .daily))
        now.move(to: "2026-12-29T09:01")
        try await schedule.putOff(1, until: Now.read("2026-12-29T09:11"))
        #expect(await schedule.due(at: now.date()).isEmpty)
        now.move(to: "2026-12-29T09:11")
        await comesAndIsDone(schedule)
        #expect(await schedule.entries[0].next(after: now.date()) == Now.read("2026-12-30T09:00"))
    }

    @Test func undoTakesBackEveryChangeOfARequest() async throws {
        let schedule = made(), call = try await schedule.addAmy(), plants = try await schedule.add(.remind, "Water the plants", timing("2026-12-29T19:00"))
        try await schedule.undo([.init(kind: .added, entry: plants)])
        #expect(await schedule.entries == [call])
        let moved = try await schedule.change(1) { $0.timing = timing("2026-12-29T18:00") }
        try await schedule.undo([.init(kind: .changed, entry: moved, old: call)])
        #expect(await schedule.entries == [call])
        let bread = try await schedule.add(.remind, "Bread", timing("2026-12-29T19:00"))
        for entry in [call, bread] { try await schedule.delete(entry.id) }
        try await schedule.undo([call, bread].map { .init(kind: .deleted, entry: $0, old: $0) })
        #expect(await schedule.entries == [call, bread])
        #expect(await made().entries == [call, bread])
    }

    @Test func undoingADeletionKeepsWhatCameAfterIt() async throws {
        let schedule = made(), call = try await schedule.addAmy()
        try await schedule.delete(1)
        try await schedule.add(.remind, "Water the plants", timing("2026-12-29T19:00"))
        try await schedule.undo([.init(kind: .deleted, entry: call, old: call)])
        #expect(await schedule.entries.map(\.text) == ["Water the plants", "Call Amy"])
        #expect(await schedule.entries.map(\.id) == [1, 2])
    }

    @Test func aClockSetFarAheadByMistakeSilencesNothing() async throws {
        now.move(to: "2030-05-01T08:00")
        let schedule = made()
        try await schedule.add(.remind, "Stretch", timing("2026-12-29T09:00", .daily))
        now.move(to: "2026-12-29T08:00")
        #expect(await schedule.due(at: now.date()).isEmpty)
        #expect(await schedule.entries[0].next(after: now.date()) == Now.read("2026-12-29T09:00"))
        now.move(to: "2026-12-29T09:00")
        await comesAndIsDone(schedule)
        now.move(to: "2026-12-30T09:00")
        await comesAndIsDone(schedule)
        #expect(await schedule.entries[0].next(after: now.date()) == Now.read("2026-12-31T09:00"))
    }

    @Test func aNewTimeZoneIsNoticedAtOnce() async throws {
        @Sendable func calendar(in zone: String) -> Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: zone)!
            return calendar
        }
        let london = calendar(in: "Europe/London"), isInParis = Mutexed(false), eight = london.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 8))!
        let schedule = Schedule(file: file, date: { eight.addingTimeInterval(-1_800) }) { calendar(in: isInParis.value ? "Europe/Paris" : "Europe/London") }
        try await schedule.add(.remind, "Stretch", Timing(from: eight.addingTimeInterval(3_600), .daily, calendar: london))
        #expect(await schedule.due(at: eight).isEmpty)
        isInParis.value = true
        #expect(await schedule.due(at: eight).map(\.at) == [eight])
    }

    @Test func whatComesNextIsKnownAhead() async throws {
        let schedule = made()
        try await schedule.add(.remind, "Stretch", timing("2026-12-29T15:00", .daily))
        #expect(await schedule.entries[0].coming(3, after: now.date()) == ["2026-12-29T15:00", "2026-12-30T15:00", "2026-12-31T15:00"].map(Now.read))
        try await schedule.putOff(1, until: Now.read("2026-12-29T14:30"))
        #expect(await schedule.entries[0].coming(2, after: now.date()) == ["2026-12-29T14:30", "2026-12-29T15:00"].map(Now.read))
    }

    @Test func pausingStopsItAndTurningItOnSkipsWhatWasMissed() async throws {
        now.move(to: "2026-12-29T08:00")
        let schedule = made()
        try await schedule.add(.act, "My day", timing("2026-12-29T09:00", .daily))
        try await schedule.change(1) { $0.isOn = false }
        now.move(to: "2026-12-31T10:00")
        #expect(await schedule.due(at: now.date()).isEmpty)
        try await schedule.change(1) { $0.isOn = true }
        #expect(await schedule.due(at: now.date()).isEmpty)
        #expect(await schedule.entries[0].next(after: now.date()) == Now.read("2027-01-01T09:00"))
    }

    @Test func aDamagedFileIsNeverWrittenOver() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not a schedule".utf8).write(to: file)
        let schedule = made()
        #expect(await schedule.isDamaged)
        await #expect(throws: Schedule.damaged) { try await schedule.addAmy() }
        #expect(try Data(contentsOf: file) == Data("not a schedule".utf8))
        try await schedule.startOver()
        try await schedule.addAmy()
        #expect(try Data(contentsOf: folder.appending(path: "Schedule.damaged.json")) == Data("not a schedule".utf8))
        #expect(await made().entries.count == 1)
    }

    @Test func whatCantBeSavedIsNotKeptEither() async throws {
        try Data().write(to: folder)
        let schedule = made()
        await #expect(throws: Schedule.notSaved) { try await schedule.addAmy() }
        #expect(await schedule.entries.isEmpty)
    }

    @Test func theListSaysWhatIsNextAndHowItWent() async throws {
        let schedule = made()
        #expect(await schedule.written() == Schedule.empty)
        try await schedule.addAmy()
        try await schedule.add(.act, "Tell me what’s on my calendar", timing("2026-12-30T09:00", .weekdays))
        try await schedule.change(2) { $0.isOn = false }
        await schedule.finish(2, .init(at: Now.read("2026-12-28T09:00"), went: false, "Calendar didn’t open."))
        try await schedule.add(.remind, "Stretch", timing("2026-12-30T15:30", .daily))
        #expect(await schedule.written(ringing: []).split(separator: "\n").dropFirst().map(String.init) == [
            "1. reminder: \"Call Amy\", once at 17:00, next Tuesday 2026-12-29 17:00",
            "3. reminder: \"Stretch\", every day at 15:30, next Wednesday 2026-12-30 15:30",
            "2. routine: \"Tell me what’s on my calendar\", every weekday at 09:00, paused, last time 2026-12-28 09:00: Calendar didn’t open.",
            "The numbers that come in the next seven days: Tuesday 2026-12-29: 1. Wednesday 2026-12-30: 3. Thursday 2026-12-31: 3. Friday 2027-01-01: 3. Saturday 2027-01-02: 3. Sunday 2027-01-03: 3. Monday 2027-01-04: 3.",
        ])
        #expect(await schedule.written(ringing: [1]).contains("due now, waiting"))
    }

    @Test func whatComesNextIsFirstOnTheList() async throws {
        let schedule = made()
        try await schedule.add(.remind, "Pay the rent", timing("2027-01-01T10:00", .monthly))
        try await schedule.addAmy()
        try await schedule.add(.remind, "Take the bread out", timing("2026-12-29T15:00"))
        #expect(await schedule.written().split(separator: "\n").dropFirst().compactMap(\.first) == ["3", "2", "1", "T"])
    }

    @Test func aDayWithNothingSaysSo() async throws {
        let schedule = made()
        try await schedule.addAmy()
        #expect(await schedule.written().hasSuffix("Tuesday 2026-12-29: 1. Wednesday 2026-12-30: nothing. Thursday 2026-12-31: nothing. Friday 2027-01-01: nothing. Saturday 2027-01-02: nothing. Sunday 2027-01-03: nothing. Monday 2027-01-04: nothing."))
    }

    @Test func whatIsLikeANewThingIsFoundByWhatItIsAbout() async throws {
        let schedule = made()
        try await schedule.add(.remind, "Take the bread out", timing("2026-12-29T15:00"))
        try await schedule.add(.remind, "Stretch", timing("2026-12-29T15:30", .daily))
        try await schedule.add(.act, "Look up bread in Safari", timing("2026-12-29T16:00"))
        func like(_ text: String) async -> [Int] { await schedule.like(.remind, text).map(\.id) }
        #expect(await like("Check the bread") == [1])
        #expect(await like("The bread needs another hour, so check it now.") == [1])
        #expect(await like("Stretch my legs") == [2])
        #expect(await like("Take my pills").isEmpty)
        #expect(await like("Go out at nine").isEmpty)
    }
}
