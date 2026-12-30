import AppKit
import SamanthaApp
import SamanthaCore
import SamanthaSession
import UserNotifications

@MainActor
enum ReminderBench {
    private static let bread = "Take the bread out"
    private static let center = UNUserNotificationCenter.current()

    static func run(_ options: Options) async throws {
        let only = options.string("only", ""), folder = URL.temporaryDirectory.appending(path: "samantha-reminders-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory), own = try TrialHome(in: folder)
        defer {
            own.forgetSettings()
            center.removeAllPendingNotificationRequests()
            center.removeAllDeliveredNotifications()
            try? FileManager.default.removeItem(at: folder)
        }
        own.use(#"{"isRemoteOn":false,"hasFace":false,"wakesByName":true}"#)
        if only.isEmpty || ["voice", "routine"].contains(only) { try own.use(Connections.hers(options)) }
        for part in ["voice", "routine"] where only.isEmpty || only == part { try await launch(part, own, folder) }
        if only == "missing" { try await launch(only, own, folder) }
        guard !["voice", "routine", "missing"].contains(only), try await mayShow() else { return }
        if only.isEmpty || only == "locked" { try await launch("locked", own, folder) }
        for ending in ["quit", "kill"] where only.isEmpty || only == ending {
            try await launch(ending, own, folder)
            guard let due = await Schedule(file: own.data.appending(path: "Schedule.json")).entries.first?.next(after: .distantPast) else { throw BenchError("she kept no reminder before the \(ending)") }
            try await Task.sleep(for: .seconds(max(0, due.timeIntervalSinceNow) + 8))
            let shown = await notice()
            report("\(ending): macOS shows it while she is closed", shown != nil, shown.map { late($0, due) } ?? "nothing shown")
            try await launch("back", own, folder)
        }
    }

    private static func mayShow() async throws -> Bool {
        _ = try await center.requestAuthorization(options: [.alert, .sound, .provisional])
        let settings = await center.notificationSettings()
        return report("macOS may show its notifications", [.authorized, .provisional].contains(settings.authorizationStatus) && settings.notificationCenterSetting == .enabled, settings.authorizationStatus == .provisional ? "quietly" : "\(settings.authorizationStatus.rawValue)")
    }

    private static func launch(_ part: String, _ own: TrialHome, _ folder: URL) async throws {
        let log = folder.appending(path: "\(part).txt"), samantha = try await own.launch(Bundle.main.bundleURL, ["reminders", "--part", part, "--log", log.path])
        if await !TrialHome.ended(samantha, within: 480) { samantha.forceTerminate() }
        print("== \(part)\n" + ((try? String(contentsOf: log, encoding: .utf8)) ?? "FAIL  she wrote nothing"))
    }

    static func play(_ options: Options) -> Never {
        let microphone = PretendMicrophone(), lock = Lock(), part = options.string("part", "")
        SamanthaApp.run(hearing: microphone.frames, isLocked: { lock.isLocked }) { model in
            Task {
                do {
                    _ = try await waitFor("her, ready to listen", seconds: 240) { @MainActor in model.isReady ? true : nil }
                    let play = Play(model: model, microphone: microphone)
                    switch part {
                    case "voice": try await byVoice(play)
                    case "routine": try await aRoutine(play)
                    case "missing": try await withoutAPermission(play)
                    case "locked": try await whileLocked(play, lock)
                    case "back": try await afterwards(play)
                    default:
                        try await play.schedule.add(.remind, bread, Timing(from: .now.addingTimeInterval(25)))
                        try await Task.sleep(for: .seconds(3))
                        if part == "kill" { kill(getpid(), SIGKILL) }
                    }
                } catch { print("FAIL  \(error)") }
                SamanthaApp.quit()
            }
        }
    }

    private static func byVoice(_ play: Play) async throws {
        try await Task.sleep(for: .seconds(3))
        try await play.say("Hey Samantha, remind me in one minute to take the bread out.", "it is on her schedule", 30) { await play.schedule.entries.first?.errand == .remind }
        try await rings(play, "it rings")
        try await play.say("In one minute.", "it is put off", 10) { play.model.status.reminders.isEmpty }
        try await rings(play, "it rings again")
        try await play.say("Done.", "it is gone", 10) { let next = await play.next; return next == nil && play.model.status.reminders.isEmpty }
        try await play.say("Hey Samantha, every day at nine in the morning, tell me what's on my calendar.", "a routine is on her schedule", 30) { await play.routine?.timing.repeats == .daily }
        print("      \(await play.schedule.entries.map { "\($0.errand.rawValue) “\($0.text)”" })")
        try await play.say("Hey Samantha, move my calendar routine to ten in the morning.", "it is moved", 30) { await play.routine?.timing.hour == 10 }
        try await play.say("Hey Samantha, delete the routine about my calendar.", "it is deleted", 30) { await play.routine == nil }
    }

    private static func rings(_ play: Play, _ what: String) async throws {
        guard let due = await play.next else { throw BenchError("no time to ring at") }
        let isRinging = await until(seconds: due.timeIntervalSinceNow + 20) { !play.model.status.reminders.isEmpty }
        report(what, isRinging, isRinging ? late(.now, due) : "nothing after 20 s")
        let isSaid = await until(seconds: 10) { play.saysIt }
        report("she says it", isSaid, isSaid ? "“\(play.model.status.saying)”" : "\(play.model.status.state)")
        _ = await until(seconds: 20) { play.model.status.state != .speaking }
    }

    private static func aRoutine(_ play: Play) async throws {
        let wasOpen = Calculator.isOpen, due = Date.now.addingTimeInterval(10)
        try await play.schedule.add(.act, "Open Calculator.", Timing(from: due, .daily))
        _ = await until(seconds: 15) { due.timeIntervalSinceNow < -1 }
        let wasUsed = FaceKeeper.idle < 60
        if wasUsed { report("it waits while the Mac is in use", play.model.status.routine != nil && !play.model.status.isWorking, "last touched \(Int(FaceKeeper.idle)) s ago") }
        let ran = await until(seconds: 240, every: .milliseconds(200)) { await play.schedule.entries.first?.runs.first != nil }, run = await play.schedule.entries.first?.runs.first
        report("it runs once nobody uses the Mac", ran && run?.went == true && Calculator.isOpen, run.map { "“\($0.words)” \($0.note)" } ?? "it never ran, last touched \(Int(FaceKeeper.idle)) s ago")
        _ = await until(seconds: 20) { play.model.status.state == .asleep }
        report("she sleeps again afterwards", play.model.status.state == .asleep, "\(play.model.status.state)")
        if !wasOpen { Calculator.running?.terminate() }
        for entry in await play.schedule.entries { try await play.schedule.delete(entry.id) }
    }

    private static func withoutAPermission(_ play: Play) async throws {
        guard case .notAllowed(let permission) = play.model.problem else { throw BenchError("every permission is allowed, so nothing is missing") }
        let due = Date.now.addingTimeInterval(5)
        try await play.schedule.add(.act, "Open Calculator.", Timing(from: due, .daily))
        try await play.schedule.add(.remind, bread, Timing(from: due))
        report("a reminder still rings without \(permission)", await until(seconds: 20) { play.saysIt }, "\(play.model.status.state)")
        let isHeld = await until(seconds: 120) { FaceKeeper.idle > 75 && play.model.status.state == .asleep && play.model.status.routine != nil }
        let hasStarted = await until(seconds: 15) { let runs = await play.routine?.runs; return runs?.isEmpty != true || play.model.status.state != .asleep || Calculator.isOpen }
        report("a routine waits without \(permission)", isHeld && !hasStarted, "held: \(isHeld), started: \(hasStarted), last touched \(Int(FaceKeeper.idle)) s ago")
        report("she still says what is missing", play.model.problem == .notAllowed(permission), "\(permission)")
        for entry in await play.schedule.entries { try await play.schedule.delete(entry.id) }
    }

    private static func whileLocked(_ play: Play, _ lock: Lock) async throws {
        lock.isLocked = true
        play.model.recheckLock()
        let due = Date.now.addingTimeInterval(15)
        try await play.schedule.add(.remind, bread, Timing(from: due))
        try await Task.sleep(for: .seconds(due.timeIntervalSinceNow + 8))
        let shown = await notice()
        report("locked: macOS shows it", shown != nil, shown.map { late($0, due) } ?? "nothing shown")
        report("locked: she stays silent", play.model.status.state == .asleep && play.model.status.reminders.isEmpty, "\(play.model.status.state)")
        lock.isLocked = false
        play.model.recheckLock()
        try await afterwards(play)
    }

    private static func afterwards(_ play: Play) async throws {
        let back = Date.now, isSaid = await until(seconds: 20) { !play.model.status.reminders.isEmpty && play.saysIt }
        report("she says it when she is back", isSaid, isSaid ? "\(late(.now, back)), “\(play.model.status.saying)”" : "\(play.model.status.state)")
        _ = await until(seconds: 20) { play.model.status.state != .speaking }
        try await play.say("Done.", "it is gone", 10) { play.model.status.reminders.isEmpty }
        report("its notification is gone too", await until(seconds: 5) { await notice() == nil }, "\(await center.deliveredNotifications().count) left")
        report("nothing is left to ring", await center.pendingNotificationRequests().isEmpty, "\(await center.pendingNotificationRequests().count) planned")
        for entry in await play.schedule.entries { try await play.schedule.delete(entry.id) }
    }

    private static func notice() async -> Date? { await center.deliveredNotifications().first { $0.request.content.body == bread }?.date }

    private static func late(_ date: Date, _ due: Date) -> String { String(format: "%.1f s after its time", date.timeIntervalSince(due)) }

    private final class Lock { var isLocked = false }

    @MainActor
    private struct Play {
        let model: AppModel, microphone: PretendMicrophone
        var schedule: Schedule { model.planner.schedule }
        var saysIt: Bool { model.status.state == .speaking && model.status.saying.contains(bread) }
        var next: Date? { get async { await schedule.entries.first?.next(after: .now) } }
        var routine: Entry? { get async { await schedule.entries.first { $0.errand == .act } } }

        func say(_ words: String, _ what: String, _ seconds: Double, until isSo: () async -> Bool) async throws {
            let spoken = try await Recordings.load("reminders-\(words.count)", [Recordings.Item(text: words, voice: "mac:Daniel")])
            let after = await FaceTalkBench.say(spoken[0], to: microphone, seconds: seconds, until: isSo)
            report("“\(words)” \(what)", after != nil, after.map { "after \($0) ms" } ?? "\(model.status.state), “\(model.status.heard)”")
            _ = await until(seconds: 20) { [.listening, .asleep].contains(model.status.state) }
            try await Task.sleep(for: .seconds(1.5))
        }
    }
}
