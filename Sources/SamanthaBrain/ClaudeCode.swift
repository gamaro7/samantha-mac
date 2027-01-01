import Foundation

package enum ClaudeCode {
    package static func find(in home: URL = .homeDirectory) -> URL? { PlanProgram.find("claude", in: [".local/bin", ".claude/local"], of: home) }

    static func isNewEnough(_ version: String) -> Bool { PlanProgram.isVersion(version, atLeast: "2.1.296") }

    package static func state(of program: URL?, within limit: Duration = .seconds(15)) async -> PlanProgram.State {
        guard let program, isNewEnough(String(decoding: await printed(by: program, ["--version"], within: limit), as: UTF8.self)) else { return .missing }
        let status = Child.fields(await printed(by: program, ["auth", "status"], within: limit)) ?? [:]
        guard status["loggedIn"] as? Bool == true else { return .signedOut }
        return status["authMethod"] as? String == "claude.ai" ? .usesPlan : .usesKey
    }

    package static func models(of program: URL?, within limit: Duration = .seconds(15)) async throws -> [CloudModel] {
        guard let program else { throw BrainError.signedOut(.claude) }
        let run = try ClaudeRun(.init(choice: .init(TurnInput(instructions: "", text: ""), chosen: nil, of: ClaudeBrain.start), instructions: "", tools: nil), program: program, listsModels: true)
        let found = try await run.first(within: limit) { started -> [CloudModel]? in
            guard started["type"] as? String == "control_response" else { return nil }
            guard ClaudeRun.isReady(started) else { throw BrainError.signedOut(.claude) }
            return models(in: started)
        }
        guard let found else { throw BrainError.unavailable }
        return found
    }

    private static func models(in started: [String: Any]) -> [CloudModel] {
        let all = ClaudeRun.answer(started)?["models"] as? [[String: Any]] ?? []
        return all.compactMap { model in
            guard model["value"] as? String != "default", model["disabled"] as? Bool != true, model["supportsAdaptiveThinking"] as? Bool == true,
                let id = model["resolvedModel"] as? String, let levels = model["supportedEffortLevels"] as? [String], !levels.isEmpty
            else { return nil }
            return CloudModel(id: id, name: ClaudeBrain.name(of: id), levels: levels, alwaysThinks: model["supportsThinkingOff"] as? Bool != true)
        }
    }

    private static func printed(by program: URL, _ arguments: [String], within limit: Duration) async -> Data {
        guard let child = try? Child(program, arguments) else { return Data() }
        let timer = Task {
            try await Task.sleep(for: limit)
            child.stop()
        }
        defer { timer.cancel() }
        var printed = Data()
        for await line in child.lines { printed += line }
        return printed
    }
}

final class ClaudeRun: PlanRun {
    struct Setup: Equatable, Sendable {
        let choice: ClaudeBrain.Choice, instructions: String, tools: Toolset?
    }

    static let prefix = "mcp__\(server)__"
    private static let server = "mac"

    let setup: Setup, events: AsyncStream<Data>
    private let child: Child

    init(_ setup: Setup, program: URL, listsModels: Bool = false) throws {
        let choice = setup.choice
        var variables = ["CLAUDE_CODE_MAX_OUTPUT_TOKENS": "\(choice.longest)", "CLAUDE_CODE_MAX_RETRIES": "0", "CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK": "1"]
        if !listsModels { variables["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"] = "1" }
        if !choice.thinks { variables["CLAUDE_CODE_DISABLE_THINKING"] = "1" }
        let child = try Child(program, [
            "-p", "--verbose", "--input-format", "stream-json", "--output-format", "stream-json", "--include-partial-messages", "--tools", "", "--strict-mcp-config",
            "--safe-mode", "--no-session-persistence", "--permission-mode", "dontAsk", "--max-turns", "1", "--model", choice.model.id, "--effort", choice.effort,
        ], adding: variables)
        let (events, feed) = AsyncStream.makeStream(of: Data.self)
        (self.setup, self.child, self.events) = (setup, child, events)
        Task { [lines = child.lines, weak child] in
            for await line in lines {
                guard let event = Child.fields(line) else { continue }
                if let reply = Self.reply(to: event, offering: setup.tools) { try? child?.say(reply) } else { feed.yield(line) }
            }
            feed.finish()
        }
        let start: [String: Any] = ["subtype": "initialize", "sdkMcpServers": setup.tools == nil ? [] : [Self.server], "systemPrompt": setup.instructions]
        try child.say(["type": "control_request", "request_id": "start", "request": start])
    }

    func sayNext(of rest: inout ArraySlice<[String: Any]>) throws {
        while let message = rest.popFirst() {
            let isUsers = message["role"] as? String == "user"
            var fields: [String: Any] = ["type": isUsers ? "user" : "assistant", "message": message]
            if isUsers { fields["client_composed"] = true }
            if isUsers, !rest.isEmpty { fields["shouldQuery"] = false }
            do { try child.say(fields) } catch { throw BrainError.interrupted }
            if isUsers { return }
        }
    }

    func stop() { child.stop() }

    static func answer(_ started: [String: Any]) -> [String: Any]? { (started["response"] as? [String: Any])?["response"] as? [String: Any] }

    static func isReady(_ started: [String: Any]) -> Bool {
        let answer = answer(started)
        return (answer?["account"] as? [String: Any])?["subscriptionType"] is String && ClaudeCode.isNewEnough(answer?["claude_code_version"] as? String ?? "")
    }

    private static func reply(to event: [String: Any], offering tools: Toolset?) -> [String: Any]? {
        guard event["type"] as? String == "control_request", let id = event["request_id"] else { return nil }
        let request = event["request"] as? [String: Any] ?? [:], message = request["message"] as? [String: Any] ?? [:]
        guard request["subtype"] as? String == "mcp_message" else {
            return ["type": "control_response", "response": ["subtype": "error", "request_id": id, "error": "Not offered"]]
        }
        let result: [String: Any] = switch message["method"] as? String {
        case "initialize":
            ["protocolVersion": (message["params"] as? [String: Any])?["protocolVersion"] ?? "2025-11-25", "capabilities": ["tools": [String: Any]()], "serverInfo": ["name": server, "version": "1"]]
        case "tools/list": ["tools": tools.map(Tools.mcp) ?? []]
        case "tools/call": ["isError": true, "content": [["type": "text", "text": "Samantha does this herself"]]]
        default: [:]
        }
        let answer: [String: Any] = ["jsonrpc": "2.0", "id": message["id"] ?? 0, "result": result]
        return ["type": "control_response", "response": ["subtype": "success", "request_id": id, "response": ["mcp_response": answer]]]
    }
}

final class ClaudeCodeBrain: Brain {
    let pictureEdge = ClaudeBrain.longestEdge
    var hasAStrongerModel: Bool { lineup.hasAStrongerModel }

    private let level: String?, lineup: Lineup, runs: PlanRuns<ClaudeRun>, runner = TurnRunner()

    init(level: String? = nil, lineup: Lineup = ClaudeBrain.start, program: URL?, patience: Duration = .seconds(300)) {
        (self.level, self.lineup) = (level, lineup)
        runs = PlanRuns(patience: patience) { setup in
            guard let program, program.isProgram else { throw BrainError.signedOut(.claude) }
            return try ClaudeRun(setup, program: program)
        }
    }

    private func setup(_ input: TurnInput) -> ClaudeRun.Setup {
        ClaudeRun.Setup(choice: ClaudeBrain.Choice(input, chosen: level, of: lineup), instructions: input.instructions, tools: input.tools)
    }

    func prepare(instructions: String, tools: Toolset?) async throws { try runs.prepare(setup(TurnInput(instructions: instructions, text: "", tools: tools))) }

    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream(isAside: input.isAside) { [self] continuation in
            var reply = ClaudeBrain.Reply(usesTools: input.tools != nil, prefix: ClaudeRun.prefix)
            defer { continuation.yield(reply.pause()) }
            var unsent = ClaudeBrain.messages(input, prefix: ClaudeRun.prefix, checksSize: false)[...]
            try await runs.answer(input, with: setup(input)) { run, event in
                switch event["type"] as? String {
                case "control_response":
                    guard ClaudeRun.isReady(event) else { throw BrainError.signedOut(.claude) }
                    try run.sayNext(of: &unsent)
                case "stream_event": return try reply.read(event["event"] as? [String: Any] ?? [:], continuation)
                case "result":
                    if event["is_error"] as? Bool == true { throw Self.failure(event) }
                    guard event["num_turns"] as? Int == 0, !unsent.isEmpty else { throw BrainError.interrupted }
                    try run.sayNext(of: &unsent)
                default: break
                }
                return false
            }
        }
    }

    func interrupt() async { await runner.cancel() }

    static func failure(_ result: [String: Any]) -> BrainError {
        let message = result["result"] as? String ?? ""
        switch (result["api_error_status"] as? Int, result["api_error"] as? String) {
        case (401, _), (403, _), (_, "no_credential"): return .signedOut(.claude)
        case (429, _): return message.contains("not your usage limit") ? .unavailable : .planLimit(.claude)
        case (_, "connection_failed"): return .offline
        case (let status?, _) where status < 500: return .failed(status: status, message: message)
        default: return .unavailable
        }
    }
}
