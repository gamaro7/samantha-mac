import Foundation

package struct PlanRequest: Codable, Equatable, Sendable {
    package enum ToolPlace: String, CaseIterable, Codable, Sendable { case added, group, addedGroup = "added-group" }

    package static let efforts = ["none", "low"]
    let quick: String, thinking: String, effort: String, tools: ToolPlace

    package init(quick: String, thinking: String, effort: String, tools: ToolPlace) { (self.quick, self.thinking, self.effort, self.tools) = (quick, thinking, effort, tools) }

    package static func ways(quick: String, thinking: String) -> [PlanRequest] {
        efforts.flatMap { effort in ToolPlace.allCases.map { PlanRequest(quick: quick, thinking: thinking, effort: effort, tools: $0) } }
    }
}

struct OpenAIBrain: Brain {
    enum Access: Sendable {
        case key(String?), plan(ChatGPTPlan, PlanRequest)

        func bearer() async throws -> String {
            switch self {
            case .key(nil): throw BrainError.notConnected
            case .key(let key?): return key
            case .plan(let plan, _): return try await Self.asked { try await plan.bearer() }
            }
        }

        func bearer(replacing rejected: String) async throws -> String {
            guard case .plan(let plan, _) = self else { throw BrainError.keyRejected }
            return try await Self.asked { try await plan.bearer(replacing: rejected) }
        }

        private static func asked(_ ask: () async throws -> String) async throws -> String {
            do { return try await ask() } catch ChatGPTPlan.Problem.signedOut { throw BrainError.signedOut(.chatGPT) }
        }
    }

    static let base = URL(string: "https://api.openai.com/v1")!
    static let quick = "gpt-6-luna", thinking = "gpt-6.1-terra"
    static let levels = ["low", "medium", "high", "xhigh", "max"]
    static let models = [
        CloudModel(id: quick, name: "GPT-6 Luna", levels: levels, alwaysThinks: false), CloudModel(id: thinking, name: "GPT-6.1 Terra", levels: levels, alwaysThinks: false),
        CloudModel(id: "gpt-6.2-sol", name: "GPT-6.2 Sol", levels: levels, alwaysThinks: true), CloudModel(id: "gpt-6.3-astra", name: "GPT-6.3 Astra", levels: levels, alwaysThinks: true),
    ]

    private let level: String?, model: CloudModel?
    private let events: EventStream
    private let access: Access
    private let runner = TurnRunner()

    init(level: String? = nil, model: CloudModel? = nil, access: Access) { self.init(level: level, model: model, events: EventStream(silence: level == nil ? 60 : 300), access: access) }

    init(level: String? = nil, model: CloudModel? = nil, events: EventStream, access: Access) { (self.level, self.model, self.events, self.access) = (level, model, events, access) }

    private var request: PlanRequest? { if case .plan(_, let request) = access { request } else { nil } }

    func prepare(instructions: String, tools: Toolset?) async throws { _ = try await listed() }

    private func listed() async throws -> Data { try await events.check(EventStream.request(Self.base.appending(path: "models"), key: access.bearer()), failure: CompatibleBrain.failure) }

    func models() async throws -> [CloudModel] {
        let reply = try JSONSerialization.jsonObject(with: await listed()) as? [String: Any], ids = (reply?["data"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        return Self.models.filter { ids.contains($0.id) }
    }

    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream(isAside: input.isAside) { continuation in
            var reply = Tools.Reply(usesTools: input.tools != nil), letters = 0
            let mostLetters = request.map { _ in 4 * longest(input) } ?? .max
            defer { continuation.yield(reply.pause()) }
            try await send(EventStream.request(Self.base.appending(path: "responses"), body(input), key: nil)) { event in
                let item = event["item"] as? [String: Any] ?? [:], response = event["response"] as? [String: Any] ?? [:]
                if let spent = response["usage"] as? [String: Any] {
                    continuation.yield(reply.pause())
                    continuation.yield(.usage(Self.usage(spent)))
                }
                letters += (event["delta"] as? String)?.utf8.count ?? 0
                guard letters <= mostLetters else { throw BrainError.cutOff }
                switch event["type"] as? String {
                case "response.output_item.added":
                    if item["type"] as? String == "reasoning" { continuation.yield(.thinking) }
                case "response.output_text.delta":
                    guard let words = event["delta"] as? String, !words.isEmpty else { break }
                    continuation.yield(reply.speak(words))
                case "response.output_item.done":
                    if item["type"] as? String == "reasoning" { continuation.yield(.thought(.openAI(Tools.json(item)))) }
                    let isWholeCall = item["type"] as? String == "function_call" && item["status"] as? String != "incomplete"
                    let call = Tools.Call(name: item["name"] as? String ?? "", arguments: item["arguments"] as? String ?? "")
                    continuation.yield(isWholeCall ? reply.act(call) : reply.pause())
                case "response.completed": return true
                case "response.incomplete":
                    let reason = (response["incomplete_details"] as? [String: Any])?["reason"] as? String
                    throw reason == "content_filter" ? BrainError.declined : BrainError.cutOff
                case "response.refusal.delta": throw BrainError.declined
                case "response.failed": throw CompatibleBrain.named(response["error"] as? [String: Any] ?? [:], status: 200, retryAfter: nil)
                case "error": throw CompatibleBrain.named(event["error"] as? [String: Any] ?? event, status: 200, retryAfter: nil)
                default: break
                }
                return false
            }
        }
    }

    private func send(_ request: URLRequest, handle: ([String: Any]) throws -> Bool) async throws {
        do {
            try await sendSigned(request, handle: handle)
        } catch let error as BrainError where self.request != nil {
            throw switch error {
            case .limitReached: BrainError.planLimit(.chatGPT)
            case .keyRejected: BrainError.signedOut(.chatGPT)
            default: error
            }
        }
    }

    private func sendSigned(_ request: URLRequest, handle: ([String: Any]) throws -> Bool) async throws {
        func signed(_ bearer: String) -> URLRequest {
            var signed = request
            signed.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
            return signed
        }
        let bearer = try await access.bearer()
        do {
            try await events.run(signed(bearer), failure: CompatibleBrain.failure, handle: handle)
        } catch BrainError.keyRejected {
            try await events.run(signed(access.bearer(replacing: bearer)), failure: CompatibleBrain.failure, handle: handle)
        }
    }

    func interrupt() async { await runner.cancel() }

    private func level(_ asked: TurnInput) -> String? { asked.level(chosen: level, of: model?.levels ?? Self.levels, alwaysThinks: model?.alwaysThinks == true) }
    private func longest(_ asked: TurnInput) -> Int { level(asked) == nil ? TurnInput.longestReply : TurnInput.longestThinking }

    func body(_ asked: TurnInput) -> [String: Any] {
        let level = level(asked), tools = asked.tools.map(Tools.openAI)
        var input: [[String: Any]] = [["role": "developer", "content": asked.instructions]], listed = tools
        if let tools, let place = request?.tools {
            let group: [String: Any] = ["type": "namespace", "name": "functions", "description": "What you can do on this Mac", "tools": tools]
            listed = place == .group ? [group] : nil
            if place != .group { input.insert(["type": "additional_tools", "role": "developer", "tools": place == .added ? tools : [group]], at: 0) }
        }
        for turn in Tools.turns(asked) {
            switch turn {
            case .assistant(let spoken, let uses, let thoughts):
                input += thoughts.compactMap { if case .openAI(let item) = $0 { Tools.fields(item) } else { nil } }
                if !spoken.isEmpty { input.append(["role": "assistant", "content": spoken]) }
                input += uses.map { ["type": "function_call", "call_id": $0.id, "name": $0.name, "arguments": Tools.json($0.input)] }
            case .user(let text, let answers, let screenshot):
                input += answers.map { ["type": "function_call_output", "call_id": $0.id, "output": $0.result] }
                let picture = screenshot.map { ["type": "input_image", "image_url": "data:image/jpeg;base64,\($0.jpeg.base64EncodedString())"] }
                input.append(["role": "user", "content": [picture, ["type": "input_text", "text": text]].compactMap(\.self)])
            }
        }
        var body: [String: Any] = [
            "model": model?.id ?? (level == nil ? request?.quick ?? Self.quick : request?.thinking ?? Self.thinking), "input": input, "stream": true, "store": false,
            "reasoning": ["effort": level ?? request?.effort ?? "none"],
        ]
        if request == nil { body["max_output_tokens"] = longest(asked) }
        if let listed { body["tools"] = listed }
        if asked.mustAnswer { body["tool_choice"] = "none" }
        return body
    }

    private static func usage(_ spent: [String: Any]) -> Usage {
        let cached = (spent["input_tokens_details"] as? [String: Any])?["cached_tokens"]
        return Usage(input: spent["input_tokens"] as? Int ?? 0, cachedInput: cached as? Int ?? 0, output: spent["output_tokens"] as? Int ?? 0)
    }
}
