import AppKit
import SamanthaBrain
import SamanthaCore

@MainActor
@Observable
final class AISettings {
    private(set) var connection: Connection?
    private(set) var connected: Set<Connection.Provider> = []
    private(set) var local: LocalModel?
    private(set) var localModels: [String] = []
    var draft: Connection?
    private(set) var problem: String?
    private(set) var isChecking = false
    private(set) var planAccount: String?
    private(set) var programs: [Plan: PlanProgram.State] = [:]
    private(set) var signInPage: URL?
    private(set) var trying: ModelChoice?
    private(set) var modelProblem: String?
    private var offered: [ModelChoice] = []
    private var offeredBy: String?
    var isNewToPlan = false

    @ObservationIgnored let brain: CurrentBrain
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored var mayAsk: () -> Bool = { true }
    @ObservationIgnored var isWorking: () -> Bool = { false }
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored let keys: SavedKeys
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var trial: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var refused: [String: Date] = [:]

    init(
        picture connection: Connection?, connected: Set<Connection.Provider>, draft: Connection? = nil, problem: String? = nil, localModels: [String] = [], planAccount: String? = nil,
        programs: [Plan: PlanProgram.State] = [:], offered: [ModelChoice] = [], trying: ModelChoice? = nil, modelProblem: String? = nil
    ) {
        settings = UserDefaults()
        keys = SavedKeys(settings: settings, folder: .temporaryDirectory)
        (self.connection, self.connected, self.draft, self.problem, brain) = (connection, connected, draft, problem, CurrentBrain(NoAI()))
        (self.localModels, self.planAccount, self.programs, local) = (localModels, planAccount, programs, connection?.local)
        (self.offered, offeredBy, self.trying, self.modelProblem) = (offered, source, trying, modelProblem)
    }

    init(settings: UserDefaults = .standard, folder: URL) {
        let keys = SavedKeys(settings: settings, folder: folder)
        (self.settings, self.keys) = (settings, keys)
        GrokBuild.tidy(in: folder)
        let saved = settings.data(forKey: "connection").flatMap { try? JSONDecoder().decode(Connection.self, from: $0) }.flatMap { $0.provider != .local || $0.local?.context != nil ? $0 : nil }
        connection = saved
        local = settings.data(forKey: Self.localKey).flatMap { try? JSONDecoder().decode(LocalModel.self, from: $0) }
        brain = CurrentBrain(saved.map { keys.brain(for: $0) } ?? NoAI())
    }

    func quit() { GrokBuild.quit(in: keys.folder) }

    var quickBrain: (any Brain)? { connection.map { keys.brain(for: $0.thinking(nil)) } }

    private static let localKey = "local-model", cloudKey = "cloud-models", lineupsKey = "lineups", knowsPlanKey = "knows-plan"

    static func receiver(_ connection: Connection?) -> String { connection?.receiver ?? "the AI you choose" }

    func refresh() {
        connected = Set(Connection.Provider.allCases.filter(has))
        planAccount = connected.contains(.chatGPT) ? keys.chatGPT.email : nil
    }

    func findProgram(of provider: Connection.Provider) async {
        guard let plan = provider.plan else { return }
        programs[plan] = await provider.programState(in: keys.folder)
    }

    private func has(_ provider: Connection.Provider) -> Bool {
        switch provider {
        case .local: local?.context != nil
        case .chatGPT: leaving == nil && keys.chatGPT.isConnected
        case .claudePlan, .grokPlan: settings.data(forKey: with(provider).keyAccount) != nil
        case .claude, .deepSeek, .grok, .openAI, .venice: keys.key(for: with(provider)) != nil
        }
    }

    private func with(_ provider: Connection.Provider) -> Connection {
        Connection(provider, level: connection?.chosen, local: local, model: cloud[provider.rawValue], lineup: lineups[provider.rawValue])
    }

    private var cloud: [String: CloudModel] {
        get { saved(Self.cloudKey) }
        set { save(newValue, Self.cloudKey) }
    }

    private var lineups: [String: Lineup] {
        get { saved(Self.lineupsKey) }
        set { save(newValue, Self.lineupsKey) }
    }

    private func saved<Value: Decodable>(_ key: String) -> [String: Value] { settings.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Value].self, from: $0) } ?? [:] }
    private func save(_ values: [String: some Encodable], _ key: String) { settings.set(try? JSONEncoder().encode(values), forKey: key) }

    func edit(_ provider: Connection.Provider) {
        cancel()
        draft = with(provider)
    }

    func cancel() {
        work?.cancel()
        (draft, problem, isChecking, signInPage) = (nil, nil, false, nil)
    }

    func use(_ provider: Connection.Provider) {
        cancel()
        take(with(provider))
    }

    func setThinking(_ level: String?) {
        guard let connection else { return }
        take(connection.thinking(level))
    }

    var model: ModelChoice? {
        guard let connection else { return nil }
        if let local = connection.local { return .own(local.name) }
        return connection.provider.start == nil ? nil : connection.model.map(ModelChoice.cloud) ?? .automatic
    }

    var models: [ModelChoice] {
        guard let model else { return [] }
        let all = model.isOwn ? offered : [.automatic] + offered
        return all.contains(model) ? all : all + [model]
    }

    var source: String? { connection.map { "\($0.provider.rawValue) \($0.server)" } }
    var knowsModels: Bool { offeredBy == source }

    func forgetModels() { offeredBy = nil }

    func followNewest() async {
        let asked = source
        guard model == .automatic, mayAsk(), let connection, let found = try? await keys.offered(for: connection), source == asked else { return }
        follow(found)
    }

    func findOffered() async {
        guard !knowsModels else { return }
        offeredBy = source
        if trying == nil { modelProblem = nil }
        guard let asked = connection, model != nil else { return offered = [] }
        do {
            if let local = asked.local {
                let names = try await LocalTrial.models(at: local.server)
                guard knowsModels else { return }
                return offered = names.filter { LocalModel(server: local.server, name: $0).isCloud == local.isCloud }.map(ModelChoice.own)
            }
            let found = try await keys.offered(for: asked)
            guard knowsModels else { return }
            offered = found.newest.map(ModelChoice.cloud)
            if let old = connection?.model, let new = found.all.first(where: { $0.id == old.id }), new != old { take(cloud: new) }
            follow(found)
        } catch {
            guard !Task.isCancelled, knowsModels else { return }
            (offered, modelProblem) = ([], Self.describe(error))
        }
    }

    func follow(_ found: Offered, _ passes: @escaping Test = LocalTrial.check) {
        guard !isFollowing, mayAsk(), let asked = connection, asked.model == nil else { return }
        following = Task {
            let lineup = await newest(for: asked, of: found, passes) { keys.brain(for: $0) }
            while isWorking(), !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
            guard !Task.isCancelled else { return }
            following = nil
            guard lineup != with(asked.provider).lineup else { return }
            lineups[asked.provider.rawValue] = lineup
            take(with(asked.provider))
        }
    }

    var isFollowing: Bool { following != nil }

    private func stopFollowing() {
        following?.cancel()
        following = nil
    }

    private func newest(for asked: Connection, of found: Offered, _ passes: @escaping Test = LocalTrial.check, _ brain: (Connection) -> any Brain) async -> Lineup? {
        guard asked.model == nil, let old = keys.automatic(for: asked) else { return asked.lineup }
        return await asked.following(found, from: old) { trial in
            guard let id = trial.model?.id, (refused[id] ?? .distantPast).timeIntervalSinceNow < -86_400 else { return nil }
            do { return try await tried(trial, passes, brain) } catch {
                if Self.isAboutTheModel(error) { refused[id] = .now }
                return nil
            }
        }
    }

    private func tried(_ trial: Connection, _ passes: Test, _ brain: (Connection) -> any Brain) async throws -> CloudModel? {
        do { try await passes(brain(trial)) } catch BrainError.failed(status: 400, _) where trial.level == nil && !trial.levels.isEmpty {
            let always = Connection(trial.provider, model: trial.model?.thinkingAlways)
            try await passes(brain(always))
            return always.model
        }
        return trial.model
    }

    private static func isAboutTheModel(_ error: any Error) -> Bool {
        switch error {
        case BrainError.failed, BrainError.declined, BrainError.cutOff, BrainError.keyRejected, is LocalTrial.Problem: true
        default: false
        }
    }

    typealias Test = @MainActor (any Brain) async throws -> Void

    func choose(_ new: ModelChoice, _ passes: @escaping Test = LocalTrial.check) {
        stopTrying()
        guard let connection, let old = model, new != old else { return }
        guard new != .automatic else { return take(cloud: nil) }
        trying = new
        trial = Task {
            do {
                if case .own(let name) = new {
                    let model = try await Self.tried(LocalModel(server: connection.server, name: name))
                    if !Task.isCancelled { take(own: model) }
                } else {
                    let model = try await tried(Connection(connection.provider, level: connection.chosen, model: new.cloud), passes) { keys.brain(for: $0) }
                    if !Task.isCancelled { take(cloud: model) }
                }
            } catch { if !Task.isCancelled { modelProblem = "\(new.refused(error)) \(old.name) is still in use." } }
            if !Task.isCancelled { trying = nil }
        }
    }

    func chooseFromADevice(_ new: ModelChoice) async throws {
        choose(new)
        await trial?.value
        guard let modelProblem else { return }
        self.modelProblem = nil
        throw Problem(modelProblem)
    }

    func stopTrying() {
        trial?.cancel()
        (trying, modelProblem) = (nil, nil)
    }

    private func take(cloud model: CloudModel?) {
        guard let provider = connection?.provider else { return }
        cloud[provider.rawValue] = model
        take(with(provider))
    }

    private func take(own model: LocalModel) {
        keep(model)
        take(with(.local))
    }

    func findLevels(_ ask: (LocalModel) async -> [String]? = LocalTrial.levels) async {
        guard let known = local, known.context != nil, known.levels == nil, let levels = await ask(known), local == known else { return }
        var model = known
        model.levels = levels
        keep(model)
        guard var new = connection, new.provider == .local else { return }
        new.local = model
        take(new)
    }

    func connect(key typed: String) {
        guard let draft, !isChecking else { return }
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return problem = Self.describe(BrainError.notConnected) }
        start { [self] in
            var new = draft
            new.lineup = await newest(for: draft, of: try await draft.offered(key: key)) { $0.brain(key: key) }
            try await new.brain(key: key).check()
            try keys.save(key, for: new)
            take(followed: new)
        }
    }

    func signIn(from place: UserRequest.Place = .mac) {
        edit(.chatGPT)
        start { [self] in
            await leaving?.value
            try await keys.chatGPT.connect { [self] page in await open(page, at: place) }
            try Task.checkCancellation()
            take(with(.chatGPT))
            isNewToPlan = settings.data(forKey: Self.knowsPlanKey) == nil
            settings.set(Data([1]), forKey: Self.knowsPlanKey)
            if place == .mac { NSApp?.activate() }
        }
    }

    private func open(_ page: URL, at place: UserRequest.Place) { if place == .mac { NSWorkspace.shared.open(page) } else { signInPage = page } }

    func signInFromADevice() async throws {
        signIn(from: .phone)
        while isChecking, signInPage == nil { try await Task.sleep(for: .milliseconds(20)) }
        if signInPage == nil { try await finish() }
    }

    func finishSigningIn(at address: String) async throws {
        guard await keys.chatGPT.take(address) else { throw Problem("That isn’t the address the sign-in ended on. Copy all of it, starting with 127.0.0.1.") }
        try await finish()
    }

    func finish() async throws {
        await work?.value
        guard problem != nil || draft != nil else { return }
        let why = problem ?? "That couldn’t be connected."
        cancel()
        throw Problem(why)
    }

    func usePlan(_ provider: Connection.Provider) {
        edit(provider)
        start { [self] in
            await findProgram(of: provider)
            guard provider.plan.flatMap({ programs[$0] }) == .usesPlan else { return }
            var plan = with(provider)
            plan.lineup = await newest(for: plan, of: try await keys.offered(for: plan)) { keys.brain(for: $0) }
            try await keys.brain(for: plan).check(tools: .mac)
            try Task.checkCancellation()
            settings.set(Data([1]), forKey: plan.keyAccount)
            take(followed: plan)
        }
    }

    private func take(followed new: Connection) {
        lineups[new.provider.rawValue] = new.lineup
        take(new)
    }

    func connectAgain() { connection?.provider == .chatGPT ? signIn() : edit(connection?.provider ?? .claudePlan) }

    func leavePlans() async {
        leavePlan()
        await leaving?.value
    }

    private func leavePlan() {
        let plan = keys.chatGPT
        guard leaving == nil, plan.isSignedIn else { return }
        leaving = Task {
            _ = try? await plan.signOut()
            leaving = nil
            refresh()
        }
    }

    func findModels(at typed: String) async {
        guard let server = Self.address(typed) else { return (localModels, problem) = ([], LocalTrial.Problem.noServer.text) }
        do {
            let found = try await LocalTrial.models(at: server)
            (localModels, problem) = (found, nil)
        } catch {
            guard !Task.isCancelled else { return }
            (localModels, problem) = ([], Self.describe(error))
        }
    }

    func connect(server typed: String, model name: String) {
        guard draft != nil, !isChecking, let server = Self.address(typed), !name.isEmpty else { return }
        start { [self] in take(own: try await Self.tried(LocalModel(server: server, name: name))) }
    }

    private static func tried(_ untried: LocalModel) async throws -> LocalModel {
        var model = untried
        model.context = try await LocalTrial.run(model).context
        model.billions = await LocalTrial.billions(of: model)
        model.levels = await LocalTrial.levels(of: model)
        return model
    }

    private func keep(_ model: LocalModel) {
        settings.set(try? JSONEncoder().encode(model), forKey: Self.localKey)
        local = model
    }

    func billions(of name: String, at typed: String) async -> Double? {
        guard let server = Self.address(typed), !name.isEmpty else { return nil }
        return await LocalTrial.billions(of: LocalModel(server: server, name: name))
    }

    private static func address(_ typed: String) -> URL? {
        let url = URL(string: typed.trimmingCharacters(in: .whitespacesAndNewlines))
        return url.flatMap { ["http", "https"].contains($0.scheme) && $0.host() != nil ? $0 : nil }
    }

    func disconnect(_ provider: Connection.Provider) {
        cancel()
        stopFollowing()
        (cloud[provider.rawValue], lineups[provider.rawValue]) = (nil, nil)
        switch provider {
        case .local:
            settings.removeObject(forKey: Self.localKey)
            local = nil
        case .chatGPT: leavePlan()
        case .claude, .claudePlan, .deepSeek, .grok, .grokPlan, .openAI, .venice: keys.forget(with(provider))
        }
        connected.remove(provider)
        if connection?.provider == provider, let other = next(after: provider) {
            take(with(other))
        } else if connection?.provider == provider {
            connection = nil
            settings.removeObject(forKey: "connection")
            brain.use(NoAI())
            changed()
        }
        refresh()
    }

    func next(after provider: Connection.Provider) -> Connection.Provider? {
        provider.plan == nil ? Connection.Provider.allCases.first { $0 != provider && connected.contains($0) } : nil
    }

    private func start(_ what: @escaping @MainActor () async throws -> Void) {
        work?.cancel()
        stopTrying()
        (isChecking, problem, signInPage) = (true, nil, nil)
        work = Task {
            do {
                try await what()
                guard !Task.isCancelled else { return }
                (draft, isChecking, signInPage) = (draft.flatMap { has($0.provider) ? nil : $0 }, false, nil)
            } catch {
                guard !Task.isCancelled else { return }
                (problem, isChecking, signInPage) = (Self.describe(error), false, nil)
            }
            refresh()
        }
    }

    private func take(_ new: Connection) {
        let old = source
        connection = new
        if source != old {
            stopTrying()
            stopFollowing()
            offered = []
        }
        settings.set(try? JSONEncoder().encode(new), forKey: "connection")
        brain.use(keys.brain(for: new))
        changed()
        refresh()
    }

    static func describe(_ error: any Error) -> String {
        switch error {
        case BrainError.offline: "There is no internet connection."
        case BrainError.notConnected: "Paste a key first."
        case BrainError.keyRejected: "This key wasn’t accepted."
        case BrainError.noCredit: "The key is right, but the account has no credit."
        case BrainError.limitReached: "The key is right, but its limit is reached for now."
        case BrainError.planLimit(let plan): "The sign-in worked, but your \(plan.rawValue) plan’s limit is reached for now."
        case BrainError.signedOut(let plan): "Sign in to \(plan.rawValue) again."
        case let problem as LocalTrial.Problem: problem.text
        case let problem as ChatGPTPlan.Problem: problem.text
        case BrainError.failed(let status, let message):
            message.isEmpty ? "It answered with error \(status)." : "It answered: \(message.prefix(160))"
        case is BrainError: "It isn’t answering right now. Try again in a moment."
        case Sealer.Problem.noChip: "This Mac has no security chip to seal the key with."
        default: "The key couldn’t be saved."
        }
    }
}

extension ChatGPTPlan.Problem {
    var text: String {
        switch self {
        case .signedOut: "Sign in to ChatGPT again."
        case .turnedDown: "ChatGPT wasn’t connected."
        case .noPlanUse: "This account has no plan Samantha can use. Try another account, or add a key."
        case .otherAccount: "That’s another ChatGPT account. Continue with ChatGPT again to connect it."
        case .notGenuine: "The answer couldn’t be checked, so nothing was connected. Try again."
        case .timedOut: "The sign-in took too long. Try again."
        }
    }
}

extension LocalModel {
    package static let strengths = "quick for chat and simple steps"

    package static func note(_ billions: Double?) -> String? {
        guard let billions, isSmall(billions) else { return nil }
        let size = billions.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en")))
        let article = ["8", "11", "18"].contains(where: size.hasPrefix) ? "An" : "A"
        return "\(article) \(size)B model is \(strengths). Longer tasks go best from about \(Int(baseline))B."
    }
}

extension LocalTrial.Problem {
    package var text: String {
        switch self {
        case .noServer: "Nothing answers at that address. Start Ollama, LM Studio or llama.cpp’s server, or check the address."
        case .noModels: "That server has no models yet. Download one that reads pictures and uses tools, like qwen3.5:9b in Ollama."
        case .missingModel: "That server doesn’t have this model. Choose another one."
        case .failedToLoad: "The server couldn’t run this model. It may need more memory than this Mac has free."
        case .cloudOff: "This is one of Ollama’s cloud models. Sign in to Ollama and allow cloud models in its settings, then connect again."
        case .cannotSee: "This model can’t read pictures, so it can’t see the screen. Choose a vision model."
        case .toolsRefused: "This model can’t use tools, so it can’t act on the Mac. Choose one that supports tools."
        case .toolsIgnored: "This model read the screen but didn’t use Samantha’s tools, so it can’t act on the Mac. Try a larger model."
        case .contextTooSmall(let tokens?): "This model holds \(Self.counted(tokens)) tokens, and Samantha needs at least \(Self.counted(LocalModel.leastContext)). Raise its context length in the server’s settings, then connect again."
        case .contextUnknown: "This server doesn’t say how much context the model holds, so Samantha can’t check that it has the \(Self.counted(LocalModel.leastContext)) tokens she needs. Use a recent Ollama, LM Studio or llama.cpp."
        case .contextTooSmall(nil): "Samantha’s instructions don’t fit in this model’s context. Raise its context length to \(Self.counted(LocalModel.leastContext)) tokens or more in the server’s settings, then connect again."
        case .misread(let word, let answer) where answer.isEmpty: "This model got the screenshot but gave no answer. The code word on it was \(word). Try a larger vision model."
        case .misread(let word, let answer): "This model got the screenshot but misread it: the code word was \(word), and it answered “\(answer.prefix(60))”. Try a larger vision model."
        case .answered(let message): "It answered: \(message.prefix(160))"
        }
    }

    private static func counted(_ tokens: Int) -> String { tokens.formatted(.number.locale(Locale(identifier: "en"))) }
}

extension Connection {
    var receiver: String {
        guard let local, !local.staysOnThisMac else { return provider.company }
        return local.isCloud ? "Ollama’s cloud" : "the server at \(local.host)"
    }
}

extension Connection.Provider {
    package var name: String {
        switch self {
        case .claude: "Claude"
        case .claudePlan: "Claude plan"
        case .deepSeek: "DeepSeek"
        case .grok: "Grok"
        case .grokPlan: "Grok plan"
        case .openAI: "OpenAI"
        case .chatGPT: "ChatGPT plan"
        case .venice: "Venice"
        case .local: "Your own model"
        }
    }

    var company: String {
        switch self {
        case .claude, .claudePlan: "Anthropic"
        case .deepSeek: "DeepSeek"
        case .grok, .grokPlan: "SpaceXSI"
        case .openAI, .chatGPT: "OpenAI"
        case .venice: "Venice"
        case .local: "the model on this Mac"
        }
    }

    var keyPage: URL {
        switch self {
        case .claude, .claudePlan: URL(string: "https://platform.claude.com/settings/keys")!
        case .deepSeek: URL(string: "https://platform.deepseek.com/api_keys")!
        case .grok, .grokPlan: URL(string: "https://console.x.ai/team/default/api-keys")!
        case .openAI, .chatGPT: URL(string: "https://platform.openai.com/api-keys")!
        case .venice: URL(string: "https://venice.ai/settings/api")!
        case .local: URL(string: "https://ollama.com/download")!
        }
    }

    var billingPage: URL? {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/billing")!
        case .claudePlan: URL(string: "https://claude.ai/settings/usage")!
        case .deepSeek: URL(string: "https://platform.deepseek.com/top_up")!
        case .grok: URL(string: "https://console.x.ai/team/default/billing")!
        case .grokPlan: URL(string: "https://grok.com/?_s=usage")!
        case .openAI: URL(string: "https://platform.openai.com/settings/organization/billing/overview")!
        case .chatGPT: URL(string: "https://chatgpt.com/settings/usage")!
        case .venice: keyPage
        case .local: nil
        }
    }
}
