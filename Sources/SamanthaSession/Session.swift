import Foundation
import os
import SamanthaBrain
import SamanthaCore

private let sessionLog = Logger.samantha("session")

public actor Session {
    public enum State: Equatable, Sendable { case asleep, listening, thinking, acting, speaking, needsYou, paused }

    public struct Notice: Equatable, Sendable, ExpressibleByStringLiteral {
        public enum Remedy: Sendable { case dismiss, allow, raiseLimit, connect, changeKey, addCredit, manageUsage, signIn, aiSettings }
        public let text: String
        public let remedy: Remedy

        public init(_ text: String, _ remedy: Remedy = .dismiss) { (self.text, self.remedy) = (text, remedy) }
        public init(stringLiteral text: String) { self.init(text) }
    }

    public struct Status: Equatable, Sendable {
        public var state = State.asleep
        public var profile: Profile
        public var heard = LiveText()
        public var saying = ""
        public var notice: Notice?
        public var isMuted = false, hears = true
        public var question: Question?
        public var questions = 0
        public var answerBy: Date?
        public var isAskingAloud = false
        public var doing = ""
        public var steps: [String] = []
        public var isWorking = false
        public var reminders: [Due] = []
        public var routine: Due?

        public init(profile: Profile) { self.profile = profile }
    }

    public enum Chime: Sendable { case awake, asleep, skipped, stopped, timedOut, question }
    public enum SleepReason: String, Sendable { case asked, goodbye, menu, screenLocked, wakePhraseTrial, muted, timedOut, notCalled }
    public enum Update: Equatable, Sendable {
        case status(Status)
        case chime(Chime)
        case used(Usage)
        case happened(Moment)
        case conversationEnded
        case face(FaceWish)
        case planned(Schedule.Change)
    }

    public struct Habits: Equatable, Sendable {
        public var answering: Set<String> = []
        public var wakesByName = true
        public var awake = Duration.seconds(300)
        public var mayBeInterrupted = true
        public var mayRunCommands = false, asksEveryTime = false
        public var writesIn: String?
        public var learns = true
        public init() {}
    }

    public struct Waits: Sendable {
        var memory = Duration.seconds(30 * 60)
        public var answer = Duration.seconds(20)
        public var firstWord = Duration.seconds(8)
        var glance = Duration.milliseconds(400)
        var reading = Duration.seconds(4), naming = Duration.seconds(4), thinkingAside = Duration.seconds(30)
        var follows = Duration.seconds(10)
        var apart = Duration.seconds(4 * 3_600)
        var quiet = Duration.seconds(2)
        var face = Duration.seconds(3)
        var calm = Duration.seconds(30)
        var effect = Duration.seconds(5), list = Duration.milliseconds(1_500)
        public init(memory: Duration = .seconds(30 * 60), answer: Duration = .seconds(20), firstWord: Duration = .seconds(8)) {
            (self.memory, self.answer, self.firstWord) = (memory, answer, firstWord)
        }
    }

    public nonisolated let updates: AsyncStream<Update>
    private let send: AsyncStream<Update>.Continuation

    private var profiles: [Profile]
    private var habits: Habits
    private let brain: any Brain
    private let voice: any Voice
    private let ears: any Ears
    private let hands: any Hands
    private let waits: Waits
    private let limits: WorkLimits
    private let history: History?
    private let lessons: Lessons?
    private let schedule: Schedule?
    private let holdUp: @Sendable () async -> String?
    private let refusal: @Sendable () async -> Notice?

    private var status: Status {
        didSet { if status != oldValue { send.yield(.status(status)) } }
    }
    private var memory = Memory()
    private var lastDone: InstantCommand?
    private var sleepTimer: Task<Void, Never>?
    private var sleepsAt: ContinuousClock.Instant?
    private var memoryTimer: Task<Void, Never>?
    private var greets: Task<Void, Never>?
    private var spokeAt: Date?
    private let openedAt: Date
    private let date: @Sendable () -> Date
    private var isWakeCertain = true
    private var askedOnceMore: Int?
    private var unread: (said: Said, reading: Task<Void, Never>)?

    private var acting: Task<Void, Never>?
    private var acts = 0
    private var waiting: (answer: CheckedContinuation<Verdict, Never>, timer: Task<Void, Never>, since: ContinuousClock.Instant)?

    private enum Verdict: Equatable {
        case yes, no(String), other, silence
        var kept: String { switch self { case .yes: "Yes"; case .no: "No"; case .other, .silence: "No answer" } }
        var refusal: String? { if case .no(let words) = self { words } else { nil } }
    }
    private struct TurnedDown {
        let message: Question
        var said = "", meaning: HeardAnswer.Meaning?
    }
    private var turnedDown: TurnedDown?
    private var openTask: (id: UUID, said: String)?

    private struct Work: Sendable {
        var request: UserRequest
        var rounds: [TurnInput.Message] = []
        var results: [String] = []
        var steps: [String] = []
        var endings: [Int: String] = [:]
        var limits: WorkLimits
        var news: [String] = []
        var isNudged = false, isToldEnglish = false, isToldSetting = false, isToldWhatIsLeft = false
        var sentOn = 0, sentInVain = 0, sentAfter: ContinuousClock.Instant?
        var unfinished: (left: String, round: Int)?
        var learned: String?
        var did: [String] = []
        var isFailing = false
        var hasActed = false
        var problem: String?, noPicture: String?
        var isAsking = false
        var isSecret = false
        var screen = "", outline: [UInt8] = []
        var place = ""
        var lastSeen = "", left: Int?
        var seen: Snapshot?
        var doneNow: [Action] = []
        var doneOnScreen: [Action] = [], lastDone: ContinuousClock.Instant?
        var asked: [Action] = [], looks = Looks(), lastNew = 0, lastAhead = 0
        var unproven: Action?, told: [Action] = [], insisted: [Action] = [], silent: [Action] = [], missed: [Action] = [], isAgreed = false, isToldToAnswer = false
        var mustAnswer: Bool { isToldToAnswer || looks.isOver }
        var isLong: Bool { rounds.count >= 2 * Self.roundsOfALongJob }
        private static let roundsOfALongJob = 6
        var turns = 0, isWeighed = false, openable: [String] = [], named = 0
        private static let mostNamed = 20
        var thinksItOver: Bool { turns >= 3 || isWeighed }
        private var mayThinkOn: Bool { turns > 1 && closing == .open && !mustAnswer }
        var isUnweighed: Bool { mayThinkOn && !thinksItOver }
        var mayLookFurther: Bool { mayThinkOn && openable.count > named }
        mutating func saw(_ openable: [String]) { self.openable += openable.filter { !self.openable.contains($0) } }
        mutating func unopened() -> String {
            defer { named = openable.count }
            return openable.count == named ? "" : " " + Session.alsoThere(openable.dropFirst(named).suffix(Self.mostNamed))
        }
        var avoided: [Action] = []
        var toldOnce: Set<Question> = [], refused: [(action: Action, question: String, screen: String)] = [], refusals = 0
        var allowed: [Question: Question] = [:], agreed: AgreedDeletion?
        var isTyped = false
        var heard = ""
        var parting: SpokenControl?
        var tried: String?
        var stoppedFor = ""
        var before = ""
        var routine: (due: Due, began: Date)?, trouble: String?, again = 0, planned: Set<Int> = [], knowsTheSchedule = false, hasUsedTheSchedule = false, readings: Set<String> = [], halves: [String: HalfOfTheDay.Half] = [:], hasToldTheTime = false, closing = Closing.open
        mutating func leave(for place: String) {
            defer { self.place = place }
            guard place != self.place, let last = rounds.lastIndex(where: { $0.role == .user }) else { return }
            rounds[last] = .init(.user, lastSeen, screenshot: rounds[last].screenshot)
            left = last
        }
        mutating func finished(_ step: Action, at time: ContinuousClock.Instant) {
            doneNow.append(step)
            if step.acts { (hasActed, lastDone) = (true, time) }
            if step.mayMiss { unproven = step }
        }
        mutating func goesOnChecking() -> Bool {
            guard closing == .open, !mustAnswer, refused.isEmpty else { return false }
            (sentInVain, sentAfter, sentOn) = (lastDone == sentAfter ? sentInVain + 1 : 0, lastDone, sentOn + 1)
            return sentInVain < 2 && sentOn <= 6
        }
        mutating func forgetSteps() {
            (doneOnScreen, doneNow, unproven, isToldToAnswer) = ([], [], nil, false)
            (told, silent, missed, avoided, refused, refusals) = ([], [], [], [], [], 0)
        }
        mutating func forgetLooksInVain() {
            guard looks.inVain > 0 else { return lastNew = rounds.count }
            if looks.isTimeToTell { forget(from: lastNew) }
        }
        mutating func forget(from first: Int) {
            guard first + 1 < rounds.count - 1 else { return }
            rounds.removeSubrange(first + 1..<rounds.count - 1)
            if let left, left > first { self.left = nil }
        }
        mutating func forgetPictures() { for index in rounds.indices where index != left { rounds[index].screenshot = nil } }
        var thinksHard: Bool { hasUsedTheSchedule || request.routine == nil && RequestKind.isForTheSchedule(allSaid) }
        var allSaid: String { before.isEmpty ? request.said : before + "\n" + request.said }
        var ended: [String] { steps.indices.map { endings[$0] ?? "\(steps[$0]) (cut off, so it may not have happened)" } }
    }
    private struct Held: Sendable {
        let work: Work, place: String
    }
    private var work: Work?
    private var shown: Snapshot?
    private var pictured: (width: Int, height: Int)?
    private var secretAsked: (asked: Secret.Asked, lines: Int)?
    private var saidBeforeRound = 0
    private var held: Held?
    private var waited = Duration.zero

    private struct Before: Sendable {
        let work: Work?
        let held: Held?
        let glide: InstantCommand?
        let memory: Memory
        let said: Moment
        var stopped: Work? { held?.work ?? work.flatMap { $0.stoppedFor.isEmpty ? nil : $0 } }
    }

    private struct Reply {
        let id: Int
        let question: String
        var news: [String] = []
        var place = ""
        var sentences: [String] = []
        var held: [String] = []
        var heard: [String] = []
        var isComplete = false
        var isUnheard = false
        var before: Before?
        var isHers = false
        var hasSpoken = false
        var spoken: String { heard.joined(separator: " ") }
        var given: String { isUnheard ? sentences.joined(separator: " ") : spoken }
    }
    private var reply: Reply?
    private var replies = 0
    private var asking: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    private var isHearing = false, isFaceUp = false, isCovered = false, isLocked = false
    private var keeping: [Task<Void, Never>] = []
    private var lookedAt: Date?, whys: [Int: String] = [:], settled: [Int: Date] = [:]
    private var wanted: Int?, tries: [Int: Int] = [:]
    private var blockedSince: ContinuousClock.Instant?
    private var isVisiting = false
    private var device: String?
    private var own: [OwnSetting] = [], apps: [String] = []
    private let settings: @Sendable () async -> [OwnSetting]
    private var warmed: (instructions: String, tools: Toolset, at: ContinuousClock.Instant)?
    private var given = 0, glides = 0
    private var isVoiceDone = true
    private var questionsAloud: [(sentence: String, number: Int)] = []
    private var readingQuestion: Int?
    private var quietSince: ContinuousClock.Instant?
    private var turn: (at: ContinuousClock.Instant, was: String)?
    private var isOverheard = false
    private var lastSpoken = ""
    private var isFollowingHer = false
    private var ignoredAt: ContinuousClock.Instant?
    private var began = "", beganAt: ContinuousClock.Instant
    private var isNamed = false
    private var hasAsked = false
    private let clock: Timekeeper
    private var isHeld = false
    private var ready: String?

    public init(
        profiles: [Profile], active: Profile, habits: Habits = Habits(), brain: any Brain, voice: any Voice, ears: any Ears,
        hands: any Hands, waits: Waits = Waits(), limits: WorkLimits = WorkLimits(), history: History? = nil, lessons: Lessons? = nil, schedule: Schedule? = nil,
        holdUp: @escaping @Sendable () async -> String? = { nil }, clock: Timekeeper = Timekeeper(), date: @escaping @Sendable () -> Date = { .now }, refusal: @escaping @Sendable () async -> Notice? = { nil },
        settings: @escaping @Sendable () async -> [OwnSetting] = { [] }
    ) {
        (self.clock, self.settings, self.date, openedAt, beganAt) = (clock, settings, date, date(), clock.now())
        (self.profiles, self.habits, self.brain, self.voice, self.ears) = (profiles, habits, brain, voice, ears)
        (self.hands, self.waits, self.limits, self.history, self.lessons, self.refusal) = (hands, waits, limits, history, lessons, refusal)
        (self.schedule, self.holdUp) = (schedule, holdUp)
        status = Status(profile: active)
        (updates, send) = AsyncStream.makeStream()
    }

    public static func isComplete(_ text: String, profiles: [Profile]) -> Bool {
        let spoken = profiles.lazy.compactMap { WakePhrase($0).request(in: text) }.first ?? text
        if profiles.contains(where: { SpokenControl.parse(spoken, active: $0, all: profiles) != nil }) { return true }
        return InstantCommand.parse(spoken)?.isWhole ?? false
    }

    public func listen() async {
        status.notice = nil
        guard waiting == nil else { return }
        await endReply()
        if status.state == .asleep {
            await ears.startOver()
            isHearing = false
        }
        await wake()
    }

    public func finishTalking() async { await ears.finishNow() }

    public func typed(_ text: String) async { await typed(text, from: .mac) }

    public func fromPhone(_ text: String) async { await typed(text, from: .phone) }

    public func answerFromPhone(_ yes: Bool, to question: Int, faceID: Bool) {
        guard !yes || faceID || status.question?.needsFaceID == false else { return }
        answer(yes, to: question)
    }

    private func typed(_ text: String, from place: UserRequest.Place) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if waiting != nil { return await answered(text, byHand: place == .mac, isTyped: true, from: place) }
        if !isBusy { await wake() }
        await take(text, isTyped: true, isForHer: true, from: place)
    }

    public func stop() async {
        let wasBusy = isAtWork
        stopWatching()
        dropAction()
        letGo()
        await endReply()
        if wasBusy { send.yield(.chime(.stopped)) }
        await rest()
    }

    private func skipping() async {
        if status.state == .speaking { await skip() } else { await rest() }
    }

    private func skip() async {
        send.yield(.chime(.skipped))
        await hold(false)
        await voice.skip()
    }

    public func dismiss() { status.notice = nil }

    public func changedAI() {
        warmed = nil
        if status.state != .asleep { warmUp() }
    }

    public func hears(_ on: Bool, isMuted: Bool) async {
        guard on != status.hears || isMuted != status.isMuted else { return }
        (status.hears, status.isMuted, status.heard) = (on, isMuted, LiveText())
        if !on, status.state == .listening { await sleep(nil, because: .muted) }
    }

    public func sleep(because reason: SleepReason = .asked) async {
        stopWatching()
        await sleep(.asleep, because: reason)
    }

    public func use(_ id: String) async {
        guard let profile = profiles.first(where: { $0.id == id }), profile != status.profile else { return }
        status.profile = profile
        warmUp()
    }

    public func use(_ habits: Habits) {
        guard habits != self.habits else { return }
        self.habits = habits
        if status.state == .listening { keepAwake() }
    }

    public func setProfiles(_ new: [Profile]) {
        profiles = new
        guard let now = new.first(where: { $0.id == status.profile.id }) ?? new.first, now != status.profile else { return }
        status.profile = now
        if status.state != .asleep { warmUp() }
    }

    public func tryVoice(_ sentence: String, _ name: String) async {
        await endReply()
        await rest()
        given += 1
        await voice.say(sentence, as: name)
    }

    private var remembered = ""
    private var instructions: String {
        let text = Instructions.text(for: status.profile, writesIn: habits.writesIn, apps: apps, settings: own)
        return remembered.isEmpty ? text : text + "\n\n" + remembered
    }

    private var tools: Toolset { habits.mayRunCommands ? .macAndShell : .mac }

    public func remember(_ notes: String) { remembered = notes }

    public func showsFace(_ isUp: Bool) { isFaceUp = isUp }
    public func wearsCover(_ isUp: Bool) { isCovered = isUp }
    public func isMacLocked(_ isLocked: Bool) { self.isLocked = isLocked }
    public func isUsed(from device: String?) { self.device = device }

    public func heard(_ event: HearingEvent, from place: UserRequest.Place = .mac) async {
        switch event {
        case .started:
            isOverheard = place == .mac && mayStillHearHerself
            lineBegan()
            isHearing = true
            guard status.state != .asleep else { return }
            readAhead()
            sleepTimer?.cancel()
            if isBusy, habits.mayBeInterrupted || !isTalking { await hold(true) }
            warmUp()
        case .partial(let live):
            if status.state == .asleep {
                guard await wakeIfCalled(live.text, isUnfinished: true) else { return }
                isWakeCertain = false
                warmUp()
            }
            sleepTimer?.cancel()
            if status.state == .listening { status.heard = withoutWakePhrase(live) }
        case .paused: if status.state != .asleep { readAhead() }
        case .finished, .nothing:
            isHearing = false
            if case .finished(let text, _) = event { await finished(text, from: place) } else { await goOn() }
            if isHeld, !isHearing { await hold(false) }
        case .failed(let problem): failed(Notice("My ears failed: \(problem)"))
        }
    }

    private func goOn() async {
        status.heard = LiveText()
        if waiting == nil, acting == nil, !isBusy { await rest() }
    }

    private func failed(_ notice: Notice) {
        guard status.notice != notice else { return }
        status.notice = notice
        happened(.failed, notice.text)
    }

    static let saidHerName = "The user said your name, so this is for you."
    static let spokeOnThePhone = "The user spoke into their paired device, so this is for you."
    static let typedToHer = "The user typed this to you, so it is for you."
    static let leftOutHerName = " They didn't say your name. Settle first who they were talking to: you, or a person in the room or on the phone. If it was a person, call ignore and write nothing."
    static let whileFaceToFace = " Words about when you come up, go away or show your work are for you."

    static func planned(_ count: Int, for request: UserRequest) -> String {
        guard request.routine == nil else { return "" }
        return (count == 0 ? "" : " \(count == 1 ? "One thing is" : "\(count) things are") on your schedule: look there before you say what is or isn't planned.")
            + (RequestKind.saysHowOften(request.said) ? " They said how often, so that is for your schedule, not for now, unless it is something to write down or to keep in an app they named." : "")
    }

    private func you(from place: UserRequest.Place) -> String {
        let device = device.map { ", \(Snapshot.quote($0, 60))," } ?? ""
        return (isFaceUp ? "You are Face to Face now." : "You are not Face to Face now.") + (place == .phone ? " The user is at their paired device\(device) not at this Mac." : isCovered ? " The cover is up, so nobody is at this Mac." : " The user is at this Mac.")
    }

    private func tookTurn(_ was: String? = nil) {
        turn = (clock.now(), was ?? (status.state == .asleep ? "you woke" : hasAsked ? "your question" : "your last turn"))
        ignoredAt = nil
    }

    private func lineBegan() {
        beganAt = clock.now()
        isFollowingHer = isTalking || ignoredAt == nil && turn.map { clock.now() - $0.at < waits.follows } ?? false
        began = whenBegun
    }

    private var whenBegun: String {
        if isTalking { return "The user began while you were speaking." }
        if isAtWork { return "The user began while you were in the middle of a task." }
        guard let turn else { return "" }
        let now = clock.now(), since = { (then: ContinuousClock.Instant) in "\((now - then).components.seconds) seconds after" }
        return "The user began " + (ignoredAt.map { since($0) + " a line you ignored, whose talk may still be going on, and " } ?? "") + since(turn.at) + " \(turn.was)."
    }

    private var isGliding: Bool { isAtWork && lastDone?.glide != nil }

    private func readAhead() {
        guard !isGliding else { return }
        Task { [hands] in await hands.prepare() }
    }

    private func finished(_ text: String, from place: UserRequest.Place) async {
        isNamed = caller(text) != nil || WakePhrase(status.profile).isNamed(in: text)
        let isWaking = status.state == .asleep || !isWakeCertain
        if status.state == .asleep {
            guard await wakeIfCalled(text) else { return }
        } else if waiting != nil {
            return await answered(caller(text)?.request ?? text, byHand: false, from: place)
        } else if !isWakeCertain, caller(text) == nil {
            isWakeCertain = true
            return await sleep(nil, because: .notCalled)
        } else if status.state != .speaking {
            await useCalledProfile(text)
        }
        isWakeCertain = true
        let called = caller(text), isCalled = called != nil
        if let called, isWaking || isOnlyCalled(text) || WakePhrase(called.profile).isGreeted(in: text), !hasOwnChime(control(in: called.request, isForHer: true)) {
            send.yield(.chime(.awake))
        }

        if isTalking, !habits.mayBeInterrupted, !isCalled, SpokenControl.parse(text, active: status.profile, all: profiles) == nil {
            status.heard = LiveText()
            return
        }
        let isReplying = reply != nil, words = Words.normalized(text)
        let said = reply?.spoken ?? (place == .mac && isOverheard ? lastSpoken : "")
        let mayAnswer = said.contains("?") && words.count <= 4
        let isEcho = EchoCheck.isEcho(heard: text, of: said)
        let isUnmeant = isReplying ? isEcho || Self.nods.contains(words.joined(separator: " "))
            : (isEcho || EchoCheck.isEnd(heard: text, of: said)) && SpokenControl.parse(text, active: status.profile, all: profiles) == nil
        if !mayAnswer, isUnmeant {
            status.heard = LiveText()
            if !isReplying { await rest() }
            return
        }
        if isReplying { await useCalledProfile(text) }

        guard let request = caller(text)?.request ?? Optional(text), !Words.normalized(request).isEmpty else {
            if reply != nil { await endReply() }
            status.heard = LiveText()
            tookTurn("the user called you")
            await rest()
            return isCalled ? greetWhenQuiet(text, from: place) : ()
        }
        await take(request, isForHer: place == .phone || isFollowingHer || isNamed, from: place)
    }

    private func lastSpoke() async -> Date? {
        let last = if let spokeAt { spokeAt } else { await history?.last(.reply, before: openedAt) }
        return last.flatMap { .seconds(date().timeIntervalSince($0)) >= waits.apart ? $0 : nil }
    }

    static let greetsCaller = "They only said your name now. Greet them for this time of day, by a name you may call them, and ask how their day is going or was."
    static let greetsFirst = "Your first words now are a greeting for this time of day with a name you may call them, like “Good evening, Amy.”, and what they asked comes right after it. "
        + "In a task, done begins with the greeting. Don't ask about their day."

    private func isOnlyCalled(_ said: String) -> Bool { caller(said).map { Words.normalized($0.request).isEmpty } ?? false }

    private func greeting(for said: String) async -> String {
        guard reply?.hasSpoken == false, let last = await lastSpoke() else { return "" }
        return "You last spoke to the user \(LocalTime.apart(last, date())) ago, on \(LocalTime.now(last)). \(isOnlyCalled(said) ? Self.greetsCaller : Self.greetsFirst)"
    }

    private func greetWhenQuiet(_ called: String, from place: UserRequest.Place) {
        greets?.cancel()
        greets = Task {
            guard await lastSpoke() != nil else { return }
            repeat { try? await clock.sleep(waits.quiet) } while isHearing && !Task.isCancelled
            guard !Task.isCancelled, status.state == .listening, !isAtWork else { return }
            await ask(called, isTyped: false, isAnswer: false, from: place)
        }
    }

    private static let nods: Set<String> = [
        "yeah", "yes", "yep", "ok", "okay", "mm", "mhm", "mm hmm", "mmhmm", "hmm", "hm", "uh huh", "right", "sure", "i see", "oh", "ah", "uh", "um",
    ]

    private func control(in text: String, isForHer: Bool) -> SpokenControl? {
        let control = SpokenControl.parse(text, active: status.profile, all: profiles)
        return switch control {
        case .sleep where !isForHer: nil
        case .stop where !isForHer && !isAtWork: nil
        case .face(.goAway) where !isForHer, .face(.show) where !isForHer && !isFaceUp, .face(.hide) where !isFaceUp, .face(.justHer) where !isFaceUp: nil
        default: control
        }
    }

    private func take(_ text: String, isTyped: Bool = false, isForHer: Bool, from place: UserRequest.Place) async {
        greets?.cancel()
        let isAnswer = answers(text)
        status.notice = nil
        status.heard = LiveText(final: text)
        let profile = status.profile, words = WakePhrase(profile).withoutName(text)
        if !status.reminders.isEmpty, let answer = ReminderAnswer.parse(words, isForHer: isForHer) { return await answered(answer) }
        isVisiting = false
        if isGliding, Glide.isPaused(by: words) { return await stop() }
        let control = control(in: text, isForHer: isForHer)
        switch control {
        case .stop: return await stop()
        case .sleep, .face: return await follow(control)
        case .skip: return await skipping()
        case .carryOn where held != nil: return await carryOn(from: place)
        case .carryOn where reply != nil: return await hold(false)
        case .switchTo(let id):
            await endReply()
            await use(id)
            let name = status.profile.callsYou.first.map { ", \($0)" } ?? ""
            return await announce("\(status.profile.name) here\(name).")
        case .carryOn, nil: break
        }

        if let command = InstantCommand.parse(text, to: WakePhrase(profile)).flatMap({ $0.resolved(after: lastDone) }), isForHer || !command.isForHerAlone, command != .leaving || !isCovered {
            if command == .cover, work != nil { return await cover(during: UserRequest(text, from: place), saying: words, isTyped: isTyped) }
            if command == .leaving, reply?.isComplete == false, let work { await setAside(work, because: Self.leaving) } else { await endReply() }
            let did = command == .leaving ? Action.cover.did(on: nil) : words
            let saying = isAnswer || Secret.isMentioned(in: words) ? Secret.notKept : did.prefix(1).uppercased() + did.dropFirst()
            return await act(command, UserRequest(text, from: place), saying: saying, isTyped: isTyped, isAnswer: isAnswer)
        }
        if held != nil, let goesOn = Question.answer(text) {
            if goesOn { return await carryOn(from: place) }
            letGo()
            return await rest()
        }
        await ask(words.isEmpty ? text : words, isTyped: isTyped, isAnswer: isAnswer, parting: isForHer ? nil : self.control(in: text, isForHer: true), from: place)
    }

    private func hasOwnChime(_ control: SpokenControl?) -> Bool {
        switch control {
        case .sleep, .face(.goAway): true
        case .stop: isAtWork
        case .skip: status.state == .speaking
        default: false
        }
    }

    private func follow(_ control: SpokenControl?) async {
        switch control {
        case .sleep:
            if isFaceUp { send.yield(.face(.rest)) }
            await sleep(because: .goodbye)
        case .face(let wish):
            send.yield(.face(wish))
            tookTurn()
            if wish == .goAway { await sleep(because: .goodbye) } else { await goOn() }
        default: await rest()
        }
    }

    static let notFaceToFace = "The screen didn't change. Face to Face stays away during setup, while a permission is missing, and while the user types to you."
    static let staysAway = "Not possible now, and no setting changes that: the user is at their device, and Face to Face is only for someone at this Mac. Tell them so in one sentence."

    private func carryOut(_ wish: FaceWish) async -> String? {
        guard work?.request.place != .phone else { return Self.staysAway }
        let isUp = wish == .show, asked = clock.now()
        send.yield(.face(wish))
        while isFaceUp != isUp, clock.now() - asked < waits.face, !Task.isCancelled { try? await clock.sleep(.milliseconds(50)) }
        return isFaceUp == isUp ? nil : Self.notFaceToFace
    }

    private enum Ending: Equatable {
        case done, landed(String), text(String), problem(String, hint: String), lost(String), declined(String, no: String? = nil), allowedBefore(Question), doneBefore(String), stopped(isBegun: Bool), avoidable(String)
        var isDone: Bool { switch self { case .done, .landed, .text: true; default: false } }
        var told: String? { switch self { case .text(let told), .problem(let told, _): told; default: nil } }
    }

    private func act(_ command: InstantCommand, _ request: UserRequest, saying words: String, isTyped: Bool = false, isAnswer: Bool = false) async {
        dropAction()
        sleepTimer?.cancel()
        hasAsked = false
        let id = acts, turn = replies, isKeptInMemory = !words.isEmpty && words != Secret.notKept && !Secret.isPrivate(request.said)
        if command.glide != nil { lastDone = command }
        let (moment, end) = AsyncStream.makeStream(of: Never.self)
        acting = Task {
            let ending = await self.settle(self.performing(isGlide: command.glide != nil) { await self.hands.perform(command, for: request) })
            if case .problem(let problem, _) = ending, command.mayMeanMore {
                await self.handOver(request, id, tried: problem, isTyped: isTyped, isAnswer: isAnswer)
            } else {
                if !words.isEmpty { self.record(ending, words) }
                let isKept = id == self.acts && ending.isDone
                if isKept, turn == self.replies { self.lastDone = command.repeatable(after: self.lastDone) }
                await self.acted(ending, id)
                if command.isForHerAlone, let told = ending.told { await self.announce(told) } else if id == self.acts, self.held?.work.stoppedFor == Self.leaving { await self.carryOn(from: request.place) }
                if isKept, isKeptInMemory, command.glide == nil { await self.remember(instant: request, saying: words) }
            }
            end.finish()
        }
        if let glide = command.glide {
            await isStillActing(id, Action.glide(control: nil, glide).doing(on: nil))
            if isKeptInMemory { await remember(instant: request, saying: words) }
            return
        }
        Task {
            try? await clock.sleep(.milliseconds(250))
            await self.isStillActing(id, "Working on it")
            end.finish()
        }
        for await _ in moment {}
    }

    private func cover(during request: UserRequest, saying words: String, isTyped: Bool) async {
        let ending = await settle(await hands.perform(InstantCommand.cover, for: request))
        if case .problem(let problem, _) = ending { return await ask(words, isTyped: isTyped, isAnswer: false, tried: problem, from: request.place) }
        record(ending, words)
        await goOn()
    }

    private func happened(_ kind: Moment.Kind, _ text: String, detail: String? = nil) {
        let isHidden = work?.isSecret == true && (kind == .reply || kind == .question)
        send.yield(.happened(Moment(kind, isHidden ? Secret.notKept : text, detail: detail, by: status.profile.name)))
    }

    private func wasHers() {
        guard let said = reply?.before?.said, reply?.isHers == false else { return }
        reply?.isHers = true
        hasAsked = false
        send.yield(.happened(said))
    }

    static let answerLines = 3

    private func answers(_ text: String) -> Bool {
        guard let secretAsked else { return false }
        let isAnswer = Secret.answers(text, secretAsked.asked)
        self.secretAsked = isAnswer || secretAsked.lines <= 1 ? nil : (secretAsked.asked, secretAsked.lines - 1)
        return isAnswer
    }

    static let cutOff = "It was cut off, so it may not have happened."

    private func record(_ ending: Ending, _ done: String) {
        switch ending {
        case .done, .landed, .text: happened(.did, done)
        case .problem(let problem, _), .lost(let problem): happened(.failed, done, detail: problem)
        case .stopped(isBegun: true): happened(.failed, done, detail: Self.cutOff)
        case .declined, .allowedBefore, .doneBefore, .stopped, .avoidable: break
        }
    }

    private func remember(instant request: UserRequest, saying words: String) async {
        let place = await hands.place()
        memory.add(asked: Snapshot.turn(request.said, on: place, at: date()), answered: Snapshot.did(words), replacingTheSame: true)
    }

    private func handOver(_ request: UserRequest, _ id: Int, tried: String, isTyped: Bool, isAnswer: Bool) async {
        guard id == acts else { return }
        acting = nil
        await ask(request.said, isTyped: isTyped, isAnswer: isAnswer, tried: tried, from: request.place)
    }

    private func acted(_ ending: Ending, _ id: Int) async {
        guard id == acts else { return }
        acting = nil
        status.isWorking = false
        tookTurn()
        switch ending {
        case .problem(let problem, _), .lost(let problem): status.notice = Notice(problem)
        case .done, .landed, .text, .declined, .allowedBefore, .doneBefore, .stopped, .avoidable: break
        }
        await rest()
    }

    private func isStillActing(_ id: Int, _ doing: String) async {
        guard id == acts, acting != nil, waiting == nil else { return }
        (status.doing, status.isWorking, status.steps) = (doing, true, [])
        await enter(.acting)
    }

    private func settle(_ outcome: ActionOutcome, of action: Action? = nil, avoiding: (Question) async -> Ending? = { _ in nil }) async -> Ending {
        var outcome = outcome, allowed: [Question: Question] = [:], known: (step: StepToWeigh, kind: Consequence)?, agreed: AgreedDeletion?
        while true {
            switch outcome {
            case .done, .landed, .text:
                work?.allowed.merge(allowed) { $1 }
                if action?.acts == true, action?.mayShowMore == false { work?.agreed = agreed }
                if !allowed.isEmpty { work?.isAgreed = true }
                return switch outcome { case .landed(let place): .landed(place); case .text(let text): .text(text); default: .done }
            case .problem(let problem, let hint): return .problem(problem, hint: hint)
            case .lost(let lost): return .lost(lost)
            case .doneBefore(let why): return .doneBefore(why)
            case .stopped(let isBegun): return .stopped(isBegun: isBegun)
            case .question(let asked, let go):
                let question = known.map { asked.about($0.step) } ?? asked
                let before = known.flatMap { agreedBefore(leadingTo: $0.step, $0.kind) }
                let yes = question.isMessage || before != nil || work?.toldOnce.contains(question) == true ? nil : work?.allowed[question]
                if yes != nil, known == nil { return .allowedBefore(question) }
                if let ending = await avoiding(question) { return ending }
                if let before, let window = known.flatMap({ before.compared(with: $0.step) }), await isSame(window, by: AgreedDeletion.comparingTheWindow), !Task.isCancelled {
                    work?.agreed = nil
                    allowed[question] = before.card
                    outcome = await go()
                    continue
                }
                let card = await named(question, known)
                if let yes, await isStillCovered(card, by: yes) { return .allowedBefore(question) }
                work?.agreed = nil
                guard let verdict = await verdict(on: card) else { return .declined(Self.left(question, .other)) }
                happened(.question, card.text, detail: verdict.kept)
                guard verdict == .yes, !Task.isCancelled else {
                    guard !question.isMessage, let work, work.stoppedFor.isEmpty, let action, let refusal = verdict.refusal else { return .declined(Self.left(question, verdict)) }
                    self.work?.refused.append((action, question.text, work.screen))
                    return .declined(Self.left(question, verdict), no: refusal)
                }
                if question.isMessage { turnedDown = nil }
                allowed[question] = card
                agreed = known.flatMap { known in work.flatMap { AgreedDeletion(card, known.step, known.kind, for: $0.request.id) } }
                await enter(.acting)
                outcome = await go()
            case .weigh(let step, let go):
                let weighed = await weighed(step.question)
                known = if case .brings(let kind) = weighed, kind != .none { (step, kind) } else { nil }
                outcome = await go(weighed)
            }
        }
    }

    private func agreedBefore(leadingTo step: StepToWeigh, _ kind: Consequence) -> AgreedDeletion? {
        guard !habits.asksEveryTime, let work, let agreed = work.agreed, agreed.leads(to: step, kind, for: work.request.id) else { return nil }
        return agreed
    }

    private func isStillCovered(_ card: Question, by yes: Question) async -> Bool {
        guard let both = card.compared(after: yes) else { return true }
        return await isSame(both, by: AgreedDeletion.comparing)
    }

    private func isSame(_ both: String, by instructions: String) async -> Bool {
        let (isSame, used) = await brain.isSame(both, by: instructions, within: waits.thinkingAside, clock: clock)
        send.yield(.used(used))
        return isSame
    }

    private func named(_ question: Question, _ known: (step: StepToWeigh, kind: Consequence)?) async -> Question {
        guard let known, question.canBeNamed else { return question }
        let (words, used) = await brain.sentence(for: known.step, as: known.kind, within: waits.naming, clock: clock)
        send.yield(.used(used))
        return question.named(words)
    }

    private func weighed(_ step: String) async -> Weighed {
        guard await refusal() == nil else { return .unanswered }
        async let byTheLines = weighed(step, by: Consequence.byTheLines)
        let first = await weighed(step, by: Consequence.instructions)
        return first == .brings(.none) ? await byTheLines : first
    }

    private func weighed(_ step: String, by instructions: String) async -> Weighed {
        let first = await looked(at: step, by: instructions)
        guard case .brings(let kind) = first, kind != .none, brain.hasAStrongerModel else { return first }
        let (isHarmless, used) = await brain.callsHarmless(step, by: instructions, within: waits.thinkingAside, clock: clock)
        send.yield(.used(used))
        return isHarmless ? .brings(.none) : first
    }

    private func looked(at step: String, by instructions: String) async -> Weighed {
        let limit = patience, pause = limit / 4
        return await withTaskGroup(of: (answer: String?, used: Usage).self) { [brain, clock, send] looks in
            for wait in [.zero, pause] {
                looks.addTask {
                    guard (try? await clock.sleep(wait)) != nil else { return (nil, Usage()) }
                    return await brain.askAside(step, instructions: instructions, within: limit - wait, clock: clock)
                }
            }
            var weighed = Weighed.unanswered
            for await (answer, used) in looks {
                send.yield(.used(used))
                guard weighed == .unanswered, let brings = Consequence(answer: answer) else { continue }
                weighed = .brings(brings)
                looks.cancelAll()
            }
            return weighed
        }
    }

    private func verdict(on question: Question) async -> Verdict? {
        while waiting != nil, !Task.isCancelled { try? await clock.sleep(.milliseconds(50)) }
        guard !Task.isCancelled else { return nil }
        sleepTimer?.cancel()
        let asked = clock.now(), isAloud = reply != nil || question.isOffer
        defer { waited += clock.now() - asked }
        status.questions += 1
        return await withCheckedContinuation { answer in
            waiting = (answer, waitForAnswer(whileReading: isAloud), asked)
            (status.question, status.isAskingAloud, status.saying, status.state) = (question, isAloud, "", .needsYou)
            send.yield(.chime(.question))
            Task { [ears] in await ears.attend(.awake) }
            Task { await self.ask(aloud: question) }
        }
    }

    private static let longestReading = Duration.seconds(60)

    private func waitForAnswer(whileReading: Bool = false) -> Task<Void, Never> {
        let wait = whileReading ? waits.answer + Self.longestReading : waits.answer
        status.answerBy = whileReading ? nil : Date.now.addingTimeInterval(wait.milliseconds / 1_000)
        return Task {
            try? await clock.sleep(wait)
            if !Task.isCancelled { self.answer(.silence) }
        }
    }

    private func restartWait(whileReading: Bool) {
        guard let (answer, timer, since) = waiting else { return }
        timer.cancel()
        waiting = (answer, waitForAnswer(whileReading: whileReading), since)
    }

    private func ask(aloud question: Question) async {
        guard status.isAskingAloud, waiting != nil, status.question == question else { return }
        questionsAloud.append((question.spoken, status.questions))
        await sayMore(question.spoken)
    }

    public func answer(_ yes: Bool, to question: Int) {
        guard waiting != nil, question == status.questions, !yes || couldBeRead(by: clock.now()) else { return }
        answer(yes ? .yes : .no(""))
    }

    private func couldBeRead(by moment: ContinuousClock.Instant) -> Bool { waiting.map { moment - $0.since >= waits.glance } ?? false }

    private func answer(_ verdict: Verdict) {
        unread?.reading.cancel()
        unread = nil
        guard let (answer, timer, _) = waiting else { return }
        if verdict.refusal != nil, let question = status.question, question.isMessage { turnedDown = TurnedDown(message: question) }
        timer.cancel()
        waiting = nil
        if readingQuestion == status.questions {
            readingQuestion = nil
            Task { [voice] in await voice.skip() }
        }
        (status.question, status.answerBy) = (nil, nil)
        answer.resume(returning: verdict)
    }

    public func userTookOver() async {
        guard status.isWorking, waiting == nil else { return }
        if acting != nil {
            dropAction()
            status.notice = "You took over, so I stopped."
            return await rest()
        }
        guard var work else { return }
        work.results.append("The user used the mouse or keyboard, so you were paused. The screen may have changed.")
        await setAside(work, because: Self.tookOver)
        if isHearing { return await rest() }
        await announce(Self.pausedForYou)
    }

    private func setAside(_ work: Work, because why: String) async {
        var work = work
        (work.stoppedFor, work.limits) = (why, limits)
        let place = reply?.place ?? ""
        await endReply(isOver: false)
        held = Held(work: work, place: place)
    }

    private func letGo() {
        guard let left = held else { return }
        held = nil
        ended(left.work, trouble: Self.stoppedRoutine)
        memory.add(
            asked: Snapshot.turn(left.work.request.said, on: left.place, at: date()),
            answered: Snapshot.did((left.work.ended + [Self.notFinished]).joined(separator: ", ")))
    }

    func carryOn(from place: UserRequest.Place = .mac) async {
        guard var work = held?.work else { return }
        work.request.isAlso(from: place)
        held = nil
        status.notice = nil
        await endReply()
        await start(work)
    }

    private struct Said {
        var text: String, isUnsure: Bool
        let isTyped: Bool, place: UserRequest.Place
    }

    static let needsFaceID = "This one needs Face ID. Tap your answer on the phone."

    private func answered(_ text: String, byHand: Bool, isTyped: Bool = false, from place: UserRequest.Place) async {
        let text = WakePhrase(status.profile).withoutName(text), words = Set(Words.normalized(text))
        guard let question = status.question, !words.isEmpty else { return }
        let mayBeHers = !byHand && place == .mac && isOverheard
        var said = Said(text: text, isUnsure: mayBeHers || !isTyped && !couldBeRead(by: beganAt), isTyped: isTyped, place: place)
        let hers = reply?.spoken ?? question.spoken, control = SpokenControl.parse(text, active: status.profile, all: profiles)
        if control == .stop, held != nil { return await stop() }
        let plain = control == .carryOn && !Question.asks(text) ? true : question.answer(text)
        if said.isUnsure, plain == true { return mayBeHers && EchoCheck.isHers(yes: text, of: hers) ? () : askOnceMore() }
        if mayBeHers, plain == nil, EchoCheck.isEcho(heard: text, of: hers) || words.isSubset(of: Words.normalized(hers)) { return }
        if let plain, !plain || unread == nil { return await settle(said, plain ? .yes : .no, question) }
        if let unread { (said.text, said.isUnsure) = ("\(unread.said.text) \(text)", said.isUnsure || unread.said.isUnsure) }
        unread?.reading.cancel()
        restartWait(whileReading: isTalking)
        unread = (said, Task { [said] in
            let meaning = await reading(of: said.text, to: question)
            while isHearing, !Task.isCancelled { try? await clock.sleep(.milliseconds(50)) }
            guard !Task.isCancelled else { return }
            unread = nil
            switch meaning {
            case .yes where said.isUnsure, .maybe where said.isUnsure || askedOnceMore != status.questions: askOnceMore()
            default: await settle(said, meaning, question)
            }
        })
    }

    private func reading(of text: String, to question: Question) async -> HeardAnswer.Meaning {
        guard let heard = HeardAnswer(text, to: question), await refusal() == nil else { return .other }
        let (answer, used) = await brain.askAside(heard.text, instructions: HeardAnswer.instructions, within: waits.reading, clock: clock)
        send.yield(.used(used))
        return answer.map(heard.meaning) ?? .other
    }

    private func settle(_ said: Said, _ meaning: HeardAnswer.Meaning, _ question: Question) async {
        switch meaning {
        case .yes:
            if said.place == .phone, question.needsFaceID { await sayMore(Self.needsFaceID) } else { answer(.yes) }
        case .no: answer(.no(said.text))
        case .maybe, .more, .changes, .other:
            if let work, let step = work.steps.indices.last {
                self.work?.stoppedFor = Self.asked(question)
                self.work?.endings[step] = Self.refused(work.steps[step])
            }
            answer(meaning == .changes ? .no(said.text) : .other)
            await take(said.text, isTyped: said.isTyped, isForHer: true, from: said.place)
        }
    }

    private func sayMore(_ sentence: String) async {
        guard let id = reply?.id else { return await announce(sentence) }
        await say(sentence, id)
        saidBeforeRound += 1
    }

    static let shallI = "Shall I?"

    private func askOnceMore() {
        let card = status.questions
        guard askedOnceMore != card else { return }
        askedOnceMore = card
        Task {
            while waiting != nil, status.questions == card, mayStillHearHerself || isHearing || unread != nil { try? await clock.sleep(.milliseconds(50)) }
            guard waiting != nil, status.questions == card, status.question != nil else { return }
            await sayMore(Self.shallI)
        }
    }

    private func dropAction() {
        acts += 1
        acting?.cancel()
        acting = nil
        answer(.other)
        status.isWorking = false
    }

    private func caller(_ text: String, isUnfinished: Bool = false) -> (profile: Profile, request: String)? {
        for profile in profiles where profile.id == status.profile.id || habits.answering.contains(profile.id) {
            if let request = WakePhrase(profile).request(in: text, isUnfinished: isUnfinished) { return (profile, request) }
        }
        return nil
    }

    private func wakeIfCalled(_ text: String, isUnfinished: Bool = false) async -> Bool {
        guard habits.wakesByName, let caller = caller(text, isUnfinished: isUnfinished) else { return false }
        await use(caller.profile.id)
        await wake()
        return true
    }

    private func useCalledProfile(_ text: String) async {
        if let caller = caller(text) { await use(caller.profile.id) }
    }

    private func withoutWakePhrase(_ live: LiveText) -> LiveText {
        guard let request = caller(live.text, isUnfinished: true)?.request else { return live }
        return live.dropping(LiveText(final: live.text).settled.count - LiveText(final: request).settled.count)
    }

    private func wake() async {
        memoryTimer?.cancel()
        isVisiting = false
        status.heard = LiveText()
        isWakeCertain = true
        readAhead()
        keepAwake()
        sessionLog.notice("Awake")
        await enter(.listening)
        lineBegan()
    }

    private func sleep(_ chime: Chime?, because reason: SleepReason) async {
        guard status.state != .asleep else { return }
        sessionLog.notice("Asleep: \(reason.rawValue, privacy: .public), was \(String(describing: self.status.state), privacy: .public)")
        sleepTimer?.cancel()
        dropAction()
        (turnedDown, openTask) = (nil, nil)
        letGo()
        await endReply()
        status.heard = LiveText()
        await enter(.asleep)
        if let chime { send.yield(.chime(chime)) }
        memoryTimer?.cancel()
        memoryTimer = Task { [clock, waits] in
            try? await clock.sleep(waits.memory)
            if !Task.isCancelled { self.forget() }
        }
    }

    private func forget() {
        memory = Memory()
        lastDone = nil
        secretAsked = nil
        send.yield(.conversationEnded)
    }

    private func keepAwake(until deadline: ContinuousClock.Instant? = nil) {
        sleepTimer?.cancel()
        let sleepsAt = deadline ?? clock.now() + habits.awake
        self.sleepsAt = sleepsAt
        sleepTimer = Task {
            try? await clock.sleep(sleepsAt - clock.now())
            if !Task.isCancelled { await self.sleep(.timedOut, because: .timedOut) }
        }
    }

    private func rest(until deadline: ContinuousClock.Instant? = nil) async {
        guard reply == nil, waiting == nil, status.state != .asleep else { return }
        if !status.hears, held == nil { return await sleep(nil, because: .muted) }
        keepAwake(until: deadline ?? (isVisiting ? clock.now() + waits.answer : nil))
        await enter(held == nil ? .listening : .paused, hasIgnored: deadline != nil)
    }

    private var isAtWork: Bool { reply != nil || acting != nil || waiting != nil || held != nil }

    public var isOnTask: Bool { watching != nil || glides == 0 && (reply?.isComplete == false || acting != nil || waiting != nil) }

    private func performing(isGlide: Bool, _ step: () async -> ActionOutcome) async -> ActionOutcome {
        glides += isGlide ? 1 : 0
        defer { glides -= isGlide ? 1 : 0 }
        return await step()
    }

    private var isTalking: Bool { reply.map { !$0.heard.isEmpty } == true && !isVoiceDone }

    private var mayStillHearHerself: Bool { isTalking || quietSince.map { clock.now() - $0 < .milliseconds(500) } ?? false }

    private var isBusy: Bool { [.thinking, .speaking].contains(status.state) || status.state == .acting && reply != nil }

    private func enter(_ state: State, hasIgnored: Bool = false) async {
        if state != status.state, [.listening, .paused].contains(state) {
            if hasIgnored { ignoredAt = clock.now() } else { tookTurn() }
        }
        status.state = state
        if state != .speaking { status.saying = "" }
        await ears.attend(state == .asleep ? .asleep : state == .speaking ? .speaking : .awake)
    }

    private func warmUp() {
        Task {
            (own, apps) = (await settings(), await hands.apps())
            let (instructions, tools) = (instructions, tools)
            if let last = warmed, last.instructions == instructions, last.tools == tools, clock.now() - last.at < .seconds(30) { return }
            warmed = (instructions, tools, clock.now())
            try? await brain.prepare(instructions: instructions, tools: tools)
        }
    }

    private func ask(_ text: String, isTyped: Bool, isAnswer: Bool, parting: SpokenControl? = nil, tried: String? = nil, from place: UserRequest.Place) async {
        var next = Work(request: UserRequest(text, from: place), limits: limits), isSameLine = false
        if let work, work.news.isEmpty, !isTyped, status.state == .thinking, reply?.heard.isEmpty == true, work.steps.isEmpty {
            isSameLine = true
            next.request = UserRequest(work.request.said + " " + text, from: work.request.place)
            next.request.isAlso(from: place)
            next.isSecret = work.isSecret
        } else if var work = work ?? held?.work, work.news.isEmpty, let addition = RequestKind.addition(text) ?? (Question.agrees(text) || self.work != nil && SafetyGate.ordersTheCover(text) ? text : nil) {
            work.request.add(addition, isExtra: true)
            work.request.isAlso(from: place)
            work.results.append("The user added something to the request.")
            work.forgetSteps()
            next = work
        }
        next.isSecret = next.isSecret || isAnswer || Secret.isMentioned(in: next.request.said)
        next.isTyped = isTyped
        next.heard = isTyped ? Self.typedToHer : place == .phone ? Self.spokeOnThePhone : isNamed ? Self.saidHerName : began + Self.leftOutHerName + (isFaceUp ? Self.whileFaceToFace : "")
        (next.parting, next.tried) = (parting, tried)
        if let tried { next.results.append("You tried this at once, and it didn't work: \(tried)") }
        if let turnedDown {
            if turnedDown.said.isEmpty || isSameLine { next.results.append(Self.turnedDown(turnedDown.message)) }
            self.turnedDown = TurnedDown(message: turnedDown.message, said: isSameLine ? "\(turnedDown.said) \(text)" : text)
        }
        let isHidden = next.isSecret || Secret.hasCard(next.request.said) && !Secret.hasCard(text)
        let before = Before(work: work, held: held, glide: acting != nil && isGliding ? lastDone : nil, memory: memory, said: Moment(.you, isHidden ? Secret.notKept : text, detail: isTyped ? "Typed" : nil))
        dropAction()
        if let stopped = before.stopped, stopped.request.id != next.request.id {
            next.results.append(Self.stopped(in: stopped))
            letGo()
        }
        held = nil
        await endReply()
        if let openTask {
            next.request.isPart(of: openTask.id)
            next.before = openTask.said
        }
        if !status.reminders.isEmpty { next.results.append(Self.ringing(status.reminders)) }
        await start(next, before: before)
    }

    private func start(_ work: Work, before: Before? = nil) async {
        sleepTimer?.cancel()
        lastDone = nil
        replies += 1
        let id = replies
        status.heard = LiveText(final: work.request.said)
        status.steps = work.steps
        reply = Reply(id: id, question: work.request.said, news: work.news, before: before)
        self.work = work
        self.work?.stoppedFor = ""
        if before == nil { self.work?.heard = "" }
        await enter(.thinking)
        guard id == replies else { return }
        asking = Task { await self.run(id) }
    }

    private func stopWatching() {
        watching?.cancel()
        watching = nil
    }

    private func watch() {
        stopWatching()
        watching = Task {
            defer { if !Task.isCancelled { watching = nil } }
            guard let answer = await hands.answer() else { return }
            while !Task.isCancelled, isHearing || isAtWork { try? await clock.sleep(.milliseconds(200)) }
            guard !Task.isCancelled else { return }
            if status.state == .asleep { await wake() }
            var work = Work(request: UserRequest(""), limits: limits)
            let text = answer.text.count > 6_000 ? "…" + answer.text.suffix(6_000) : answer.text
            work.news = ["\(answer.name) answered: \(Snapshot.quote(text, 6_001))"]
            work.results = work.news
            await start(work)
        }
    }

    private enum Closing { case open, asked, over }

    private enum Next { case finished, again(isLookAsked: Bool), declined(String, goesOn: Bool), ignored, resumed, stuck, problem(Notice), gone }

    private func run(_ id: Int) async {
        var isLookAsked = false
        while reply?.id == id {
            switch await round(id, isLookAsked: isLookAsked) {
            case .gone: return
            case .finished:
                await learnFromWork()
                return await finish(id)
            case .problem(let problem):
                work?.trouble = problem.text
                status.notice = problem
                return await finish(id)
            case .ignored:
                guard let before = reply?.before else {
                    status.notice = Self.noAnswer
                    return await finish(id)
                }
                return await overlook(before)
            case .resumed: return await resume()
            case .stuck: return await giveBack(id)
            case .declined(let words, let goesOn):
                work?.trouble = words
                if !status.steps.isEmpty { status.steps.removeLast() }
                work?.isAsking = words.hasSuffix(Self.whatToChange)
                await enter(.thinking)
                await say(words, id)
                guard goesOn else { return await finish(id) }
                isLookAsked = false
            case .again(let asked):
                isLookAsked = asked
                guard let work, !work.limits.isReached else { return await giveBack(id) }
                if status.state != .speaking { await enter(.thinking) }
            }
        }
    }

    private func overlook(_ before: Before) async {
        let heard = reply.map { Snapshot.turn($0.question, on: $0.place, at: date()) }
        (reply, work, status.isWorking, status.heard) = (nil, nil, false, LiveText())
        (memory, held) = (before.memory, before.held)
        turnedDown?.said = ""
        send.yield(.happened(Moment(.overheard, before.said.text, at: before.said.at)))
        if let heard { memory.add(asked: heard, answered: Action.ignore.line) }
        if let glide = before.glide { return await act(glide, UserRequest(""), saying: "") }
        guard var paused = before.work else { return await rest(until: sleepsAt) }
        paused.results.append(Self.spokeToOthers)
        await start(paused)
    }

    private func resume() async {
        guard let reply, let before = reply.before, var work = before.stopped else { return }
        memory = before.memory
        work.request.add(reply.question)
        work.results.append(Self.saidWhileStopped)
        work.forgetSteps()
        work.isSecret = work.isSecret || self.work?.isSecret == true
        await endReply(isOver: false)
        await start(work)
    }

    private func finish(_ id: Int) async {
        guard reply?.id == id else { return }
        status.isWorking = false
        reply?.isComplete = true
        if reply?.sentences.isEmpty == true || isVoiceDone { await completeReply() }
    }

    private func giveBack(_ id: Int) async {
        guard let work else { return }
        let isFailing = work.limits.keepsFailing, isStuck = work.limits.headway.isStuck, problem = work.problem ?? work.noPicture
        if work.routine != nil {
            self.work?.trouble = isFailing ? problem ?? Self.keptFailing : isStuck ? Self.gotStuck : Self.tookTooLong
            return await finish(id)
        }
        await setAside(work, because: Self.gaveBack)
        await announce(isFailing ? Self.keepsFailing(problem) : isStuck ? Self.stuck : Self.tooLong)
    }

    private func round(_ id: Int, isLookAsked: Bool) async -> Next {
        guard var now = work else { return .gone }
        if let refusal = await refusal() { return .problem(refusal) }
        if now.learned == nil { now.learned = await fitting(now.request.said) }
        let learned = now.rounds.isEmpty ? now.learned ?? "" : ""
        shown = nil
        let started = clock.now()
        waited = .zero
        let unsettled = now.rounds.isEmpty ? nil : await hands.settle()
        if let unsettled { now.results.append(unsettled) }
        await listOpens(after: now, id)
        own = await settings()
        if apps.isEmpty { apps = await hands.apps() }
        let greeting = await greeting(for: now.request.said)
        guard reply?.id == id else { return .gone }
        let place = await hands.place()
        var screen = place + "\n" + Snapshot.unread, picture: Photograph?, failure: String?
        (pictured, now.noPicture) = (nil, nil)
        if now.closing != .asked, isLookAsked || !now.rounds.isEmpty || RequestKind.needsScreen(now.request.said) || now.learned?.isEmpty == false {
            do {
                do { picture = try await hands.photograph(longEdge: brain.pictureEdge) } catch {
                    if isLookAsked {
                        now.noPicture = Self.notice(for: error).text
                        now.results.append("look: no picture. \(Self.notice(for: error).text) \(Self.withoutAPicture)")
                    }
                }
                pictured = picture.map { ($0.width, $0.height) }
                var seen = try await hands.look()
                seen.imageSize = picture.map { ($0.width, $0.height) }
                screen = seen.text
                if let news = seen.news(since: now.seen, after: now.doneNow) { now.results.append(news) }
                if case .type? = now.doneNow.last, let list = seen.openList { now.results.append(list) }
                (shown, now.seen) = (seen, seen)
                now.saw(seen.openable)
            } catch let lost as AppLost {
                return reply?.id == id ? .problem(Notice(lost.text)) : .gone
            } catch {
                now.results.append("look: failed. \(Self.notice(for: error).text)")
                if let pictured { screen = place + "\n" + Snapshot.pictureOnly(pictured) } else { failure = Self.notice(for: error).text }
            }
        }
        guard reply?.id == id else { return .gone }
        if reply?.place.isEmpty == true { reply?.place = place }
        let read = shown.map(Self.read) ?? ""
        let isSame = !read.isEmpty && read == now.screen
        let outline = picture?.outline ?? [], isAlike = Photograph.isUnchanged(outline, since: now.outline)
        if let last = now.unproven, let shown, last.putsTheCursor(in: shown) { now.unproven = nil }
        if isSame, let last = now.unproven, unsettled == nil || !now.doneNow.contains(where: \.mayMiss) {
            let next = Self.next(after: last, now.doneOnScreen + now.doneNow, on: shown, isAgreed: now.isAgreed)
            now.unproven = nil
            if !isAlike {
                now.results.append(Self.onlyThePictureChanged + next)
            } else {
                let isKnownToShow = now.missed.contains { last.isAnotherWay(than: $0, on: shown) }, effect = isKnownToShow ? .shown : await effect(of: last, now.request)
                switch effect {
                case .shown:
                    if await showsItLate(id) { return .again(isLookAsked: false) }
                    now.missed.append(last)
                    now.results.append(Self.missedIt + next)
                case .silent:
                    now.silent.append(last)
                    now.results.append(Self.worksSilently)
                }
            }
            guard reply?.id == id else { return .gone }
        }
        now.doneOnScreen = isSame ? now.doneOnScreen + now.doneNow : []
        if !isSame {
            if now.unproven != nil, now.doneNow.count(where: \.mayChangeScreen) > 1 { now.results.append(Self.checkEach) }
            (now.unproven, now.silent, now.missed) = (nil, [], [])
        }
        if shown != nil || picture != nil {
            let (texts, outline) = (Set(shown?.texts ?? []), picture?.outline ?? [])
            now.looks.came(to: texts, seeing: outline, after: now.asked)
            now.limits.headway.came(to: texts, seeing: outline, after: now.asked)
            if !now.limits.headway.isRepeating { now.lastAhead = now.rounds.count }
            if now.limits.headway.isInCircles {
                now.forget(from: now.lastAhead)
                now.results.append(Self.inCircles)
            }
        }
        now.forgetLooksInVain()
        if now.looks.isTimeToTell { now.results.append((now.looks.isOver ? Self.answerNow : Self.nothingNew) + " You tried: \(now.looks.tried).") }
        (now.screen, now.doneNow, now.asked) = (read, [], [])
        now.turns += 1
        if now.unproven == nil { now.outline = outline }
        now.leave(for: place)
        if picture == nil { now.left = nil }
        now.forgetPictures()

        let screenshot = picture.map { TurnInput.Screenshot(jpeg: $0.jpeg) }
        var input = TurnInput(
            instructions: instructions, history: memory.messages + now.rounds,
            text: Snapshot.turn(now.request.said, on: screen, results: now.results, at: date(), learned: learned, goal: await lessons?.goal?.written ?? "", you: you(from: now.request.place) + Self.planned(await schedule?.entries.count ?? 0, for: now.request), heard: now.rounds.isEmpty ? now.heard : "", greeting: greeting, isGoingOn: !now.rounds.isEmpty), screenshot: screenshot,
            needsThinking: now.limits.needsThinking, tools: tools)
        (input.isSeeing, input.thinksHard, input.thinksItOver, input.mustAnswer) = (shown != nil || pictured != nil, now.thinksHard, now.thinksItOver, now.mustAnswer)
        if now.mustAnswer { input.text += "\n\n" + Self.inWords }
        func turn(on screen: String) -> String { Snapshot.turn(now.request.said, on: screen, results: now.results, at: date(), learned: learned, isGoingOn: !now.rounds.isEmpty) }
        let (asked, seen) = (turn(on: place), turn(on: shown == nil ? place : screen))
        let told = now.results
        now.results = []
        work = now

        saidBeforeRound = reply?.sentences.count ?? 0
        var reader = CommandStream(), lines: [String] = [], thoughts: [Thought] = [], next: Next?, isLastSpeech = true
        var letters: Int?, isCounted = false, isCutOff = false
        defer { if let letters, !isCounted { send.yield(.used(Usage(brokenOff: input, after: letters))) } }
        do {
            answer: for try await event in brain.turn(input, patience: patience, clock: clock) {
                if letters == nil { letters = 0 }
                if case .usage(let usage) = event {
                    isCounted = true
                    send.yield(.used(usage))
                }
                guard reply?.id == id else { return .gone }
                switch event {
                case .usage, .thinking: break
                case .thought(let thought): thoughts.append(thought)
                case .refused(let refusal):
                    next = await handle(.refused(refusal), id, &lines, &isLastSpeech, &failure)
                    if next != nil { break answer }
                case .text(let text):
                    letters = (letters ?? 0) + text.utf8.count
                    for event in reader.add(text) {
                        next = await handle(event, id, &lines, &isLastSpeech, &failure)
                        if next != nil { break answer }
                    }
                }
            }
            if next == nil {
                for event in reader.finish() where next == nil { next = await handle(event, id, &lines, &isLastSpeech, &failure) }
            } else { await brain.interrupt() }
        } catch {
            await sayHeld(id)
            guard reply?.id == id else { return .gone }
            if let tried = now.tried, case .notConnected? = error as? BrainError { return .problem(Notice(tried)) }
            guard now.routine != nil || now.hasActed, !now.rounds.isEmpty || !lines.isEmpty, now.again < Self.mostAgain, (error as? BrainError)?.mayPass == true else { return .problem(Self.notice(for: error)) }
            work?.again += 1
            isCutOff = true
            try? await clock.sleep(Self.beforeAgain)
            guard reply?.id == id else { return .gone }
            next = .again(isLookAsked: isLookAsked)
            if lines.isEmpty {
                work?.results.insert(contentsOf: told, at: 0)
                return next!
            }
        }
        await sayHeld(id)
        guard reply?.id == id, !Task.isCancelled else { return .gone }
        if lines.isEmpty { return .problem(Self.noAnswer) }
        work?.forgetPictures()
        work?.lastSeen = seen
        if now.closing == .asked { work?.closing = .over }
        work?.rounds += [.init(.user, asked, screenshot: screenshot), .init(.assistant, lines.joined(separator: "\n"), thoughts: thoughts)]
        if failure == nil, work?.steps.count == now.steps.count { failure = now.noPicture }
        work?.limits.ended(failure, took: clock.now() - started - waited)
        if !isCutOff { work?.again = 0 }
        if let next { return next }
        if !isLastSpeech || work?.steps.count ?? 0 > now.steps.count { return .again(isLookAsked: false) }
        if now.hasActed, now.closing == .open, !now.mustAnswer {
            work?.closing = .asked
            work?.results.append(Self.notEnded)
            return .again(isLookAsked: false)
        }
        guard now.rounds.isEmpty, now.steps.isEmpty, !now.isNudged, !isOnlyCalled(now.request.said),
            RequestKind.needsScreen(now.request.said) || RequestKind.promises(reply?.sentences.joined(separator: " ") ?? "")
        else { return .finished }
        work?.isNudged = true
        work?.results.append(Self.onlySpoke)
        return .again(isLookAsked: false)
    }

    static let unchanged = "not done again. You did this already and the screen hasn't changed since. If it shows that this worked, go on with the next step, or call done if there is none. If not, tell the user plainly."
    static let inCircles = "You are going round in circles: the screen is as it was before, and your last steps only repeated earlier ones. Do it another way now: another button or menu, an address, another site or app. If only the user can help, call ask and say what you need from them."
    static let nothingNew = "Your last steps only looked, and brought nothing you hadn't seen or read before, so what you look for likely isn't here. "
        + "Don't do them again. Go another way, or tell the user what you found and what isn't there."
    static let withoutAPicture = "Go on with the controls and the text you get. Only if it can't be done without seeing it, tell the user why."
    static let inWords = "Answer now, in words, without calling a tool."
    static let answerNow = "You have looked at all of this before. Tell the user now what you found, and plainly what isn't there."
    static let worksSilently = "Nothing on the screen changed after that step, which is normal for one like this. Don't do it another way. Go on, and tell the user that you did it but the screen doesn't show whether it worked."
    static let missedIt = "Nothing on the screen changed after that step, and this one should have shown something, so it doesn't seem to have worked. "
    static let onlyThePictureChanged = "No text on the screen changed after that step, but the picture did. See in the screenshot whether it did what it was meant to before you say so. If it didn't: "
    static let triedBefore = "not done again. You did this already and nothing on the screen has changed since. "
    static let didSilently = "not done again. It can work without showing it. Go on, and tell the user that you did it but the screen doesn't show whether it worked."
    private static let stopHere = "stop here and tell the user that you tried, that nothing on the screen changed, and that it doesn't seem to have worked."
    static func next(after step: Action, _ tried: [Action], on screen: Snapshot?, isAgreed: Bool) -> String {
        guard !isAgreed else { return "The user said yes to it, and one yes counts once, so " + stopHere }
        guard step.isPointed else { return "If you know another way, try it once. If not, " + stopHere }
        guard screen == nil || screen?.imageSize != nil else { return "Now " + stopHere }
        let here = [step] + tried.filter { $0.isAnotherWay(than: step, on: screen) }
        func has(_ isWay: (Action) -> Bool) -> Bool { here.contains(where: isWay) }
        if !has({ if case .press = $0 { true } else { false } }), step.isByPosition { return "Find the thing by its words, then press its number." }
        if !has({ if case .click(_, _, .left) = $0 { true } else { false } }) { return "Click its spot in the screenshot instead." }
        if !has({ if case .click(_, _, .double) = $0 { true } else { false } }) { return "If it is something to open, double click its spot. If not, " + stopHere }
        return "Now " + stopHere
    }
    static let checkEach = "The screen changed, but you did several steps, so see on it that each one worked before you say so."
    static let saidTooSoon = "not said yet. You wrote it before you could see whether it worked."
    static let elsewhere = "not done again. It doesn't work here, so leave this step. Go on with the task another way: another control, another page or another site. Only when nothing else is left, tell the user what is missing."
    static let saidNothing = "The user heard nothing from you yet. Tell them the answer, or what you did."
    static func saidNo(_ words: String) -> String {
        "not done. The user was asked and said no\(words.isEmpty ? "" : ", in these words: \(Snapshot.quote(words, 400))"). So this one stays as it is, although they asked for it before, and they don't want it done another way either. If a window still asks about it, cancel that window. Then go on with the others they asked for. Is nothing else left, or do their words stop all of it? Then end with done: say in one short sentence what you did or found, and if that was nothing, give done no words."
    }
    static let refusedBefore = "not done. The user said no to this, so it stays as it is and they aren't asked again. Cancel the window that asks about it, and go on with the others they asked for, or end with done when nothing is left. If you meant another one with the same name, use its number."
    private static let mostRefusals = 2
    static let tellNow = "not done again, and this task ends here. Tell the user now, in one or two short sentences, what is done and plainly what isn't."
    static let knownBefore = "not done again. You have this already and the screen hasn't changed since. Go on from it, or tell the user what isn't there."
    static let allowedBefore = "not done again. The user said yes to exactly this earlier in this task, and it was done once then. "
        + "Go on with the next step, or call done if there is none. One yes counts once: when this is for another one of several, or they wanted it more than once, do the same step again, and the user is asked."
    static let nameless = "not done. It needs the user's yes, and nothing at that spot says its name, so they couldn't tell what they allow. "
        + "Get the link or control it belongs to with find, by the words beside it in the screenshot, and press its number. Only if find has none, click the same spot again, and the user is asked."
    static let carriesText = "not done. The address holds more than the user's own words, and it could carry their screen to a stranger, so it is never opened. "
        + "Press the link itself on the page, open the site's front page, or search the web with only words the user said, and go on from there."
    static func doneBefore(_ why: String) -> String { "not done again. \(why), so it already worked. Go on with the next step, or call done if there is none." }
    static let noAnswer: Notice = "I didn't get an answer. Please ask again."
    static let spokeToOthers = "You paused while the user spoke to someone else. Go on with the task."
    static let notStopped = "You haven't stopped in the middle of a task."
    static let notFinished = "then you stopped before it was finished"
    static let saidWhileStopped = "You had stopped. The last line under User said is what the user told you then. Go on with the task as they want it now."
    private static let tookOver = "The user took the mouse or keyboard, so you paused, and you wait for them to tell you to go on"
    private static let leaving = "The user said that they are leaving, so you paused to ask whether to cover the screen"
    private static let gaveBack = "It was taking very long, kept failing or went round in circles, so you stopped and asked the user whether to go on"
    static let whatToChange = "What should I change?"
    private static func left(_ question: Question, _ verdict: Verdict) -> String {
        let left = question.isMessage ? "I didn’t send it" : "I left it"
        return switch verdict {
        case .no where question.isMessage: "Okay, \(left). \(whatToChange)"
        case .silence: "I heard no answer, so \(left)."
        case .yes, .no, .other: "Okay, \(left)."
        }
    }
    private static func turnedDown(_ message: Question) -> String {
        "The user said no to \(Snapshot.quote(message.spoken, 400)). If they now say what to change, in its words or in who gets it, change only that, keep the rest of their words and send it: the app shows them the new message and asks, so never ask that yourself. "
            + "If they say something else about it, call ask with only \"\(whatToChange)\" when they want it sent and it isn't clear what to change. Don't offer the same message again unless they ask for exactly that one."
    }
    static let sameMessage = "not done. It is still the message the user said no to. If they told you what to change, change it in the box and send that. If they didn't, call ask with only \"\(whatToChange)\" and explain nothing."
    private static func asked(_ question: Question) -> String {
        "You asked the user \(Snapshot.quote(question.text, 400)), and what they say now is their answer. It isn't a plain yes, so that step isn't done"
    }
    private static func stopped(in work: Work) -> String {
        "\(work.stoppedFor). It was in the middle of the task before this one, \(Snapshot.quote(work.request.said, 1_000)), which isn't finished. "
            + "If what they say now is about that task, to go on with it in any words, change it, add to it or answer you, call resume. "
            + "If they want it left, say so in a few words. If they ask you for anything else, answer it or do it as usual, without going on with that task."
    }
    public static let notEnglish = "That was not said, because it isn't in English and your voice speaks only English. Say it in English, and go on from there. "
        + "Leave names, titles and words the user asked for in another language as they are, inside an English sentence."
    static func isASetting(_ setting: OwnSetting) -> String {
        "not saved yet. This sounds like your setting “\(setting.label)”, in the pane \(setting.pane.rawValue). If it is, change it there. If it isn't, call learn again."
    }
    static func seeTheListFirst(_ field: String) -> String {
        "not done yet. \(Snapshot.quote(field, 80)) may have opened a list, and going on to the next field could empty it. See on the screen whether something has to be picked there first."
    }
    static let onlySpoke = "You only spoke, and nothing was done. If the user asked you to do something, do it now with your tools, without repeating what you said. If they only wanted an answer, call done."

    static func stillLeft(_ left: String) -> String {
        "not ended yet. You kept \(Snapshot.quote(left, 400)) as left to do, and never said that it is done. If it is, call done again. "
            + "If a site showed an error or didn't have it, go on now, on another site. If only the user can go on, call done again and say what you need from them."
    }

    static func stillUnchecked(_ what: String) -> String {
        "not ended yet. You say this is unchecked: \(Snapshot.quote(what, 400)). Do or check it now. What you didn't find may be somewhere else: another app, another folder, another page or another site. Then tell the user what you found and call done again. "
            + "Only when you tried and it can't be found out, say so in one sentence and call done with nothing unchecked."
    }

    static let weighTheQuestion = "not asked yet. Think it over first: has the user said it already, or can you find it out yourself, on the screen, in another app or in another way? Then go on. If only the user can tell you, call ask again."
    static let weighTheStep = "not done yet. It needs the user's yes. Think it over first: what exactly did they ask for, all of it and nothing else? When it is several, settle now which ones, and how many. Is this one of them? If so, do it again. If not, leave it and go on with the right one."

    static let notEnded = "The user heard your words, but you didn't end the task. If all they asked for is done, call done now, with the then that fits, and write nothing else: what you put in it isn't said again. If something is left, do it now."

    private func unsaid(_ event: CommandStream.Event) -> String? {
        switch event {
        case .sentence(let words), .action(.ask(let words)): words
        case .action(.done(let words, _, _)): reply?.sentences.count == saidBeforeRound ? words : nil
        default: nil
        }
    }

    private func thinkItOver(_ action: Action, _ why: String) -> Next {
        let why = why + (work?.unopened() ?? "") + dropHeld()
        work?.isWeighed = true
        work?.results.append(Snapshot.result(of: action.line, why))
        return .again(isLookAsked: false)
    }

    static func alsoThere(_ openable: some Sequence<String>) -> String {
        "You saw these too, and what you look for can be in one you haven't opened: \(openable.joined(separator: ", ")). A pop-up button shows only what is chosen now: press it to see all it offers."
    }

    private func handle(_ event: CommandStream.Event, _ id: Int, _ lines: inout [String], _ isLastSpeech: inout Bool, _ failure: inout String?) async -> Next? {
        func note(_ line: String, _ result: String) { work?.results.append(Snapshot.result(of: line, result)) }
        let event = event == .sentence(Action.ignore.line) ? .action(.ignore) : event
        if event != .action(.ignore) { wasHers() }
        if let work, !work.isToldEnglish, let words = unsaid(event), Words.isForeign(words, inReplyTo: work.request.said) {
            self.work?.isToldEnglish = true
            lines.append(Action.say(words).line)
            self.work?.results.append(Self.notEnglish)
            return .again(isLookAsked: false)
        }
        switch event {
        case .sentence(let sentence):
            reply?.hasSpoken = true
            await sayOrHold(sentence, id)
            return nil
        case .refused(let refusal):
            lines.append(refusal.line)
            note(refusal.line, "not understood, \(refusal.reason)")
            failure = refusal.reason
            return .again(isLookAsked: false)
        case .action(let action):
            lines.append(action.line)
            if case .say = action { isLastSpeech = true; return nil }
            isLastSpeech = false
            if case .done = action {} else { await sayHeld(id) }
            if work?.news.isEmpty == false, action.isSpoken == false { return .finished }
            if work?.mustAnswer == true, action.isSpoken == false { return .stuck }
            switch action {
            case .ask(let question):
                if work?.isUnweighed == true || work?.mayLookFurther == true { return thinkItOver(action, Self.weighTheQuestion) }
                work?.isAsking = true
                await say(question, id)
                return .finished
            case .done(let words, let unchecked, let isBack):
                if await isUnproven(id) {
                    reply?.held = []
                    note(action.line, Self.saidTooSoon)
                    return .again(isLookAsked: false)
                }
                guard reply?.id == id else { return .gone }
                if !unchecked.isEmpty, work?.goesOnChecking() == true {
                    return thinkItOver(action, Self.stillUnchecked(unchecked))
                }
                if let work, !work.isToldWhatIsLeft, let (left, round) = work.unfinished, round < work.rounds.count {
                    self.work?.isToldWhatIsLeft = true
                    note(action.line, Self.stillLeft(left) + dropHeld())
                    return .again(isLookAsked: false)
                }
                await sayHeld(id)
                if words.isEmpty, reply?.sentences.isEmpty == true, work?.closing != .asked, work?.hasToldTheTime == false, work?.isToldToAnswer == false {
                    work?.isToldToAnswer = true
                    note(action.line, Self.saidNothing)
                    return .again(isLookAsked: false)
                }
                if reply?.sentences.count == saidBeforeRound, work?.closing != .asked, let ending = ending(words), !ending.isEmpty { await say(ending, id) }
                if isBack, reply?.id == id, let request = work?.request { await hands.goBack(after: request) }
                return .finished
            case .resume:
                guard reply?.before?.stopped == nil else { return .resumed }
                note(action.line, "failed. \(Self.notStopped)")
                failure = Self.notStopped
                return .again(isLookAsked: false)
            case .ignore where work?.isTyped == true && reply?.sentences.isEmpty == true:
                guard work?.told.contains(action) == false else { return .problem(Self.noAnswer) }
                work?.told.append(action)
                note(action.line, "failed. \(Self.typedToHer)")
                failure = Self.typedToHer
                return .again(isLookAsked: false)
            case .ignore: return work?.rounds.isEmpty == true && work?.steps.isEmpty == true && reply?.sentences.isEmpty == true ? .ignored : .finished
            case .look:
                work?.asked.append(action)
                return .again(isLookAsked: true)
            case .history(let from, let to, let search):
                note(action.line, await lookUp(from, to, search))
                return .again(isLookAsked: false)
            case .until(let time):
                note(action.line, LocalTime.until(time, now: date()) ?? "not a time")
                return .again(isLookAsked: false)
            case .face(let wish):
                let problem = await carryOut(wish)
                guard reply?.id == id else { return .gone }
                note(action.line, problem.map { "failed. \($0)" } ?? "done")
                failure = problem
                return problem == nil ? nil : .again(isLookAsked: false)
            case .goal(let goal, let left):
                guard let lessons = mayKeep("\(goal) \(left)", action.line) else { return nil }
                await lessons.keep(goal: goal, left: left)
                let round = work?.rounds.count ?? 0
                work?.unfinished = left.isEmpty ? nil : (left, round)
                note(action.line, left.isEmpty ? "finished" : "kept")
                return nil
            case .learn(let when, let how):
                if let work, !work.isToldSetting, let setting = own.first(where: { RequestKind.mentions($0.label, in: work.request.said) }) {
                    self.work?.isToldSetting = true
                    note(action.line, Self.isASetting(setting))
                    return .again(isLookAsked: false)
                }
                guard let lessons = mayKeep("\(when) \(how)", action.line) else { return nil }
                await lessons.teach(when: when, how: how)
                happened(.did, action.did(on: nil), detail: how)
                note(action.line, "saved")
                return nil
            case .schedule, .plan, .replan, .unplan: return await arrange(action, id, &failure)
            default: break
            }
            work?.asked.append(action)
            work?.hasToldTheTime = false
            if action.control != nil && shown == nil || action.isByPosition && pictured == nil {
                let problem = action.isByPosition ? "There was no screenshot to take that position from." : "You hadn't seen the controls yet."
                note(action.line, "failed. \(problem)")
                failure = problem
                return .again(isLookAsked: action.isByPosition)
            }
            if case .type(let next?, _) = action, let work, case .type(let last?, _)? = work.doneNow.last, last != next,
                let field = shown?.controls.first(where: { $0.number == last }), await hasOpenedAList(field, after: work, id) {
                note(action.line, Self.seeTheListFirst(field.label))
                return .again(isLookAsked: false)
            }
            let isAnOffer = action == .cover || action == .lock
            if isAnOffer, work?.told.contains(action) == true {
                note(action.line, Self.notWanted)
                return .again(isLookAsked: false)
            }
            let isSilent = work?.silent.contains { action.repeats($0, on: shown) || action.isAnotherWay(than: $0, on: shown) } == true
            if work?.doneNow.contains(where: \.mayChangeScreen) == false, isSilent || work?.doneOnScreen.contains(where: { action.repeats($0, on: shown) }) == true {
                if action.acts, isTold(action) { return answerNow(insteadOf: action) }
                let why = switch action {
                case .read, .find: Self.knownBefore
                case _ where isSilent: Self.didSilently
                case _ where action.mayMiss && shown.map(action.putsTheCursor) != true: Self.triedBefore + Self.next(after: action, work?.doneOnScreen ?? [], on: shown, isAgreed: work?.isAgreed == true)
                default: Self.unchanged
                }
                work?.told.append(action)
                note(action.line, why)
                if action.acts { failure = why }
                return .again(isLookAsked: false)
            }
            let (doing, done) = (action.doing(on: shown), action.did(on: shown))
            (status.doing, status.isWorking) = (doing, true)
            status.steps.append(doing)
            let step = work?.steps.count ?? 0
            work?.steps.append(doing)
            if status.state != .speaking { await enter(.acting) }
            guard let request = work?.request else { return .gone }
            if action.acts { lastDone = action.glide.map(InstantCommand.glide) }
            if action.mayMiss { work?.isAgreed = false }
            let began = clock.now(), ending = await settle(performing(isGlide: action.glide != nil) { await hands.perform(action, for: request) }, of: action) { await avoid($0, action, on: shown) }
            if action.glide != nil { waited += clock.now() - began }
            record(ending, done)
            guard reply?.id == id else { return .gone }
            work?.endings[step] = Self.ended(doing, ending)
            switch ending {
            case .done, .landed, .text:
                work?.isFailing = false
                work?.did.append(done)
                work?.finished(action, at: clock.now())
                if case .write(_, _, true) = action { watch() }
            case .problem(let problem, _), .lost(let problem):
                work?.isFailing = true
                work?.problem = problem
            case .declined, .allowedBefore, .doneBefore, .stopped, .avoidable: break
            }
            switch ending {
            case .done: note(action.line, "done")
            case .landed(let place): note(action.line, "done, \(place)")
            case .text(let text):
                work?.looks.got(text)
                work?.limits.headway.got(text)
                note(action.line, Snapshot.quote(text, Snapshot.longestResult))
                return .again(isLookAsked: false)
            case .problem(let problem, let hint):
                note(action.line, "failed. \(problem)" + (hint.isEmpty ? "" : " " + hint))
                let isHersToSolve = problem == ActionOutcome.changedMeanwhile || problem == action.control.map { Problem.noNumber($0).text }
                if !action.mayShowMore, !isHersToSolve { failure = problem }
                return .again(isLookAsked: false)
            case .allowedBefore(let question):
                work?.toldOnce.insert(question)
                note(action.line, Self.allowedBefore)
                failure = Self.allowedBefore
                return .again(isLookAsked: false)
            case .doneBefore(let why):
                if isTold(action) { return answerNow(insteadOf: action) }
                work?.told.append(action)
                note(action.line, Self.doneBefore(why))
                failure = Self.doneBefore(why)
                return .again(isLookAsked: false)
            case .stopped:
                note(action.line, "failed. \(Self.cutOff)")
                failure = Self.cutOff
                return .again(isLookAsked: false)
            case .avoidable(let why):
                note(action.line, why)
                failure = Snapshot.result(of: action.line, why)
                return .again(isLookAsked: false)
            case .lost(let lost): return .problem(Notice(lost))
            case .declined where isAnOffer:
                work?.told.append(action)
                note(action.line, Self.notWanted)
            case .declined(let words, let no): return leave(action, words, no)
            }
            return nil
        }
    }

    private func leave(_ action: Action, _ words: String, _ no: String?) -> Next {
        guard let no else { return .declined(words, goesOn: false) }
        work?.results.append(Snapshot.result(of: action.line, Self.saidNo(no)))
        return .declined(words, goesOn: true)
    }

    private func avoidWhatGotANo(_ question: Question, _ action: Action) -> Ending? {
        let isRefused = work?.refused.contains { refused, asked, screen in
            (asked, screen) == (question.text, work?.screen) && (action.line == refused.line || action.control == nil || refused.control == nil)
        }
        guard isRefused == true, let refusals = work?.refusals else { return nil }
        work?.refusals += 1
        work?.isToldToAnswer = refusals >= Self.mostRefusals
        return .avoidable(refusals < Self.mostRefusals ? Self.refusedBefore : Self.tellNow)
    }

    private func avoid(_ question: Question, _ action: Action, on screen: Snapshot?) async -> Ending? {
        if let ending = avoidWhatGotANo(question, action) { return ending }
        if let ending = await avoidTheSameMessage(question) { return ending }
        if !question.isOffer, work?.isUnweighed == true {
            work?.isWeighed = true
            return .avoidable(Self.weighTheStep)
        }
        guard let why = question.isNameless ? Self.nameless : question.carriesText ? Self.carriesText : nil else { return nil }
        guard question.carriesText || work?.avoided.contains(where: { action.repeats($0, on: screen) }) != true else { return nil }
        if question.isNameless { work?.avoided.append(action) }
        return .avoidable(why)
    }

    private func avoidTheSameMessage(_ question: Question) async -> Ending? {
        guard let turnedDown, question.isSameMessage(as: turnedDown.message), !question.isAskedForAgain(by: turnedDown.said) else { return nil }
        if let known = turnedDown.meaning { return known == .more ? nil : .declined(Self.whatToChange) }
        let meaning = await reading(of: turnedDown.said, to: question)
        guard ![.yes, .maybe].contains(meaning) else { return nil }
        self.turnedDown?.meaning = meaning
        return .avoidable(Self.sameMessage)
    }

    private func isTold(_ action: Action) -> Bool { work?.told.contains { action.repeats($0, on: shown) } == true }

    private func answerNow(insteadOf action: Action) -> Next {
        let mayTryElsewhere = work.map { now in now.isLong && !now.insisted.contains { action.repeats($0, on: shown) } } == true
        if mayTryElsewhere { work?.insisted.append(action) } else { work?.isToldToAnswer = true }
        work?.results.append(Snapshot.result(of: action.line, mayTryElsewhere ? Self.elsewhere : Self.tellNow))
        return .again(isLookAsked: false)
    }

    private static func read(_ screen: Snapshot) -> String {
        var content = screen
        (content.focused, content.tabs) = (nil, [])
        return "\(content.text)\n\(content.count) \(content.textDigest) \(content.copies)"
    }

    private var patience: Duration { brain.firstWordWait ?? waits.firstWord }

    private func effect(of step: Action, _ request: UserRequest) async -> StepEffect {
        guard let shown, let question = StepEffect.question(about: step, on: shown, for: request.said) else { return .shown }
        guard await refusal() == nil else { return .silent }
        let (answer, used) = await brain.askAside(question, instructions: StepEffect.instructions, within: patience, clock: clock)
        send.yield(.used(used))
        return StepEffect(answer: answer)
    }

    private func looksTheSame() async -> Bool? {
        guard let screen = work?.screen, !screen.isEmpty, var now = try? await hands.look() else { return nil }
        now.imageSize = pictured
        return Self.read(now) == screen && work?.unproven?.putsTheCursor(in: now) != true
    }

    private func isUnproven(_ id: Int) async -> Bool {
        guard let work, work.unproven != nil else { return false }
        guard work.doneNow.count(where: \.mayChangeScreen) < 2 else { return true }
        if let unsettled = await hands.settle(), reply?.id == id { self.work?.results.append(unsettled) }
        return await looksTheSame() == true && reply?.id == id
    }

    private func listOpens(after work: Work, _ id: Int) async {
        guard case .type(_, let text)? = work.doneNow.last, let typed = work.lastDone else { return }
        var last: Snapshot?
        while reply?.id == id, let seen = try? await hands.look(), seen.page != nil, seen.mayStillList(text, since: last) {
            guard clock.now() - typed < (seen.listed.isEmpty ? waits.list : waits.list * 2), (try? await clock.sleep(.milliseconds(300))) != nil else { return }
            last = seen
        }
    }

    private func hasOpenedAList(_ field: Snapshot.Control, after work: Work, _ id: Int) async -> Bool {
        if field.opensAList { return true }
        await listOpens(after: work, id)
        return (try? await hands.look())?.listed.isEmpty == false
    }

    private func showsItLate(_ id: Int) async -> Bool {
        while reply?.id == id, let last = work?.lastDone {
            if await looksTheSame() == false { return true }
            guard clock.now() - last < waits.effect, !Task.isCancelled else { return false }
            try? await clock.sleep(.milliseconds(300))
        }
        return false
    }

    private func ending(_ words: String) -> String? {
        guard let work, work.hasToldTheTime else { return closing(words) }
        return work.problem == nil ? nil : words
    }

    private func closing(_ words: String) -> String {
        guard let work, !work.hasActed, let problem = work.problem, !RequestKind.onlyAsks(work.request.said) else { return words }
        return "I couldn't do it. \(problem)"
    }

    private static func ended(_ doing: String, _ ending: Ending) -> String? {
        switch ending {
        case .done, .landed, .text: doing
        case .problem(let problem, _), .lost(let problem): "\(doing) (failed: \(problem))"
        case .declined: refused(doing)
        case .stopped: nil
        case .allowedBefore, .doneBefore: "\(doing) (not done again: it was done earlier)"
        case .avoidable: "\(doing) (not done: there may be a way that needs no question)"
        }
    }

    static let notWanted = "not done. The user was asked and didn't say yes, so leave the screen as it is and don't offer it again. Go on with whatever else they asked for."
    static let notKept = "Nothing can be planned here."
    static let lookFirst = "not done yet. Nothing has changed. Find the one they mean in this list, then call it with that number. "

    private func arrange(_ action: Action, _ id: Int, _ failure: inout String?) async -> Next? {
        func note(_ result: String) { work?.results.append(Snapshot.result(of: action.line, result)) }
        guard let schedule, let work else {
            note("failed. \(Self.notKept)")
            return .again(isLookAsked: false)
        }
        self.work?.hasUsedTheSchedule = true
        let isTooSoon = switch action { case .unplan: !work.thinksHard; case .replan(_, _, let asked, _): asked.isEmpty && !work.thinksHard; default: false }
        if action == .schedule || isTooSoon {
            self.work?.knowsTheSchedule = true
            note((isTooSoon ? Self.lookFirst : "") + (await schedule.written(ringing: Set(status.reminders.map(\.id)))))
            return .again(isLookAsked: false)
        }
        let ending: Ending
        do throws(Problem) {
            let (settled, chosen, told) = try await settled(action, work, schedule)
            if let told {
                note(told)
                return .again(isLookAsked: false)
            }
            ending = await settle(await planned(settled, chosen, work, schedule), of: action) { avoidWhatGotANo($0, action) }
        } catch { ending = .problem(error.text, hint: "") }
        guard reply?.id == id else { return .gone }
        switch ending {
        case .text(let text):
            note(text)
            return self.work?.hasToldTheTime == true ? .again(isLookAsked: false) : nil
        case .declined(let words, let no): return leave(action, words, no)
        case .problem(let problem, _):
            note("failed. \(problem)")
            failure = problem
            return .again(isLookAsked: false)
        case .avoidable(let why):
            note(why)
            failure = why
            return .again(isLookAsked: false)
        default: return nil
        }
    }

    private func settled(_ action: Action, _ work: Work, _ schedule: Schedule) async throws(Problem) -> (action: Action, chosen: TimeReading.Choice?, told: String?) {
        func reading(_ asked: Timing.Asked, _ old: Timing?) throws(Problem) -> TimeReading { try TimeReading(asked, said: work.allSaid, changing: old, at: date()) }
        func isNew(_ reading: TimeReading) -> Bool {
            self.work?.readings.insert(reading.meaning).inserted == true
        }
        switch action {
        case .plan(let errand, let text, let asked):
            let reading = try await settlingTheHalf(of: reading(asked, nil), about: "", work)
            if isNew(reading) { return (action, nil, reading.written(for: text, errand) + (work.knowsTheSchedule ? "" : await schedule.alike(errand, text, besides: work.planned))) }
            let chosen = try reading.chosen(asked)
            return (.plan(errand, text: text, reading.asked(chosen.timing, as: asked)), chosen, nil)
        case .replan(let id, let text, let asked, let isOn) where !asked.isEmpty:
            let old = try await schedule.entry(id), isPutOff = isDue(old) && text.isEmpty && isOn == nil, once = isPutOff ? try reading(asked, nil) : nil
            let meant = if let once, once.choices[0].timing.repeats == .once { once } else { try reading(asked, old.timing) }
            let planned = old.timing.next(after: date()).map { "It is about “\(old.text)”, which is planned for \(old.timing.spoken(first: $0, at: date())) until now." } ?? ""
            let reading = try await settlingTheHalf(of: meant, about: planned, work)
            if isNew(reading) { return (action, nil, reading.written(for: text.isEmpty ? old.text : text, nil)) }
            let chosen = try reading.chosen(asked)
            return (.replan(id, text: text, reading.asked(chosen.timing, as: asked), isOn: isOn), chosen, nil)
        default: return (action, nil, nil)
        }
    }

    private func settlingTheHalf(of reading: TimeReading, about thing: String, _ work: Work) async throws(Problem) -> TimeReading {
        guard var question = reading.halfOfTheDay(said: work.allSaid, about: thing, talk: memory.talk) else { return reading }
        if let half = self.work?.halves[reading.meaning] { return reading.taking(half) }
        for _ in 0..<2 where question.meant == nil {
            await withTaskGroup { group in
                for _ in 0..<HalfOfTheDay.answers {
                    group.addTask { [brain, waits, clock, question] in await brain.askAside(question.text, instructions: question.instructions, thinksHard: true, within: waits.thinkingAside, clock: clock) }
                }
                for await (answer, used) in group {
                    send.yield(.used(used))
                    if let answer { question.count(answer) }
                }
            }
        }
        guard let half = question.meant else { throw question.isAnswered ? reading.isUnclear : Problem("Not kept. Nobody answered which half of the day they mean.") }
        self.work?.halves[reading.meaning] = half
        return reading.taking(half)
    }

    private func isDue(_ entry: Entry) -> Bool { entry.timing.repeats != .once && status.reminders.contains { $0.id == entry.id } }

    private func planned(_ action: Action, _ chosen: TimeReading.Choice?, _ work: Work, _ schedule: Schedule) async -> ActionOutcome {
        var rules = ControlRules(), context = ActionContext(.ai, said: work.allSaid, app: "Samantha"), judged = action
        rules.asksEveryTime = habits.asksEveryTime
        (context.place, context.routine) = (work.request.place, work.request.routine)
        do throws(Problem) {
            switch action {
            case .replan(let id, let text, let asked, _) where work.planned.contains(id):
                judged = .plan(try await schedule.entry(id).errand, text: text, asked)
            case .replan(let id, _, _, _), .unplan(let id):
                let entry = try await schedule.entry(id)
                context.target = .init(entry.kind, entry.title)
            default: break
            }
        } catch { return .problem(error.text) }
        switch SafetyGate(rules).decide(judged, context) {
        case .allow: return await plan(action, chosen, work, schedule)
        case .ask(let risk): return .question(Question(about: action, risk, context)) { await self.plan(action, chosen, work, schedule) }
        case .weigh: return .problem("I can't tell what that does")
        case .refuse(let why): return .problem(why)
        }
    }

    private func plan(_ action: Action, _ chosen: TimeReading.Choice?, _ work: Work, _ schedule: Schedule) async -> ActionOutcome {
        let now = date(), timing = chosen?.timing, change: Schedule.Change
        do throws(Problem) {
            switch action {
            case .plan(let errand, let text, _):
                guard let timing else { return .problem(Self.notKept) }
                guard !work.isSecret, !Secret.isPrivate(text) else { return .problem("Passwords and codes are never kept.") }
                if let same = await schedule.same(errand, text, timing), work.planned.contains(same.id) { return .text(Schedule.written(.init(kind: .added, entry: same), at: now)) }
                change = .init(kind: .added, entry: try await schedule.add(errand, text, timing, said: work.allSaid))
                self.work?.planned.insert(change.entry.id)
            case .replan(let id, let text, _, let isOn):
                let old = try await schedule.entry(id)
                if let timing, timing.repeats == .once, text.isEmpty, isOn == nil, isDue(old) {
                    guard let later = timing.next(after: now) else { return .problem("That time has passed.") }
                    await putOff(id, until: later)
                    return .text("it comes again \(LocalTime.now(later)), and its usual times stay")
                }
                change = .init(kind: .changed, entry: try await schedule.change(id) { entry in
                    if !text.isEmpty { (entry.text, entry.name, entry.said, entry.maySend) = (text, "", work.allSaid + "\n" + text, nil) }
                    (entry.timing, entry.isOn) = (timing ?? old.timing, isOn ?? (timing == nil ? entry.isOn : true))
                }, old: old)
            case .unplan(let id):
                let old = try await schedule.delete(id)
                change = .init(kind: .deleted, entry: old, old: old)
            default: return .done
            }
        } catch { return .problem(error.text) }
        send.yield(.planned(change))
        happened(.did, action.did(on: nil), detail: change.entry.title)
        let result = Schedule.written(change, at: now) + (chosen == nil ? "" : await toldTheTime(of: change.entry, isOnlyTheNext: chosen?.isOnlyTheNext == true, at: now))
        let isNewWork = switch action { case .plan: true; case .replan(_, let text, _, _): !text.isEmpty; default: false }
        guard isNewWork, change.entry.errand == .act, let sending = RequestKind.message(in: change.entry.text) ?? RequestKind.message(in: work.allSaid) else { return .text(result) }
        let mayIt = await mayItSend(change.entry, sending, schedule)
        return .text("\(result). \(mayIt ? Self.sendsAlone : Self.asksEachTime)")
    }

    static let onlyTheNext = "I can only keep the next one, as its date changes."

    private func toldTheTime(of entry: Entry, isOnlyTheNext: Bool, at now: Date) async -> String {
        guard let id = reply?.id, let spoken = entry.spoken(at: now).map({ isOnlyTheNext ? "\($0) \(Self.onlyTheNext)" : $0 }) else { return "" }
        await say(spoken, id)
        work?.hasToldTheTime = true
        let ending = work?.problem.map { "and say in it what you did in another way than they asked, because a step failed: \($0)" } ?? "whose words aren't spoken this time"
        return ". The user has just heard you say \(Snapshot.quote(spoken, 200)), so say nothing more about it and no time. If they asked for something else too, do or say that now. Then call done, \(ending)"
    }

    static let sendsAlone = "The user allowed it to send that message without asking each time"
    static let asksEachTime = "The app asks the user each time before it sends the message, so don’t ask them about that"

    private func mayItSend(_ entry: Entry, _ sending: Sending, _ schedule: Schedule) async -> Bool {
        let question = Question(before: sending, entry.timing.oftenInASentence)
        guard let verdict = await verdict(on: question) else { return false }
        happened(.question, question.text, detail: verdict.kept)
        await enter(.thinking)
        guard verdict == .yes else { return false }
        return (try? await schedule.change(entry.id) { $0.maySend = sending }) != nil
    }

    static let look = Duration.seconds(1)
    private static let gap = 120.0, mostTries = 10, tryAgainAfter = 60.0
    private static let passing = Set([BrainError.offline, .interrupted, .unavailable].map { notice(for: $0).text })
    static let beforeAgain = Duration.seconds(20), mostAgain = 5
    static let stoppedRoutine = "It was stopped before it was finished.", keptFailing = "It kept failing.", gotStuck = "I kept ending up in the same place, so I stopped.", tookTooLong = "It took too long, so I stopped."
    static let whileClosed = "while I wasn’t open", whileAsleep = "while this Mac was asleep", whileLocked = "while this Mac was locked"
    public static let whileUsed = "as you were using the Mac", whileNotAllowed = "while I was missing a permission"

    public func keepSchedule() async {
        guard let schedule, keeping.isEmpty else { return }
        await schedule.tidy()
        func everySecond(_ look: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
            Task { [clock] in
                while !Task.isCancelled {
                    await look()
                    try? await clock.sleep(Self.look)
                }
            }
        }
        keeping = [everySecond { await self.remind(from: schedule) }, everySecond { await self.startNext(from: schedule) }]
    }

    private func dueNow(on schedule: Schedule, _ errand: Errand) async -> (now: Date, due: [Due]) {
        let now = date(), due = await schedule.due(at: now), last = lookedAt
        if errand == .remind { lookedAt = now }
        for one in due where whys[one.id] == nil && now.timeIntervalSince(one.at) > Self.gap {
            whys[one.id] = one.at < openedAt ? Self.whileClosed : last.map { now.timeIntervalSince($0) > Self.gap && one.at > $0 } == true ? Self.whileAsleep : isLocked ? Self.whileLocked : ""
        }
        return (now, due.filter { $0.entry.errand == errand && settled[$0.id] != $0.at }.map { Due(entry: $0.entry, at: $0.at, why: whys[$0.id] ?? "") })
    }

    func remind(from schedule: Schedule) async {
        let reminders = await dueNow(on: schedule, .remind).due
        status.reminders.removeAll { shown in !reminders.contains { $0.id == shown.id && $0.at == shown.at } }
        await remind(reminders.filter { one in !status.reminders.contains { $0.id == one.id } })
    }

    public var isNobodyHere: Bool { (isLocked || isCovered) && device == nil }

    private func remind(_ new: [Due]) async {
        guard !new.isEmpty else { return blockedSince = nil }
        guard waiting == nil, !isNobodyHere else { return }
        if isHearing {
            let since = blockedSince ?? clock.now()
            blockedSince = since
            guard clock.now() - since > waits.calm else { return }
        }
        blockedSince = nil
        status.reminders += new
        send.yield(.chime(.question))
        let sentence = Self.reminding(new)
        guard reply == nil else {
            reply?.news.append(Self.reminded(new))
            return await sayMore(sentence)
        }
        let wasAsleep = status.state == .asleep
        await announce(sentence, news: [Self.reminded(new)])
        isVisiting = isVisiting || wasAsleep
    }

    static func reminding(_ due: [Due]) -> String {
        let words = due.map { $0.entry.text.trimmingCharacters(in: CharacterSet(charactersIn: ". ")) + "." }.joined(separator: " ")
        return (due.count == 1 ? due[0].why.isEmpty ? "A reminder: " : "A reminder from earlier: " : "\(due.count) reminders: ") + words
    }

    private static func reminded(_ due: [Due]) -> String { "Due on your schedule, and you told the user: " + due.map { "number \($0.id), \(Snapshot.quote($0.entry.text, 200))" }.joined(separator: "; ") }

    private static func ringing(_ due: [Due]) -> String {
        reminded(due) + ". It shows until they answer. If they want to hear it again at another time, call schedule_change with its number and that time. If they talk about something else, leave it."
    }

    private func answered(_ answer: ReminderAnswer) async {
        await endReply()
        for due in status.reminders { await self.answer(reminder: due.id, answer) }
        status.heard = LiveText()
        let said = switch answer {
        case .done: "Okay."
        case .later(let minutes): "Okay, in \(minutes == 60 ? "an hour" : minutes == 1 ? "a minute" : minutes % 60 == 0 ? "\(minutes / 60) hours" : "\(minutes) minutes")."
        }
        await announce(said)
    }

    public func answer(reminder id: Int, _ answer: ReminderAnswer) async {
        guard let schedule, let entry = try? await schedule.entry(id) else { return }
        let now = date()
        switch answer {
        case .done:
            let due = status.reminders.first { $0.id == id }
            settled[id] = due?.at
            await schedule.finish(id, .init(at: now, went: true, "You said done", note: due.map { note($0, now) } ?? ""))
            happened(.did, "Reminder done", detail: entry.title)
            settle(id)
        case .later(let minutes): await putOff(id, until: now.addingTimeInterval(60 * Double(minutes)))
        }
    }

    private func putOff(_ id: Int, until later: Date) async {
        settled[id] = status.reminders.first { $0.id == id }?.at
        try? await schedule?.putOff(id, until: later)
        settle(id)
    }

    private func settle(_ id: Int) {
        (whys[id], tries[id]) = (nil, nil)
        status.reminders.removeAll { $0.id == id }
        if status.routine?.id == id { status.routine = nil }
    }

    private func note(_ due: Due, _ began: Date) -> String {
        guard began.timeIntervalSince(due.at) > Self.gap else { return "" }
        return "\(LocalTime.apart(due.at, began)) late" + (due.why.isEmpty ? "" : ", \(due.why)")
    }

    public func run(routine id: Int) { wanted = id }

    public func skip(routine id: Int) async {
        guard let due = status.routine, due.id == id else { return }
        settled[id] = due.at
        await schedule?.finish(id, .init(at: date(), went: true, "You skipped it"))
        settle(id)
    }

    func startNext(from schedule: Schedule) async {
        let (now, due) = await dueNow(on: schedule, .act)
        for missed in due where !Calendar.current.isDate(missed.at, inSameDayAs: now) {
            settled[missed.id] = missed.at
            await schedule.finish(missed.id, .init(at: missed.at, went: false, "Missed", note: missed.why))
            settle(missed.id)
        }
        var next = due.first { Calendar.current.isDate($0.at, inSameDayAs: now) }
        if let wanted, let entry = try? await schedule.entry(wanted) { next = due.first { $0.id == wanted } ?? Due(entry: entry, at: now) }
        guard var next else { return status.routine = nil }
        guard !isAtWork, !isHearing, blockedSince == nil else { return }
        if wanted == nil {
            guard !isLocked else { return }
            let isTalkedTo = status.state != .asleep && turn.map { clock.now() - $0.at < waits.calm } == true
            if let why = await holdUp() ?? (isTalkedTo ? Self.whileUsed : nil) {
                if whys[next.id]?.isEmpty != false { whys[next.id] = why }
                return status.routine = next
            }
        }
        guard !isAtWork, !isHearing else { return }
        next.why = whys[next.id] ?? ""
        await start(next, schedule)
    }

    private func start(_ due: Due, _ schedule: Schedule) async {
        (wanted, settled[due.id]) = (nil, due.at)
        do { try await schedule.begin(due.id) } catch { return failed(Notice(error.text)) }
        whys[due.id] = nil
        status.routine = nil
        let wasAsleep = status.state == .asleep
        if wasAsleep { await wake() }
        isVisiting = wasAsleep
        var work = Work(request: UserRequest(due.entry.said, routine: .init(maySend: due.entry.maySend)), limits: limits)
        (work.routine, work.results) = ((due, date()), [Self.itIsTime(due.entry.text)])
        happened(.did, "Started from the schedule", detail: due.entry.title)
        await start(work)
    }

    static func itIsTime(_ text: String) -> String {
        "The user planned this earlier, and it is due now. Do it now: \(Snapshot.quote(text, 1_000)). It is on your schedule already, so don’t add it again. "
            + "They may not be at this Mac, so don’t ask anything you can settle yourself, and end by telling them the result in a sentence."
    }

    private func ended(_ work: Work, trouble: String?) {
        guard let schedule, let (due, began) = work.routine else { return }
        let mayPass = trouble.map(Self.passing.contains) == true && work.steps.isEmpty, tried = tries[due.id] ?? 0
        let said = reply?.given ?? "", run = Entry.Run(at: began, went: trouble == nil, trouble ?? (said.isEmpty ? Self.doneAlready : said), note: note(due, began))
        tries[due.id] = mayPass ? tried + 1 : nil
        Task {
            if mayPass, tried < Self.mostTries { try? await schedule.putOff(due.id, until: began.addingTimeInterval(Self.tryAgainAfter)) } else { await schedule.finish(due.id, run) }
        }
    }

    private static func refused(_ doing: String) -> String { "\(doing) (not done: the user didn't say yes)" }

    static let shownMoments = 60

    private func mayKeep(_ text: String, _ line: String) -> Lessons? {
        let problem = lessons == nil ? "Nothing can be kept here." : work?.isSecret == true || Secret.isPrivate(text) ? "Passwords and codes are never kept." : nil
        if let problem { work?.results.append(Snapshot.result(of: line, "failed. \(problem)")) }
        return problem == nil ? lessons : nil
    }

    private func fitting(_ said: String) async -> String {
        guard let lessons, !said.isEmpty else { return "" }
        return Lessons.written(await lessons.fitting(said))
    }

    private func learnFromWork() async {
        guard habits.learns, let lessons, let work, !work.request.said.isEmpty, !work.did.isEmpty, !work.isFailing, !work.isAsking,
            !work.isSecret, !Secret.hasCard(work.request.said)
        else { return }
        await lessons.learn(from: work.request.said, steps: work.did)
    }

    private func lookUp(_ from: String, _ to: String, _ search: String) async -> String {
        guard let history, let span = LocalTime.span(from: from, to: to) else { return "failed. No history is kept." }
        let found = await history.moments(in: span, matching: search)
        guard !found.isEmpty else { return search.isEmpty ? "nothing in that time" : "nothing found. Try fewer words, or none, or a wider time" }
        let shown = found.suffix(Self.shownMoments)
        let more = found.count > shown.count ? "the last \(shown.count) of \(found.count). Narrow the time or add words for the rest.\n" : "\n"
        return more + Recall.transcript(Array(shown), as: status.profile.name)
    }

    private static let roundsBeforeHolding = 3, mostHeld = 4
    static let notSpoken = " The user didn't hear what you said just now."

    private func sayOrHold(_ sentence: String, _ id: Int) async {
        guard let reply, reply.id == id else { return }
        if let work, work.hasActed, work.rounds.count >= 2 * Self.roundsBeforeHolding, reply.held.count < Self.mostHeld, reply.sentences.count == saidBeforeRound { return self.reply!.held.append(sentence) }
        await sayHeld(id)
        await say(sentence, id)
    }

    private func sayHeld(_ id: Int) async {
        guard let reply, reply.id == id else { return }
        self.reply?.held = []
        for sentence in reply.held { await say(sentence, id) }
    }

    private func dropHeld() -> String {
        defer { reply?.held = [] }
        return reply?.held.isEmpty == false ? Self.notSpoken : ""
    }

    private func say(_ sentence: String, _ id: Int) async {
        guard reply?.id == id else { return }
        reply?.sentences.append(sentence)
        given += 1
        isVoiceDone = false
        await voice.say(sentence, as: status.profile.voice)
    }

    private func announce(_ sentence: String, news: [String] = []) async {
        replies += 1
        reply = Reply(id: replies, question: "", news: news)
        reply?.isComplete = true
        await say(sentence, replies)
    }

    public static let tooLong = "This is taking a while. Shall I go on?"
    public static let stuck = "I keep ending up in the same place. Shall I go on?"
    static let pausedForYou = "Paused, you're using the Mac."
    static func keepsFailing(_ problem: String?) -> String { "That keeps failing. " + (problem.map { $0 + " " } ?? "") + "Shall I go on?" }
    static let doneAlready = "Done."
    public static let limitReached = Notice("Today’s token limit is reached. Instant commands still work.", .raiseLimit)

    public static func notice(for error: any Error, now: Date = .now) -> Notice {
        if let problem = error as? Problem { return Notice(problem.text) }
        return switch error as? BrainError ?? .unavailable {
        case .offline: "No internet. Instant commands still work."
        case .notConnected: Notice("No AI is connected yet. Instant commands still work.", .connect)
        case .keyRejected: Notice("Your AI didn’t accept the key.", .changeKey)
        case .noCredit: Notice("Your AI account has no credit left.", .addCredit)
        case .planLimit(let plan): Notice("Your \(plan.rawValue) plan’s limit is reached. Instant commands still work.", .manageUsage)
        case .signedOut(let plan): Notice("\(plan.rawValue) needs you to sign in again. Instant commands still work.", .signIn)
        case .limitReached(let seconds): Notice("Your AI account’s limit is reached.\(seconds.map { " " + Self.again(in: $0, now) } ?? "")", .aiSettings)
        case .declined: "The AI declined to answer that."
        case .cutOff: "The answer was cut off."
        case .interrupted, .unavailable, .failed: "The AI isn’t answering right now."
        }
    }

    private static func again(in seconds: TimeInterval, _ now: Date) -> String {
        if seconds < 90 * 60 { return "Try again in \(max(1, Int((seconds / 60).rounded(.up)))) min." }
        let time = now.addingTimeInterval(seconds), clock = time.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDate(time, inSameDayAs: now) ? "Try again at \(clock)." : "Try again on \(time.formatted(.dateTime.weekday(.wide))) at \(clock)."
    }

    public func voice(_ event: VoiceEvent) async {
        switch event {
        case .failed(let problem):
            reply?.isUnheard = true
            failed(Notice("My voice failed: \(problem)"))
        case .began(let sentence):
            guard reply != nil else { return }
            if let next = questionsAloud.first, next.sentence == sentence {
                questionsAloud.removeFirst()
                guard waiting != nil, next.number == status.questions else { return await voice.skip() }
                readingQuestion = next.number
            } else {
                readingQuestion = nil
            }
            restartWait(whileReading: true)
            if isHeld, status.state != .speaking { ready = sentence } else { await begin(sentence) }
        case .finished(let count):
            guard reply != nil, count == given else { return }
            (isVoiceDone, quietSince, questionsAloud, readingQuestion) = (true, clock.now(), [], nil)
            hasAsked = reply?.spoken.hasSuffix("?") == true
            tookTurn()
            restartWait(whileReading: false)
            if reply?.isComplete == true { await completeReply() } else if status.state == .speaking { await enter(status.isWorking ? .acting : .thinking) }
        }
    }

    private func begin(_ sentence: String) async {
        reply?.heard.append(sentence)
        if let asked = Secret.asks(sentence) { secretAsked = (max(asked, secretAsked?.asked ?? asked), Self.answerLines) }
        isOverheard = true
        status.heard = LiveText()
        if status.state != .speaking, waiting == nil { await enter(.speaking) }
        if waiting == nil { status.saying = sentence }
    }

    private func hold(_ on: Bool) async {
        isHeld = on
        if !on, let sentence = ready {
            ready = nil
            await begin(sentence)
        }
        await voice.hold(on)
    }

    private func completeReply() async {
        wasHers()
        if let work { ended(work, trouble: work.trouble) }
        lastSpoken = reply?.spoken ?? ""
        remember()
        let parting = work?.steps.isEmpty == true && !hasAsked ? work?.parting : nil
        leaveOpen()
        (reply, work, status.isWorking) = (nil, nil, false)
        if isHeld { await hold(false) }
        await follow(parting)
    }

    private func endReply(isOver: Bool = true) async {
        replies += 1
        guard reply != nil else { return }
        asking?.cancel()
        wasHers()
        if isOver, let work { ended(work, trouble: reply?.isComplete == true ? work.trouble : Self.stoppedRoutine) }
        lastSpoken = reply?.spoken ?? ""
        if isOver { remember() }
        if isTalking { quietSince = clock.now() }
        leaveOpen()
        (reply, work, ready, isHeld, isVoiceDone, questionsAloud, readingQuestion) = (nil, nil, nil, false, true, [], nil)
        status.isWorking = false
        answer(.other)
        await brain.interrupt()
        await voice.stop()
    }

    private func leaveOpen() { openTask = work.flatMap { $0.isAsking ? ($0.request.task, $0.allSaid) : nil } }

    private func remember() {
        guard let reply, !reply.question.isEmpty || !reply.news.isEmpty else { return }
        var lines: [String] = []
        if let steps = work?.ended, !steps.isEmpty { lines.append(Snapshot.did(steps.joined(separator: ", "))) }
        if !reply.given.isEmpty { lines.append("say \(Snapshot.quote(reply.given, 4_000))") }
        guard !lines.isEmpty else { return }
        if !reply.given.isEmpty {
            happened(.reply, reply.given)
            spokeAt = date()
        }
        memory.add(asked: Snapshot.turn(reply.question, on: reply.place, results: reply.news, at: date()), answered: lines.joined(separator: "\n"))
        if work?.isSecret != true { memory.said(reply.question, answered: reply.given) }
    }
}

public struct Memory: Sendable {
    public static let characters = 160_000
    private static let lines = 6, longestLine = 400
    public private(set) var messages: [TurnInput.Message] = []
    private(set) var talk: [String] = []

    public init() {}

    mutating func said(_ question: String, answered: String) {
        let lines = [("They", question), ("Their assistant", answered)].filter { !$0.1.isEmpty }.map { "\($0.0): “\($0.1.replacing("\n", with: " ").cut(to: Self.longestLine))”" }
        talk = (talk + lines).suffix(Self.lines)
    }

    public mutating func add(asked: String, answered: String, replacingTheSame: Bool = false) {
        if replacingTheSame, messages.last?.text == answered { messages.removeLast(2) }
        messages += [.init(.user, asked), .init(.assistant, answered)]
        var size = messages.reduce(0) { $0 + $1.text.count }
        while size > Self.characters, messages.count > 2 {
            size -= messages[0].text.count + messages[1].text.count
            messages.removeFirst(2)
        }
    }
}
