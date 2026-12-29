import Foundation
import SamanthaTesting
import Synchronization
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private func events(_ reply: String, status: Int = 200) -> EventStream { EventStream(session: FakeServer.session(.init(status: status, chunks: [reply]))) }

private func listed(
    _ name: String, id: String? = nil, _ created: Int = 1, isPrivate: Bool = true, sees: Bool = true, acts: Bool = true, context: Int = 256_000,
    efforts: [String] = ["none", "low", "high"], extra: [String: Any] = [:], can: [String: Any] = [:]
) -> [String: Any] {
    let abilities: [String: Any] = ["supportsVision": sees, "supportsFunctionCalling": acts, "supportsReasoning": true, "reasoningEffortOptions": efforts]
    let about: [String: Any] = [
        "name": name, "privacy": isPrivate ? "private" : "anonymized", "availableContextTokens": context, "offline": false, "capabilities": abilities.merging(can) { $1 },
    ]
    return ["id": id ?? name, "created": created, "model_spec": about.merging(extra) { $1 }]
}

private func models(_ all: [[String: Any]]) throws -> [CloudModel] { Venice.models(in: try JSONSerialization.data(withJSONObject: ["data": all])) }

private func model(levels: [String] = ["low", "high"], alwaysThinks: Bool = false, longest: Int? = nil) -> CloudModel {
    CloudModel(id: "some-model", name: "Some 1", levels: levels, alwaysThinks: alwaysThinks, marks: [.isPrivate], longest: longest)
}

private func parts(of list: String) -> [String] { list.split(separator: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }

private let december = """
    Abliterated Large Flash|P|2026-10-23;Abliterated Large Flash v2|P|2026-12-16;Arlen|P|2026-12-23;Claude Fable 5|A|2026-06-10;Claude Fable 5.1|A|2026-08-29;
    Claude Fable 5.2|A|2026-11-09;Claude Haiku 5.5|A|2026-10-07;Claude Opus 4.6|A|2026-02-05;Claude Opus 4.7|A|2026-04-16;Claude Opus 4.8|A|2026-05-28;
    Claude Opus 5|A|2026-07-23;Claude Opus 5 Fast|A|2026-07-23;Claude Opus 5.5|A|2026-09-18;Claude Opus 5.5 Fast|A|2026-09-26;Claude Opus 5.6|A|2026-12-19;
    Claude Sonnet 4.6|A|2026-02-17;Claude Sonnet 5|A|2026-06-29;Claude Sonnet 5.5|A|2026-09-26;Claude Sonnet 5.6|A|2026-12-19;DeepSeek V4.1 Flash (1214)|P|2026-12-14;
    DeepSeek V4.1 Flash 1017 Ultrafast|P|2026-10-23;DeepSeek V4.1 Flash 1017 Uncensored|P|2026-10-27;DeepSeek V4.1 Flash 1214 Unrestricted|P|2026-12-16;
    DeepSeek V4.1 Flash Uncensored|P|2026-10-23;Gemini 3 Flash Preview|A|2025-12-19;Gemini 3.1 Pro Preview|A|2026-02-19;Gemini 3.5 Flash|A|2026-05-22;
    Gemini 3.5 Flash-Lite|A|2026-07-09;Gemini 3.6 Flash|A|2026-07-09;Gemini 3.7 Flash|A|2026-08-14;Gemini 3.8 Flash|A|2026-09-02;Gemini 4 Argon|A|2026-10-13;
    Gemini 4 Carbon|A|2026-11-10;Gemini 4 Hydrogen|A|2026-11-14;Gemini 4 Neon|A|2026-11-19;Gemini Helium|A|2026-12-18;GLM 5.3 Flash|P|2026-08-21;
    GLM 5.3 Flash|T|2026-09-06;GLM 5.3 Flash Uncensored|P|2026-11-13;GLM 5.4|P|2026-11-23;GLM 5V Turbo|A|2026-04-01;Google Gemma 3 27B Instruct|P|2025-11-04;
    Google Gemma 4 26B A4B Instruct|P|2026-04-02;Google Gemma 4 31B Instruct|P|2026-04-03;GPT-5.4|A|2026-03-05;GPT-5.4 Mini|A|2026-03-27;GPT-5.4 Pro|A|2026-03-05;
    GPT-5.5|A|2026-04-23;GPT-5.5 Pro|A|2026-04-24;GPT-5.6 Luna|A|2026-07-09;GPT-5.6 Luna Pro|A|2026-07-09;GPT-5.6 Sol|A|2026-07-09;GPT-5.6 Sol Pro|A|2026-07-09;
    GPT-5.6 Terra|A|2026-07-09;GPT-5.6 Terra Pro|A|2026-07-09;GPT-6 Astra|A|2026-09-05;GPT-6 Astra Pro|A|2026-09-05;GPT-6 Luna|A|2026-09-22;GPT-6 Sol|A|2026-09-22;
    GPT-6.1 Sol|A|2026-09-29;GPT-6.1 Sol Ultrafast|A|2026-10-08;GPT-6.1 Terra|A|2026-10-26;GPT-6.2 Astra|A|2026-11-17;GPT-6.2 Astra Pro|A|2026-11-17;
    GPT-6.2 Sol|A|2026-11-17;GPT-6.2 Sol Pro|A|2026-11-17;GPT-6.3 Astra|A|2026-12-11;Grok 4.20|P|2026-03-12;Grok 4.3|P|2026-04-18;Grok 4.5|P|2026-07-07;
    Grok 4.6|P|2026-08-10;Grok 4.7|P|2026-09-16;Hy4|P|2026-11-25;Inkling 2 Mini|P|2026-11-24;Kimi K2.6|P|2026-04-20;Kimi K3|P|2026-07-16;Kimi K3 Fast|P|2026-08-03;
    Kimi K3.1 Pro|P|2026-10-23;Kimi K3.1 Pro|T|2026-11-17;Kimi K3.1 Pro Highspeed|A|2026-10-23;Kimi K3.2 Flash|A|2026-12-25;MiMo-V2.6-Flash|P|2026-09-28;
    MiniMax M3 Preview|P|2026-06-12;MiniMax M3.1 Flash|P|2026-10-18;MiniMax M4|A|2026-12-03;Mistral 5 Flash|A|2026-12-20;Mistral 5 Nano|A|2026-12-20;
    Mistral Small 3.2 24B Instruct|P|2026-01-15;Muse Glimmer 1.5|P|2026-12-20;Muse Spark Open|P|2026-10-15;Muse Wonder|A|2026-10-12;
    NVIDIA Nemotron 3.5 Super VL 120B|P|2026-10-16;Obliteratus Kimi K3.1 Pro|P|2026-12-09;Qwen 3.5 35B A3B|P|2026-02-25;Qwen 3.5 397B|A|2026-02-16;
    Qwen 3.6 27B|P|2026-04-24;Qwen 3.6 35B A3B (Beta)|P|2026-07-20;Qwen 3.6 Plus Uncensored|A|2026-04-06;Qwen 3.7 Max|A|2026-05-22;Qwen 3.7 Plus|A|2026-06-02;
    Qwen 3.8 27B (Beta)|P|2026-08-17;Qwen 3.8 27B|T|2026-09-06;Qwen 3.8 Flash|A|2026-09-10;Qwen 3.8 Max|A|2026-07-22;Qwen 4 35B A3B (Beta)|P|2026-12-04;
    Qwen 4 Max|P|2026-11-16;Qwen3 VL 235B|P|2026-01-16;Qwen3 VL 30B A3B|T|2026-03-18;Seed 2.1 Turbo|A|2026-06-28;Venice Role Play Uncensored|P|2026-02-20;
    Venice Uncensored 1.2|P|2026-04-01;
    """

private let newest = """
    Abliterated Large Flash v2 · Private · Uncensored;Arlen · Private;Claude Fable 5.2 · Anonymized;Claude Haiku 5.5 · Anonymized;Claude Opus 5.6 · Anonymized;
    Claude Sonnet 5.6 · Anonymized;DeepSeek V4.1 Flash (1214) · Private;DeepSeek V4.1 Flash 1017 Ultrafast · Private;
    DeepSeek V4.1 Flash 1017 Uncensored · Private · Uncensored;DeepSeek V4.1 Flash 1214 Unrestricted · Private · Uncensored;Gemini 4 Argon · Anonymized;
    Gemini 4 Carbon · Anonymized;Gemini 4 Hydrogen · Anonymized;Gemini 4 Neon · Anonymized;Gemini Helium · Anonymized;GLM 5.3 Flash · Private;GLM 5.3 Flash · TEE;
    GLM 5.3 Flash Uncensored · Private · Uncensored;GLM 5.4 · Private;GLM 5V Turbo · Anonymized;Google Gemma 4 26B A4B Instruct · Private;
    Google Gemma 4 31B Instruct · Private;GPT-6 Luna · Anonymized;GPT-6.1 Terra · Anonymized;GPT-6.2 Sol · Anonymized;GPT-6.2 Sol Pro · Anonymized;
    GPT-6.3 Astra · Anonymized;Grok 4.7 · Private;Hy4 · Private;Inkling 2 Mini · Private;Kimi K3 · Private;Kimi K3 Fast · Private;Kimi K3.1 Pro · Private;
    Kimi K3.1 Pro · TEE;Kimi K3.1 Pro Highspeed · Anonymized;Kimi K3.2 Flash · Anonymized;MiMo-V2.6-Flash · Private;MiniMax M4 · Anonymized;Mistral 5 Flash · Anonymized;
    Mistral 5 Nano · Anonymized;Muse Glimmer 1.5 · Private;Muse Spark Open · Private;Muse Wonder · Anonymized;NVIDIA Nemotron 3.5 Super VL 120B · Private;
    Obliteratus Kimi K3.1 Pro · Private · Uncensored;Qwen 4 35B A3B (Beta) · Private;Qwen 4 Max · Private;Seed 2.1 Turbo · Anonymized;
    Venice Role Play Uncensored · Private · Uncensored;Venice Uncensored 1.2 · Private · Uncensored;
    """

@Suite struct VeniceTests {
    @Test func onlyModelsThatSeeActAndStayAreOffered() throws {
        let all = [
            listed("Fits 1"), listed("Blind 1", sees: false), listed("Talker 1", acts: false), listed("Asleep 1", extra: ["offline": true]), listed("Short 1", context: 16_000),
            listed("Leaving 1", extra: ["deprecation": ["date": "2027-01-15", "autoRemap": true]]), ["id": "bare"],
        ]
        #expect(try models(all).map(\.name) == ["Fits 1"])
        #expect(Venice.models(in: Data("nothing".utf8)).isEmpty)
    }

    @Test func ofVenicesOwnListOnlyTheNewestStaysFromAToZ() throws {
        let day = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
        let all = try parts(of: december).map { line in
            let parts = line.split(separator: "|").map(String.init)
            return listed(parts[0], id: line, Int(try day.parse(parts[2]).timeIntervalSince1970), isPrivate: parts[1] != "A", can: ["supportsTeeAttestation": parts[1] == "T"])
        }
        #expect(all.count == 111 && all.count > parts(of: newest).count)
        #expect(try Set(models(all).map(\.title)) == Set(parts(of: newest)))
        #expect(try models(all).map(\.title) == models(all.reversed()).map(\.title))
        #expect(Venice.automatic(in: try models(all))?.name == "DeepSeek V4.1 Flash 1214 Unrestricted")
        let names = try models(all).map { $0.name.lowercased() }
        #expect(names.first == "abliterated large flash v2" && names.last == "venice uncensored 1.2" && zip(names, names.dropFirst()).allSatisfy { $0.0.prefix(1) <= $0.1.prefix(1) })
    }

    @Test func anOlderNumberStaysWhenItCameOutLater() throws {
        #expect(try models([listed("Muse Spark 2", 1), listed("Muse Glimmer 1.5", 2)]).map(\.name) == ["Muse Glimmer 1.5", "Muse Spark 2"])
        #expect(try models([listed("Muse Spark 2", 2), listed("Muse Glimmer 1.5", 1)]).map(\.name) == ["Muse Spark 2"])
        #expect(try models([listed("Grok 4.20", 1), listed("Grok 4.7", 2)]).map(\.name) == ["Grok 4.7"], "Its date says more than its number")
    }

    @Test func everyModelHasALabelFromVenice() throws {
        let sealed = ["supportsTeeAttestation": true]
        let all = [
            listed("GLM 5.3 Flash"), listed("GLM 5.3 Flash E2EE", id: "e2ee-glm", can: sealed), listed("GLM 5.3 Flash Uncensored"), listed("Qwen 4 27B", extra: ["uncensored": true]),
            listed("Obliteratus Kimi K3.1 Pro"), listed("Claude Opus 5.6", isPrivate: false), listed("Odd 1", isPrivate: false, can: sealed),
        ]
        #expect(try models(all).map(\.title) == [
            "Claude Opus 5.6 · Anonymized", "GLM 5.3 Flash · Private", "GLM 5.3 Flash · TEE", "GLM 5.3 Flash Uncensored · Private · Uncensored", "Obliteratus Kimi K3.1 Pro · Private · Uncensored",
            "Odd 1 · Anonymized", "Qwen 4 27B · Private · Uncensored",
        ])
    }

    @Test func automaticIsTheNewestUnrestrictedDeepSeekFlashThatKeepsNothing() throws {
        let plain = [listed("DeepSeek V4.1 Flash", 1), listed("DeepSeek V4.1 Flash (1214)", 2), listed("DeepSeek V4.1 Flash Uncensored", 3)]
        let flash = try models(plain + [listed("DeepSeek V4.1 Flash 1017 Unrestricted", 4), listed("DeepSeek V4.1 Flash 1214 Unrestricted", 5)])
        let others = try models([listed("Arlen", isPrivate: false), listed("DeepSeek V5 Flash Unrestricted", isPrivate: false), listed("Dark Uncensored"), listed("Grok 4.7")])
        #expect(Venice.automatic(in: flash)?.name == "DeepSeek V4.1 Flash 1214 Unrestricted")
        #expect(Venice.automatic(in: try models(plain))?.name == "DeepSeek V4.1 Flash (1214)", "Without it, the one it is made from")
        #expect(Venice.automatic(in: others)?.name == "Grok 4.7")
        #expect(Venice.automatic(in: []) == nil && Connection.Provider.claude.automatic(in: flash) == nil)
    }

    @Test func automaticFindsItsModelOnceAndThinksAtALevelItHas() async throws {
        let asked = Mutex<[String]>([]), list = try JSONSerialization.data(withJSONObject: ["data": [listed("DeepSeek V5 Flash", id: "flash-5", efforts: ["none", "high"])]])
        let session = FakeServer.session { request in
            let path = request.url?.lastPathComponent ?? "", sent = (try? JSONSerialization.jsonObject(with: SoftOpenAI.body(request))) as? [String: Any]
            asked.withLock { $0.append([path, sent?["model"] as? String, sent?["reasoning_effort"] as? String].compactMap(\.self).joined(separator: " ")) }
            return path == "models" ? .init(body: [list]) : .init(chunks: [chunk(#""content":"hi""#, #""stop""#)])
        }
        let brain = CompatibleBrain(.venice(nil), level: "low", events: EventStream(session: session), key: "automatic")
        for _ in 1...2 { #expect(await collect(brain).events == [.text("hi")]) }
        #expect(asked.withLock { $0 } == ["models", "completions flash-5 high", "completions flash-5 high"])
        let nobody = await collect(CompatibleBrain(.venice(nil), events: EventStream(session: session), key: nil))
        #expect(nobody.error == .notConnected)
    }

    @Test(arguments: [
        (["none", "low", "medium", "max"], true, ["low", "medium", "max"], false), (["max", "low"], true, ["low", "max"], true), ([], true, ["on"], false), ([], false, [], false),
    ])
    func thinkingIsWhatTheModelTakes(efforts: [String], reasons: Bool, levels: [String], alwaysThinks: Bool) throws {
        let found = try #require(models([listed("Some 1", efforts: efforts, extra: ["maxCompletionTokens": 9_000], can: ["supportsReasoning": reasons])]).first)
        #expect(found.levels == levels && found.alwaysThinks == alwaysThinks && found.longest == 9_000)
    }

    @Test func everyKindOfModelPassesTheTestOnAServerThatKeepsVenicesRules() async throws {
        let kinds: [(efforts: [String], reasons: Bool, longest: Int?)] = [
            (["none", "low", "medium", "high"], true, nil), (["low", "high"], true, 64_000), (["minimal", "low", "max"], true, 8_000), ([], true, 4_096), ([], false, 1_500), (["none", "high", "xhigh", "max"], true, 131_072),
        ]
        let list = try JSONSerialization.data(withJSONObject: ["data": kinds.enumerated().map { index, kind in
            listed("Kind\(["A", "B", "C", "D", "E", "F"][index]) 1", efforts: kind.efforts, extra: kind.longest.map { ["maxCompletionTokens": $0] } ?? [:], can: ["supportsReasoning": kind.reasons])
        }])
        let venice = SoftVenice(list), models = Venice.models(in: list)
        #expect(models.count == kinds.count)
        for model in models {
            for level in [nil] + model.levels.map(Optional.some) {
                let brain = venice.brain(model, level: level)
                try await LocalTrial.check(brain, typing: SoftVenice.word)
                try await brain.check()
                for input in try turns() { #expect(await collect(brain, input).error == nil, "\(model.name), \(level ?? "off")") }
            }
        }
        #expect(venice.refusals.isEmpty && venice.count > 100)
    }

    private func turns() throws -> [TurnInput] {
        let picture = TurnInput.Screenshot(jpeg: Data("jpeg".utf8)), text = Snapshot.turn("text Amy", on: "1 text field Message", results: [Snapshot.result(of: "press #1", "done")])
        let history: [TurnInput.Message] = [.init(.user, "text Amy", screenshot: picture), .init(.assistant, "say \"On it.\"\npress #1\nnonsense"), .init(.user, text), .init(.assistant, "nonsense"), .init(.user, "go on"), .init(.assistant, "say \"Done.\"")]
        var must = TurnInput(instructions: "fixed", history: history, text: "now", tools: .mac), aside = TurnInput(instructions: "fixed", text: "Was that for you?"), seeing = TurnInput(instructions: "fixed", text: "now", tools: .mac)
        (must.mustAnswer, aside.isAside, seeing.isSeeing) = (true, true, true)
        return [
            must, aside, seeing, TurnInput(instructions: "fixed", history: history, text: text, screenshot: picture, needsThinking: true, tools: .macAndShell),
            TurnInput(instructions: "fixed", history: history, text: "now", needsThinking: true),
        ]
    }

    @Test func theStandInIsStrict() async throws {
        let venice = SoftVenice(try JSONSerialization.data(withJSONObject: ["data": [listed("Kind 1", efforts: ["low"])]]))
        let wrong = CloudModel(id: "Kind 1", name: "Kind 1", levels: ["max"], alwaysThinks: false, marks: [])
        #expect(await collect(venice.brain(wrong)).error == .failed(status: 400, message: "it always thinks"))
        #expect(await collect(venice.brain(wrong, level: "max")).error == .failed(status: 400, message: "max isn’t one of its efforts"))
        #expect(await collect(venice.brain(CloudModel(id: "gone", name: "Gone 1", levels: [], alwaysThinks: false))).error == .failed(status: 400, message: "no such model"))
        #expect(await collect(venice.brain(wrong, key: "wrong")).error == .keyRejected)
    }

    @Test func theListNeedsAKeyAndSaysWhatWentWrong() async throws {
        let one = String(decoding: try JSONSerialization.data(withJSONObject: ["data": [listed("Fits 1")]]), as: UTF8.self)
        #expect(try await Venice.models(key: "test", events: events(one)).map(\.name) == ["Fits 1"])
        await #expect(throws: BrainError.notConnected) { try await Venice.models(key: nil, events: events(one)) }
        await #expect(throws: BrainError.keyRejected) { try await Venice.models(key: "test", events: events(#"{"error":"Authentication failed"}"#, status: 401)) }
        await #expect(throws: BrainError.noCredit) { try await Venice.models(key: "test", events: events(#"{"error":"Insufficient balance"}"#, status: 402)) }
    }

    @Test func veniceAddsNoWordsOfItsOwnAndThinksOnlyWhenAsked() {
        func sent(_ model: CloudModel, level: String? = nil, retry: Bool = false) -> [String?] {
            let body = CompatibleBrain(.venice(model), level: level, key: "test").body(TurnInput(instructions: "fixed", text: "now", needsThinking: retry))
            #expect((body["venice_parameters"] as? [String: Bool]) == ["include_venice_system_prompt": false] && body["max_tokens"] == nil && body["thinking"] == nil)
            return [(body["reasoning"] as? [String: Bool])?["enabled"].map(String.init), body["reasoning_effort"] as? String, (body["max_completion_tokens"] as? Int).map(String.init)]
        }
        let long = String(TurnInput.longestThinking), short = String(TurnInput.longestReply)
        #expect(sent(model()) == ["false", nil, short] && sent(model(), retry: true) == [nil, "low", long] && sent(model(), level: "high") == [nil, "high", long])
        #expect(sent(model(levels: ["on"])) == ["false", nil, short] && sent(model(levels: ["on"]), retry: true) == ["true", nil, long])
        #expect(sent(model(levels: [])) == [nil, nil, short] && sent(model(alwaysThinks: true)) == [nil, "low", long])
        #expect(sent(model(alwaysThinks: true, longest: 8_000)) == [nil, "low", "8000"])
    }

    @Test func aRoundThatMustAnswerUsesNoTool() {
        var input = TurnInput(instructions: "fixed", text: "now", tools: .mac)
        input.mustAnswer = true
        #expect(CompatibleBrain(.venice(model()), key: "test").body(input)["tool_choice"] as? String == "none")
    }

    @Test func gettingReadyAsksForSomethingOnlyAKeyOpens() async throws {
        let asked = Mutex<[String]>([])
        let session = FakeServer.session { request in
            asked.withLock { $0.append(request.url?.path() ?? "") }
            return .init(chunks: ["{}"])
        }
        try await CompatibleBrain(.venice(model()), events: EventStream(session: session), key: "test").prepare(instructions: "fixed", tools: nil)
        #expect(asked.withLock { $0 } == ["/api/v1/api_keys/rate_limits"])
    }

    @Test func aChosenModelStaysWithVenice() throws {
        let chosen = Connection(.venice, model: model(alwaysThinks: true))
        #expect(chosen.level == "low" && Connection(.venice).level == nil && Connection(.venice).levels == Venice.usualLevels)
        #expect(try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(chosen)) == chosen)
    }
}
