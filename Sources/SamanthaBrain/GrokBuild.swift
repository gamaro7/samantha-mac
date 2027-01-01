import Foundation
import Synchronization

package enum GrokBuild {
    package static func find(in home: URL = .homeDirectory) -> URL? { PlanProgram.find("grok", in: [".grok/bin", ".local/bin"], of: home) }

    package static func state(of program: PlanProgram?, within limit: Duration = .seconds(15)) async -> PlanProgram.State {
        guard let program, let started = try? await hello(from: program, within: limit) else { return .missing }
        guard !GrokRun.isOtherBuild(started) else { return .otherBuild }
        guard GrokRun.isNewEnough(started) else { return .missing }
        return GrokRun.usesPlan(started) ? .usesPlan : .signedOut
    }

    package static func models(of program: PlanProgram?, within limit: Duration = .seconds(15)) async throws -> [CloudModel] {
        guard let program else { throw BrainError.signedOut(.grok) }
        guard let started = try await hello(from: program, within: limit) else { throw BrainError.unavailable }
        guard GrokRun.isReady(started) else { throw BrainError.signedOut(.grok) }
        let all = (GrokRun.about(started)["modelState"] as? [String: Any])?["availableModels"] as? [[String: Any]] ?? []
        return all.compactMap { model in
            let efforts = (model["_meta"] as? [String: Any])?["reasoningEfforts"] as? [[String: Any]] ?? []
            return (model["modelId"] as? String).flatMap { Grok.model($0, efforts: efforts.compactMap { $0["value"] as? String }) }
        }
    }

    private static func hello(from program: PlanProgram, within limit: Duration) async throws -> [String: Any]? {
        let run = try GrokRun(.init(model: Grok.start.quick, level: nil, instructions: "", tools: nil), program: program)
        return await run.first(within: limit) { $0["id"] as? Int == GrokRun.Step.start.rawValue ? $0 : nil }
    }

    static func home(in folder: URL) -> URL { folder.appending(path: "Grok Build", directoryHint: .isDirectory) }

    package static func tidy(in folder: URL) { for left in GrokHome.conversations { try? FileManager.default.removeItem(at: home(in: folder).appending(path: left)) } }

    package static func quit(in folder: URL) {
        GrokRun.end(in: home(in: folder), by: .now() + 2)
        tidy(in: folder)
    }

    static func forget(in folder: URL) { try? FileManager.default.removeItem(at: home(in: folder)) }
}

final class GrokRun: PlanRun {
    struct Setup: Equatable, Sendable {
        let model: CloudModel, level: String?, instructions: String, tools: Toolset?
    }

    enum Step: Int { case start = 1, session, turn }

    static let tool = "use_tool"

    private struct Going { var children: [URL: Child] = [:], hasQuit = false }

    private static let going = Mutex<[URL: Going]>([:])

    let setup: Setup, events: AsyncStream<Data>
    private let child: Child

    init(_ setup: Setup, program: PlanProgram) throws {
        let folder = GrokBuild.home(in: program.folder), home = try GrokHome(folder)
        let (child, place) = try Self.going.withLock { going in
            guard going[folder]?.hasQuit != true else { throw BrainError.interrupted }
            let place = home.newPlace()
            let child = try Child(
                program.file,
                GrokHome.forbidden.flatMap { ["--deny", $0] } + ["agent", "--no-leader", "--agent-profile", home.profile.path, "-m", setup.model.id]
                    + (setup.level.map { ["--reasoning-effort", $0] } ?? []) + ["stdio"],
                adding: home.variables, without: GrokHome.keys)
            going[folder, default: Going()].children[place] = child
            return (child, place)
        }
        let (events, feed) = AsyncStream.makeStream(of: Data.self)
        (self.setup, self.child, self.events) = (setup, child, events)
        Task {
            for await line in child.lines {
                guard let event = Child.fields(line) else { continue }
                if let reply = Self.reply(to: event) { try? child.say(reply) } else { feed.yield(line) }
            }
            feed.finish()
            home.forget(place)
            Self.going.withLock { $0[folder]?.children[place] = nil }
        }
        try ask(.start, "initialize", ["protocolVersion": 1, "clientCapabilities": ["fs": ["readTextFile": false, "writeTextFile": false], "terminal": false], "clientInfo": ["name": "Samantha", "version": "1"]])
        try ask(.session, "session/new", ["cwd": place.path, "mcpServers": [Any](), "_meta": ["systemPromptOverride": Self.told(setup)]])
    }

    func say(_ input: TurnInput, in session: String) throws {
        do { try ask(.turn, "session/prompt", ["sessionId": session, "prompt": Self.prompt(input)]) } catch { throw BrainError.interrupted }
    }

    private func ask(_ step: Step, _ method: String, _ asked: [String: Any]) throws { try child.say(["jsonrpc": "2.0", "id": step.rawValue, "method": method, "params": asked]) }

    deinit { stop() }

    func stop() { child.stop() }

    static func end(in folder: URL, by limit: DispatchTime) {
        let children = going.withLock { going in
            going[folder, default: Going()].hasQuit = true
            return going[folder]?.children.values.map(\.self) ?? []
        }
        for child in children { child.stop() }
        for child in children { child.waitForEnd(until: limit) }
    }

    private static func reply(to event: [String: Any]) -> [String: Any]? {
        guard let id = event["id"], let method = event["method"] as? String else { return nil }
        guard method == "session/request_permission" else { return ["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Not offered"]] }
        return ["jsonrpc": "2.0", "id": id, "result": ["outcome": ["outcome": "selected", "optionId": "reject-once"]]]
    }

    static func about(_ started: [String: Any]) -> [String: Any] { (started["result"] as? [String: Any])?["_meta"] as? [String: Any] ?? [:] }
    static func isOtherBuild(_ started: [String: Any]) -> Bool { about(started)["grokShell"] as? Bool == false }
    static func isNewEnough(_ started: [String: Any]) -> Bool { about(started)["grokShell"] as? Bool == true && PlanProgram.isVersion(about(started)["agentVersion"] as? String ?? "", atLeast: "1.0.116") }
    static func usesPlan(_ started: [String: Any]) -> Bool { about(started)["defaultAuthMethodId"] as? String == "cached_token" }
    static func isReady(_ started: [String: Any]) -> Bool { isNewEnough(started) && usesPlan(started) }

    static func told(_ setup: Setup) -> String {
        guard let tools = setup.tools else { return setup.instructions }
        return """
            \(setup.instructions)

            # Your tools
            Call each of these with \(tool): tool_name is its name, and tool_input what it takes. They are all there is and they are ready, so never search for tools.
            \(Tools.listed(tools).map(Tools.json).joined(separator: "\n"))
            """
    }

    static func prompt(_ input: TurnInput) -> [[String: Any]] {
        var parts: [[String: Any]] = [], lines: [String] = []
        func show(_ screenshot: TurnInput.Screenshot?) {
            guard let screenshot else { return }
            parts += [["type": "text", "text": lines.joined(separator: "\n")], ["type": "image", "mimeType": "image/jpeg", "data": screenshot.jpeg.base64EncodedString()]]
            lines = []
        }
        let turns = Tools.turns(input)
        if turns.count > 1 { lines.append("What came before, oldest first, each message on a line of its own as JSON:") }
        for (index, turn) in turns.enumerated() {
            switch turn {
            case .assistant(let spoken, let uses, _):
                var message: [String: Any] = ["from": "you", "said": spoken]
                if !uses.isEmpty { message["called"] = uses.map { ["id": $0.id, "tool_name": $0.name, "tool_input": $0.input] } }
                lines.append(Tools.json(message))
            case .user(let text, let answers, let screenshot):
                let results = answers.map { ["id": $0.id, "result": $0.result] }
                if index < turns.count - 1 {
                    lines.append(Tools.json(["from": "user", "said": text].merging(results.isEmpty ? [:] : ["results": results]) { $1 }))
                } else {
                    if !results.isEmpty { lines.append("What your last calls gave:\n" + results.map(Tools.json).joined(separator: "\n")) }
                    if turns.count > 1 { lines.append("Now:") }
                    lines.append(text)
                }
                show(screenshot)
            }
        }
        return parts + (lines.isEmpty ? [] : [["type": "text", "text": lines.joined(separator: "\n")]])
    }
}

struct GrokHome: Sendable {
    static let forbidden = ["Bash", "Read", "Edit", "Grep", "WebFetch", "WebSearch"]
    static let keys: Set = ["XAI_API_KEY", "GROK_CODE_XAI_API_KEY", "GROK_AUTH", "GROK_DEPLOYMENT_KEY"]

    private static let off = [
        "GROK_MEMORY", "GROK_SUBAGENTS", "GROK_WORKFLOWS", "GROK_MANAGED_MCPS_ENABLED", "GROK_TELEMETRY_ENABLED", "GROK_TELEMETRY_TRACE_UPLOAD", "GROK_ERROR_REPORTING", "GROK_FEEDBACK_ENABLED",
        "GROK_CAMPAIGNS", "GROK_TITLE_REFRESH", "GROK_SESSION_RECAP", "GROK_SESSION_SEARCH", "GROK_PROMPT_SUGGESTIONS", "GROK_TURN_SUMMARY", "GROK_MAX_RETRIES",
    ] + ["CLAUDE", "CURSOR", "CODEX"].flatMap { maker in ["SKILLS", "RULES", "AGENTS", "MCPS", "HOOKS", "SESSIONS"].map { "GROK_\(maker)_\($0)_ENABLED" } }

    private static let files = [
        "samantha.md": """
            ---
            name: samantha
            description: Samantha
            tools: \(GrokRun.tool)
            skills: []
            discoverSkills: false
            ---
            You are Samantha.

            """,
        ".grok/config.toml": """
            [models]
            session_summary = "off"

            [model.off]
            model = "off"
            name = "Off"
            base_url = "http://127.0.0.1:1/v1"
            api_key = "none"

            """,
        ".grok/requirements.toml": """
            [features]
            writeback = false

            """,
    ]

    static let conversations = [".grok/sessions", "turns"]

    private let folder: URL
    private var store: URL { folder.appending(path: ".grok", directoryHint: .isDirectory) }
    private var sessions: URL { folder.appending(path: Self.conversations[0], directoryHint: .isDirectory) }
    private var places: URL { folder.appending(path: Self.conversations[1], directoryHint: .isDirectory) }
    var profile: URL { folder.appending(path: "samantha.md") }

    init(_ folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for (name, text) in Self.files {
            let file = folder.appending(path: name)
            if (try? String(contentsOf: file, encoding: .utf8)) != text { try text.write(to: file, atomically: true, encoding: .utf8) }
        }
    }

    var variables: [String: String] {
        let signIn = URL.homeDirectory.appending(path: ".grok/auth.json").resolvingSymlinksInPath()
        return Dictionary(uniqueKeysWithValues: Self.off.map { ($0, "0") }).merging([
            "HOME": folder.path, "GROK_HOME": store.path, "GROK_AUTH_PATH": signIn.path, "GROK_DISABLE_AUTOUPDATER": "1", "GROK_DISABLE_EXPERIMENTS": "1",
        ]) { $1 }
    }

    func newPlace() -> URL {
        let place = places.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        return place
    }

    func forget(_ place: URL) {
        let kept = (try? FileManager.default.contentsOfDirectory(at: sessions, includingPropertiesForKeys: nil)) ?? []
        for left in kept.filter({ $0.lastPathComponent.contains(place.lastPathComponent) }) + [place] { try? FileManager.default.removeItem(at: left) }
    }
}

final class GrokBuildBrain: Brain {
    private let level: String?, lineup: Lineup, runs: PlanRuns<GrokRun>, runner = TurnRunner()

    init(level: String? = nil, lineup: Lineup = Grok.start, program: PlanProgram?, patience: Duration = .seconds(300)) {
        (self.level, self.lineup) = (level, lineup)
        runs = PlanRuns(patience: patience) { setup in
            guard let program, program.file.isProgram else { throw BrainError.signedOut(.grok) }
            return try GrokRun(setup, program: program)
        }
    }

    private func setup(_ input: TurnInput) -> GrokRun.Setup {
        let (model, level) = lineup.choice(input, chosen: level)
        return GrokRun.Setup(model: model, level: level, instructions: input.instructions, tools: input.tools)
    }

    func prepare(instructions: String, tools: Toolset?) async throws { try runs.prepare(setup(TurnInput(instructions: instructions, text: "", tools: tools))) }

    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream(isAside: input.isAside) { [self] continuation in
            var reply = Reply(usesTools: input.tools != nil), isReady = false, session: String?
            defer { continuation.yield(reply.pause()) }
            try await runs.answer(input, with: setup(input)) { run, event in
                guard event["method"] == nil else { return reply.read(event, continuation) }
                let result = event["result"] as? [String: Any], step = (event["id"] as? Int).flatMap(GrokRun.Step.init)
                switch step {
                case .start:
                    guard GrokRun.isReady(event) else { throw BrainError.signedOut(.grok) }
                    isReady = true
                case .session, .turn:
                    if let error = event["error"] as? [String: Any] { throw Self.failure(error) }
                    if step == .turn { return try reply.end(result?["stopReason"] as? String) }
                    session = result?["sessionId"] as? String
                case nil: return false
                }
                if isReady, let session { try run.say(input, in: session) }
                return false
            }
        }
    }

    func interrupt() async { await runner.cancel() }

    static func failure(_ error: [String: Any]) -> BrainError {
        let about = error["data"] as? [String: Any], message = about?["message"] as? String ?? error["data"] as? String ?? error["message"] as? String ?? ""
        switch (error["code"] as? Int, about?["http_status"] as? Int) {
        case (-32_000, _), (_, 401): return .signedOut(.grok)
        case (-32_003, _), (_, 429): return message.contains("too quickly") ? .unavailable : .planLimit(.grok)
        case (_, 402): return .planLimit(.grok)
        case (_, let status?) where status < 500: return .failed(status: status, message: message)
        case (_, nil) where message.contains("error sending request"): return .offline
        default: return .unavailable
        }
    }

    struct Reply {
        private var reply: Tools.Reply, call: (index: Int, name: String, arguments: String)?, hasActed = false

        init(usesTools: Bool) { reply = Tools.Reply(usesTools: usesTools) }

        mutating func pause() -> [BrainEvent] { reply.pause() }

        private mutating func act() -> [BrainEvent] {
            guard let whole = call else { return [] }
            (call, hasActed) = (nil, true)
            guard whole.name == GrokRun.tool, let given = Tools.fields(whole.arguments), let name = given["tool_name"] as? String else { return reply.act(.init(name: whole.name, arguments: whole.arguments)) }
            return reply.act(.init(name: name, arguments: given["tool_input"] as? String ?? Tools.json(given["tool_input"] as? [String: Any] ?? [:])))
        }

        mutating func read(_ event: [String: Any], _ continuation: AsyncThrowingStream<BrainEvent, Error>.Continuation) -> Bool {
            let update = (event["params"] as? [String: Any])?["update"] as? [String: Any] ?? [:]
            switch update["sessionUpdate"] as? String {
            case "agent_thought_chunk": continuation.yield(.thinking)
            case "agent_message_chunk":
                guard let words = (update["content"] as? [String: Any])?["text"] as? String, !words.isEmpty else { break }
                continuation.yield(reply.speak(words))
            case "tool_call_delta_chunk":
                let index = update["tool_index"] as? Int ?? 0
                if let call, call.index != index { continuation.yield(act()) }
                call = (index, (call?.name ?? "") + (update["name"] as? String ?? ""), (call?.arguments ?? "") + (update["arguments_delta"] as? String ?? ""))
            case "response_completed":
                continuation.yield(act())
                let spent = update["usage"] as? [String: Any] ?? [:], cached = spent["cache_read_input_tokens"] as? Int ?? 0
                continuation.yield(reply.pause())
                continuation.yield(.usage(Usage(input: (spent["input_tokens"] as? Int ?? 0) + cached, cachedInput: cached, output: spent["output_tokens"] as? Int ?? 0)))
                return hasActed
            default: break
            }
            return false
        }

        func end(_ reason: String?) throws -> Bool {
            switch reason {
            case "end_turn": return true
            case "max_tokens": throw BrainError.cutOff
            case "refusal": throw BrainError.declined
            default: throw BrainError.interrupted
            }
        }
    }
}
