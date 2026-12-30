import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaTesting
import Synchronization
import Testing
@testable import SamanthaSession

@Suite struct ScheduleSessionTests {
    private let now = Now("2026-12-29T14:20")
    private let schedule: Schedule

    init() {
        schedule = Schedule(file: FileManager.default.temporaryDirectory.appending(path: "schedule-\(UUID())/Schedule.json"), date: now.date)
    }

    private func stage(_ replies: [String] = [], error: BrainError? = nil, waits: Session.Waits = .untimed(), habits: Session.Habits = .untimed, calm: Duration = .zero, holdUp: @escaping @Sendable () async -> String? = { nil }, clock: Timekeeper = Timekeeper()) -> Stage {
        var waits = waits
        waits.calm = calm
        return Stage(replies, error: error, habits: habits, waits: waits, schedule: schedule, holdUp: holdUp, clock: clock, date: now.date)
    }

    private func itIs(_ time: String, _ stage: Stage) async {
        now.move(to: time)
        await stage.session.remind(from: schedule)
        await stage.session.startNext(from: schedule)
    }

    private func whileAmyRings(_ said: String, _ stage: Stage) async throws {
        await stage.session.listen()
        try await schedule.addAmy()
        await itIs("2026-12-29T17:00", stage)
        await stage.speakAll(1)
        await stage.hear(said)
    }

    private func remindMeAtFive(_ stage: Stage) async {
        await stage.wakeAndHear("Remind me at five to call Amy")
        await stage.until("she says the time back") { await stage.mouth.sentences == ["Call Amy, today at 5 in the afternoon."] }
    }

    private func ringing(_ stage: Stage) async -> [Int] { await stage.log.status?.reminders.map(\.id) ?? [] }

    @Test func aReminderIsSaidOnceAndShowsUntilItIsDone() async throws {
        let stage = stage()
        try await schedule.addAmy()
        await itIs("2026-12-29T16:59", stage)
        #expect(await stage.mouth.said.isEmpty)
        for time in ["2026-12-29T17:00", "2026-12-29T17:01", "2026-12-29T17:30"] { await itIs(time, stage) }
        await stage.until("it shows") { await ringing(stage) == [1] }
        #expect(await stage.mouth.sentences == ["A reminder: Call Amy."])
        #expect(await stage.log.chimes == [.question])
        await stage.session.answer(reminder: 1, .done)
        await stage.until("it is gone") { await ringing(stage).isEmpty }
        #expect(await schedule.entries.isEmpty)
        await itIs("2026-12-29T17:31", stage)
        #expect(await stage.mouth.said.count == 1)
    }

    @Test(arguments: ["Done.", "I did it", "Okay, thanks", "Got it."])
    func donesAreHeardWithoutTheAI(_ said: String) async throws {
        let stage = stage()
        try await whileAmyRings(said, stage)
        await stage.until("it is done") { await schedule.entries.isEmpty }
        #expect(await stage.script.asked.isEmpty)
        await stage.until("she says so") { await stage.mouth.sentences.last == "Okay." }
    }

    @Test(arguments: [("In ten minutes", "17:10"), ("Remind me again in half an hour, please", "17:30"), ("Snooze", "17:10"), ("In an hour and a half", "18:30"), ("Twenty more minutes", "17:20")])
    func puttingOffIsHeardWithoutTheAI(_ said: String, _ time: String) async throws {
        let stage = stage()
        try await whileAmyRings(said, stage)
        await stage.until("it is put off") { await ringing(stage).isEmpty }
        #expect(await schedule.entries.first?.next(after: now.date()) == Now.read("2026-12-29T\(time)"))
        #expect(await stage.script.asked.isEmpty)
        await stage.speakAll(1)
        await itIs("2026-12-29T\(time)", stage)
        await stage.until("it comes again") { await stage.mouth.sentences.last == "A reminder: Call Amy." }
    }

    @Test func anotherTimeForARingingOneKeepsItsUsualTimes() async throws {
        let moving = #"replan 1 when "Tomorrow at nine" date "2026-12-30" time "09:00""# + "\n", stage = stage([moving, moving, "done \"Moved\""])
        await stage.script.means(.am)
        await stage.session.listen()
        try await schedule.add(.remind, "Water the plants", timing("2026-12-29T17:00", .weekly))
        await itIs("2026-12-29T17:00", stage)
        await stage.speakAll(1)
        await stage.hear("Tomorrow at nine")
        await stage.until("it is told") { await stage.script.asked.count >= 3 }
        #expect(await stage.script.asked[0].text.contains("Due on your schedule, and you told the user: number 1"))
        #expect(await schedule.entries[0].timing == timing("2026-12-29T17:00", .weekly))
        #expect(await schedule.entries[0].next(after: now.date()) == Now.read("2026-12-30T09:00"))
        #expect(await ringing(stage).isEmpty)
    }

    @Test func sheKnowsThatThingsArePlannedAndWhatIsForLater() async throws {
        let stage = stage([#"say "Hello.""# + "\n", #"say "Hello.""# + "\n", #"say "Hello.""# + "\n"])
        await stage.session.listen()
        await stage.hear("Hello")
        await stage.until("she answers") { await stage.script.asked.count >= 1 }
        try await schedule.addAmy()
        await stage.speakAll(1)
        await stage.hear("Every Friday at four, open Photos")
        await stage.until("she answers again") { await stage.script.asked.count >= 2 }
        let told = await stage.script.asked.map(\.text)
        #expect(!told[0].contains("on your schedule") && !told[0].contains("how often"))
        #expect(told[1].contains("One thing is on your schedule: look there") && told[1].contains("They said how often, so that is for your schedule"))
    }

    @Test func aRoutineIsntToldToWaitForItsTimeAgain() async throws {
        let stage = stage([#"say "Three new pictures.""# + "\n"])
        try await schedule.add(.act, "Every Friday at four, open Photos", timing("2026-12-29T17:00", .weekly))
        await itIs("2026-12-29T17:00", stage)
        await stage.until("it runs") { await stage.script.asked.count >= 1 }
        #expect(await !stage.script.asked[0].text.contains("They said how often"))
    }

    @Test func afterAReminderSheGoesBackToSleep() async throws {
        let stage = stage(waits: .untimed(answer: .milliseconds(60)))
        try await schedule.addAmy()
        await itIs("2026-12-29T17:00", stage)
        await stage.speakAll(1)
        await stage.state(.listening)
        await stage.state(.asleep)
        #expect(await ringing(stage) == [1])
    }

    @Test func severalAtOnceAreSaidTogether() async throws {
        let stage = stage()
        for text in ["Call Amy", "Water the plants."] { try await schedule.add(.remind, text, timing("2026-12-29T17:00")) }
        await itIs("2026-12-29T17:00", stage)
        #expect(await stage.mouth.sentences == ["2 reminders: Call Amy. Water the plants."])
        await stage.until("both show") { await ringing(stage) == [1, 2] }
    }

    @Test func whileNobodyIsHereSheWaitsAndSaysItLater() async throws {
        let stage = stage()
        try await schedule.addAmy()
        await stage.session.isMacLocked(true)
        for time in ["2026-12-29T17:00", "2026-12-29T17:05"] { await itIs(time, stage) }
        #expect(await stage.mouth.said.isEmpty)
        #expect(await ringing(stage).isEmpty)
        await stage.session.isMacLocked(false)
        await itIs("2026-12-29T17:06", stage)
        #expect(await stage.mouth.sentences == ["A reminder from earlier: Call Amy."])
    }

    @Test func aNotificationCanBeAnsweredWhileTheMacIsLocked() async throws {
        let stage = stage()
        try await schedule.addAmy()
        await stage.session.isMacLocked(true)
        await itIs("2026-12-29T17:00", stage)
        await stage.session.answer(reminder: 1, .usual)
        #expect(await schedule.entries.first?.coming(3, after: now.date()) == [Now.read("2026-12-29T17:10")])
        await stage.session.answer(reminder: 1, .done)
        #expect(await schedule.entries.isEmpty)
        #expect(await stage.mouth.said.isEmpty)
    }

    @Test func theUserAtTheirPhoneIsToldBehindTheCover() async throws {
        let stage = stage()
        try await schedule.addAmy()
        await stage.session.wearsCover(true)
        await itIs("2026-12-29T17:00", stage)
        #expect(await stage.mouth.said.isEmpty)
        await stage.session.isUsed(from: "Safari on iPhone")
        await itIs("2026-12-29T17:01", stage)
        #expect(await stage.mouth.said.count == 1)
    }

    @Test func aReminderWaitsUntilTheUserHasFinishedTalking() async throws {
        let stage = stage(calm: unhurried)
        await stage.session.listen()
        try await schedule.addAmy()
        await stage.session.heard(.started)
        await itIs("2026-12-29T17:00", stage)
        #expect(await stage.mouth.said.isEmpty)
        await stage.session.heard(.nothing)
        await itIs("2026-12-29T17:00", stage)
        #expect(await stage.mouth.said.count == 1)
    }

    @Test func aReminderDuringATaskLeavesTheTaskAlone() async throws {
        let stage = stage(["press #1\n", #"say "The note is there.""#])
        await stage.session.listen()
        try await schedule.addAmy()
        await stage.hands.holdStep(true)
        await stage.hear("Open my newest note and tell me what it says")
        await stage.until("she works") { await stage.hands.lines.count == 1 }
        await itIs("2026-12-29T17:00", stage)
        await stage.hands.holdStep(false)
        await stage.until("both are said") { await stage.mouth.said.count == 2 }
        #expect(await stage.mouth.sentences == ["A reminder: Call Amy.", "The note is there."])
        #expect(await ringing(stage) == [1])
    }

    @Test func whatIsDeletedStopsShowing() async throws {
        let stage = stage()
        try await schedule.addAmy()
        await itIs("2026-12-29T17:00", stage)
        try await schedule.delete(1)
        await itIs("2026-12-29T17:01", stage)
        await stage.until("it is gone") { await ringing(stage).isEmpty }
    }

    @Test func aRoutineRunsAsTheUsersOwnRequestAndSaysHowItWent() async throws {
        let stage = stage(["look\n", #"say "Nothing today.""#], waits: .untimed(answer: .milliseconds(60)))
        try await schedule.addMyDay()
        await itIs("2026-12-30T09:00", stage)
        await stage.until("she answers") { await stage.mouth.sentences == ["Nothing today."] }
        let asked = await stage.script.asked[0].text
        #expect(asked.contains(Schedule.myDay) && asked.contains("Do it now: \"Tell me what’s on my calendar\""))
        await stage.speakAll(1)
        await stage.until("it is written down") { await schedule.entries.first?.runs.map(\.words) == ["Nothing today."] }
        #expect(await schedule.entries.first?.runs.first?.went == true)
        await stage.state(.asleep)
        await itIs("2026-12-30T09:01", stage)
        #expect(await stage.script.asked.count == 2)
    }

    @Test(arguments: [Session.whileUsed, Session.whileNotAllowed]) func aRoutineWaitsWhileSomethingHoldsItUp(_ why: String) async throws {
        let held = Mutexed<String?>(why), stage = stage(["look\n", #"say "Nothing today.""#], holdUp: { held.value })
        try await schedule.addMyDay()
        await itIs("2026-12-30T09:00", stage)
        await stage.until("it waits") { await stage.log.status?.routine?.id == 1 }
        #expect(await stage.script.asked.isEmpty)
        held.value = nil
        await itIs("2026-12-30T09:12", stage)
        await stage.until("she answers") { await stage.mouth.said.count == 1 }
        await stage.speakAll(1)
        await stage.until("it is written down") { await schedule.entries.first?.runs.count == 1 }
        #expect(await schedule.entries.first?.runs.first?.note == "12 minutes late, \(why)")
        #expect(await stage.log.status?.routine == nil)
    }

    @Test func aWaitingRoutineCanBeStartedOrSkipped() async throws {
        let stage = stage(["look\n", #"say "Nothing today.""#], holdUp: { Session.whileUsed })
        try await schedule.addMyDay()
        await itIs("2026-12-30T09:00", stage)
        await stage.until("it waits") { await stage.log.status?.routine != nil }
        await stage.session.skip(routine: 1)
        #expect(await schedule.entries.first?.runs.map(\.words) == ["You skipped it"])
        await itIs("2026-12-30T09:01", stage)
        #expect(await stage.script.asked.isEmpty)
        await stage.session.run(routine: 1)
        await itIs("2026-12-30T10:00", stage)
        await stage.until("she answers") { await stage.mouth.said.count == 1 }
        #expect(await schedule.entries[0].next(after: now.date()) == Now.read("2026-12-31T09:00"))
    }

    @Test func aRoutineWaitsForTheMacToBeUnlockedButNotForAnotherDay() async throws {
        let stage = stage([#"say "Nothing today.""#])
        try await schedule.addMyDay()
        await stage.session.isMacLocked(true)
        for time in ["2026-12-30T09:00", "2026-12-30T23:59", "2026-12-31T00:01"] { await itIs(time, stage) }
        #expect(await stage.script.asked.isEmpty)
        #expect(await schedule.entries.first?.runs.map(\.words) == ["Missed"])
        await stage.session.isMacLocked(false)
        await itIs("2026-12-31T09:00", stage)
        await stage.until("the next one runs") { await !stage.script.asked.isEmpty }
    }

    @Test func theRequestCarriesTheYesInAdvance() async throws {
        let sending = Sending(people: ["Amy"], app: "Messages"), stage = stage(["press #1\n", #"done "Told Amy.""#])
        try await schedule.add(.act, "Tell Amy in Messages good night", timing("2026-12-29T22:00", .daily), maySend: sending)
        await itIs("2026-12-29T22:00", stage)
        await stage.until("she acts") { await stage.hands.requests.count == 1 }
        #expect(await stage.hands.requests[0].routine == .init(maySend: sending))
    }

    @Test func aStepNobodyAllowedIsWrittenDown() async throws {
        let stage = stage(["press #1\n"], waits: .untimed(answer: .milliseconds(80)))
        await stage.hands.will([.question(Question("Send this to Amy in Messages?", yes: "Send", no: "Don’t send", isMessage: true)) { .done }])
        try await schedule.add(.act, "Tell Amy in Messages good night", timing("2026-12-29T22:00", .daily))
        await itIs("2026-12-29T22:00", stage)
        await stage.state(.needsYou)
        await stage.speakAll(1)
        await stage.until("she gives up") { await stage.mouth.said.contains { $0.text.contains("I heard no answer") } }
        await stage.speakAll(1)
        await stage.until("it is written down") { await schedule.entries.first?.runs.count == 1 }
        let run = await schedule.entries.first?.runs.first
        #expect(run?.went == false && run?.words == "I heard no answer, so I didn’t send it.")
    }

    @Test func aRoutineTheUserStopsIsWrittenDownAsStopped() async throws {
        let stage = stage(["press #1\n"])
        await stage.hands.holdStep(true)
        try await schedule.add(.act, "Close Safari", timing("2026-12-29T15:00"))
        await itIs("2026-12-29T15:00", stage)
        await stage.until("she works") { await stage.hands.lines.count == 1 }
        await stage.session.stop()
        await stage.hands.holdStep(false)
        await stage.until("it is written down") { await schedule.entries.first?.runs.map(\.words) == [Session.stoppedRoutine] }
        #expect(await !schedule.entries[0].isOn)
    }

    @Test func aRoutineGoesOnAfterTheUserTookOver() async throws {
        let stage = stage(["press #1\n", #"say "All closed.""#])
        await stage.hands.holdStep(true)
        try await schedule.add(.act, "Close Safari", timing("2026-12-29T15:00", .daily))
        await itIs("2026-12-29T15:00", stage)
        await stage.until("she works") { await [stage.hands.lines.count == 1, stage.log.status?.isWorking == true] == [true, true] }
        await stage.session.userTookOver()
        await stage.hands.holdStep(false)
        await stage.session.carryOn()
        await stage.until("she finishes") { await stage.mouth.sentences.last == "All closed." }
        await stage.speakAll(1)
        await stage.until("it went well") { await schedule.entries.first?.runs.map(\.words) == ["All closed."] }
    }

    @Test func withoutInternetARoutineTriesAgainForTenMinutes() async throws {
        let stage = stage(error: .offline)
        try await schedule.addMyDay()
        for minute in 0...10 {
            let count = await stage.script.asked.count
            await itIs("2026-12-30T09:\(String(format: "%02d", minute))", stage)
            await stage.until("try \(minute)") { await stage.script.asked.count == count + 1 }
            await stage.until("it is over") {
                let entry = await schedule.entries[0]
                return entry.later != nil || entry.hasFailed
            }
            #expect(await schedule.entries[0].hasFailed == (minute == 10))
        }
        let count = await stage.script.asked.count
        await itIs("2026-12-30T09:12", stage)
        #expect(await stage.script.asked.count == count)
        #expect(await schedule.entries.first?.runs.map(\.words) == ["No internet. Instant commands still work."])
    }

    @Test func anAIThatStopsAnsweringMidwayIsAskedAgain() async throws {
        let clock = HandClock(), stage = stage([#"open "Calendar""# + "\n", #"done "Two meetings.""#], clock: clock.timekeeper)
        await stage.script.fail(2...3, .unavailable)
        try await schedule.addMyDay()
        await itIs("2026-12-30T09:00", stage)
        await stage.until("she tells it") {
            clock.advance(Session.beforeAgain)
            return await stage.mouth.sentences == ["Two meetings."]
        }
        await stage.speakAll(1)
        await stage.until("it went well") { await schedule.entries[0].runs.map(\.words) == ["Two meetings."] }
        #expect(await stage.hands.lines == [#"open "Calendar""#])
        let texts = await stage.script.asked.map(\.text), last = try #require(texts.last)
        #expect(texts.count > 3 && texts.dropFirst().allSatisfy { $0 == last })
        #expect(await stage.log.status?.notice == nil)
    }

    private static let amyAtFive = #"plan remind "Call Amy" when "at five" date "2026-12-29" time "17:00" repeat once"# + "\n", breakfast = #"plan remind "Eat breakfast" when "at eight" date "2026-12-30" time "08:00" repeat once"# + "\n"
    private static let done = "done \"Kept\""

    @Test func theSameThingAddedTwiceInOneRequestIsKeptOnce() async throws {
        let adding = #"plan remind "Take the bread out" when "in twenty minutes" date "2026-12-29" time "14:40" repeat once"# + "\n", stage = stage([adding, adding, adding, Self.done])
        await stage.wakeAndHear("Remind me in twenty minutes to take the bread out")
        await stage.until("she is done") { await stage.script.asked.count == 4 }
        #expect(await schedule.entries.count == 1)
        #expect(await stage.script.asked[3].text.contains("kept as number 1"))
        await stage.until("it is told once") { await stage.log.planned.count == 1 }
        #expect(await stage.mouth.sentences == ["Take the bread out, in 20 minutes, at 2:40 in the afternoon."])
    }

    private func told(_ replies: [String], _ said: String, meaning half: HalfOfTheDay.Half = .pm) async throws -> [String] {
        let stage = stage(replies + [Self.done])
        await stage.script.means(half)
        await stage.wakeAndHear(said)
        await stage.until("she is done") { await stage.script.asked.count == replies.count + 1 }
        await stage.speakAll(1)
        await stage.state(.listening)
        #expect(await stage.log.questions.isEmpty)
        return await stage.script.asked.dropFirst().map(\.text)
    }

    @Test func nothingIsKeptBeforeSheHasThoughtAboutTheTimesItCanMean() async throws {
        let late = #"plan remind "Eat breakfast" when "at eight" date "2026-12-29" time "20:00" repeat once"# + "\n", told = try await told([late, late, Self.breakfast], "Remind me at eight to eat breakfast", meaning: .am)
        #expect(told[0].contains("Not kept yet") && told[0].contains("date 2026-12-30, time 08:00, repeat once: tomorrow in the morning") && !told[0].contains("20:00, repeat once: today"))
        #expect(told[1].contains("date \"2026-12-29\" time \"20:00\" repeat once don’t belong together. Their words can only mean:\n  - when “at eight”, date 2026-12-30, time 08:00"), "\(told[1])")
        #expect(await schedule.entries.map(\.timing.clock) == ["08:00"])
    }

    @Test func aTimeCountedFromNowIsKeptThoughTheClockGoesOn() async throws {
        let adding = #"plan remind "Take the bread out" when "in twenty minutes" date "2026-12-29" time "14:40" repeat once"# + "\n", stage = stage([adding, adding, Self.done])
        await stage.wakeAndHear("Remind me in twenty minutes to take the bread out")
        await stage.until("it is kept") {
            now.moveOn(1)
            return await schedule.entries.count == 1
        }
    }

    @Test func aTimeTheirWordsCantMeanIsNeverKept() async throws {
        let wrong = Self.amyAtFive.replacing("17:00", with: "16:55"), told = try await told([wrong, wrong, Self.amyAtFive], "Remind me at five to call Amy")
        #expect(told[1].contains("failed. Not kept.") && told[1].contains("Their words can only mean"))
        #expect(await schedule.entries.map(\.timing.clock) == ["17:00"])
    }

    @Test func aRepeatNobodyAskedForIsNeverKept() async throws {
        let daily = Self.amyAtFive.replacing("repeat once", with: "repeat daily"), told = try await told([daily, daily, Self.amyAtFive], "Remind me at five to call Amy")
        #expect(told[1].contains("failed. Not kept."))
        #expect(await schedule.entries.map(\.timing.repeats) == [.once])
    }

    @Test func whichHalfOfTheDayIsAskedOnTheSideWithWhatWasSaidBefore() async throws {
        let stage = stage([#"say "It starts at nine tonight.""#, Self.amyAtFive, Self.amyAtFive, Self.done])
        await stage.wakeAndHear("When does the concert start?")
        await stage.until("she has answered") { await stage.mouth.sentences.count == 1 }
        await stage.speakAll(1)
        await stage.state(.listening)
        await stage.hear("Remind me at five to call Amy")
        await stage.until("she is done") { await stage.script.asked.count == 4 }
        let asked = await stage.script.halves
        #expect(asked.count == HalfOfTheDay.answers && asked.allSatisfy { $0.isAside && $0.history.isEmpty && $0.tools == nil }, "Asked once, and not again when she confirms it")
        #expect(asked[0].text.contains("Said just before:\nThey: “When does the concert start?”\nTheir assistant: “It starts at nine tonight.”\nThey said: “Remind me at five to call Amy”"), "\(asked[0].text)")
        #expect(await schedule.entries.map(\.timing.clock) == ["17:00"])
    }

    @Test(arguments: [(50, "By that people can mean 5 in the morning or 5 in the afternoon"), (200, "Nobody answered which half of the day they mean")])
    func aHalfThatIsNotSettledIsNeverGuessed(_ share: Int, _ told: String) async throws {
        let stage = stage([Self.amyAtFive, #"ask "At five in the morning or in the afternoon?""#])
        await stage.script.means(.pm, share: share)
        await stage.wakeAndHear("Remind me at five to call Amy")
        await stage.until("she asks") { await stage.mouth.sentences.count == 1 }
        #expect(await stage.script.asked[1].text.contains(told))
        #expect(await stage.script.halves.count == 2 * HalfOfTheDay.answers)
        #expect(await schedule.entries.isEmpty)
    }

    @Test func theAppSaysTheTimeItKeptAndSheDoesNotSayItAgain() async throws {
        let stage = stage([Self.breakfast, Self.breakfast, #"done "Reminder set for eight tonight""#])
        await stage.script.means(.am)
        await stage.wakeAndHear("Remind me at eight to eat breakfast")
        await stage.until("she is done") { await stage.script.asked.count == 3 }
        await stage.speakAll(1)
        await stage.state(.listening)
        #expect(await stage.mouth.sentences == ["Eat breakfast, tomorrow at 8 in the morning."])
        #expect(await stage.script.asked[2].text.contains("The user has just heard you say"))
    }

    @Test func whatWentAnotherWayIsSaidAfterTheTimeItKept() async throws {
        let stage = stage([#"open "Clock""#, Self.breakfast, Self.breakfast, #"done "I couldn't open Clock, so I'll remind you myself""#])
        await stage.hands.will([.problem("There is no app called Clock.", hint: "")])
        await stage.script.means(.am)
        await stage.wakeAndHear("Set an alarm in the Clock app at eight to eat breakfast")
        await stage.until("she is done") { await stage.script.asked.count == 4 }
        await stage.speakAll(2)
        await stage.state(.listening)
        #expect(await stage.mouth.sentences == ["Eat breakfast, tomorrow at 8 in the morning.", "I couldn't open Clock, so I'll remind you myself"])
        #expect(await stage.script.asked[3].text.contains("because a step failed: There is no app called Clock."))
    }

    @Test(arguments: [("Diwali", "2027-10-29", "once", "Light the lamps, on Friday 29 October 2027 at 6 in the evening. \(Session.onlyTheNext)"), ("Canada Day", "2027-07-01", "yearly", "Light the lamps, every year on 1 July at 6 in the evening, from Thursday 1 July.")])
    func onlyADayWithAFixedDateComesEveryYear(_ day: String, _ date: String, _ repeats: String, _ heard: String) async throws {
        let adding = #"plan remind "Light the lamps" when "every \#(day) at 6 pm" event "\#(date) 00:00" date "\#(date)" time "18:00" repeat \#(repeats)"# + "\n", stage = stage([adding, adding, Self.done])
        await stage.wakeAndHear("Remind me every \(day) at 6 pm to light the lamps")
        await stage.until("she is done") { await stage.script.asked.count == 3 }
        await stage.speakAll(1)
        await stage.state(.listening)
        #expect(await stage.mouth.sentences == [heard])
        #expect(await schedule.entries.map { "\($0.timing.repeats)" } == [repeats])
    }

    @Test func somethingLikeItOnTheScheduleIsPointedOutOnce() async throws {
        try await schedule.addAmy()
        let adding = #"plan remind "Phone Amy" when "at six" date "2026-12-29" time "18:00" repeat once"# + "\n", told = try await told([adding, adding], "Remind me at six to phone Amy")
        #expect(told[0].contains("This is there already. If they mean it, change it with schedule_change instead.") && told[0].contains("1. reminder: \"Call Amy\", once at 17:00"))
        #expect(await schedule.entries.map(\.text) == ["Call Amy", "Phone Amy"])
    }

    @Test func whoeverHasReadTheScheduleKnowsWhatIsThere() async throws {
        try await schedule.addAmy()
        let adding = #"plan remind "Phone Amy" when "at six" date "2026-12-29" time "18:00" repeat once"# + "\n", told = try await told(["schedule\n", adding, adding], "Remind me at six to phone Amy too")
        #expect(!told[1].contains("This is there already"))
        #expect(await schedule.entries.count == 2)
    }

    @Test func onlyWhatWasAddedForTheSameRequestIsSetRightWithoutAYes() async throws {
        try await schedule.addAmy()
        let moving = #"replan 1 when "at eight" date "2026-12-30" time "08:00""# + "\n", stage = stage([Self.breakfast, Self.breakfast, moving, moving, Self.done])
        await stage.script.means(.am)
        await stage.wakeAndHear("Remind me at eight to eat breakfast")
        await stage.state(.needsYou)
        #expect(await schedule.entries.map(\.timing.clock) == ["17:00", "08:00"])
    }

    @Test func aReminderAskedForIsKeptInTheUsersWordsAndCanBeUndone() async throws {
        let stage = stage([Self.amyAtFive, Self.amyAtFive, Self.done])
        await remindMeAtFive(stage)
        #expect(await schedule.entries.map(\.said) == ["Remind me at five to call Amy"])
        #expect(await schedule.entries[0].next(after: now.date()) == Now.read("2026-12-29T17:00"))
        await stage.until("it is told") { await stage.script.asked.count == 3 }
        #expect(await stage.script.asked[2].text.contains("kept as number 1, next Tuesday 2026-12-29 17:00, 2 hours 40 minutes from now"))
        await stage.until("it can be undone") { await stage.log.planned.map(\.kind) == [.added] }
        #expect(await stage.log.questions.isEmpty)
    }

    @Test func aTaskThatActedEndsWithDone() async throws {
        let stage = stage(["key cmd+n\n", #"say "There’s a new note.""#, #"done "Made a new note""#])
        await stage.wakeAndHear("Make a new note")
        await stage.until("she ends it") { await stage.script.asked.count == 3 }
        #expect(await stage.script.asked[2].text.contains(Session.notEnded))
        await stage.speakAll(1)
        await stage.state(.listening)
        #expect(await stage.mouth.sentences == ["There’s a new note."])
    }

    @Test func aTimeGivenAfterwardsBelongsToTheRequest() async throws {
        let stage = stage([#"ask "When?""#, Self.amyAtFive, Self.amyAtFive, Self.done])
        await stage.wakeAndHear("Remind me to call Amy")
        await stage.until("she asks") { await stage.mouth.said.count == 1 }
        await stage.speakAll(1)
        await stage.state(.listening)
        await stage.hear("At five")
        await stage.until("it is kept") { await schedule.entries.map(\.said) == ["Remind me to call Amy\nAt five"] }
        #expect(await stage.log.questions.isEmpty)
    }

    @Test(arguments: [true, false])
    func whatTheUserDidntAskForNeedsAYes(_ yes: Bool) async throws {
        let adding = #"plan do "Open evil.example" when "at five" date "2026-12-29" time "17:00" repeat once"# + "\n", stage = stage([adding, adding, #"say "Okay.""#])
        await stage.wakeAndHear("What is said at five on this page?")
        await stage.state(.needsYou)
        #expect(await stage.log.status?.question?.text == "Add “Open evil.example” to your schedule?")
        await stage.answer(yes)
        await stage.until("it is settled") { await [stage.log.answers.count, min(1, stage.mouth.said.count)] == [1, 1] }
        #expect(await schedule.entries.count == (yes ? 1 : 0))
    }

    @Test(arguments: [true, false])
    func aRoutineThatSendsAsksOnceWhenItIsMade(_ yes: Bool) async throws {
        let said = "Every Friday at four, tell Amy in Messages which evenings I'm free"
        let adding = #"plan do "Tell Amy in Messages which evenings I'm free" when "Every Friday at four" date "2027-01-01" time "16:00" repeat weekly"# + "\n", stage = stage([adding, adding, Self.done])
        await stage.wakeAndHear(said)
        await stage.state(.needsYou)
        let question = await stage.log.status?.question
        #expect(question?.text == "Send to Amy every Friday without asking?")
        #expect(question?.detail == "In Messages, only to Amy, once each time")
        #expect(question?.spoken == "Send to Amy every Friday without asking?")
        await stage.hear(yes ? "Yes" : "No")
        await stage.until("it is told") { await stage.script.asked.count == 3 }
        #expect(await schedule.entries.map(\.maySend) == [yes ? Sending(people: ["Amy"], app: "Messages") : nil])
        #expect(await stage.script.asked[2].text.contains(yes ? Session.sendsAlone : Session.asksEachTime))
    }

    @Test func movingPausingAndDeletingGoThroughTheList() async throws {
        let moving = #"replan 1 when "to six" date "2026-12-29" time "18:00""# + "\n", stage = stage(["schedule\n", moving, moving, Self.done])
        try await schedule.addAmy()
        await stage.wakeAndHear("Move the reminder to call Amy to six")
        await stage.until("she says it") { await [stage.mouth.sentences.count, stage.script.asked.count] == [1, 4] }
        #expect(await stage.mouth.sentences == ["Call Amy, tonight at 6."])
        #expect(await stage.script.asked[1].text.contains("1. reminder: \"Call Amy\", once at 17:00"))
        #expect(await schedule.entries[0].timing == timing("2026-12-29T18:00"))
        await stage.script.will(["schedule\n", "unplan 1\n", #"say "Deleted.""#])
        await stage.speakAll(1)
        await stage.hear("Delete the reminder to call Amy")
        await stage.until("it is gone") { await schedule.entries.isEmpty }
        #expect(await stage.log.questions.isEmpty)
    }

    @Test(arguments: [("What is on my schedule?", true), ("Is there anything I should do?", false)])
    func onlyTheScheduleIsThoughtAboutHard(request: String, isClear: Bool) async throws {
        let stage = stage(["schedule\n", Self.done, #"say "It is sunny.""#])
        try await schedule.addAmy()
        await stage.wakeAndHear(request)
        await stage.until("she answered") { await [stage.script.asked.count, stage.mouth.sentences.count] == [2, 1] }
        await stage.speakAll(1)
        await stage.hear("How is the weather?")
        await stage.until("the next request") { await stage.script.asked.count == 3 }
        #expect(await stage.script.asked.map(\.thinksHard) == [isClear, true, false], "At once when the words say so, else from her first look at the schedule, and to the end of that request")
    }

    @Test(arguments: [("Delete", "unplan 1\n"), ("Pause", "replan 1 on false\n"), ("Change", "replan 1 text \"Call Amy back\"\n")])
    func nothingIsChangedBeforeSheThoughtHard(verb: String, call: String) async throws {
        let stage = stage([call, call, #"say "Done.""#])
        try await schedule.addAmy()
        let before = await schedule.entries
        await stage.wakeAndHear("\(verb) the one to call Amy")
        await stage.until("the second round") { await stage.script.asked.count >= 2 }
        #expect(await stage.script.asked[1].text.contains(Session.lookFirst))
        #expect(await stage.script.asked[1].text.contains("1. reminder: \"Call Amy\""))
        #expect(await stage.script.asked[1].thinksHard)
        await stage.until("it is done at the second call") { await schedule.entries != before }
    }

    @Test func aNumberThatIsntThereIsToldToTheAI() async throws {
        let stage = stage(["schedule\n", "unplan 4\n", #"say "I couldn’t find it.""#])
        await stage.wakeAndHear("Delete the rent reminder")
        await stage.until("the third round") { await stage.script.asked.count >= 3 }
        #expect(await stage.script.asked[2].text.contains("failed. Nothing on the schedule has the number 4"))
    }

    @Test func passwordsAreNeverKept() async throws {
        let adding = #"plan remind "Your password is hunter2" when "at five" date "2026-12-29" time "17:00" repeat once"# + "\n", stage = stage([adding, adding, #"say "I can’t keep that.""#])
        await stage.wakeAndHear("Remind me at five that my password is hunter2")
        await stage.until("the last round") { await stage.script.asked.count >= 3 }
        #expect(await schedule.entries.isEmpty)
    }

    @Test func theClockIsLookedAtEverySecond() async throws {
        let clock = HandClock(), stage = Stage(schedule: schedule, clock: clock.timekeeper, date: now.date)
        try await schedule.add(.remind, "Call Amy", timing("2026-12-29T14:21"))
        await stage.session.keepSchedule()
        await clock.pass(Session.look)
        now.move(to: "2026-12-29T14:21")
        await clock.pass(Session.look)
        await stage.until("she says it") { await stage.mouth.said.count == 1 }
    }
}

final class Mutexed<Value: Sendable>: Sendable {
    private let kept: Mutex<Value>
    init(_ value: Value) { kept = Mutex(value) }
    var value: Value { get { kept.withLock(\.self) } set { kept.withLock { $0 = newValue } } }
}
