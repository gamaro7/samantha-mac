import Foundation
import SamanthaCore
import SamanthaTesting
import Testing
@testable import SamanthaSession

private struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite struct ScheduleStressTests {
    private struct Time: Hashable { let id: Int, at: Date }

    private final class Life {
        let now = Now("2026-12-01T07:00"), file = FileManager.default.temporaryDirectory.appending(path: "schedule-\(UUID())/Schedule.json")
        private(set) var schedule: Schedule, stage: Stage, spoken = 0, isLocked = false
        var shown: [Int: Date] = [:], done: Set<Time> = [], started: [Time] = [], sayings = 0

        init() { (schedule, stage) = Self.opened(file, now) }

        private static func opened(_ file: URL, _ now: Now) -> (Schedule, Stage) {
            let schedule = Schedule(file: file, date: now.date)
            var waits = Session.Waits.untimed()
            waits.calm = .zero
            return (schedule, Stage(Array(repeating: #"say "Finished.""#, count: 300), waits: waits, schedule: schedule, date: now.date))
        }

        func open() async {
            (schedule, stage) = Self.opened(file, now)
            (spoken, shown, isLocked) = (0, [:], false)
            await schedule.tidy()
        }

        func turnLock() async {
            isLocked.toggle()
            await stage.session.isMacLocked(isLocked)
        }

        func due(_ errand: Errand) async -> [Due] { await schedule.due(at: now.date()).filter { $0.entry.errand == errand } }

        func speak() async {
            let count = await stage.mouth.said.count
            guard count > spoken else { return }
            await stage.speakAll(count - spoken)
            spoken = count
        }

        func remind(_ dice: inout Dice) async {
            let due = await due(.remind), before = shown
            for one in due { #expect(!done.contains(Time(id: one.id, at: one.at)), "\(one.entry.text) came again after it was done") }
            await stage.session.remind(from: schedule)
            shown = Dictionary(uniqueKeysWithValues: due.filter { !isLocked || before[$0.id] == $0.at }.map { ($0.id, $0.at) })
            await stage.until("exactly what is due shows") { [shown] in await Set(stage.log.status?.reminders.map(\.id) ?? []) == Set(shown.keys) }
            let isNew = shown.contains { before[$0.key] != $0.value }, said = await stage.mouth.said.count
            #expect(said == spoken + (isNew ? 1 : 0), "what is new is said once")
            sayings += isNew ? 1 : 0
            await speak()
            for (id, at) in shown.sorted(by: { $0.key < $1.key }) where Bool.random(using: &dice) {
                let isDone = Bool.random(using: &dice)
                await stage.session.answer(reminder: id, isDone ? .done : .usual)
                if isDone { done.insert(Time(id: id, at: at)) }
                shown[id] = nil
            }
        }

        func routines() async {
            for _ in 0..<30 {
                let due = await due(.act), today = due.first { Calendar.current.isDate($0.at, inSameDayAs: now.date()) }, asked = await stage.script.asked.count
                await stage.session.startNext(from: schedule)
                guard !isLocked, let today else { break }
                await stage.until("\(today.entry.text) starts") { await stage.script.asked.count == asked + 1 }
                started.append(Time(id: today.id, at: today.at))
                await stage.until("it is written down") {
                    await speak()
                    let entry = await schedule.entries.first { $0.id == today.id }
                    return entry.map { $0.runs.first?.words == "Finished." && $0.runs.first?.at == now.date() } ?? true
                }
            }
            if !isLocked { #expect(await due(.act).isEmpty, "a routine was left behind") }
        }
    }

    @Test(arguments: 1...6)
    func twoRoughMonthsLoseNoReminderAndRepeatNoRoutine(_ seed: Int) async throws {
        var dice = Dice(state: UInt64(seed)), restarts = 0
        let life = Life(), end = life.now.date().addingTimeInterval(60 * 86_400)
        for index in 1...24 {
            let first = life.now.date().addingTimeInterval(Double.random(in: 3_600...40 * 86_400, using: &dice))
            let days: Set<Timing.Day> = [Timing.Day.allCases.randomElement(using: &dice)!]
            try await life.schedule.add(index % 2 == 0 ? .act : .remind, "Thing \(index)", Timing(from: first, Timing.Repeat.allCases.randomElement(using: &dice)!, on: days))
        }
        while life.now.date() < end {
            let steps: [Double] = [1, 30, 600, 3_600, 9 * 3_600, 30 * 3_600], step = steps.randomElement(using: &dice)!
            life.now.moveOn(Double.random(in: 1...step + 1, using: &dice))
            switch Int.random(in: 0..<12, using: &dice) {
            case 0:
                restarts += 1
                await life.open()
            case 1, 2: await life.turnLock()
            case 3: life.now.moveOn(-Double.random(in: 1...90, using: &dice))
            default: break
            }
            await life.remind(&dice)
            await life.routines()
        }
        #expect(restarts > 3 && life.sayings > 20 && life.started.count > 20)
        #expect(Set(life.started).count == life.started.count, "a routine ran twice for the same time")
        let now = life.now.date()
        for entry in await life.schedule.entries where entry.isOn { #expect(entry.next(after: now) != nil || entry.due(at: now, .current) != nil, "\(entry.text) would never come again") }
    }

    @Test func lookingAtAFullScheduleEverySecondCostsNextToNothing() async throws {
        let life = Life()
        for index in 0..<Schedule.most { try await life.schedule.add(index % 2 == 0 ? .act : .remind, "Thing \(index)", Timing(from: life.now.date().addingTimeInterval(Double(3_600 + index)), Timing.Repeat.allCases[index % 6])) }
        let clock = ContinuousClock(), took = await clock.measure { for _ in 0..<200 { _ = await life.schedule.due(at: life.now.date()) } }
        let reading = await clock.measure { _ = await life.schedule.written() }
        print("One look at \(Schedule.most) entries: \(took / 200). The whole list for the AI: \(reading)")
        #expect(reading < .seconds(1))
        #expect(took / 200 < .milliseconds(2))
    }
}
