import AppKit
import CryptoKit
import LocalAuthentication
import SamanthaControl
import SamanthaCore
import SamanthaRemote
import SamanthaSession
import SamanthaSpeech
import os

@MainActor
@Observable
final class RemoteService {
    enum Pairing: Equatable {
        case idle
        case password(problem: String?)
        case showing(URL, until: Date)
        case confirming(name: String, code: String, syncs: Bool)
    }

    static let page = (Bundle.main.object(forInfoDictionaryKey: "SamanthaPage") as? String).flatMap { URL(string: $0) }
    static let website = page?.deletingLastPathComponent()
    nonisolated static let messagesAtOnce = 50

    private(set) var pairing = Pairing.idle
    private(set) var devices: [PairedDevice] = []
    private(set) var visitor: UUID?
    private var failure: String?
    private var isNetworkRefused = false

    var problem: String? { failure ?? (isNetworkRefused ? "Browsers on the same network can’t connect. Click Allow when macOS asks, or turn on Samantha in System Settings, Privacy & Security, Local Network" : nil) }

    @ObservationIgnored var session: () -> Session? = { nil }
    @ObservationIgnored var status: () -> Session.Status? = { nil }
    @ObservationIgnored var hidden: () -> Set<String> = { [] }
    @ObservationIgnored var turn: (Bool) -> Void = { _ in }
    @ObservationIgnored var unlock: (Data) async -> String? = { _ in nil }
    @ObservationIgnored var update: () async -> String? = { nil }
    @ObservationIgnored var locksToUpdate: () -> Bool = { false }
    @ObservationIgnored var showPane: () -> Void = {}
    @ObservationIgnored var phoneChanged: (String?) -> Void = { _ in }
    @ObservationIgnored var settings: @MainActor (PhonePage?) async -> ShownSettings = { _ in ShownSettings() }
    @ObservationIgnored var prepare: @MainActor (PhonePage) async -> PhonePage = { $0 }
    @ObservationIgnored var talks: (Bool) -> Void = { _ in }
    @ObservationIgnored var heard: ([Float], Int) -> Void = { _, _ in }
    @ObservationIgnored var inCharge: (Bool) -> Void = { _ in }
    @ObservationIgnored var notReady: () -> String? = { nil }
    @ObservationIgnored var played: (Int) -> Void = { _ in }
    @ObservationIgnored var unheard: () -> Void = {}
    @ObservationIgnored var past: (History.Place?) async -> (moments: [Moment], earlier: History.Place?)? = { _ in nil }

    @ObservationIgnored private var visits: Visits?
    @ObservationIgnored private var mirror = PhoneMirror()
    @ObservationIgnored var helper: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private let sending = DispatchQueue(label: "samantha.remote.sending")
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var questions: [String: Int] = [:]
    @ObservationIgnored private var changes: [String: Change] = [:]
    @ObservationIgnored private var opened: PhonePage?
    @ObservationIgnored private var updateAsked: String?
    @ObservationIgnored private var updateTold: PhoneMessage?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var spots: (step: CGRect?, question: CGRect?) = (nil, nil)
    @ObservationIgnored private var sentSettings: PhoneMessage?
    @ObservationIgnored private var earlier: History.Place?
    @ObservationIgnored private var shownThere: [String] = []
    @ObservationIgnored private var lastVisit: LastVisit?
    @ObservationIgnored private var askedToUnlock: Date?
    @ObservationIgnored private var whyLocked: String?
    @ObservationIgnored private var isUnlocking = false
    @ObservationIgnored private var startedAt = ContinuousClock.now
    @ObservationIgnored private let own: OwnData
    @ObservationIgnored private let sealer: Sealer
    @ObservationIgnored private let password: MacPassword
    @ObservationIgnored private let page: URL?
    @ObservationIgnored private let log = Logger.samantha("remote")

    init(_ own: OwnData, page: URL? = RemoteService.page, password: MacPassword = MacPassword()) {
        (self.own, self.page, self.password, sealer) = (own, page, password, Sealer(folder: own.folder))
        try? FileManager.default.removeItem(at: own.passwordOfTheChipAlone)
        devices = signIn()?.devices ?? []
    }

    var isRunning: Bool { helper != nil }

    func start() {
        guard helper == nil else { return }
        guard let signIn = signIn(), let executable = Bundle.main.url(forAuxiliaryExecutable: "samantha-remote"), let script = Self.script() else {
            failure = "Remote isn’t part of this copy of Samantha."
            return
        }
        let process = Process(), toHelper = Pipe(), fromHelper = Pipe()
        process.executableURL = executable
        process.standardInput = toHelper
        process.standardOutput = fromHelper
        process.terminationHandler = { [weak self] _ in Task { @MainActor in self?.ended(process) } }
        do { try process.run() } catch {
            failure = "Remote couldn’t start."
            return
        }
        begin(signIn, through: toHelper.fileHandleForWriting)
        (helper, failure, startedAt) = (process, signIn.unread.map { "Add your passkeys again. \($0)" }, .now)
        let reading = fromHelper.fileHandleForReading
        Task.detached { [weak self] in
            for try await line in reading.bytes.lines {
                guard let event = try? JSONDecoder().decode(HelperWire.Event.self, from: Data(line.utf8)) else { continue }
                await self?.received(event)
            }
        }
        send(.init(load: script))
        listen()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                await self?.tick()
            }
        }
        checkNetwork()
        log.notice("Remote started")
    }

    func begin(_ signIn: SignIn, through input: FileHandle) {
        signal(SIGPIPE, SIG_IGN)
        visits = Visits(signIn: signIn, version: Updates.current, mac: Host.current().localizedName ?? "this Mac")
        visits?.notReady = notReady()
        self.input = input
    }

    func stop(saying why: String = "Remote was turned off.") {
        disconnect(saying: why)
        send(.init(listen: []))
        ticker?.cancel()
        Task { [helper, input, sending] in
            try? await Task.sleep(for: .seconds(1))
            helper?.terminate()
            sending.async { try? input?.close() }
        }
        (helper, input, ticker, visits, pairing, askedToUnlock, lastVisit) = (nil, nil, nil, nil, .idle, nil, nil)
        questions = [:]
    }

    private func checkNetwork() { Task { isNetworkRefused = await LocalNetwork.isRefused() } }

    static let isSupported = ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 26, minorVersion: 0, patchVersion: 0))

    static var unavailable: String? {
        if !isSupported { return "Needs macOS 26 or later" }
        return page == nil ? "Not part of this copy of Samantha" : nil
    }

    func turnOn() async {
        guard await Self.ownerConfirms("turn on Remote") else { return }
        turn(true)
        if devices.isEmpty { await pairPhone(confirmed: true) } else if canSavePassword { askForPassword() }
    }

    func turnedOff() {
        stop()
        changeSaved { $0.forgetPassword() }
    }

    var canSavePassword: Bool { devices.contains(where: \.canHavePassword) }

    func askForPassword() { pairing = .password(problem: nil) }

    func save(_ typed: String) async {
        do { try await keep(typed) } catch { return pairing = .password(problem: error.explained) }
        pairing = .idle
    }

    func keep(_ typed: String) async throws(MacPassword.Problem) {
        try await password.check(typed)
        apply(try visits?.keep(typed, sealer: sealer) ?? [])
        refreshSettings()
    }

    func openPassword(with opening: Data) async throws(MacPassword.Problem) -> String {
        guard let visitor, let opened = visits?.signIn.password(of: visitor, opening: opening, sealer: sealer) else { throw .cantOpen }
        do { try await password.check(opened) } catch {
            guard error == .wrong else { throw error }
            apply(visits?.forgetPassword() ?? [])
            throw .changed
        }
        do { apply(try visits?.keep(opened, for: visitor, sealer: sealer) ?? []) } catch { log.error("The password couldn’t be sealed anew: \(error.explained, privacy: .public)") }
        return opened
    }

    func pairPhone(confirmed: Bool = false) async {
        guard visits != nil, let page else { return }
        if !confirmed { guard await Self.ownerConfirms("add a passkey") else { return } }
        guard let secret = visits?.invite() else { return }
        let until = Date.now + SignIn.invitationLife
        pairing = .showing(URL(string: page.absoluteString + "#pair=" + secret.base64URL) ?? page, until: until)
        listen()
    }

    func cancelPairing() {
        pairing = .idle
        apply(visits?.decline() ?? [])
    }

    func disconnect(saying why: String = "Disconnected at the Mac.") { apply(visits?.disconnect(saying: why) ?? []) }

    func shutOut(saying why: String) {
        whyLocked = why
        apply(visits?.shutOut() ?? [])
    }

    func unlocked() {
        visits?.letIn()
        followLock()
    }

    func confirm(_ yes: Bool) {
        guard case .confirming = pairing else { return }
        let effects = (yes ? visits?.pair(sealer: sealer) : visits?.decline()) ?? []
        apply(effects)
        pairing = effects.contains(.save) ? .password(problem: nil) : .idle
    }

    func forget(_ device: UUID) {
        if lastVisit?.device == device { lastVisit = nil }
        if visits != nil { return apply(visits?.forget(device) ?? []) }
        changeSaved { $0.forget(device) }
    }

    private func changeSaved(_ change: (inout SignIn) -> Void) {
        guard var signIn = signIn(), !signIn.devices.isEmpty else { return }
        change(&signIn)
        keep(signIn)
    }

    private func keep(_ signIn: SignIn) {
        do {
            try signIn.save(to: own.devices)
            failure = nil
        } catch { failure = "Your passkeys couldn’t be saved: \(error.explained)" }
        devices = signIn.devices
    }

    func followReadiness() {
        let why = notReady()
        guard visits != nil, visits?.notReady != why else { return }
        visits?.notReady = why
        mirror = PhoneMirror()
        showState()
        if ScreenLock.isLocked { askedToUnlock = nil }
        followLock()
    }

    private func showState() {
        if let why = visits?.notReady { return tell(.init(.state, text: why, name: "thinking", on: false)) }
        if let status = status() { follow(status) }
    }

    func follow(_ status: Session.Status) {
        guard visitor != nil, visits?.notReady == nil else { return }
        let (line, question) = mirror.follow(status)
        if let line { tell(line) }
        for (id, number) in questions where !isAsking(number, status) {
            questions[id] = nil
            apply(visits?.close(id) ?? [])
        }
        if let question { Task { await ask(question.0, question.number) } }
    }

    private func isAsking(_ number: Int, _ status: Session.Status?) -> Bool { status?.question != nil && status?.questions == number }

    func refreshSettings() { Task { await sendSettings() } }

    private func sendSettings() async {
        guard visitor != nil else { return }
        let page = opened, now = Self.message(await settings(page))
        guard visitor != nil, page == opened, now != sentSettings else { return }
        sentSettings = now
        tell(now)
    }

    private static func message(_ shown: ShownSettings) -> PhoneMessage {
        var message = PhoneMessage(.settings, name: shown.page)
        (message.detail, message.settings) = (shown.title, shown.rows.map(\.shown))
        return message
    }

    private func open(_ page: PhonePage?) async {
        (opened, sentSettings) = (page, nil)
        await sendSettings()
        guard let page else { return }
        let ready = await prepare(page)
        guard opened == page else { return }
        opened = ready
        await sendSettings()
    }

    func showMore() { opened?.more += 1 }

    func record(_ moment: Moment) {
        guard visitor != nil, let said = PhoneMirror.said(moment) else { return }
        lastVisit?.keep(moment)
        if moment.kind != .you || !isShownThere(moment.text) { tell(said) }
        if [.did, .failed].contains(moment.kind) { spots.step = nil }
    }

    private struct LastVisit {
        let device: UUID
        var moments: [Moment] = []

        mutating func keep(_ moment: Moment) { moments = moments.suffix(messagesAtOnce - 1) + [moment] }
    }

    private func isShownThere(_ text: String) -> Bool {
        guard let sent = shownThere.firstIndex(where: { text == Secret.notKept || Moment(.you, $0).text.localizedStandardContains(text) }) else { return false }
        shownThere.removeSubrange(...sent)
        return true
    }

    private func tellPast(before place: History.Place? = nil) async {
        let (moments, earlier) = await past(place) ?? (lastVisit?.moments ?? [], nil)
        guard visitor != nil, self.earlier == place else { return }
        self.earlier = earlier
        var message = PhoneMessage(.past, on: earlier != nil)
        message.lines = moments.compactMap(PhoneMirror.said)
        tell(message)
    }

    func forgetPast() {
        earlier = nil
        lastVisit?.moments = []
        tell(.init(.cleared))
    }

    func acts(at spot: CGRect?, asks: Bool) async {
        guard visitor != nil else { return }
        if asks { spots.question = spot } else { spots.step = spot }
        if watching != nil, !asks { await showScreen(ringing: spot) }
    }

    private func watch(_ on: Bool) {
        watching?.cancel()
        watching = on ? Task { [weak self] in
            while !Task.isCancelled {
                await self?.showChange()
                try? await Task.sleep(for: .seconds(1))
            }
        } : nil
    }

    private func showChange() async {
        guard visits?.awaitsPicture == true, let jpeg = await picture(ringing: spots.step), watching != nil else { return }
        apply(visits?.showChange(jpeg) ?? [])
    }

    static func ownerConfirms(_ reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    private func signIn() -> SignIn? {
        guard let site = page?.host() else { return nil }
        return SignIn(from: own.devices, origin: "https://\(site)", site: site)
    }

    private static func script() -> String? {
        let files = ["link", "remote-helper"].compactMap { Bundle.main.url(forResource: $0, withExtension: "js", subdirectory: "Remote") }
        let parts = files.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
        return parts.count == 2 ? parts.joined(separator: "\n") : nil
    }

    private func ended(_ process: Process) {
        guard helper === process else { return }
        log.error("Remote's helper stopped")
        let lasted = startedAt.duration(to: .now)
        stop()
        if lasted > .seconds(60) { start() } else { failure = "Remote stopped. Turn it off and on again." }
    }

    func received(_ event: HelperWire.Event) {
        guard event.quit != true else { return SamanthaApp.quit() }
        apply(visits?.received(event) ?? [])
    }

    private func tick() async {
        let isOnTask = await session()?.isOnTask == true
        apply(visits?.tick(isAtWork: isOnTask || updateTold?.on == true) ?? [])
        followReadiness()
        followLock()
        refreshSettings()
        if isNetworkRefused { checkNetwork() }
        if case .showing(_, let until) = pairing, until < .now {
            pairing = .idle
            listen()
        }
    }

    private func listen() { apply([.rooms]) }

    private func send(_ command: HelperWire.Command) {
        guard let input else { return }
        sending.async { HelperWire.line(command).map { try? input.write(contentsOf: $0) } }
    }

    private func apply(_ effects: [Visits.Effect]) {
        for effect in effects {
            if let command = visits?.command(for: effect, sealer: sealer) {
                send(command)
                continue
            }
            switch effect {
            case .save:
                if let signIn = visits?.signIn { keep(signIn) }
                if let phones = visits?.phones { tell(phones) }
            case .offered(let pending):
                pairing = .confirming(name: pending.name, code: pending.code, syncs: pending.syncs)
                showPane()
            case .visit(let device):
                visitor = device
                phoneChanged(visits?.signIn.devices.first { $0.id == device }?.name ?? "A browser")
                startOver()
                if lastVisit?.device != device { lastVisit = LastVisit(device: device) }
                Task { await tellPast() }
                followLock()
                refreshSettings()
                showState()
            case .left(let device):
                guard visitor == device else { continue }
                visitor = nil
                startOver()
                phoneChanged(nil)
                talks(false)
                inCharge(false)
            case .ask(let text): fromPhone(text)
            case .setting(let change): Task { await make(change) }
            case .page(let name, let fields): Task { await open(PhonePage(name, fields)) }
            case .past: if let earlier { Task { await tellPast(before: earlier) } }
            case .answer(let id, let yes, let faceID) where id == updateAsked:
                updateAsked = nil
                Task { await update(isApproved: yes && faceID) }
            case .answer(let id, let yes, let faceID):
                if let change = changes.removeValue(forKey: id) {
                    Task { yes && faceID ? await make(change) : await answer(change.id, isDone: false) }
                    continue
                }
                guard let number = questions.removeValue(forKey: id) else { continue }
                Task { await session()?.answerFromPhone(yes, to: number, faceID: faceID) }
            case .stop: Task { await session()?.stop() }
            case .screen(let on): watch(on)
            case .remoteOff: turn(false)
            case .update: askToUpdate()
            case .unlock(let opening): Task { await openMac(opening) }
            case .talk(let on): on && ScreenLock.isLocked ? askToUnlock() : talks(on)
            case .sound(let rate, let samples): heard(samples, rate)
            case .shutOut: askToUnlock()
            case .leftCharge: inCharge(false)
            case .tookCharge:
                inCharge(true)
                if visitor == nil { return }
            case .failed(let why): failure = why
            case .played(let id): played(id)
            case .unheard: unheard()
            case .send, .picture, .voice, .close, .trust, .rooms, .hear: continue
            }
        }
    }

    private func startOver() {
        watch(false)
        (mirror, sentSettings, opened, askedToUnlock, whyLocked, changes, spots, updateAsked, updateTold) = (PhoneMirror(), nil, nil, nil, nil, [:], (nil, nil), nil, nil)
        (earlier, shownThere) = (nil, [])
    }

    func speak(_ say: SpeechRoute.ToPhone) {
        switch say {
        case .voice(let id, let flac): apply(visits?.voice(id, flac) ?? [.unheard])
        case .failed(let problem): tell(.init(.said, text: problem, name: "step"))
        case .hold(let on): tell(.init(.hold, on: on))
        case .silence: tell(.init(.silence))
        }
    }

    func echo(_ words: String) {
        shownThere.append(words)
        tell(.init(.said, text: words, name: "you"))
    }

    private func tell(_ message: PhoneMessage) { apply(visits?.tell(message) ?? []) }

    private struct Change {
        let id: String
        let act: @MainActor () async throws -> String?
    }

    private func make(_ asked: Visits.Change) async {
        let rows = await settings(opened).rows
        guard let row = rows.first(where: { $0.shown.id == asked.setting }), row.shown.takes(asked.wanted, with: asked.fields, on: rows.map(\.shown)), let set = row.set else { return await answer(asked.id, isDone: false) }
        let question = row.asks[asked.wanted], isButton = row.shown.buttons?.contains { $0.label == asked.wanted } == true
        var tap = ActionContext(.user, said: "", app: "Samantha")
        (tap.isOwn, tap.window, tap.place) = (true, row.shown.pane, .phone)
        tap.target = isButton ? .init("button", question?.yes ?? asked.wanted, isWeb: false) : .init("switch", row.shown.label, isWeb: false)
        if isButton, !row.shown.label.isEmpty { tap.selection = .init(row.shown.label) }
        await decide(tap, question, Change(id: asked.id) { try await set(asked.wanted, asked.fields) })
    }

    private func decide(_ tap: ActionContext, _ question: Question?, _ change: Change) async {
        let press = Action.press(control: 1), decision = SafetyGate().decide(press, tap)
        if case .refuse(let why) = decision { return await answer(change.id, "That can’t be changed here: \(why).", isDone: false) }
        var question = question
        if question == nil, case .ask(let risk) = decision { question = Question(about: press, risk, tap) }
        guard let question else { return await make(change) }
        if let id = ask(question, showing: nil) { changes[id] = change }
    }

    private func make(_ change: Change) async {
        do { await answer(change.id, try await change.act(), isDone: true) } catch { await answer(change.id, error.explained, isDone: false) }
    }

    private func answer(_ id: String, _ words: String? = nil, isDone: Bool) async {
        let now = Self.message(await settings(opened))
        guard visitor != nil else { return }
        sentSettings = now
        var message = now
        (message.id, message.text, message.yes) = (id, words?.seenFromAway, isDone)
        tell(message)
    }

    func askToUpdate() {
        var context = ActionContext(.user, said: "", app: "Samantha")
        context.place = .phone
        guard case .ask(let risk) = SafetyGate().decide(.update, context) else { return }
        updateAsked = ask(Question(about: .update, risk, context), showing: nil)
    }

    private var beforeUpdating: String? {
        guard locksToUpdate() else { return nil }
        let isOpenedFromHere = devices.contains { $0.id == visitor && $0.hasPassword }
        return isOpenedFromHere ? "The Mac locks first.\nUnlock it from here afterwards." : "The Mac locks first.\nYour passkey can’t unlock it afterwards."
    }

    private func update(isApproved: Bool) async {
        if let problem = isApproved ? await update() : "Your passkey couldn’t be checked." { tellUpdate(problem, isGoing: false) }
    }

    func follow(_ updating: Updates.State) {
        let words = updating.row(status()?.profile.name ?? "Samantha", checked: nil).words
        switch updating {
        case .downloading, .checking, .waiting: tellUpdate(words, isGoing: true)
        case .failed: tellUpdate(words, isGoing: false)
        default: if updateTold?.on == true { tellUpdate("The update was cancelled at the Mac", isGoing: false) }
        }
    }

    private func tellUpdate(_ words: String, isGoing: Bool) {
        let message = PhoneMessage(.update, text: words, on: isGoing)
        guard visitor != nil, message != updateTold else { return }
        updateTold = message
        tell(message)
        guard !isGoing else { return }
        askedToUnlock = nil
        followLock()
    }

    func followLock() {
        guard visitor != nil, !isUnlocking else { return }
        if ScreenLock.isLocked {
            if askedToUnlock.map({ Date.now.timeIntervalSince($0) > SignIn.challengeLife * 0.75 }) ?? true { askToUnlock() }
        } else if askedToUnlock != nil {
            (askedToUnlock, whyLocked) = (nil, nil)
            tell(.init(.locked, on: false))
        }
    }

    func askToUnlock(_ problem: String? = nil) {
        askedToUnlock = .now
        if let why = visits?.notReady { return tell(.init(.locked, text: why, on: true)) }
        func explained(_ next: String) -> String { problem ?? [whyLocked, next].compactMap { $0 }.joined(separator: " ") }
        do { apply(try visits?.askToUnlock(explained("\(status()?.profile.name ?? "Samantha") can unlock it and work on it."), sealer: sealer) ?? []) } catch {
            tell(.init(.locked, text: explained(error.explained), on: true))
        }
    }

    private func openMac(_ opening: Data?) async {
        guard !isUnlocking else { return }
        guard let opening else { return askToUnlock("Your passkey couldn’t be checked. Try again.") }
        (isUnlocking, whyLocked) = (true, nil)
        let problem = await unlock(opening)
        isUnlocking = false
        if let problem, visitor != nil, ScreenLock.isLocked { askToUnlock(whyLocked == nil ? problem : nil) } else { followLock() }
    }

    func summary(isOn: Bool, _ name: String) -> String {
        if let unavailable = Self.unavailable { return unavailable }
        if let problem, isOn { return problem }
        if !isOn { return "Talk to \(name) from a browser, wherever you are. Off until you turn it on" }
        return devices.isEmpty ? "Add a passkey to reach this Mac" : "Any browser with your passkey can reach this Mac"
    }

    private func fromPhone(_ text: String) {
        guard !ScreenLock.isLocked else { return askToUnlock() }
        shownThere.append(text)
        Task { await session()?.fromPhone(text) }
    }

    private func picture(ringing spot: CGRect?) async -> Data? {
        guard await !Permission.allowed(checking: [.screenRecording]).isEmpty, !ScreenLock.isLocked else { return nil }
        let accent = Accent(status()?.profile.accentColor ?? "")
        return try? await ScreenCapture.picture(hidden: hidden(), ringing: spot, in: CGColor(srgbRed: accent.red, green: accent.green, blue: accent.blue, alpha: 1))
    }

    @discardableResult
    private func showScreen(ringing spot: CGRect?) async -> Data? {
        guard let jpeg = await picture(ringing: spot) else { return nil }
        apply(visits?.show(jpeg) ?? [])
        return jpeg
    }

    private func ask(_ question: Question, _ number: Int) async {
        let spot = spots.question
        spots.question = nil
        let jpeg = await showScreen(ringing: spot)
        if isAsking(number, status()), let id = ask(question, showing: jpeg) { questions[id] = number }
    }

    private func ask(_ question: Question, showing jpeg: Data?) -> String? {
        let detail = question.isAboutUpdating ? beforeUpdating : question.detail, words = [question.text, question.button ?? "", detail ?? "", question.no, question.yes].joined(separator: "\n")
        let step = Data(SHA256.hash(data: Data(words.utf8) + (jpeg ?? Data())))
        let id = UUID().uuidString
        guard let effects = visits?.ask(question.text, button: question.button, detail: detail, choices: (question.no, question.yes), about: step, faceID: question.needsFaceID, id: id), visitor != nil else { return nil }
        apply(effects)
        return id
    }
}
