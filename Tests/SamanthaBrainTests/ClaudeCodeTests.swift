import Foundation
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private let script = #"""
    #!/bin/bash
    cd "$(dirname "$0")"
    if [ "$1" = --version ]; then cat version; exit; fi
    if [ "$1" = auth ]; then cat status; exit; fi
    env > environment.$$ && mv environment.$$ environment
    echo "$*" >> arguments
    while IFS= read -r line; do
      printf '%s\n' "$line" >> heard
      case "$line" in
        *'"subtype":"initialize"'*) echo '{"type":"control_request","request_id":"r1","request":{"subtype":"mcp_message","server_name":"mac","message":{"jsonrpc":"2.0","id":7,"method":"tools/list"}}}'; cat started ;;
        *'"shouldQuery":false'*) IFS= read -r -t 1 early || echo '{"type":"result","is_error":false,"num_turns":0}' ;;
        *'"type":"user"'*) cat answer; [ -f ends ] && exit ;;
      esac
    done
    """#

private func softClaude(
    _ answer: [String] = [], status: String = "{}", version: String = "2.1.296", account: String = #"{"subscriptionType":"Claude Pro","apiProvider":"firstParty"}"#, models: String = "[]", ends: Bool = false
) throws -> SoftProgram {
    let started = #"{"type":"control_response","response":{"subtype":"success","request_id":"start","response":{"claude_code_version":"\#(version)","account":\#(account),"models":\#(models)}}}"#
    let files = ["answer": answer.joined(separator: "\n") + "\n", "started": started + "\n", "version": "\(version) (Claude Code)\n", "status": status]
    return try SoftProgram("claude", script, answering: ends ? files.merging(["ends": ""]) { $1 } : files)
}

private func streamed(_ event: String) -> String { #"{"type":"stream_event","event":\#(event)}"# }
private let start = streamed(#"{"type":"message_start","message":{"usage":{"input_tokens":5,"cache_read_input_tokens":900}}}"#)
private let words = streamed(#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"On it."}}"#)
private let press = [
    streamed(#"{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"t","name":"mcp__mac__press","input":{}}}"#),
    streamed(#"{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"control\":3}"}}"#), streamed(#"{"type":"content_block_stop","index":1}"#),
]
private let end = [streamed(#"{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":7}}"#), streamed(#"{"type":"message_stop"}"#)]
private let plain = [start, words] + end

@Suite(.timeLimit(.minutes(2))) struct ClaudeCodeTests {
    @Test func aPlansModelsComeFromClaudeCodeWithoutAQuestion() async throws {
        func model(_ value: String, _ id: String, _ more: String = "") -> String {
            #"{"value":"\#(value)","resolvedModel":"\#(id)","supportedEffortLevels":["low","high"],"supportsAdaptiveThinking":true\#(more)}"#
        }
        let listed = [
            model("default", "claude-opus-5-5"), model("opus", "claude-opus-5-5"), model("opus-new", "claude-opus-5-6", #","disabled":true"#), model("sonnet", "claude-sonnet-5-5"),
            model("haiku", "claude-haiku-5-5", #","supportsThinkingOff":true"#), #"{"value":"old","resolvedModel":"claude-haiku-4-5-20251001"}"#,
        ]
        let claude = try softClaude(models: "[\(listed.joined(separator: ","))]")
        let models = try await ClaudeCode.models(of: claude.file)
        #expect(models.map(\.name) == ["Opus 5.5", "Sonnet 5.5", "Haiku 5.5"] && models.map(\.alwaysThinks) == [true, true, false] && models.allSatisfy { $0.levels == ["low", "high"] })
        #expect(!claude.heard.contains { $0["type"] as? String == "user" } && !claude.text("environment").contains("CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"))
        let ahead = Lineup(CloudModel(id: "claude-haiku-6", name: "Haiku 6", levels: ["low"], alwaysThinks: false))
        #expect(try await Connection(.claudePlan).offered(key: nil, program: PlanProgram(file: claude.file, folder: claude.folder)).newest.map(\.name) == ["Haiku 5.5", "Sonnet 5.6", "Opus 5.6"], "A Claude Code that is behind takes nothing back")
        #expect(try await Connection(.claudePlan, lineup: ahead).offered(key: nil, program: PlanProgram(file: claude.file, folder: claude.folder)).newest.map(\.name) == ["Haiku 6", "Sonnet 5.6", "Opus 5.6"])
        let signedOut = try softClaude(account: "{}")
        await #expect(throws: BrainError.signedOut(.claude)) { try await ClaudeCode.models(of: signedOut.file) }
        await #expect(throws: BrainError.signedOut(.claude)) { try await ClaudeCode.models(of: nil) }
    }

    @Test func theChosenModelAnswersEveryTurnOnAPlan() async throws {
        let claude = try softClaude(plain), opus = CloudModel(id: "claude-opus-5-5", name: "Opus 5.5", levels: ["low", "high"], alwaysThinks: true)
        #expect(await collect(ClaudeCodeBrain(lineup: Lineup(opus), program: claude.file)).error == nil)
        #expect(claude.text("arguments").contains("--model claude-opus-5-5") && claude.text("arguments").contains("--effort low") && !claude.text("environment").contains("DISABLE_THINKING"))
    }

    @Test func aTurnGoesThroughClaudeCodeAndHerToolsComeBackAsActions() async throws {
        let claude = try softClaude([start, words] + press + end)
        let result = await collect(ClaudeCodeBrain(program: claude.file), actingInput)
        #expect(result.error == nil)
        #expect(result.events == [.text("say \"On it."), .text("\"\n"), .text("press #3\n"), .usage(Usage(input: 905, cachedInput: 900, output: 7))])

        let first = try #require(claude.heard.first?["request"] as? [String: Any])
        #expect(first["systemPrompt"] as? String == "fixed" && !claude.text("arguments").contains("fixed"), "Other programs can read a program's arguments")
        let offered = claude.heard.compactMap { ($0["response"] as? [String: Any])?["response"] as? [String: Any] }.compactMap { $0["mcp_response"] as? [String: Any] }
        let tools = (offered.first?["result"] as? [String: Any])?["tools"] as? [[String: Any]]
        #expect(offered.first?["id"] as? Int == 7 && tools?.map { $0["name"] as? String } == Tools.anthropic(.mac).map { $0["name"] as? String })

        let said = claude.heard.filter { $0["message"] != nil }
        #expect(said.map { $0["type"] as? String } == ["user", "assistant", "user"] && said.map { $0["shouldQuery"] as? Bool } == [false, nil, nil])
        #expect(said.map { $0["client_composed"] as? Bool } == [true, nil, true], "Else Claude Code opens a file whose name stands on the screen")
        let calls = (said[1]["message"] as? [String: Any])?["content"] as? [[String: Any]], now = (said[2]["message"] as? [String: Any])?["content"] as? [[String: Any]]
        #expect(calls?.map { $0["name"] as? String } == [nil, "mcp__mac__press"] && now?.map { $0["type"] as? String } == ["tool_result", "text", "image"])
        #expect(now?.last?["transformations"] == nil)
    }

    @Test(arguments: [
        (["mcp__mac__schedule"], ["schedule\n"]), (["mc", "p__mac", "__sched", "ule"], ["schedule\n"]),
        (["mcp__mac__ask({\"question\": ", "\"At what time (roughly)?\"})"], ["ask \"At what time (roughly)?\"\n"]),
        (["Let me look.\n", "mcp__mac__schedule"], ["say \"Let me look.\\n", "\"\n", "schedule\n"]),
        (["I'm", " with them", " at five p.m"], ["say \"I'", "m with the", "m at five p.", "m", "\"\n"]),
    ])
    func aCallWrittenAsWordsIsDoneNotSaid(_ pieces: [String], _ lines: [String]) async throws {
        let written = try pieces.map { streamed(#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":\#(String(decoding: try JSONEncoder().encode($0), as: UTF8.self))}}"#) }
        let claude = try softClaude([start] + written + [streamed(#"{"type":"content_block_stop","index":0}"#)] + end)
        let result = await collect(ClaudeCodeBrain(program: claude.file), actingInput)
        #expect(result.error == nil && result.events.dropLast() == lines.map { .text($0) }[...])
    }

    @Test(arguments: ["mcp__mac__lock", "mcp__mac__ask)", "mcp__mac__", "mcp__mac__press({"])
    func aWrittenCallCutOffHalfwayDoesNothing(_ words: String) async throws {
        let claude = try softClaude([start, streamed(##"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"\##(words)"}}"##), #"{"type":"result","is_error":true,"api_error":"connection_failed"}"#])
        let result = await collect(ClaudeCodeBrain(program: claude.file), actingInput)
        #expect(result.error == .offline && result.events.isEmpty)
    }

    @Test(arguments: ["mcp__mac__ask)", "mcp__mac__", "mcp__mac__press({"])
    func aBrokenWrittenCallIsRefused(_ words: String) async throws {
        let claude = try softClaude([start, streamed(##"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"\##(words)"}}"##)] + end)
        let result = await collect(ClaudeCodeBrain(program: claude.file), actingInput)
        #expect({ if case .refused? = result.events.first { true } else { false } }(), "\(result.events)")
    }

    @Test func aWrittenCallToNothingIsToldToTheAI() async throws {
        let claude = try softClaude([start, streamed(#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"mcp__mac__fly"}}"#)] + end)
        let result = await collect(ClaudeCodeBrain(program: claude.file), actingInput)
        #expect(result.events.first == .refused(.init(line: "fly", reason: "there is no tool called fly")))
    }

    @Test func earlierMessagesGoOneAfterAnotherToKeepTheirOrder() async throws {
        let claude = try softClaude(plain), history: [TurnInput.Message] = [.init(.user, "a"), .init(.assistant, "b"), .init(.user, "c"), .init(.assistant, "d")]
        #expect(await collect(ClaudeCodeBrain(program: claude.file), TurnInput(instructions: "fixed", history: history, text: "now")).error == nil)
        let said = claude.heard.compactMap { ($0["message"] as? [String: Any])?["content"] as? [[String: Any]] }
        #expect(said.map { $0.compactMap { $0["text"] as? String } } == [["a"], ["b"], ["c"], ["d"], ["now"]])
    }

    @Test func claudeCodeCanDoNothingOnItsOwn() async throws {
        let claude = try softClaude(plain)
        _ = await collect(ClaudeCodeBrain(program: claude.file))
        for rule in ["--tools  --strict-mcp-config --safe-mode --no-session-persistence --permission-mode dontAsk --max-turns 1", "--model \(ClaudeBrain.start.quick.id) --effort low"] {
            #expect(claude.text("arguments").contains(rule))
        }
        for line in ["CLAUDE_CODE_DISABLE_THINKING=1", "CLAUDE_CODE_MAX_RETRIES=0", "CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK=1", "CLAUDE_CODE_MAX_OUTPUT_TOKENS=2048"] { #expect(claude.text("environment").contains(line)) }
        let thinking = try softClaude(plain)
        _ = await collect(ClaudeCodeBrain(level: "high", program: thinking.file))
        #expect(thinking.text("arguments").contains("--model \(ClaudeBrain.start.thinking.id) --effort high") && !thinking.text("environment").contains("DISABLE_THINKING"))
    }

    @Test(arguments: [
        #"{"tokenSource":"claude.ai","apiKeySource":"ANTHROPIC_API_KEY","apiProvider":"firstParty"}"#, #"{"tokenSource":"apiKeyHelper","apiKeySource":"apiKeyHelper","apiProvider":"firstParty"}"#,
        #"{"tokenSource":"none","apiKeySource":"/login managed key","apiProvider":"firstParty"}"#, #"{"tokenSource":"ANTHROPIC_AUTH_TOKEN","apiProvider":"firstParty"}"#,
        #"{"apiProvider":"bedrock"}"#, #"{"tokenSource":"none","apiProvider":"firstParty"}"#, "null",
    ])
    func nothingIsSentUnlessThePlanPays(_ account: String) async throws {
        let claude = try softClaude(plain, account: account)
        let result = await collect(ClaudeCodeBrain(program: claude.file))
        #expect(result.error == .signedOut(.claude) && result.events.isEmpty)
        #expect(claude.heard.contains { $0["type"] as? String == "control_request" } && !claude.heard.contains { $0["message"] != nil })
    }

    @Test(arguments: [("2.1.296", true), ("2.1.358", true), ("2.10.0", true), ("3.0.1", true), ("2.1.295", false), ("2.1.99", false), ("1.9.900", false), ("", false), ("unknown", false)])
    func onlyAVersionThatTakesPlainTextAndSaysSoIsUsed(_ version: String, _ isUsed: Bool) async throws {
        let claude = try softClaude(plain, status: #"{"loggedIn":true,"authMethod":"claude.ai"}"#, version: version)
        #expect(await ClaudeCode.state(of: claude.file) == (isUsed ? .usesPlan : .missing))
        #expect(await collect(ClaudeCodeBrain(program: claude.file)).error == (isUsed ? nil : .signedOut(.claude)))
        #expect(claude.heard.contains { $0["message"] != nil } == isUsed)
    }

    @Test func oneIsReadyBeforeItIsNeeded() async throws {
        let claude = try softClaude(plain), brain = ClaudeCodeBrain(program: claude.file)
        try await brain.prepare(instructions: "fixed", tools: .mac)
        try await brain.prepare(instructions: "fixed", tools: .mac)
        try await claude.started(1)
        #expect(await collect(brain, TurnInput(instructions: "fixed", text: "go", tools: .mac)).error == nil)
        try await claude.started(2)
    }

    @Test func aShortQuestionLeavesOneReadyForTheNextBesideHerOwn() async throws {
        let claude = try softClaude(plain), brain = ClaudeCodeBrain(program: claude.file)
        try await brain.prepare(instructions: "fixed", tools: .mac)
        var aside = TurnInput(instructions: "other", text: "go")
        aside.isAside = true
        for starts in [3, 4] {
            #expect(await collect(brain, aside).error == nil)
            try await claude.started(starts)
        }
        #expect(await collect(brain, TurnInput(instructions: "fixed", text: "go", tools: .mac)).error == nil)
        try await claude.started(5)
        aside.thinksHard = true
        #expect(await collect(brain, aside).error == nil)
        try await claude.started(6)
    }

    @Test func oneThatWaitsTooLongLeaves() async throws {
        let claude = try softClaude(plain), brain = ClaudeCodeBrain(program: claude.file, patience: .seconds(1))
        try await brain.prepare(instructions: "fixed", tools: .mac)
        try await claude.started(1)
        try await Task.sleep(for: .milliseconds(1_500))
        #expect(await collect(brain, TurnInput(instructions: "fixed", text: "go", tools: .mac)).error == nil)
        #expect(claude.starts >= 2)
    }

    @Test func aRunThatEndsOrIsStoppedDoesNotHang() async throws {
        let ending = try softClaude([start, words], ends: true)
        #expect(await collect(ClaudeCodeBrain(program: ending.file)).error == .interrupted)
        for answer in [[start, words, streamed(#"{"type":"message_stop"}"#)], [#"{"type":"result","is_error":false,"num_turns":1,"result":"Whole answer."}"#]] {
            let odd = try softClaude(answer)
            #expect(await collect(ClaudeCodeBrain(program: odd.file)).error == .interrupted)
        }
        let silent = try softClaude(), brain = ClaudeCodeBrain(program: silent.file)
        let asking = Task { await collect(brain) }
        try await silent.started(1)
        await brain.interrupt()
        _ = await asking.value
    }

    @Test func failuresAreNamed() async throws {
        let signedOut = try softClaude([#"{"type":"result","is_error":true,"num_turns":1,"subtype":"success","api_error_status":null,"api_error":"no_credential","result":"Not logged in"}"#])
        #expect(await collect(ClaudeCodeBrain(program: signedOut.file)).error == .signedOut(.claude))
        for (status, kind, message, error) in [
            (401, nil, "", .signedOut(.claude)), (429, nil, "You’ve hit your limit", .planLimit(.claude)), (429, nil, "limiting requests (not your usage limit)", .unavailable),
            (529, nil, "Overloaded", .unavailable), (400, nil, "Bad", .failed(status: 400, message: "Bad")), (nil, "connection_failed", "", .offline), (nil, nil, "", .unavailable),
        ] as [(Int?, String?, String, BrainError)] {
            var result: [String: Any] = ["result": message]
            (result["api_error_status"], result["api_error"]) = (status, kind)
            #expect(ClaudeCodeBrain.failure(result) == error, "\(String(describing: status)) \(message)")
        }
    }

    @Test func claudeCodeThatIsGoneAsksToSignInAgain() async throws {
        let claude = try softClaude(plain), brain = ClaudeCodeBrain(program: claude.file)
        #expect(await collect(brain).error == nil)
        try FileManager.default.removeItem(at: claude.file)
        #expect(await collect(brain, TurnInput(instructions: "other", text: "go")).error == .signedOut(.claude))
    }

    @Test func onlyASignInWithAPlanCounts() async throws {
        for (status, state) in [
            (#"{"loggedIn":true,"authMethod":"claude.ai"}"#, .usesPlan), (#"{"loggedIn":true,"authMethod":"api_key"}"#, .usesKey),
            (#"{"loggedIn":true,"authMethod":"oauth_token"}"#, .usesKey), (#"{"loggedIn":false,"authMethod":"none"}"#, .signedOut), ("broken", .signedOut),
        ] as [(String, PlanProgram.State)] {
            let claude = try softClaude(status: status)
            #expect(await ClaudeCode.state(of: claude.file) == state, "\(status)")
        }
        #expect(await ClaudeCode.state(of: nil) == .missing)
    }

    @Test func claudeCodeIsFoundWhereItsInstallersPutIt() throws {
        for place in [".local/bin", ".claude/local", ".nvm/versions/node/v24.1.0/bin"] {
            let claude = try softClaude(), bin = claude.folder.appending(path: place)
            try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: claude.file, to: bin.appending(path: "claude"))
            let found = try #require(ClaudeCode.find(in: claude.folder))
            #expect(found.path == bin.appending(path: "claude").path || !found.path.hasPrefix(claude.folder.path), "\(place)")
        }
    }
}
