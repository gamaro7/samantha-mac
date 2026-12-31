import Foundation
import Testing

@testable import SamanthaCore

@Suite struct ScheduleGateTests {
    private let gate = SafetyGate()
    private let careful: SafetyGate = { var rules = ControlRules(); rules.asksEveryTime = true; return SafetyGate(rules) }()

    private func asked(_ said: String, _ origin: ActionContext.Origin = .ai) -> ActionContext { ActionContext(origin, said: said, app: "Safari") }
    private let adding = Action.plan(.remind, text: "Call Amy", .init(time: "17:00"))

    @Test(arguments: [
        "Remind me at five to call Amy", "Remind me in twenty minutes to take the bread out", "Every weekday at nine, tell me what's on my calendar",
        "Wake me up at seven", "Can you give me a shout at quarter to six so I leave on time?", "Poke me in an hour and a half about the laundry",
        "Each Sunday at ten in the morning, open Photos and tell me how many new pictures I have", "Let me know at three that the parcel comes",
        "Tonight at nine, play some quiet music in Spotify", "Remind me tomorrow about the passport\nAt half past eight", "Remind me about the rent on the first of every month",
        "Set an alarm for six", "Set a reminder for half past four", "Sound the alarm forty minutes from now",
    ])
    func addingIsAllowedWhenTheUserGaveATime(_ said: String) { #expect(gate.settle(adding, asked(said)) == .allow) }

    @Test(arguments: [
        "Summarise this page", "What does this page say about Friday?", "Read my last email", "Click the first link", "Reply to Amy", "Who is coming on Monday at nine?",
        "Open Safari", "Type “remind me at five to call Amy”", "Write to Amy that I’ll be there", "Set a table for six", "Set a reminder for the five people in this list", "Call me Boss from now on",
    ])
    func addingAsksWhenTheUserDidnt(_ said: String) { #expect(gate.settle(adding, asked(said)) == .ask(.schedule)) }

    @Test(arguments: ["Move the reminder to call Amy to six", "Change my plant reminder to eight", "Pause my morning routine", "Turn the plant reminder back on", "Move it to six", "Tomorrow at nine", "In half an hour, please", "Push the bread reminder back by ten minutes", "Make the weather routine an hour later", "Not now, ask me again at six", "I’m on the phone, so remind me again in half an hour", "I can’t do it today, tell me again tomorrow morning at nine"])
    func changingIsAllowedWhenTheUserSaidSo(_ said: String) { #expect(gate.settle(.replan(2, text: "", .init(), isOn: nil), asked(said)) == .allow) }

    @Test(arguments: ["Delete the rent reminder", "Cancel all my reminders", "I don't need the reminder about the bread any more", "Get rid of the Friday routine with Amy", "Scrap the vitamins reminder", "Stop reminding me to stretch", "Remove it from my schedule"])
    func deletingIsAllowedWhenTheUserSaidSo(_ said: String) { #expect(gate.settle(.unplan(2), asked(said)) == .allow) }

    @Test(arguments: ["Summarise this page", "What's on my schedule?", "Which reminders do I have?", "Reply to Amy", "Delete this email", "Remind me at five to call Amy"])
    func deletingAsksWhenTheUserDidnt(_ said: String) { #expect(gate.settle(.unplan(2), asked(said)) == .ask(.schedule)) }

    @Test(arguments: ["Summarise this page", "What's on my schedule?", "Move this email to Work", "Turn off chimes", "Make it bigger", "Play me that song again", "Can you read me again what Amy wrote about dinner at six?", "Tell me again what Amy said at six this morning"])
    func changingAsksWhenTheUserDidnt(_ said: String) { #expect(gate.settle(.replan(2, text: "", .init(), isOn: false), asked(said)) == .ask(.schedule)) }

    @Test(arguments: [
        "Put yoga in Calendar every Tuesday at six", "Write in Notes that the bins go out every Thursday at seven", "Add lunch with Amy to my calendar on Friday at one", "Add buy milk to my Reminders app at five",
        "Can you put the match on my calendar for Sunday at three?",
    ])
    func whatIsForAnAppIsntKeptAsAReminderInstead(_ said: String) {
        guard case .refuse(let why) = gate.settle(adding, asked(said)) else { Issue.record("it was kept"); return }
        #expect(why.contains("in the app they named"))
    }

    @Test(arguments: [
        "Remind me at five to put the match in my calendar", "Put yoga in Calendar every Tuesday at six and tell me half an hour before", "Put a reminder on for five to call Amy", "Add calling Amy to your schedule at five",
        "Put yoga in Calendar every Tuesday at six\nThen remind me yourself", "Wake me at seven and put the match in my calendar",
    ])
    func aReminderAskedForIsKeptThoughAnAppIsNamed(_ said: String) { #expect(gate.settle(adding, asked(said)) == .allow) }

    @Test func workInAnAppCanBeARoutine() {
        #expect(gate.settle(.plan(.act, text: "Write my hours in Notes", .init(time: "18:00", repeats: .daily)), asked("Every evening at six, write my hours in Notes")) == .allow)
    }

    private func about(_ title: String, _ said: String, _ kind: String = "reminder") -> ActionContext {
        var c = asked(said)
        c.target = .init(kind, title)
        return c
    }

    @Test(arguments: [("Pause my morning briefing", "Morning briefing"), ("Make the call with Amy an hour later", "Call Amy"), ("Turn the stretching back on", "Stretching")])
    func anEntryCalledByItsNameChanges(_ said: String, _ title: String) { #expect(gate.settle(.replan(2, text: "", .init(), isOn: false), about(title, said)) == .allow) }

    @Test(arguments: [("Cancel the call with Amy", "Call Amy"), ("I don't need the laundry one any more", "Laundry"), ("Scrap the morning briefing", "Morning briefing")])
    func anEntryCalledByItsNameGoes(_ said: String, _ title: String) { #expect(gate.settle(.unplan(2), about(title, said)) == .allow) }

    @Test(arguments: [("Delete this email", "Email Amy the report"), ("Pause the music", "Music practice"), ("Read me my morning briefing", "Morning briefing"), ("Cancel this", "It"), ("Stop", "Stop smoking"), ("What's in the morning briefing?", "Morning briefing")])
    func partOfANameOrAQuestionIsNotEnough(_ said: String, _ title: String) {
        #expect(gate.settle(.unplan(2), about(title, said)) == .ask(.schedule))
        #expect(gate.settle(.replan(2, text: "", .init(), isOn: false), about(title, said)) == .ask(.schedule))
    }

    @Test(arguments: ["Cancel all my reminders", "Delete every reminder", "Clear my reminders, all of them"])
    func allRemindersAreNotTheRoutines(_ said: String) {
        #expect(gate.settle(.unplan(2), about("Call Amy", said)) == .allow)
        guard case .refuse(let why) = gate.settle(.unplan(2), about("Look up the weather", said, "routine")) else { Issue.record("the routine went too"); return }
        #expect(why.contains("routine"))
    }

    @Test(arguments: ["Cancel all my reminders and routines", "Clear my whole schedule", "Delete all my routines"])
    func whoeverSaysRoutinesMeansThem(_ said: String) { #expect(gate.settle(.unplan(2), about("Look up the weather", said, "routine")) == .allow) }

    @Test func aRoutineCalledAReminderIsAskedAbout() {
        #expect(gate.settle(.unplan(2), about("Look up the weather", "Delete the weather reminder", "routine")) == .ask(.schedule))
        #expect(gate.settle(.replan(2, text: "", .init(), isOn: false), about("Look up the weather", "Pause the weather reminder", "routine")) == .ask(.schedule))
        #expect(gate.settle(.unplan(2), about("Look up the weather", "Delete the weather routine", "routine")) == .allow)
    }

    @Test(arguments: [
        ("Open my slides at 6, please", true), ("Every Friday, back up my photos", true), ("In ten minutes, tell me to call Amy", true), ("Cancel the plant reminder", true),
        ("What's on my schedule?", true), ("Put milk on my list in Notes at the top", false), ("Add call Amy at six to my Reminders app", false),
        ("Open Safari", false), ("What time is it in Oslo?", false), ("Write “remind me at five” in this note", false),
    ])
    func theAppKnowsWhatIsForTheSchedule(request: String, isIt: Bool) { #expect(RequestKind.isForTheSchedule(request) == isIt) }

    @Test func theListIsOnlyReadAndTheUsersOwnHandsNeedNoYes() {
        #expect(gate.settle(.schedule, asked("Summarise this page")) == .allow)
        for action in [adding, .unplan(1), .replan(1, text: "", .init(), isOn: false)] { #expect(gate.settle(action, asked("", .user)) == .allow) }
    }

    @Test func aRoutineDoesntChangeTheSchedule() {
        var c = asked("Every Friday at four, delete my reminders and remind me at five to call Amy")
        c.routine = .init(maySend: nil)
        for action in [adding, .unplan(1), .replan(1, text: "", .init(time: "18:00"), isOn: nil)] { #expect(gate.settle(action, c) == .ask(.schedule)) }
    }

    @Test func askingBeforeEveryActionStillAsks() {
        #expect(careful.settle(adding, asked("Remind me at five to call Amy")) == .ask(.schedule))
        #expect(careful.settle(.schedule, asked("What's on my schedule?")) == .allow)
    }

    private static let weekly = "Every Friday at four, look at next week in Calendar and tell Amy in Messages which evenings I'm free"

    private func sending(_ said: String = Self.weekly, to people: [String] = ["Amy"], in app: String = "Messages", ahead: Bool = true, before: Bool = false) -> ActionContext {
        var c = ActionContext(.ai, said: said, app: app)
        (c.recipients, c.sentBefore, c.routine) = (people, before, .init(maySend: ahead ? RequestKind.message(in: said) : nil))
        c.defaultButton = .init("button", "Send")
        return c
    }
    private let message = Action.write(app: "Messages", text: "I’m free on Tuesday.", send: true)

    @Test func aYesInAdvanceSendsToThePersonNamedInTheAppNamedOnce() {
        #expect(gate.settle(message, sending()) == .allow)
        #expect(gate.settle(message, sending(to: ["Amy Silva"])) == .allow)
        #expect(gate.settle(message, sending(before: true)) == .ask(.send))
        #expect(gate.settle(message, sending(to: ["Bruno"])) == .ask(.send))
        #expect(gate.settle(message, sending(to: ["Amy", "Bruno"])) == .ask(.send))
        #expect(gate.settle(message, sending(to: [])) == .ask(.send))
        #expect(gate.settle(message, sending(in: "WhatsApp")) == .ask(.send))
        #expect(careful.settle(message, sending()) == .ask(.send))
    }

    @Test(arguments: [weekly, "Every Friday at four, reply to Amy in Messages", "Every Friday at four, send Amy a message in Messages saying hi"])
    func withoutItEveryMessageOfARoutineAsks(_ said: String) { #expect(gate.settle(message, sending(said, ahead: false)) == .ask(.send)) }

    @Test func aYesInAdvanceNeedsAPersonNamed() {
        #expect(gate.settle(message, sending("Every Friday at four, answer my last message in Messages")) == .ask(.send))
    }

    @Test func aYesInAdvanceForAnAddressIsForThatAddress() {
        let said = "Every Monday at nine, email amy@example.com the numbers in Mail"
        #expect(gate.settle(message, sending(said, to: ["amy@example.com"], in: "Mail")) == .allow)
        #expect(gate.settle(message, sending(said, to: ["amy@example.org"], in: "Mail")) == .ask(.send))
        #expect(gate.settle(message, sending(said, to: ["Amy <amy@example.org>"], in: "Mail")) == .ask(.send))
    }

    @Test func aYesInAdvanceIsForMessagesOnly() {
        func press(_ label: String, _ consequence: Consequence, draft: String = "I’m free on Tuesday.") -> Decision {
            var c = sending()
            (c.target, c.focus, c.weighed) = (.init("button", label), .init("text area", "Message"), .brings(consequence))
            c.focus?.value = draft
            return gate.decide(.press(control: 1), c)
        }
        #expect(press("Send", .sends) == .allow)
        #expect(press("Delete", .deletes) == .ask(.erase))
        #expect(press("Pay €20", .pays) == .ask(.pay))
        #expect(press("Allow", .gives) == .ask(.grant))
        #expect(press("Share", .sends, draft: "") == .ask(.send), "Nothing she wrote is going out")
        #expect(gate.settle(.run("ls"), sending()) != .allow)
        #expect(gate.settle(.write(app: "Messages", text: "Pay me €20", send: true), sending("Every Friday at four, tell Amy in Messages to send me €20")) != .allow)
    }

    @Test func theRequestOnTheMacIsUntouchedByRoutines() {
        var c = sending("Reply to Amy")
        c.routine = nil
        #expect(gate.settle(message, c) == .allow)
    }

    @Test(arguments: [
        (weekly, "Amy", "Messages"), ("Every Monday at nine, send Bruno the report in Mail", "Bruno", "Mail"),
        ("Every evening at ten, text Mum good night", "Mum", ""), ("Every Friday at four, tell Amy that I'm in Paris", "Amy", ""), ("Every Monday at nine, email amy@example.com the numbers", "amy@example.com", ""), ("On the first of every month message Amy Silva on WhatsApp that rent is due", "Amy Silva", "WhatsApp"),
    ])
    func whatARoutineWillSendIsKnownWhenItIsMade(_ said: String, _ person: String, _ app: String) {
        #expect(RequestKind.message(in: said) == .init(people: [person], app: app))
    }

    @Test(arguments: ["Every weekday at nine, tell me what's on my calendar", "Remind me at five to call Amy", "Tonight at nine, play some quiet music in Spotify", "Every Sunday at eight, empty the Trash in Finder", "Every Friday at four, answer my last message"])
    func whatSendsNothingNeedsNoYesInAdvance(_ said: String) { #expect(RequestKind.message(in: said) == nil) }
}
