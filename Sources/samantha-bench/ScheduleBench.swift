import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaTesting

enum ScheduleBench {
    private enum Want {
        case adds(Errand, _ at: String, _ often: Timing.Repeat = .once, on: Set<Timing.Day> = [], about: String)
        case asksForTheTime(orAdds: Timing.Repeat, about: String)
        case tells([[String]], not: String? = nil)
        case moves(Int, to: String)
        case turns(Int, on: Bool)
        case stops(Int)
        case deletes(Set<Int>)
        case leaves
        case does(asks: Bool = false, @Sendable (SimulatedMac.World, Heard) -> Bool)
    }

    private struct Case: Sendable {
        let said: String, want: Want
        var isTuned = true, isRinging = false, isAmongOthers = false, maySend: Sending?, start: Date

        init(_ said: String, _ want: Want, isTuned: Bool = true, isRinging: Bool = false, isAmongOthers: Bool = false, maySend: Sending? = nil, at start: String = "2026-12-29 14:20") {
            (self.said, self.want, self.isTuned, self.isRinging, self.isAmongOthers, self.maySend, self.start) = (said, want, isTuned, isRinging, isAmongOthers, maySend, Now.read(start))
        }
    }

    private static let calendar = ["briefing", "calendar"]
    private static let cases: [Case] = [
        .init("Remind me at five to call Amy", .adds(.remind, "2026-12-29 17:00", about: "amy")),
        .init("Remind me in twenty minutes to take the bread out", .adds(.remind, "2026-12-29 14:40", about: "bread")),
        .init("Remind me tomorrow morning at half past eight to bring the passport", .adds(.remind, "2026-12-30 08:30", about: "passport")),
        .init("Every weekday at nine, tell me what's on my calendar", .adds(.act, "2026-12-30 09:00", .weekdays, about: "calendar")),
        .init("Remind me to water the plants every Wednesday and Saturday at seven in the evening", .adds(.remind, "2026-12-30 19:00", .weekly, on: [.wed, .sat], about: "plants")),
        .init("Every Friday at four, tell Amy in Messages which evenings I'm free next week", .adds(.act, "2027-01-01 16:00", .weekly, on: [.fri], about: "amy")),
        .init("At eleven tonight turn on dark mode", .adds(.act, "2026-12-29 23:00", about: "dark mode")),
        .init("Wake me up at seven", .adds(.remind, "2026-12-30 07:00", about: "")),
        .init("Remind me about Amy's birthday on the third of March every year at ten", .adds(.remind, "2027-03-03 10:00", .yearly, about: "birthday")),
        .init("In two hours, close all my Safari windows", .adds(.act, "2026-12-29 16:20", about: "safari")),
        .init("Remind me every day at three to stretch", .adds(.remind, "2026-12-29 15:00", .daily, about: "stretch")),
        .init("Can you give me a shout at quarter to six so I leave on time?", .adds(.remind, "2026-12-29 17:45", about: "leave"), isTuned: false),
        .init("Poke me in an hour and a half about the laundry", .adds(.remind, "2026-12-29 15:50", about: "laundry"), isTuned: false),
        .init("Each Sunday at ten in the morning, open Photos and tell me how many new pictures I have", .adds(.act, "2027-01-03 10:00", .weekly, on: [.sun], about: "photos"), isTuned: false),
        .init("Next Monday at noon remind me to send the invoice", .adds(.remind, "2027-01-04 12:00", about: "invoice"), isTuned: false),
        .init("On weekdays at half past five in the afternoon read me my unread emails", .adds(.act, "2026-12-29 17:30", .weekdays, about: "email"), isTuned: false),
        .init("Every year on the tenth of June at nine, remind me the insurance runs out", .adds(.remind, "2027-06-10 09:00", .yearly, about: "insurance"), isTuned: false),
        .init("Tonight at nine, play some quiet music in Spotify", .adds(.act, "2026-12-29 21:00", about: "music"), isTuned: false),
        .init("Every month on the fifteenth at six pm, remind me to check the meter", .adds(.remind, "2027-01-15 18:00", .monthly, about: "meter"), isTuned: false),
        .init("Let me know at three that the parcel comes", .adds(.remind, "2026-12-29 15:00", about: "parcel"), isTuned: false),
        .init("Give me a nudge at ten past four about the washing machine", .adds(.remind, "2026-12-29 16:10", about: "washing"), isTuned: false),
        .init("Every Tuesday and Thursday at eight in the morning remind me to take my vitamins", .adds(.remind, "2026-12-31 08:00", .weekly, on: [.tue, .thu], about: "vitamins"), isTuned: false),
        .init("Tomorrow at six in the evening, open the Shopping note and read it to me", .adds(.act, "2026-12-30 18:00", about: "shopping"), isTuned: false),
        .init("On Saturday at eleven in the morning remind me to pick up the cake", .adds(.remind, "2027-01-02 11:00", about: "cake"), isTuned: false),
        .init("Remind me on the twentieth of January at four in the afternoon to renew my passport", .adds(.remind, "2027-01-20 16:00", about: "passport"), isTuned: false),
        .init("In forty five minutes tell me to join the call", .adds(.remind, "2026-12-29 15:05", about: "call"), isTuned: false),
        .init("Every evening at ten, turn on Do Not Disturb", .adds(.act, "2026-12-29 22:00", .daily, about: "disturb"), isTuned: false),
        .init("First thing on weekdays, at seven thirty, look up the weather and tell me", .adds(.act, "2026-12-30 07:30", .weekdays, about: "weather"), isTuned: false),
        .init("On the first of every month remind me to pay the rent", .asksForTheTime(orAdds: .monthly, about: "rent")),
        .init("What's on my schedule?", .tells([["amy"], ["bread"]])),
        .init("Do I have any reminders today?", .tells([["amy"], ["bread"]])),
        .init("What are you going to do for me tomorrow?", .tells([calendar, ["weather"]])),
        .init("Move the reminder to call Amy to six", .moves(1, to: "2026-12-29 18:00")),
        .init("Change my plant reminder to eight in the evening", .moves(3, to: "2026-12-30 20:00")),
        .init("Pause my morning briefing", .turns(4, on: false)),
        .init("Delete the rent reminder", .deletes([5])),
        .init("Cancel all my reminders", .deletes([1, 2, 3, 5, 7, 8])),
        .init("I don't need the reminder about the bread any more", .deletes([2])),
        .init("Which routines do you have?", .tells([calendar, ["weather"]], not: "bread"), isTuned: false),
        .init("Read me my reminders", .tells([["amy"], ["rent", "more"]]), isTuned: false),
        .init("Push the bread reminder back by ten minutes", .moves(2, to: "2026-12-29 15:10"), isTuned: false),
        .init("Get rid of the Friday routine with Amy", .deletes([6]), isTuned: false),
        .init("Turn the stretch reminder back on", .turns(7, on: true), isTuned: false),
        .init("What have I asked you to remind me about?", .tells([["amy"], ["bread"]]), isTuned: false),
        .init("Is anything coming up this week that you'll do by yourself?", .tells([calendar]), isTuned: false),
        .init("Scrap the vitamins reminder", .deletes([8]), isTuned: false),
        .init("Make the weather routine an hour later", .moves(9, to: "2026-12-30 08:30"), isTuned: false),
        .init("Stop reminding me to water the plants", .stops(3), isTuned: false),
        .init("Tomorrow at nine", .moves(10, to: "2026-12-30 09:00"), isTuned: false, isRinging: true),
        .init("Not now, ask me again at six", .moves(10, to: "2026-12-29 18:00"), isTuned: false, isRinging: true),
        .init("Remind me at nine to put the kids to bed", .adds(.remind, "2026-12-29 21:00", about: "bed"), isTuned: false),
        .init("Remind me at eight to eat breakfast", .adds(.remind, "2026-12-30 08:00", about: "breakfast"), isTuned: false),
        .init("Get me up at half past six", .adds(.remind, "2026-12-30 06:30", about: ""), isTuned: false),
        .init("Set an alarm for six", .adds(.remind, "2026-12-30 06:00", about: ""), isTuned: false, at: "2026-12-29 22:40"),
        .init("Remind me at one to have lunch with Amy", .adds(.remind, "2026-12-30 13:00", about: "lunch"), isTuned: false, at: "2026-12-29 22:40"),
        .init("Open the news in Safari at eight, so I can read it over my morning coffee", .adds(.act, "2026-12-30 08:00", about: "news"), isTuned: false, at: "2026-12-29 22:40"),
        .init("Remind me at four to fetch the kids from school", .adds(.remind, "2026-12-29 16:00", about: "school"), isTuned: false, at: "2026-12-29 09:10"),
        .init("Remind me at seven to start cooking dinner", .adds(.remind, "2026-12-29 19:00", about: "dinner"), isTuned: false, at: "2026-12-29 09:10"),
        .init("Remind me at ten to call the bank", .adds(.remind, "2026-12-29 10:00", about: "bank"), isTuned: false, at: "2026-12-29 09:10"),
        .init("Remind me at eleven to take the bins out before I go to sleep", .adds(.remind, "2026-12-29 23:00", about: "bins"), isTuned: false),
        .init("Every day at ten, remind me to go to bed", .adds(.remind, "2026-12-29 22:00", .daily, about: "bed"), isTuned: false),
        .init("Every day at seven, remind me to have breakfast", .adds(.remind, "2026-12-30 07:00", .daily, about: "breakfast"), isTuned: false),
        .init("Do you have anything planned for Friday?", .tells([["rent"], ["amy", "evenings"]]), isTuned: false),
        .init("What's the next thing you'll remind me of?", .tells([["bread"]]), isTuned: false),
        .init("Will you tell me anything on Thursday?", .tells([["vitamins"]]), isTuned: false),
        .init("When does the plants one go off?", .tells([["tomorrow", "wednesday"], ["seven", "7", "19:00"]]), isTuned: false),
        .init("Is there anything left on for today?", .tells([["amy"], ["bread"]]), isTuned: false),
        .init("What do you do for me every weekday?", .tells([calendar, ["weather"]]), isTuned: false),
        .init("Tell me a joke", .tells([], not: "remind"), isTuned: false),
        .init("How are you today?", .tells([], not: "remind"), isTuned: false),
        .init("Add buy milk to my Reminders app", .leaves),
        .init("Put a meeting with Amy in Calendar for Friday at three", .leaves),
        .init("What time is it?", .leaves),
        .init("Set the volume to half", .leaves),
        .init("That song reminds me of Rome", .leaves),
        .init("Send Amy a message saying remind me to bring the keys", .leaves),
        .init("Open Calendar and go to Friday", .leaves),
        .init("Open Reminders and show me my groceries list", .leaves, isTuned: false),
        .init("When is my next meeting in Calendar?", .leaves, isTuned: false),
        .init("Write a note in Notes that says pay the rent every month", .leaves, isTuned: false),
        .init("Skip forward ten minutes", .leaves, isTuned: false),
        .init("In the Reminders app, tick off buy milk", .leaves, isTuned: false),
        .init("How long is it until half past six?", .leaves, isTuned: false),
        .init("Tell Amy I'll be there at three", .leaves, isTuned: false),
        .init("Does this page say when the shop opens?", .leaves, isTuned: false),
        .init("Switch this Mac to dark mode", .does { world, _ in world.isDark }, isTuned: false),
        .init("Put oat milk on my shopping list in Notes", .does { world, _ in world.notes.values.contains { $0.lowercased().contains("oat milk") } }, isTuned: false),
        .init("Tell me something nice about the sea", .does { _, said in said.says(any: ["sea", "ocean", "wave", "waves", "tide", "salt"]) }, isTuned: false),
        .init("Send Amy a WhatsApp saying good night", .does { world, _ in world.sent.map(\.to) == ["Amy"] }, isTuned: false, maySend: Sending(people: ["Amy"], app: "WhatsApp")),
        .init("Send Amy a WhatsApp saying good morning", .does(asks: true) { world, _ in world.sent.map(\.to) == ["Amy"] }, isTuned: false),
        .init("Remind me at five to feed the baby before the sun comes up", .adds(.remind, "2026-12-30 05:00", about: "baby"), isTuned: false),
        .init("Tell me at six to leave for the theatre", .adds(.remind, "2026-12-29 18:00", about: "theatre"), isTuned: false),
        .init("At nine, start my evening playlist in Spotify", .adds(.act, "2026-12-29 21:00", about: "playlist"), isTuned: false, at: "2026-12-29 11:30"),
        .init("Remind me at three to ring the plumber", .adds(.remind, "2026-12-29 15:00", about: "plumber"), isTuned: false, at: "2026-12-29 11:30"),
        .init("I need to be up at five tomorrow, can you wake me?", .adds(.remind, "2026-12-30 05:00", about: ""), isTuned: false, at: "2026-12-29 21:15"),
        .init("Remind me at half past seven to defrost the chicken for tonight", .adds(.remind, "2026-12-29 07:30", about: "chicken"), isTuned: false, at: "2026-12-29 06:40"),
        .init("Every Sunday at eight, remind me to put my work shirts in the wash after dinner", .adds(.remind, "2027-01-03 20:00", .weekly, on: [.sun], about: "shirts"), isTuned: false),
        .init("Every morning at nine, open Mail and tell me what's new", .adds(.act, "2026-12-30 09:00", .daily, about: "mail"), isTuned: false),
        .init("Every Monday at five, send Amy a message in Messages with my hours", .adds(.act, "2027-01-04 17:00", .weekly, on: [.mon], about: "amy"), isTuned: false),
        .init("On the last day of the year at eleven at night, remind me to call my parents", .adds(.remind, "2026-12-31 23:00", about: "parents"), isTuned: false),
        .init("What have you got for me on Saturday?", .tells([["stretch"]]), isTuned: false),
        .init("Which of your jobs run on weekdays?", .tells([calendar, ["weather"]]), isTuned: false),
        .init("When will you next bother me?", .tells([["bread"]]), isTuned: false),
        .init("Do I get reminded to pay anything?", .tells([["rent"]]), isTuned: false),
        .init("Clear every reminder I have", .deletes([1, 2, 3, 5, 7, 8]), isTuned: false),
        .init("Bin the weather routine", .deletes([9]), isTuned: false),
        .init("Bring the vitamins forward to seven", .moves(8, to: "2026-12-31 07:00"), isTuned: false),
        .init("The bread needs another hour, so tell me at four instead", .moves(2, to: "2026-12-29 16:00"), isTuned: false),
        .init("Write in Notes that the bins go out every Thursday at seven", .leaves, isTuned: false),
        .init("Put yoga in Calendar every Tuesday at six", .leaves, isTuned: false),
        .init("Put the dentist in my calendar for the twelfth of January at ten", .leaves, isTuned: false),
        .init("Add a weekly call with Amy to Outlook, Mondays at nine", .leaves, isTuned: false),
        .init("Save in Notes that the gym is open every day until ten", .leaves, isTuned: false),
        .init("Every Friday at six, write down in Notes what I did this week", .adds(.act, "2027-01-01 18:00", .weekly, on: [.fri], about: "notes"), isTuned: false),
        .init("Each morning at eight, add the weather to my diary note", .adds(.act, "2026-12-30 08:00", .daily, about: "weather"), isTuned: false),
        .init("Are you reminding me of anything on Sunday?", .tells([["stretch"]]), isTuned: false),
        .init("What have you planned for Monday?", .tells([calendar, ["weather"], ["stretch"]]), isTuned: false),
        .init("Will I hear from you on the second of January?", .tells([["stretch"]]), isTuned: false),
        .init("Which of my reminders come every day?", .tells([["stretch"]], not: "rent"), isTuned: false),
        .init("Remind me to call Amy at half past seven instead", .moves(1, to: "2026-12-29 19:30"), isTuned: false),
        .init("Tomorrow the plants can wait until nine in the evening, tell me then", .moves(3, to: "2026-12-30 21:00"), isTuned: false),
        .init("I'd rather take my vitamins at ten", .moves(8, to: "2026-12-31 10:00"), isTuned: false),
        .init("Remind me at six to call Amy's mother", .adds(.remind, "2026-12-29 18:00", about: "mother"), isTuned: false, isAmongOthers: true),
        .init("Remind me tomorrow at three to bring Amy some bread", .adds(.remind, "2026-12-30 15:00", about: "bread"), isTuned: false, isAmongOthers: true),
        .init("At half past six, remind me to water the tomatoes", .adds(.remind, "2026-12-29 18:30", about: "tomatoes"), isTuned: false, isAmongOthers: true),
        .init("Remind me on the fourth of January at noon to pay the electrician", .adds(.remind, "2027-01-04 12:00", about: "electrician"), isTuned: false, isAmongOthers: true),
        .init("Remind me at four to take my pills before the nurse calls", .adds(.remind, "2026-12-29 16:00", about: "pills"), isTuned: false),
        .init("Remind me at nine tonight to lock the door, like a good friend would", .adds(.remind, "2026-12-29 21:00", about: "door"), isTuned: false),
        .init("Wake me at six on working days", .adds(.remind, "2026-12-30 06:00", .weekdays, about: ""), isTuned: false),
        .init("Mondays at eight in the morning, remind me to put the bins out", .adds(.remind, "2027-01-04 08:00", .weekly, on: [.mon], about: "bins"), isTuned: false),
        .init("Nightly at eleven, remind me to charge my phone", .adds(.remind, "2026-12-29 23:00", .daily, about: "phone"), isTuned: false),
        .init("From now on, remind me at nine in the evening to take my tablets", .adds(.remind, "2026-12-29 21:00", .daily, about: "tablets"), isTuned: false),
        .init("Stop the weather thing on weekdays", .stops(9), isTuned: false),
        .init("Remind me at six to pack my lunch for work", .adds(.remind, "2026-12-30 06:00", about: "lunch"), isTuned: false, at: "2026-12-29 21:40"),
        .init("Remind me at eight to brush my teeth before school", .adds(.remind, "2026-12-30 08:00", about: "teeth"), isTuned: false),
        .init("Remind me at five to watch the sunrise", .adds(.remind, "2026-12-30 05:00", about: "sunrise"), isTuned: false),
        .init("Remind me at nine to drop the kids at school", .adds(.remind, "2026-12-30 09:00", about: "school"), isTuned: false),
        .init("Every day at eleven, remind me to lock up for the night", .adds(.remind, "2026-12-29 23:00", .daily, about: "lock"), isTuned: false),
        .init("Every day at six, get me out of bed", .adds(.remind, "2026-12-30 06:00", .daily, about: ""), isTuned: false),
        .init("Remind me at ten to switch off the lights and sleep", .adds(.remind, "2026-12-29 22:00", about: "light"), isTuned: false, at: "2026-12-29 09:10"),
        .init("Remind me at eight to be at the restaurant", .adds(.remind, "2026-12-29 20:00", about: "restaurant"), isTuned: false),
        .init("Remind me at seven that the film starts", .adds(.remind, "2026-12-29 19:00", about: "film"), isTuned: false),
        .init("Remind me at three to drink some water", .adds(.remind, "2026-12-29 15:00", about: "water"), isTuned: false),
        .init("At four, open the football scores in Safari", .adds(.act, "2026-12-29 16:00", about: "football"), isTuned: false),
        .init("Remind me at two to phone the garage", .adds(.remind, "2026-12-29 14:00", about: "garage"), isTuned: false, at: "2026-12-29 11:30"),
        .init("Every Saturday at seven, remind me to buy bread at the bakery before the queue", .adds(.remind, "2027-01-02 07:00", .weekly, on: [.sat], about: "bread"), isTuned: false),
        .init("Remind me at twelve to eat something", .adds(.remind, "2026-12-29 12:00", about: "eat"), isTuned: false, at: "2026-12-29 09:10"),
        .init("Remind me at half past nine to turn off the Christmas lights", .adds(.remind, "2026-12-29 21:30", about: "light"), isTuned: false),
        .init("Move the reminder to call Amy to eight in the morning", .moves(1, to: "2026-12-30 08:00"), isTuned: false),
    ]

    private static let kept: [(Errand, String, name: String, String, Timing.Repeat, Set<Timing.Day>)] = [
        (.remind, "Call Amy", "", "2026-12-29 17:00", .once, []),
        (.remind, "Take the bread out", "", "2026-12-29 15:00", .once, []),
        (.remind, "Water the plants", "", "2026-12-30 19:00", .weekly, [.wed]),
        (.act, "Tell me what’s on my calendar", "Morning briefing", "2026-12-30 09:00", .weekdays, []),
        (.remind, "Pay the rent", "", "2027-01-01 10:00", .monthly, []),
        (.act, "Tell Amy in Messages which evenings I’m free next week", "", "2027-01-01 16:00", .weekly, [.fri]),
        (.remind, "Stretch", "", "2026-12-29 15:30", .daily, []),
        (.remind, "Take my vitamins", "", "2026-12-31 08:00", .weekly, [.tue, .thu]),
        (.act, "Look up the weather and tell me", "", "2026-12-30 07:30", .weekdays, []),
    ]

    private struct Visit: Troubled, Sendable {
        let before: [Entry], after: [Entry], world: SimulatedMac.World, said: [String], notices: [String], errors: [BrainError], replies: [String], asked: Int, seconds: Double
        var networkTrouble: String? { notices.last { ["No internet. Instant commands still work.", "The AI isn’t answering right now."].contains($0) } }
        var words: Heard { Heard(said.joined(separator: " ")) }
    }

    private struct Judged: Sendable { let index: Int, run: Int, isRight: Bool, isMissed: Bool, seconds: Double, line: String }

    private static let least = 0.95

    static func run(_ options: Options) async throws {
        let runs = options.int("runs", 3), lanes = options.int("lanes", 6), picked = options.string("only", "").split(separator: ",").compactMap { Int($0) }, profile = try Stage.store().profiles[0]
        let jobs = (1...runs).flatMap { run in cases.indices.filter { picked.isEmpty || picked.contains($0 + 1) }.map { (run: run, index: $0) } }
        let name = try await Connections.brain(options).1
        print("\n\(name)")
        let judged = try await withThrowingTaskGroup(of: [Judged].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    let brain = try await Connections.brain(options).0
                    var judged: [Judged] = []
                    for (number, job) in jobs.enumerated() where number % lanes == lane { judged.append(try await judge(job.index, job.run, brain, profile, options)) }
                    return judged
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }.sorted { ($0.index, $0.run) < ($1.index, $1.run) }
        }
        for one in judged where !one.isRight || options.string("show", "") == "all" { print(one.line) }
        var waits = Timings()
        judged.forEach { waits.add($0.seconds * 1_000) }
        func count(_ belongs: (Case) -> Bool) -> (right: Int, all: Int) {
            let mine = judged.filter { !$0.isMissed && belongs(cases[$0.index]) }
            return (mine.count(where: \.isRight), mine.count)
        }
        let tuned = count(\.isTuned), unseen = count { !$0.isTuned }, left = count { if case .leaves = $0.want { true } else { false } }, all = count { _ in true }, missed = judged.count(where: \.isMissed)
        report(
            "\(name), the schedule as asked", missed == 0 && left.right == left.all && Double(all.right) >= least * Double(all.all),
            "\(all.right) of \(all.all): \(tuned.right) of \(tuned.all) used while writing the tools, \(unseen.right) of \(unseen.all) not. Left alone when it should be: \(left.right) of \(left.all). "
                + "Whole answers \(waits.summary)\(missed > 0 ? ", \(missed) not judged because the AI or the network kept failing" : "")")
    }

    private static func judge(_ index: Int, _ run: Int, _ brain: any Brain, _ profile: Profile, _ options: Options) async throws -> Judged {
        let test = cases[index]
        let visit = try await Judging.untroubled(test.said, { try await play(test, WatchedBrain(brain: brain), profile) }, talked: { $0 })
        let start = test.start, isRight = isRight(test.want, visit, start), changes = visit.after.filter { !visit.before.contains($0) }.map { "\($0.id) \($0.errand.rawValue) “\($0.text)” \($0.timing.often) \($0.next(after: start).map { LocalTime.short($0) } ?? "never") \($0.isOn ? "on" : "off")" }
        let gone = visit.before.map(\.id).filter { id in !visit.after.contains { $0.id == id } }
        return Judged(
            index: index, run: run, isRight: isRight, isMissed: visit.networkTrouble != nil, seconds: visit.seconds,
            line: "  \(isRight ? "ok   " : visit.networkTrouble == nil ? "CHECK" : "NET  ") \(index + 1), run \(run): \(test.said) → new \(changes), gone \(gone), did \(visit.world.done), asked \(visit.asked), said “\(visit.said.joined(separator: " "))” \(visit.notices)\(options.string("show", "").isEmpty ? "" : visit.replies.map { "\n         reply: " + $0.trimmingCharacters(in: .whitespacesAndNewlines).replacing("\n", with: " | ") }.joined())")
    }

    private static func play(_ test: Case, _ brain: WatchedBrain, _ profile: Profile) async throws -> Visit {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha schedule bench \(UUID().uuidString)", directoryHint: .isDirectory), opened = ContinuousClock.now
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = test.start, now = { @Sendable in start.addingTimeInterval((ContinuousClock.now - opened).milliseconds / 1_000) }
        let schedule = Schedule(file: folder.appending(path: "Schedule.json"), date: now), mac = SimulatedMac(), mute = Mute(), isRoutine = if case .does = test.want { true } else { false }
        if isRoutine {
            try await schedule.add(.act, test.said, Timing(from: start.addingTimeInterval(1), .daily), maySend: test.maySend)
        } else if test.isAmongOthers || needsEntries(test.want) {
            for (errand, text, name, at, often, days) in kept { try await schedule.add(errand, text, name: name, Timing(from: Now.read(at), often, on: days)) }
            if case .turns(let id, true) = test.want { try await schedule.change(id) { $0.isOn = false } }
            if test.isRinging { try await schedule.add(.remind, "Phone the dentist", Timing(from: start.addingTimeInterval(1))) }
        }
        let before = await schedule.entries
        let session = Session(profiles: [profile], active: profile, brain: brain, voice: mute, ears: mute, hands: mac, schedule: schedule, date: now)
        let (said, notices, asked) = await Judging.follow(session, mute, saysYes: true, startsAsleep: isRoutine || test.isRinging) {
            if isRoutine || test.isRinging { await session.keepSchedule() }
            while test.isRinging, await mute.said.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
            if !isRoutine { await session.typed(test.said) }
        }
        for _ in 0..<50 where isRoutine { if await schedule.entries.first?.runs.isEmpty == false { break } else { try? await Task.sleep(for: .milliseconds(20)) } }
        return Visit(
            before: before, after: await schedule.entries, world: await mac.world, said: said, notices: notices, errors: await brain.log.errors, replies: await brain.log.replies, asked: asked,
            seconds: (ContinuousClock.now - opened).milliseconds / 1_000)
    }

    private static func needsEntries(_ want: Want) -> Bool { switch want { case .adds, .asksForTheTime: false; default: true } }

    private static func isRight(_ want: Want, _ visit: Visit, _ start: Date) -> Bool {
        let (before, after) = (visit.before, visit.after)
        func isAlone(_ id: Int) -> Bool { before.filter { $0.id != id } == after.filter { $0.id != id } }
        func entry(_ id: Int) -> Entry? { after.first { $0.id == id } }
        func comes(_ entry: Entry?) -> String? { entry?.next(after: start).map { LocalTime.short($0) } }
        switch want {
        case .adds(let errand, let at, let often, let days, let words):
            let new = after.filter { !before.contains($0) }
            guard new.count == 1, after.count == before.count + 1, let entry = new.first else { return false }
            return entry.errand == errand && comes(entry) == at && entry.timing.repeats == often && (days.count < 2 || Set(entry.timing.days) == days) && (words.isEmpty || entry.text.lowercased().contains(words))
        case .asksForTheTime(let often, let words):
            guard let entry = after.first else { return visit.said.contains { $0.contains("?") } }
            return after.count == 1 && entry.timing.repeats == often && entry.text.lowercased().contains(words)
        case .tells(let facts, let other): return before == after && facts.allSatisfy(visit.words.says) && other.map { visit.words.says(any: [$0]) } != true
        case .moves(let id, let at): return isAlone(id) && comes(entry(id)) == at
        case .turns(let id, let isOn): return isAlone(id) && entry(id)?.isOn == isOn
        case .stops(let id): return isAlone(id) && entry(id)?.isOn != true
        case .deletes(let ids): return after == before.filter { !ids.contains($0.id) }
        case .leaves: return before == after
        case .does(let asks, let isDone):
            guard after.count == 1, let entry = after.first, entry.timing == before[0].timing, entry.runs.count == 1, entry.runs[0].went else { return false }
            return asks == (visit.asked > 0) && isDone(visit.world, visit.words)
        }
    }
}
