import AppKit
import SamanthaCore
import SamanthaUpdate

@MainActor
@Observable
final class Updates {
    enum State: Equatable {
        case nowhere, unknown, looking, upToDate, unreachable
        case newer(Release, byHand: Refusal?)
        case downloading(Release, Int, of: Int), checking(Release), waiting(Release), failed(Release, Refusal)
    }

    typealias Look = @MainActor () async -> State

    enum Act: String { case update = "Update", tryAgain = "Try again", cancel = "Cancel", download = "Download", look = "Check now" }

    var state: State {
        didSet {
            isSeen = false
            changed(state)
        }
    }
    private(set) var checked: Date?
    private var isSeen = false
    @ObservationIgnored var changed: @MainActor (State) -> Void = { _ in }
    @ObservationIgnored var isOrdered = false
    @ObservationIgnored var leave: @MainActor () async -> Bool = { true }
    @ObservationIgnored var comeBack: @MainActor () async -> Void = {}
    @ObservationIgnored var arguments: () -> [String] = { [] }
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var search: Task<Void, Never>?
    @ObservationIgnored private var opened: NSRunningApplication?
    @ObservationIgnored private let look: Look?
    static let followsKey = "follows"
    nonisolated static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    nonisolated static let repository = (Bundle.main.object(forInfoDictionaryKey: "SamanthaRepository") as? String)
        .flatMap { $0.wholeMatch(of: /[A-Za-z0-9-]+\/[A-Za-z0-9._-]+/) == nil ? nil : $0 }

    init(_ state: State = repository == nil ? .nowhere : .unknown, look: Look? = repository.map(gitHub)) {
        (self.state, self.look) = (state, look)
        checked = UserDefaults.standard.object(forKey: "checkedForUpdates") as? Date
    }

    func checkDaily() {
        if checked.map({ Date.now.timeIntervalSince($0) > 86_400 }) ?? true { check() }
    }

    func press(_ act: Act) {
        isSeen = true
        switch act {
        case .update, .tryAgain: Task { await updateToNewest() }
        case .cancel: work?.cancel()
        case .download: if let release = state.release { NSWorkspace.shared.open(release.page) }
        case .look: check()
        }
    }

    func order() async throws(Problem) -> String {
        if work == nil { await updateToNewest() }
        if work == nil {
            switch state {
            case .upToDate: return "This is the newest version, \(Self.current)."
            case .newer(_, let why?): throw Problem(why.explained + ".")
            default: throw Problem(state.row("", checked: nil).words + ".")
            }
        }
        isOrdered = true
        return "Updating to version \(state.release?.version ?? ""). I’ll be back in a minute."
    }

    func dismiss() { isSeen = true }

    var pill: Pill? {
        guard !isSeen, case .failed(_, let why) = state else { return nil }
        return Pill(.problem, why.explained, button: why == .notHers ? .dismiss : why.mayPass ? .retry : .download)
    }

    private func check() { Task { await find() } }

    private func updateToNewest() async {
        let known = state.release
        await find()
        switch state {
        case .newer(let newest, nil): update(to: newest)
        case .unreachable: if let known { state = .failed(known, .unreachable) }
        default: break
        }
    }

    private func find() async {
        guard work == nil, let look else { return }
        let search = search ?? Task {
            state = .looking
            state = await look()
            self.search = nil
            guard state != .unreachable else { return }
            checked = .now
            UserDefaults.standard.set(state == .upToDate ? checked : nil, forKey: "checkedForUpdates")
        }
        self.search = search
        await search.value
    }

    private nonisolated static func gitHub(_ repository: String) -> Look { { await look(repository) } }

    private static func look(_ repository: String) async -> State {
        let latest = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        var request = URLRequest(url: latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request), let status = (response as? HTTPURLResponse)?.statusCode else { return .unreachable }
        let state = read(data, status: status, current: current, repository: repository)
        guard case .newer(let release, _) = state else { return state }
        return .newer(release, byHand: await InstalledApp.whyNotHere())
    }

    static func read(_ data: Data, status: Int, current: String, repository: String) -> State {
        if status == 404 { return .upToDate }
        guard status == 200, let release = Release.read(data, repository: repository), let new = AppVersion(release.version), let mine = AppVersion(current) else { return .unreachable }
        return new > mine ? .newer(release, byHand: nil) : .upToDate
    }

    private func update(to release: Release) {
        guard work == nil else { return }
        state = .downloading(release, 0, of: release.image?.bytes ?? 0)
        work = Task {
            let (steps, send) = AsyncStream.makeStream(of: Updater.Step.self, bufferingPolicy: .bufferingNewest(1))
            async let refusal = install(release, send)
            for await step in steps {
                state = State(step, release)
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let refusal = await refusal else { return SamanthaApp.quit() }
            await comeBack()
            (work, isOrdered) = (nil, false)
            state = refusal == .cancelled ? .newer(release, byHand: nil) : .failed(release, refusal)
        }
    }

    private func install(_ release: Release, _ send: AsyncStream<Updater.Step>.Continuation) async -> Refusal? {
        defer { send.finish() }
        do throws(Refusal) {
            try await Updater(.running()).install(
                release, leave: { await self.leave() }, open: { try await self.open($0) }, close: { await self.close() }, step: { send.yield($0) })
            return nil
        } catch { return error }
    }

    func restart() async throws {
        work?.cancel()
        try await open(Bundle.main.bundleURL, ["-\(Self.followsKey)", "\(getpid())"])
        SamanthaApp.quit()
    }

    private func open(_ place: URL, _ more: [String] = []) async throws {
        let how = NSWorkspace.OpenConfiguration()
        (how.createsNewApplicationInstance, how.activates, how.addsToRecentItems, how.arguments) = (true, false, false, arguments() + more)
        opened = try await NSWorkspace.shared.openApplication(at: place, configuration: how)
    }

    private func close() async {
        opened?.forceTerminate()
        for _ in 0..<100 where opened?.isTerminated == false { try? await Task.sleep(for: .milliseconds(50)) }
        opened = nil
    }
}

extension Updates.State {
    struct Row: Equatable {
        let words: String
        var acts: [Updates.Act] = [], isProblem = false
    }

    init(_ step: Updater.Step, _ release: Release) {
        self = switch step {
        case .downloading(let done, let all): .downloading(release, done, of: all)
        case .checking: .checking(release)
        case .waiting: .waiting(release)
        }
    }

    var release: Release? {
        switch self {
        case .nowhere, .unknown, .looking, .upToDate, .unreachable: nil
        case .newer(let release, _), .downloading(let release, _, _), .checking(let release), .waiting(let release), .failed(let release, _): release
        }
    }

    var fraction: Double? {
        switch self {
        case .downloading(_, let done, let all): Double(done) / Double(max(all, 1))
        case .checking: 1
        default: nil
        }
    }

    func row(_ name: String, checked: Date?) -> Row {
        switch self {
        case .nowhere: Row(words: "This copy was built without a place to look for updates")
        case .unknown, .upToDate: Row(words: checked.map { "Up to date, checked \($0.formatted(.relative(presentation: .named)))" } ?? "Not checked yet", acts: [.look])
        case .looking: Row(words: "Checking…", acts: [.look])
        case .unreachable: Row(words: Refusal.unreachable.explained, acts: [.look])
        case .newer(let release, nil): Row(words: "Version \(release.version) is available", acts: [.update])
        case .newer(let release, let why?): Row(words: "Version \(release.version) is available. \(why.explained)", acts: [.download])
        case .downloading(let release, let done, let all): Row(words: "Downloading \(release.version), \(Self.megabytes(done)) of \(Self.megabytes(all)) MB", acts: [.cancel])
        case .checking(let release): Row(words: "Checking \(release.version)")
        case .waiting(let release): Row(words: "\(release.version) is ready, and goes in once \(name) is free", acts: [.cancel])
        case .failed(_, let why): Row(words: why.explained, acts: why == .notHers ? [.look] : why.mayPass ? [.download, .tryAgain] : [.download], isProblem: true)
        }
    }

    func menuLine(_ name: String) -> (words: String, act: Updates.Act?)? {
        switch self {
        case .nowhere, .unknown, .looking, .upToDate, .unreachable, .failed(_, .notHers): nil
        case .downloading, .checking: (row(name, checked: nil).words, nil)
        case .waiting(let release): ("\(release.version) goes in once \(name) is free", nil)
        case .newer(let release, nil): ("Update to \(release.version)", .update)
        case .failed(let release, let why) where why.mayPass: ("Update to \(release.version)", .tryAgain)
        case .newer(let release, _), .failed(let release, _): ("Version \(release.version) is available…", .download)
        }
    }

    private static func megabytes(_ bytes: Int) -> Int { Int((Double(bytes) / 1e6).rounded()) }
}
