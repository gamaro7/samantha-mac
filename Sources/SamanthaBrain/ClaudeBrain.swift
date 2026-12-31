import Foundation

struct ClaudeBrain: Brain {
    static let start = Lineup(quick: model("claude-haiku-5-5", thinkingOff: "disabled"), thinking: model("claude-sonnet-5-6"), hardest: model("claude-opus-5-6"))
    static let levels = ["low", "medium", "high", "xhigh", "max"], kinds = ["Haiku", "Sonnet", "Opus", "Fable"]
    private static let waysOff = ["disabled", "between_tools"], savedWithoutAWayOff = ["claude-sonnet-5-5": "between_tools"]
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let version = "2026-10-21"
    private static let fallbackBeta = "server-side-fallback-2026-07-01", bindingBeta = "thinking-binding-controls-2026-08-01"
    static let longestEdge = 1_920
    let pictureEdge = longestEdge
    var hasAStrongerModel: Bool { lineup.hasAStrongerModel }

    private let level: String?, lineup: Lineup
    private let events: EventStream
    private let key: String?
    private let runner = TurnRunner()

    init(level: String? = nil, lineup: Lineup = start, events: EventStream = EventStream(), key: String?) { (self.level, self.lineup, self.events, self.key) = (level, lineup, events, key) }

    private static func model(_ id: String, thinkingOff: String? = nil) -> CloudModel { CloudModel(id: id, name: name(of: id), levels: levels, alwaysThinks: thinkingOff == nil, thinkingOff: thinkingOff) }

    func offered() async throws -> Offered {
        var asked = URLRequest(url: Self.endpoint.deletingLastPathComponent().appending(path: "models").appending(queryItems: [URLQueryItem(name: "limit", value: "1000")]))
        for (name, value) in try headers { asked.setValue(value, forHTTPHeaderField: name) }
        return Self.offered(in: try await events.check(asked, failure: Self.failure))
    }

    static func name(of id: String) -> String {
        let parts = id.split(separator: "-").dropFirst().filter { $0.count < 8 || Int($0) == nil }
        return "\(parts.prefix { Int($0) == nil }.map(\.capitalized).joined(separator: " ")) \(parts.filter { Int($0) != nil }.joined(separator: "."))"
    }

    static func newest(_ all: [CloudModel]) -> Offered { Offered(newest: CloudModel.newestOfEachKind(all, in: kinds), all: all) }

    static func offered(in listed: Data) -> Offered {
        newest(CloudModel.fields(in: listed).compactMap { model in
            func can(_ path: String...) -> Bool {
                let found = path.dropLast().reduce(model["capabilities"] as? [String: Any]) { $0?[$1] as? [String: Any] }?[path.last ?? ""] as? [String: Any]
                return found?["supported"] as? Bool == true
            }
            let levels = Self.levels.filter { can("effort", $0) }
            guard let id = model["id"] as? String, !levels.isEmpty, can("image_input"), can("thinking", "types", "adaptive") else { return nil }
            let off = waysOff.first { can("thinking", "types", $0) }
            return CloudModel(id: id, name: name(of: id), levels: levels, alwaysThinks: off == nil, thinkingOff: off)
        })
    }

    func prepare(instructions: String, tools: Toolset?) async throws {
        var body = self.body(TurnInput(instructions: instructions, text: "Ready?", tools: tools))
        body["max_tokens"] = 0
        body["stream"] = nil
        try await events.check(request(body), failure: Self.failure)
    }

    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream(isAside: input.isAside) { continuation in
            var reply = Reply(usesTools: input.tools != nil)
            defer { continuation.yield(reply.pause()) }
            try await events.run(request(body(input)), failure: Self.failure) { try reply.read($0, continuation) }
        }
    }

    func interrupt() async { await runner.cancel() }

    static func messages(_ input: TurnInput, prefix: String = "", checksSize: Bool = true, keepsThoughts: Bool = true) -> [[String: Any]] {
        Tools.turns(input).map { turn in
            switch turn {
            case .assistant(let spoken, let uses, let thoughts):
                let thought = thoughts.compactMap { if keepsThoughts, case .claude(let block) = $0 { Tools.fields(block) } else { nil } }, said: [[String: Any]] = spoken.isEmpty ? [] : [["type": "text", "text": spoken]]
                return ["role": "assistant", "content": thought + said + uses.map { ["type": "tool_use", "id": $0.id, "name": prefix + $0.name, "input": $0.input] }]
            case .user(let text, let answers, let screenshot):
                var content: [[String: Any]] = answers.map { ["type": "tool_result", "tool_use_id": $0.id, "content": $0.result] }
                content.append(["type": "text", "text": text])
                if let screenshot {
                    let picture: [String: Any] = ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": screenshot.jpeg.base64EncodedString()]]
                    content.append(picture.merging(checksSize ? ["transformations": ["oversized_image": "error"]] : [:]) { $1 })
                }
                return ["role": "user", "content": content]
            }
        }
    }

    func body(_ input: TurnInput) -> [String: Any] {
        let choice = Choice(input, chosen: level, of: lineup), off = ["type": choice.model.thinkingOff ?? Self.savedWithoutAWayOff[choice.model.id] ?? "disabled"]
        let thinking: [String: Any] = choice.thinks ? ["type": "adaptive", "block_binding": ["prefix_mismatch_behavior": "drop_block"]] : off
        var body: [String: Any] = [
            "model": choice.model.id,
            "max_tokens": choice.longest,
            "thinking": thinking,
            "output_config": ["effort": choice.effort],
            "stream": true,
            "system": [["type": "text", "text": input.instructions, "cache_control": ["type": "ephemeral"]] as [String: Any]],
            "messages": Self.messages(input, keepsThoughts: choice.thinks),
        ]
        if let tools = input.tools { body["tools"] = Tools.anthropic(tools) }
        if input.mustAnswer { body["tool_choice"] = ["type": "none"] }
        if choice.thinks, choice.model.kind != Self.start.quick.kind { body["fallbacks"] = "default" }
        return body
    }

    private var headers: [String: String] {
        get throws {
            guard let key else { throw BrainError.notConnected }
            return ["x-api-key": key, "anthropic-version": Self.version]
        }
    }

    private func request(_ body: [String: Any]) throws -> URLRequest {
        var headers = try headers
        let isBound = (body["thinking"] as? [String: Any])?["block_binding"] != nil, betas = (body["fallbacks"] == nil ? [] : [Self.fallbackBeta]) + (isBound ? [Self.bindingBeta] : [])
        if !betas.isEmpty { headers["anthropic-beta"] = betas.joined(separator: ",") }
        return try EventStream.post(Self.endpoint, body, headers: headers)
    }

    static func failure(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let error = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["error"] as? [String: Any]
        let message = error?["message"] as? String ?? ""
        switch status {
        case 403: return .keyRejected
        case 400 where message.contains("credit balance"): return .noCredit
        default: return .http(status, message: message, retryAfter: EventStream.retryAfter(response))
        }
    }

    static func streamError(_ error: [String: Any]) -> BrainError {
        switch error["type"] as? String {
        case "authentication_error", "permission_error": .keyRejected
        case "billing_error": .noCredit
        case "rate_limit_error": .limitReached(retryAfter: nil)
        case "overloaded_error", "api_error", "timeout_error": .unavailable
        default: .failed(status: 200, message: error["message"] as? String ?? "")
        }
    }
}

extension ClaudeBrain {
    struct Choice: Equatable, Sendable {
        let model: CloudModel, effort: String, thinks: Bool, longest: Int

        init(_ input: TurnInput, chosen: String?, of lineup: Lineup) {
            let (model, level) = lineup.choice(input, chosen: chosen)
            (self.model, effort, thinks) = (model, level ?? "low", level != nil)
            longest = level == nil ? TurnInput.longestReply : TurnInput.longestThinking
        }
    }

    struct Reply {
        private let prefix: String
        private var usage = Usage(), reply: Tools.Reply, calls: [Int: Tools.Call] = [:], thoughts: [Int: [String: Any]] = [:], held = "", isWhole = false

        init(usesTools: Bool, prefix: String = "") { (reply, self.prefix) = (Tools.Reply(usesTools: usesTools), prefix) }

        private var isCallInWords: Bool { !prefix.isEmpty && held.hasPrefix(prefix) }

        mutating func pause() -> [BrainEvent] {
            defer { held = "" }
            return (held.isEmpty || isCallInWords ? [] : reply.speak(held)) + reply.pause()
        }

        private mutating func finish() -> [BrainEvent] {
            guard isCallInWords else { return pause() }
            defer { held = "" }
            let call = held.dropFirst(prefix.count), name = call.prefix { $0.isLetter || $0 == "_" }, rest = call.dropFirst(name.count + 1)
            return reply.act(Tools.Call(name: String(name), arguments: String(rest.lastIndex(of: ")").map { rest[..<$0] } ?? rest)))
        }

        private mutating func speak(_ words: String) -> [BrainEvent] {
            guard reply.usesTools, !prefix.isEmpty else { return reply.speak(words) }
            held += words
            let mayBegin = held.range(of: prefix)?.lowerBound ?? held.indices.first { prefix.hasPrefix(held[$0...]) } ?? held.endIndex, said = String(held[..<mayBegin])
            held = String(held[mayBegin...])
            return said.isEmpty ? [] : reply.speak(said)
        }

        mutating func read(_ event: [String: Any], _ continuation: AsyncThrowingStream<BrainEvent, Error>.Continuation) throws -> Bool {
            let index = event["index"] as? Int ?? 0
            switch event["type"] as? String {
            case "message_start":
                let start = (event["message"] as? [String: Any])?["usage"] as? [String: Any] ?? [:]
                usage.cachedInput = start["cache_read_input_tokens"] as? Int ?? 0
                usage.input = (start["input_tokens"] as? Int ?? 0) + usage.cachedInput
                    + (start["cache_creation_input_tokens"] as? Int ?? 0)
            case "content_block_start":
                let block = event["content_block"] as? [String: Any] ?? [:]
                switch block["type"] as? String {
                case "thinking", "redacted_thinking":
                    thoughts[index] = block
                    continuation.yield(.thinking)
                case "tool_use":
                    let name = block["name"] as? String ?? ""
                    calls[index] = Tools.Call(name: name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name)
                default: break
                }
            case "content_block_delta":
                let delta = event["delta"] as? [String: Any] ?? [:]
                switch delta["type"] as? String {
                case "text_delta":
                    guard let text = delta["text"] as? String, !text.isEmpty else { break }
                    continuation.yield(speak(text))
                case "input_json_delta":
                    calls[index]?.arguments += delta["partial_json"] as? String ?? ""
                case "thinking_delta":
                    let words = thoughts[index]?["thinking"] as? String ?? ""
                    thoughts[index]?["thinking"] = words + (delta["thinking"] as? String ?? "")
                case "signature_delta": thoughts[index]?["signature"] = delta["signature"]
                default: break
                }
            case "content_block_stop":
                if let thought = thoughts.removeValue(forKey: index) { continuation.yield(.thought(.claude(Tools.json(thought)))) }
                continuation.yield(calls.removeValue(forKey: index).map { reply.act($0) } ?? finish())
            case "message_delta":
                usage.output = (event["usage"] as? [String: Any])?["output_tokens"] as? Int ?? usage.output
                switch (event["delta"] as? [String: Any])?["stop_reason"] as? String {
                case nil: break
                case "refusal": continuation.yield(.usage(usage)); throw BrainError.declined
                case "max_tokens": continuation.yield(.usage(usage)); throw BrainError.cutOff
                default: isWhole = true
                }
            case "message_stop":
                continuation.yield(finish())
                continuation.yield(.usage(usage))
                guard isWhole else { throw BrainError.interrupted }
                return true
            case "error":
                throw ClaudeBrain.streamError(event["error"] as? [String: Any] ?? [:])
            default: break
            }
            return false
        }
    }
}
