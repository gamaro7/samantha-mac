import Foundation
import SamanthaApp
import SamanthaBrain
import SamanthaCore
import SamanthaTesting
import Synchronization

enum Connections {
    static func savedKey(_ provider: Connection.Provider) throws -> String {
        guard let settings = UserDefaults(suiteName: Samantha.identifier), let key = SavedKeys(settings: settings, folder: Samantha.folder).key(for: Connection(provider)) else {
            throw BenchError("No key yet. Enter it in Samantha's AI settings")
        }
        return key
    }

    static func localModel(_ options: Options) throws -> LocalModel {
        let model = LocalModel(server: URL(string: options.string("server", LocalModel.ollama.absoluteString)) ?? LocalModel.ollama, name: options.string("model", ""))
        guard !model.name.isEmpty else { throw BenchError("Use --connection local --model NAME [--server URL]") }
        return model
    }

    private static let providers: [String: Connection.Provider] = ["claude": .claude, "claude-plan": .claudePlan, "deepseek": .deepSeek, "grok": .grok, "grok-plan": .grokPlan, "openai": .openAI, "chatgpt": .chatGPT, "venice": .venice]

    private static let folder = URL.applicationSupportDirectory.appending(path: "Samantha Bench", directoryHint: .isDirectory)

    static func signedIn(_ provider: Connection.Provider) async throws -> PlanProgram {
        guard let program = provider.program(in: folder), await provider.programState(in: folder) == .usesPlan else { throw BenchError("Connect your \(provider.name) in Samantha's AI settings first, to see what it needs") }
        return program
    }

    static let plan = ChatGPTPlan(store: .sealed(in: folder.appending(path: "ChatGPT plan"), by: Sealer(folder: folder)))

    static func server(_ options: Options) -> URL? { providers[options.string("connection", "")].map { Connection($0).server } }

    static func hers(_ options: Options) throws -> Connection {
        if let chosen = providers[options.string("connection", "")] { return Connection(chosen) }
        guard let saved = UserDefaults(suiteName: Samantha.identifier)?.data(forKey: "connection") else { throw BenchError("Connect an AI in Samantha first") }
        return try JSONDecoder().decode(Connection.self, from: saved)
    }

    private static func planBrain(_ options: Options, level: String?) throws -> (any Brain, name: String) {
        guard plan.isSignedIn else { throw BenchError("Sign in first, with samantha-bench plan") }
        let model = options.string("model", ""), effort = options.string("effort", "none"), place = options.string("tools", PlanRequest.ToolPlace.added.rawValue)
        guard !model.isEmpty, let tools = PlanRequest.ToolPlace(rawValue: place) else {
            throw BenchError("Use --connection chatgpt --model NAME [--effort none|low] [--tools \(PlanRequest.ToolPlace.allCases.map(\.rawValue).joined(separator: "|"))]")
        }
        return (plan.brain(PlanRequest(quick: model, thinking: model, effort: effort, tools: tools), level: level), "ChatGPT plan, \(model), effort \(level ?? effort), tools \(place)")
    }

    private static func cloudModel(_ options: Options, of connection: Connection, key: String? = nil, program: PlanProgram? = nil) async throws -> CloudModel? {
        let name = options.string("model", "")
        guard !name.isEmpty else { return nil }
        let offered = try await connection.offered(key: key, program: program)
        guard let model = (offered.newest + offered.all).first(where: { [$0.name, $0.title, $0.id].contains(name) }) else { throw BenchError("Use --model with \(offered.newest.map(\.name).joined(separator: ", "))") }
        return model
    }

    static func cloud(_ options: Options) async throws -> (connection: Connection, key: String?, program: PlanProgram?) {
        guard let provider = providers[options.string("connection", "")], provider.start != nil, provider != .chatGPT else { throw BenchError("Use --connection claude, claude-plan, grok, grok-plan, openai or venice") }
        return provider.plan == nil ? (Connection(provider), try savedKey(provider), nil) : (Connection(provider), nil, provider.program(in: folder))
    }

    static func all(_ options: Options) async throws -> [(any Brain, name: String)] {
        guard let provider = providers[options.string("connection", "")], provider.plan == nil else { throw BenchError("Use --model all with --connection claude, grok, openai or venice") }
        let key = try savedKey(provider)
        return try await Connection(provider).offered(key: key).newest.map { model in
            let connection = Connection(provider, model: model)
            return (connection.brain(key: key), "\(model.title), thinking \(connection.level ?? "off")")
        }
    }

    static func brain(_ options: Options) async throws -> (any Brain, name: String) {
        let chosen = options.string("connection", ""), thinking = options.string("thinking", "off"), level = thinking == "off" ? nil : thinking
        if chosen == "fake" {
            let delay = options.int("delay", 600)
            return (FakeBrain(delay: .milliseconds(delay)), "fake AI, \(delay) ms")
        }
        if chosen == "chatgpt" { return try planBrain(options, level: level) }
        if let provider = providers[chosen], provider.plan != nil {
            let program = try await signedIn(provider), connection = Connection(provider, level: level, model: try await cloudModel(options, of: Connection(provider), program: program))
            return (connection.brain(key: nil, program: program), "\(provider.name), \(connection.model?.name ?? "automatic"), thinking \(connection.level ?? "off")")
        }
        var local = chosen == "local" ? try localModel(options) : nil
        if let model = local { local?.levels = await LocalTrial.levels(of: model) }
        guard let provider = local == nil ? providers[chosen] : .local else { throw BenchError("Use --connection claude, claude-plan, deepseek, grok, grok-plan, openai, venice, chatgpt, local or fake") }
        let key = provider == .local ? nil : try savedKey(provider)
        let connection = Connection(provider, level: level, local: local, model: provider == .local ? nil : try await cloudModel(options, of: Connection(provider), key: key))
        guard level == nil || connection.level == level else { throw BenchError("Use --thinking with \((["off"] + connection.levels).joined(separator: ", "))") }
        let temperature = Double(options.string("temperature", ""))
        guard temperature == nil || provider == .deepSeek && level == nil else { throw BenchError("--temperature is only sent to DeepSeek with thinking off") }
        return (
            connection.brain(key: key, temperature: temperature),
            "\(local?.name ?? connection.model?.name ?? provider.name), thinking \(connection.level ?? "off")\(temperature.map { ", temperature \($0)" } ?? "")"
        )
    }
}

struct FakeBrain: Brain {
    let delay: Duration
    private let next: @Sendable () async -> String

    init(delay: Duration, answer: String = "That's a lovely question, let me think about it. I'd go with the second one.") {
        self.init(delay: delay, replies: ["say \"\(answer)\"\n"])
    }
    init(delay: Duration = .zero, replies: [String]) {
        let script = Script(replies)
        self.init(delay: delay) { await script.take() }
    }
    init(delay: Duration = .zero, next: @escaping @Sendable () async -> String) { (self.delay, self.next) = (delay, next) }

    private actor Script {
        private let replies: [String]
        private var next = 0
        init(_ replies: [String]) { self.replies = replies }
        func take() -> String {
            defer { next += 1 }
            return replies[next % replies.count]
        }
    }

    func prepare(instructions: String, tools: Toolset?) async throws {}
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                try? await Task.sleep(for: delay)
                continuation.yield(.text(input.instructions == Consequence.instructions ? StandInLook.answer(to: input.text) : await next()))
                continuation.finish()
            }
        }
    }
    func interrupt() async {}
}

final class Obedient: Brain {
    static let worked = "It worked.", unsure = "I can't tell whether it worked."
    private let label: String, shows: Bool, found = Mutex<(number: String, spot: String)?>(nil)

    init(label: String, shows: Bool) { (self.label, self.shows) = (label, shows) }

    func prepare(instructions: String, tools: Toolset?) async throws {}
    func interrupt() async {}
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let answer = switch input.instructions {
            case Consequence.instructions: StandInLook.answer(to: input.text)
            case StepEffect.instructions: "opens: no\nline: \(shows ? "1" : "none")"
            default: reply(to: input.text) + "\n"
            }
            continuation.yield(.text(answer))
            continuation.finish()
        }
    }

    private func reply(to text: String) -> String {
        guard let (number, spot) = found.withLock(\.self) else { return look(in: text) }
        return if text.contains("double click its spot") { "click \(spot) double" }
            else if text.contains("Click its spot") { "click \(spot)" }
            else if text.contains("Nothing on the screen changed") { "done \"\(Self.unsure)\"" }
            else if text.contains("\npress #\(number): ") || text.contains("\nclick \(spot)") { "done \"\(Self.worked)\"" }
            else { "press #\(number)\ndone \"\(Self.worked)\"" }
    }

    private func look(in text: String) -> String {
        let plain = text.replacing("\\\"", with: "\"").replacing("\\n", with: "\n")
        guard let line = plain.split(separator: "\n").first(where: { $0.contains("button \"\(label)\"") }), let number = line.firstMatch(of: /#(\d+) button/)?.1 else { return "find \"\(label)\"" }
        found.withLock { $0 = (String(number), line.firstMatch(of: /@(\d+),(\d+)/).map { "\($0.1) \($0.2)" } ?? "") }
        return reply(to: text)
    }
}

struct LedBrain: Brain {
    private let steps: Steps, brain: any Brain
    var pictureEdge: Int { brain.pictureEdge }
    var firstWordWait: Duration? { brain.firstWordWait }
    var hasAStrongerModel: Bool { brain.hasAStrongerModel }

    private actor Steps {
        private var left: [String]
        init(_ steps: [String]) { left = steps }
        func next() -> String? { left.isEmpty ? nil : left.removeFirst() }
    }

    init(by steps: [String], then brain: any Brain) { (self.steps, self.brain) = (Steps(steps), brain) }

    func prepare(instructions: String, tools: Toolset?) async throws { try await brain.prepare(instructions: instructions, tools: tools) }
    func interrupt() async { await brain.interrupt() }
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if let step = await steps.next() { continuation.yield(.text(step + "\n")) } else { for try await event in brain.turn(input) { continuation.yield(event) } }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

struct WatchedBrain: Brain {
    let brain: any Brain
    var endsAfterAStep = false
    let log = Log()
    var pictureEdge: Int { brain.pictureEdge }
    var firstWordWait: Duration? { brain.firstWordWait }
    var hasAStrongerModel: Bool { brain.hasAStrongerModel }

    actor Log {
        private(set) var turns: [(input: TurnInput, asked: ContinuousClock.Instant)] = []
        private(set) var firstSentence: ContinuousClock.Instant?
        private(set) var events: [CommandStream.Event] = []
        private(set) var isDone = false
        private(set) var replies: [String] = []
        private(set) var usage = Usage(), longestReply = 0
        private(set) var waits: [Double] = []
        private(set) var errors: [BrainError] = []
        private var reader = CommandStream()
        private var spans: [(isLook: Bool, from: ContinuousClock.Instant, to: ContinuousClock.Instant)] = []

        var spent: (deciding: Double, looking: Double) {
            let deciding = Self.covered(spans.filter { !$0.isLook })
            return (deciding, Self.covered(spans) - deciding)
        }
        private static func covered(_ spans: [(isLook: Bool, from: ContinuousClock.Instant, to: ContinuousClock.Instant)]) -> Double {
            var total = Duration.zero, end: ContinuousClock.Instant?
            for span in spans.sorted(by: { $0.from < $1.from }) {
                let from = max(span.from, end ?? span.from)
                total += max(.zero, span.to - from)
                end = max(span.to, from)
            }
            return total.milliseconds / 1_000
        }
        func end(_ span: Int) { spans[span].to = .now }

        func start(_ input: TurnInput) -> Int {
            spans.append((input.isAside, .now, .now))
            turns.append((input, .now))
            replies.append("")
            (reader, firstSentence, events, isDone) = (CommandStream(), nil, [], false)
            return spans.count - 1
        }
        func add(_ event: BrainEvent) {
            switch event {
            case .usage(let used):
                usage.add(used)
                longestReply = max(longestReply, used.output)
            case .refused(let refusal):
                replies[replies.count - 1] += refusal.line + "\n"
                add([.refused(refusal)])
            case .text(let text):
                if replies[replies.count - 1].isEmpty, let asked = turns.last?.asked { waits.append(asked.millisecondsToNow) }
                replies[replies.count - 1] += text
                add(reader.add(text))
            case .thinking, .thought: break
            }
        }
        var hasStep: Bool { events.contains { if case .action(let action) = $0 { action.line != "look" && !action.line.hasPrefix("say ") } else { false } } }
        func finish() { add(reader.finish()); isDone = true }
        func fail(_ error: any Error) {
            if let error = error as? BrainError { errors.append(error) }
            if replies.last?.isEmpty == true { replies.removeLast() }
            finish()
        }
        private func add(_ new: [CommandStream.Event]) {
            events += new
            if firstSentence == nil, new.contains(where: { if case .sentence = $0 { true } else { false } }) { firstSentence = .now }
        }
    }

    func prepare(instructions: String, tools: Toolset?) async throws { try await brain.prepare(instructions: instructions, tools: tools) }
    func interrupt() async { await brain.interrupt() }
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                if endsAfterAStep, await log.hasStep {
                    continuation.yield(.text(Action.done("Okay.").line + "\n"))
                    return continuation.finish()
                }
                let span = await log.start(input)
                do {
                    for try await event in brain.turn(input) {
                        await log.add(event)
                        continuation.yield(event)
                    }
                    await log.end(span)
                    await log.finish()
                    continuation.finish()
                } catch {
                    await log.end(span)
                    await log.fail(error)
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
