import Foundation
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private let quick = TurnInput(instructions: "fixed", text: "now"), hard = TurnInput(instructions: "fixed", text: "now", needsThinking: true)

private func model(_ id: String, alwaysThinks: Bool = true) -> CloudModel { CloudModel(id: id, name: ClaudeBrain.name(of: id), levels: ClaudeBrain.levels, alwaysThinks: alwaysThinks) }

@Suite struct CloudModelTests {
    @Test func claudesModelsAreTheNewestOfEachKindThatCanSeeAndThink() async throws {
        func listed(_ id: String, sees: Bool = true, levels: [String] = ["low", "max"]) -> String {
            let effort = levels.map { #""\#($0)":{"supported":true}"# }.joined(separator: ",")
            return #"{"id":"\#(id)","capabilities":{"image_input":{"supported":\#(sees)},"effort":{\#(effort)},"thinking":{"types":{"adaptive":{"supported":\#(!levels.isEmpty)}}}}}"#
        }
        let all = [
            listed("claude-fable-5-2"), listed("claude-opus-5-5"), listed("claude-opus-5-6"), listed("claude-opus-4-8"), listed("claude-sonnet-5-5"), listed("claude-sonnet-5-6"), listed("claude-haiku-4-5-20251001", levels: []),
            listed("claude-haiku-5-5"), listed("claude-blind-6", sees: false),
        ]
        let models = try await ClaudeBrain(events: events(#"{"data":[\#(all.joined(separator: ","))]}"#), key: "test").models()
        #expect(models.map(\.name) == ["Haiku 5.5", "Sonnet 5.6", "Opus 5.6", "Fable 5.2"] && models.map(\.alwaysThinks) == [false, true, true, true])
        #expect(models.allSatisfy { $0.levels == ["low", "max"] })
        await #expect(throws: BrainError.keyRejected) { try await ClaudeBrain(events: events("{}", status: 401), key: "test").models() }
        await #expect(throws: BrainError.notConnected) { try await ClaudeBrain(events: events("{}"), key: nil).models() }
    }

    @Test(arguments: [("claude-haiku-5-5", "Haiku 5.5"), ("claude-haiku-4-5-20251001", "Haiku 4.5"), ("claude-opus-5", "Opus 5"), ("claude-fable-5-2", "Fable 5.2")])
    func aClaudeModelIsNamedByItsKindAndVersion(id: String, name: String) {
        #expect(ClaudeBrain.name(of: id) == name)
    }

    @Test(arguments: [
        (nil, ["low", "high", "max"], "high"), ("low", ["low", "high", "max"], "high"), ("max", ["low", "high", "max"], "max"),
        (nil, ["low", "medium"], "medium"), (nil, ["on"], "on"), (nil, [], nil),
    ] as [(String?, [String], String?)])
    func thinkingHardIsHighWhateverIsChosenUnlessThatIsMore(chosen: String?, levels: [String], level: String?) {
        var input = quick
        input.thinksHard = true
        #expect(input.level(chosen: chosen, of: levels) == level)
        input.isAside = true
        #expect(input.level(chosen: chosen, of: levels) == level)
    }

    @Test func everyAIThinksAtHighWhenItThinksHard() {
        var input = quick
        input.thinksHard = true
        let claude = ClaudeBrain(level: "low", model: nil, key: nil).body(input), openAI = OpenAIBrain(events: events("{}"), access: .key("test")).body(input)
        let deepSeek = CompatibleBrain(.deepSeek, key: "test").body(input)
        #expect(claude["model"] as? String == ClaudeBrain.sonnet && (claude["output_config"] as? [String: Any])?["effort"] as? String == "high")
        #expect(openAI["model"] as? String == OpenAIBrain.thinking && (openAI["reasoning"] as? [String: Any])?["effort"] as? String == "high")
        #expect(deepSeek["reasoning_effort"] as? String == "high" && (deepSeek["thinking"] as? [String: Any])?["type"] as? String == "enabled")
    }

    @Test func aChosenClaudeModelDoesEverything() {
        func sent(_ model: CloudModel?, _ input: TurnInput, level: String? = nil) -> [String] {
            let body = ClaudeBrain(level: level, model: model, key: nil).body(input)
            let thinking = (body["thinking"] as? [String: Any])?["type"] as? String, effort = (body["output_config"] as? [String: Any])?["effort"] as? String
            return [body["model"] as? String, thinking, effort, body["fallbacks"] as? String ?? "none"].map { $0 ?? "?" }
        }
        let opus = model("claude-opus-5-6"), haiku = model(ClaudeBrain.haiku, alwaysThinks: false), sonnet = model("claude-sonnet-5-5", alwaysThinks: false)
        #expect(sent(nil, quick) == [ClaudeBrain.haiku, "disabled", "low", "none"] && sent(nil, hard) == [ClaudeBrain.sonnet, "adaptive", "low", "default"])
        #expect(sent(opus, quick) == ["claude-opus-5-6", "adaptive", "low", "default"] && sent(opus, hard, level: "high") == ["claude-opus-5-6", "adaptive", "high", "default"])
        #expect(sent(haiku, quick) == [ClaudeBrain.haiku, "disabled", "low", "none"] && sent(haiku, hard) == [ClaudeBrain.haiku, "adaptive", "low", "none"])
        #expect(sent(sonnet, quick) == ["claude-sonnet-5-5", "between_tools", "low", "none"] && sent(sonnet, hard) == ["claude-sonnet-5-5", "adaptive", "low", "default"])
    }

    @Test func openAIOffersOnlyTheModelsSheKnowsThatTheKeyHas() async throws {
        let listed = #"{"data":[{"id":"gpt-6.2-sol"},{"id":"gpt-6-luna"},{"id":"gpt-7-new"},{"id":"text-embedding"}]}"#
        #expect(try await OpenAIBrain(events: events(listed), access: .key("test")).models().map(\.name) == ["GPT-6 Luna", "GPT-6.2 Sol"])
        func sent(_ model: CloudModel?, _ input: TurnInput) -> [String?] {
            let body = OpenAIBrain(model: model, events: events("{}"), access: .key("test")).body(input)
            return [body["model"] as? String, (body["reasoning"] as? [String: Any])?["effort"] as? String]
        }
        let luna = OpenAIBrain.models[0], sol = OpenAIBrain.models[2]
        #expect(sent(nil, quick) == [OpenAIBrain.quick, "none"] && sent(nil, hard) == [OpenAIBrain.thinking, "low"])
        #expect(sent(luna, quick) == ["gpt-6-luna", "none"] && sent(luna, hard) == ["gpt-6-luna", "low"])
        #expect(sent(sol, quick) == ["gpt-6.2-sol", "low"] && sent(sol, hard) == ["gpt-6.2-sol", "low"])
    }

    @Test func aModelThatAlwaysThinksStartsAtItsLowestLevelAndLeavesNoneBehind() throws {
        let opus = model("claude-opus-5-6"), connection = Connection(.claude, model: opus)
        #expect(connection.level == "low" && connection.chosen == nil && Connection(.claude, level: "high", model: opus).level == "high")
        #expect(Connection(.claude, level: connection.chosen).level == nil)
        #expect(try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(connection)) == connection)
        #expect(Connection(.deepSeek, model: opus).model == nil && Connection(.local, model: opus).model == nil)
    }
}
