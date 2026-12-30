import Foundation
import SamanthaTesting
import Synchronization
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

let actingInput = TurnInput(
    instructions: "fixed", history: [.init(.user, "Screen\nx\n\nUser said\n\"go\""), .init(.assistant, "say \"Hi.\"\npress #3")],
    text: "Screen\ny\n\nResults\npress #3: done\n\nUser said\n\"go\"", screenshot: .init(jpeg: Data([1, 2, 3])), tools: .mac)
let badPress = CommandParser.Refusal(line: "press {}", reason: "press needs control: The control's number, from Screen or find")

private func brain(_ reply: FakeServer.Reply = .init(), level: String? = nil) -> ClaudeBrain {
    ClaudeBrain(level: level, events: EventStream(session: FakeServer.session(reply)), key: "test")
}

private func event(_ json: String) -> String { "event: x\ndata: \(json)\n\n" }
private let start = event(#"{"type":"message_start","message":{"usage":{"input_tokens":5,"cache_read_input_tokens":900,"cache_creation_input_tokens":10}}}"#)
private func text(_ text: String) -> String {
    event(#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"\#(text)"}}"#)
}
private func stop(_ reason: String) -> String {
    event(#"{"type":"message_delta","delta":{"stop_reason":"\#(reason)"},"usage":{"output_tokens":7}}"#)
}
private let end = event(#"{"type":"message_stop"}"#)

@Suite struct ClaudeBrainTests {
    @Test func theAppsSwitchableBrainKeepsClaudesPictureSize() {
        let current = CurrentBrain(NoAI())
        #expect(current.pictureEdge == ScreenMap.longEdge)
        current.use(brain(.init(chunks: [])))
        #expect(current.pictureEdge == 1_920)
    }

    @Test func textArrivesInOrderAndThinkingIsSkipped() async {
        let thinking = event(#"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hm"}}"#)
        let result = await collect(brain(.init(chunks: [start, thinking, text("press"), text(" #1\\n"), stop("end_turn"), end])))
        #expect(result.error == nil)
        #expect(result.events == [.text("press"), .text(" #1\n"), .usage(Usage(input: 915, cachedInput: 900, output: 7))])
    }

    @Test func toolCallsArriveAsActionsAndTextAsSpeech() async {
        func block(_ index: Int, _ start: String) -> String { event(#"{"type":"content_block_start","index":\#(index),"content_block":\#(start)}"#) }
        func json(_ index: Int, _ part: String) -> String {
            event(#"{"type":"content_block_delta","index":\#(index),"delta":{"type":"input_json_delta","partial_json":"\#(part)"}}"#)
        }
        func blockStop(_ index: Int) -> String { event(#"{"type":"content_block_stop","index":\#(index)}"#) }
        let chunks = [
            start, block(0, #"{"type":"text","text":""}"#), text("On it."), blockStop(0),
            block(1, #"{"type":"tool_use","id":"toolu_1","name":"press","input":{}}"#), json(1, #"{\"cont"#), json(1, #"rol\": 3}"#), blockStop(1),
            block(2, #"{"type":"tool_use","id":"toolu_2","name":"press","input":{}}"#), json(2, "{}"), blockStop(2), stop("tool_use"), end,
        ]
        let result = await collect(brain(.init(chunks: chunks)), actingInput)
        #expect(result.error == nil)
        #expect(result.events == [
            .text("say \"On it."), .text("\"\n"), .text("press #3\n"), .refused(badPress), .usage(Usage(input: 915, cachedInput: 900, output: 7)),
        ])
    }

    @Test func aThoughtKeepsItsSignatureAndComesBeforeTheStepItLedTo() async {
        func delta(_ json: String) -> String { event(#"{"type":"content_block_delta","index":0,"delta":\#(json)}"#) }
        let chunks = [
            start, event(#"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}"#), delta(#"{"type":"thinking_delta","thinking":"Amy "}"#),
            delta(#"{"type":"thinking_delta","thinking":"is a friend"}"#), delta(#"{"type":"signature_delta","signature":"c2ln"}"#), event(#"{"type":"content_block_stop","index":0}"#),
            event(#"{"type":"content_block_start","index":1,"content_block":{"type":"redacted_thinking","data":"ZGF0YQ"}}"#), event(#"{"type":"content_block_stop","index":1}"#),
            event(#"{"type":"content_block_start","index":2,"content_block":{"type":"tool_use","id":"t","name":"look","input":{}}}"#), event(#"{"type":"content_block_stop","index":2}"#), stop("tool_use"), end,
        ]
        let result = await collect(brain(.init(chunks: chunks)), actingInput)
        #expect(result.events.dropLast() == [
            .thinking, .thought(.claude(#"{"signature":"c2ln","thinking":"Amy is a friend","type":"thinking"}"#)), .thinking, .thought(.claude(#"{"data":"ZGF0YQ","type":"redacted_thinking"}"#)), .text("look\n"),
        ])
    }

    @Test func aReplyThatDidNotEndNormallyThrows() async {
        #expect(await collect(brain(.init(chunks: [start, text("press"), stop("refusal"), end]))).error == .declined)
        #expect(await collect(brain(.init(chunks: [start, text("press"), stop("max_tokens"), end]))).error == .cutOff)
        #expect(await collect(brain(.init(chunks: [start, text("press")]))).error == .interrupted)
        #expect(await collect(brain(.init(chunks: [start, text("press"), end]))).error == .interrupted)
        let overloaded = event(#"{"type":"error","error":{"type":"overloaded_error","message":"busy"}}"#)
        #expect(await collect(brain(.init(chunks: [start, overloaded]))).error == .unavailable)
    }

    @Test func refusedRequestsAreNamed() async {
        let body = [#"{"type":"error","error":{"type":"x","message":"bad field"}}"#]
        #expect(await collect(brain(.init(status: 401, chunks: body))).error == .keyRejected)
        #expect(await collect(brain(.init(status: 429, headers: ["retry-after": "12"], chunks: body))).error == .limitReached(retryAfter: 12))
        #expect(await collect(brain(.init(status: 529, chunks: body))).error == .unavailable)
        #expect(await collect(brain(.init(status: 400, chunks: body))).error == .failed(status: 400, message: "bad field"))
    }

    @Test func requestsFollowTheModelRules() throws {
        let input = TurnInput(
            instructions: "fixed", history: [.init(.user, "a"), .init(.assistant, "b")], text: "now",
            screenshot: .init(jpeg: Data([1, 2, 3])))
        let haiku = brain().body(input)
        for field in ["temperature", "top_p", "top_k", "fallbacks"] { #expect(haiku[field] == nil) }
        let system = try #require(haiku["system"] as? [[String: Any]])
        #expect(system.first?["text"] as? String == "fixed")
        #expect(system.first?["cache_control"] != nil)
        let messages = try #require(haiku["messages"] as? [[String: Any]])
        #expect(messages.map { $0["role"] as? String } == ["user", "assistant", "user"])
        let content = try #require(messages.last?["content"] as? [[String: Any]])
        #expect(content.map { $0["type"] as? String } == ["text", "image"])
        #expect(haiku["tools"] == nil)
    }

    @Test func aRoundThatMustAnswerKeepsItsToolsAndCallsNone() {
        var input = TurnInput(instructions: "fixed", text: "now", tools: .mac)
        #expect(brain().body(input)["tool_choice"] == nil)
        input.mustAnswer = true
        let body = brain().body(input)
        #expect(body["tool_choice"] as? [String: String] == ["type": "none"] && (body["tools"] as? [Any])?.isEmpty == false)
    }

    @Test func eachModelGetsItsOwnThinking() {
        func sent(level: String? = nil, retry: Bool = false, isAside: Bool = false) -> [String?] {
            var input = TurnInput(instructions: "fixed", text: "now", needsThinking: retry)
            input.isAside = isAside
            let body = brain(level: level).body(input)
            return [
                body["model"] as? String, (body["thinking"] as? [String: Any])?["type"] as? String, (body["output_config"] as? [String: String])?["effort"],
                (body["max_tokens"] as? Int).map(String.init), body["fallbacks"] as? String,
            ]
        }
        let quick = [ClaudeBrain.start.quick.id, "disabled", "low", "2048", nil], long = String(TurnInput.longestThinking)
        #expect(sent() == quick && sent(level: "max", retry: true, isAside: true) == quick)
        #expect(sent(level: "high") == [ClaudeBrain.start.thinking.id, "adaptive", "high", long, "default"])
        #expect(sent(retry: true) == [ClaudeBrain.start.thinking.id, "adaptive", "low", long, "default"])
        #expect(sent(level: "high", retry: true) == [ClaudeBrain.start.hardest.id, "adaptive", "high", long, "default"])
    }

    @Test func thinkingFromBeforeAPictureWasForgottenIsLeftOutInsteadOfStoppingTheTask() async throws {
        let betas = Mutex<[String?]>([]), session = FakeServer.session { request in
            betas.withLock { $0.append(request.value(forHTTPHeaderField: "anthropic-beta")) }
            return .init(chunks: [start, text("Hi."), stop("end_turn"), end])
        }
        var input = actingInput
        input.history[1] = .init(.assistant, "press #3", thoughts: [.claude(#"{"type":"thinking","thinking":"","signature":"s"}"#)])
        for (level, setting, kinds) in [(nil, nil, ["tool_use"]), ("low", "drop_block", ["thinking", "tool_use"])] as [(String?, String?, [String])] {
            let claude = ClaudeBrain(level: level, events: EventStream(session: session), key: "test"), body = claude.body(input)
            let binding = (body["thinking"] as? [String: Any])?["block_binding"] as? [String: String], said = (body["messages"] as? [[String: Any]])?[1]["content"] as? [[String: Any]]
            #expect(binding?["prefix_mismatch_behavior"] == setting && said?.map { $0["type"] as? String } == kinds)
            #expect(await collect(claude, input).error == nil)
        }
        #expect(betas.withLock { $0 } == [nil, "server-side-fallback-2026-07-01,thinking-binding-controls-2026-08-01"])
    }

    @Test func requestsThatActCarryTheToolsAndThePastCalls() throws {
        let body = brain(.init()).body(actingInput)
        #expect((body["tools"] as? [[String: Any]])?.count == Tools.anthropic(.mac).count)
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.map { $0["role"] as? String } == ["user", "assistant", "user"])
        let reply = try #require(messages[1]["content"] as? [[String: Any]])
        #expect(reply.map { $0["type"] as? String } == ["text", "tool_use"] && reply[1]["name"] as? String == "press")
        let last = try #require(messages[2]["content"] as? [[String: Any]])
        #expect(last.map { $0["type"] as? String } == ["tool_result", "text", "image"])
        #expect(last[0]["tool_use_id"] as? String == reply[1]["id"] as? String && last[0]["content"] as? String == "Screen\ny\n\nResults\ndone")
        #expect(last[1]["text"] as? String == "User said\n\"go\"")
    }
}
