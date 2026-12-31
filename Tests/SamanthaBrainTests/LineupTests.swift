import Foundation
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private let released = """
    gpt-5.4-mini 2026-03-17;gpt-5.5-pro 2026-04-23;gpt-5.5 2026-04-23;gpt-5.6 2026-07-09;gpt-5.6-luna 2026-07-09;gpt-5.6-sol 2026-07-09;gpt-5.6-terra 2026-07-09;gpt-image-2 2026-04-21;
    gpt-6-astra 2026-09-04;gpt-6-sol 2026-09-22;gpt-6-luna 2026-09-22;gpt-6.1-sol 2026-09-29;gpt-6.1-terra 2026-10-26;gpt-6.2-astra 2026-11-17;gpt-6.2-sol 2026-11-17;
    gpt-6.2-sol-healthcare 2026-11-24;gpt-6.3-astra 2026-12-11;gpt-6.3-astra-healthcare 2026-12-11;gpt-6-luna-2026-09-22 2026-09-22;text-embedding-3-large 2024-01-25;
    claude-haiku-4-5-20251001 2025-10-15;claude-opus-4-6 2026-02-04;claude-sonnet-4-6 2026-02-17;claude-opus-4-7 2026-04-14;claude-opus-4-8 2026-05-28;claude-fable-5 2026-06-07;
    claude-sonnet-5 2026-06-29;claude-opus-5 2026-07-24;claude-fable-5-1 2026-09-01;claude-opus-5-5 2026-09-22;claude-sonnet-5-5 2026-09-28;claude-haiku-5-5 2026-10-07;
    claude-fable-5-2 2026-11-09;claude-opus-5-6 2026-12-21;claude-sonnet-5-6 2026-12-21
    """.split(separator: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").map(String.init) }

private func ids(_ maker: String, by day: String) -> [String] { released.filter { $0[0].hasPrefix(maker) && $0[1] <= day }.map { $0[0] } }

private func claude(_ ids: [String], thinkingOff: String? = nil) -> Offered {
    ClaudeBrain.newest(ids.map { CloudModel(id: $0, name: ClaudeBrain.name(of: $0), levels: ClaudeBrain.levels, alwaysThinks: thinkingOff == nil, thinkingOff: thinkingOff) })
}

private func openAI(_ ids: [String]) -> Offered { OpenAIBrain.offered(ids, knowing: []) }

@Suite struct LineupTests {
    @Test(arguments: [
        ("2026-07-09", "GPT-5.6 Luna, GPT-5.6 Terra, GPT-5.6 Sol, GPT-5.4 Mini, GPT-5.5 Pro", "Haiku 4.5, Sonnet 5, Opus 4.8, Fable 5"),
        ("2026-09-04", "GPT-5.6 Luna, GPT-5.6 Terra, GPT-5.6 Sol, GPT-6 Astra", "Haiku 4.5, Sonnet 5, Opus 5, Fable 5.1"),
        ("2026-09-28", "GPT-6 Luna, GPT-5.6 Terra, GPT-6 Sol, GPT-6 Astra", "Haiku 4.5, Sonnet 5.5, Opus 5.5, Fable 5.1"),
        ("2026-11-20", "GPT-6 Luna, GPT-6.1 Terra, GPT-6.2 Sol, GPT-6.2 Astra", "Haiku 5.5, Sonnet 5.5, Opus 5.5, Fable 5.2"),
        ("2026-12-30", "GPT-6 Luna, GPT-6.1 Terra, GPT-6.2 Sol, GPT-6.3 Astra", "Haiku 5.5, Sonnet 5.6, Opus 5.6, Fable 5.2"),
    ])
    func onEveryDayTheListAndAutomaticHaveTheNewest(day: String, gpt: String, claudes: String) async {
        let openAI = openAI(ids("gpt", by: day)), claude = claude(ids("claude", by: day))
        #expect(openAI.newest.map(\.name).joined(separator: ", ") == gpt && claude.newest.map(\.name).joined(separator: ", ") == claudes)
        for (provider, offered) in [(Connection.Provider.openAI, openAI), (.claude, claude)] {
            let lineup = await Connection(provider).following(offered, from: provider.start!) { $0.model }
            #expect(lineup.quick == offered.newest[0] && lineup.thinking == offered.newest[1] && lineup.hardest == offered.newest[provider == .claude ? 2 : 1])
        }
    }

    @Test func aNewGenerationArrivesOneKindAtATime() async {
        let before = ids("gpt", by: "2026-12-30") + ["gpt-7-astra", "gpt-7-nova"], both = openAI(before + ["gpt-7-luna"])
        #expect(openAI(before).newest.map(\.name) == ["GPT-6 Luna", "GPT-6.1 Terra", "GPT-6.2 Sol", "GPT-7 Astra", "GPT-7 Nova"])
        let lineup = await Connection(.openAI).following(both, from: OpenAIBrain.start) { $0.model }
        #expect(lineup.names == "GPT-7 Luna, and GPT-6.1 Terra when thinking")
        #expect(both.newest.map(\.alwaysThinks) == [false, false, true, true, true], "What a kind can do is known from the one before, and a new kind is asked to think")
    }

    @Test func aNewerModelIsTriedOnceTheWayItIsUsedAndKeptOnlyIfItPasses() async {
        let offered = claude(["claude-haiku-6", "claude-sonnet-6", "claude-opus-6"], thinkingOff: "disabled")
        var tried: [String] = []
        let lineup = await Connection(.claude, level: "high").following(Offered(newest: offered.newest, all: offered.all + ClaudeBrain.start.all), from: ClaudeBrain.start) { trial in
            tried.append("\(trial.model?.name ?? "") \(trial.level ?? "off")")
            return trial.model?.name == "Opus 6" ? nil : trial.model
        }
        #expect(tried == ["Haiku 6 off", "Sonnet 6 high", "Opus 6 high"])
        #expect([lineup.quick, lineup.thinking, lineup.hardest].map(\.name) == ["Haiku 6", "Sonnet 6", "Opus 5.6"])

        tried = []
        let terra = await Connection(.openAI).following(openAI(["gpt-6-luna", "gpt-7-terra"]), from: OpenAIBrain.start) { trial in
            tried.append("\(trial.model?.name ?? "") \(trial.level ?? "off")")
            return trial.model
        }
        #expect(tried == ["GPT-7 Terra low"] && terra.hardest.name == "GPT-7 Terra", "It does two jobs, and one test is enough")
    }

    @Test func nothingIsAskedWhileTheNewestIsInUseOrTheListIsEmpty() async {
        for (provider, offered) in [(Connection.Provider.claude, claude(ids("claude", by: "2026-12-30"))), (.openAI, openAI(ids("gpt", by: "2026-12-30"))), (.claude, Offered()), (.venice, Offered())] {
            let lineup = await Connection(provider).following(offered, from: provider.start!) { trial in
                Issue.record("It tried \(trial.model?.name ?? "nothing")")
                return nil
            }
            #expect(lineup.all.map(\.id) == provider.start?.all.map(\.id))
        }
    }

    @Test func aModelThatIsNoLongerOfferedIsLeftEvenForOneThatFailedNow() async {
        let gone = await Connection(.claude).following(claude(["claude-haiku-6"]), from: ClaudeBrain.start) { _ in nil }
        #expect(gone.quick.name == "Haiku 6" && gone.thinking == ClaudeBrain.start.thinking)
        let old = Venice.start.quick, shared = CloudModel(id: old.id, name: old.name, levels: old.levels, alwaysThinks: false, marks: [.isAnonymized, .isUncensored])
        let new = CloudModel(id: "new", name: "DeepSeek V4.1 Flash", levels: ["low"], alwaysThinks: false, marks: [.isPrivate])
        #expect(await Connection(.venice).following(Offered(newest: [shared, new], all: [shared, new]), from: Venice.start) { _ in nil } == Lineup(new), "It isn't private any more")
        #expect(await Connection(.venice).following(Offered(newest: [old, new], all: [old, new]), from: Venice.start) { _ in nil } == Venice.start)
    }

    @Test func whereOneModelDoesEverythingItHasToPassWithThinkingOnAndOff() async {
        let old = Venice.start.quick, new = CloudModel(id: "new", name: "DeepSeek V5 Flash Unrestricted", levels: ["low", "high"], alwaysThinks: false, marks: [.isPrivate, .isUncensored]), both = Offered(newest: [new], all: [old, new])
        for failing in [nil, "low"] { #expect(await Connection(.venice).following(both, from: Venice.start) { $0.level == failing ? nil : $0.model } == Venice.start) }
        #expect(await Connection(.venice).following(both, from: Venice.start) { $0.model } == Lineup(new))
    }

    @Test func aQuickModelThatAlwaysThinksIsGivenItsLowestLevel() {
        func model(_ name: String, _ levels: [String], alwaysThinks: Bool = false) -> CloudModel { CloudModel(id: name, name: name, levels: levels, alwaysThinks: alwaysThinks) }
        let lineup = Lineup(quick: model("Haiku 7", ["low", "max"], alwaysThinks: true), thinking: model("Sonnet 7", ["low", "xhigh"]), hardest: model("Opus 7", ["low", "high"]))
        func sent(_ chosen: String?, retry: Bool = false) -> [String?] {
            let choice = lineup.choice(TurnInput(instructions: "fixed", text: "now", needsThinking: retry), chosen: chosen)
            return [choice.model.name, choice.level]
        }
        #expect(sent(nil) == ["Haiku 7", "low"] && sent(nil, retry: true) == ["Sonnet 7", "low"] && sent("xhigh") == ["Sonnet 7", "xhigh"])
        #expect(sent("xhigh", retry: true) == ["Opus 7", "high"], "Its highest, where it doesn't have the chosen one")
        #expect(Connection(.claude, lineup: lineup).alwaysThinks && Connection(.claude, lineup: lineup).levels == ["low", "xhigh"])
    }

    @Test func onlyAnAIThatThinksWithAnotherModelHasAStrongerOne() {
        let chosen = Connection(.claude, model: ClaudeBrain.start.quick)
        #expect(Connection(.claude).brain(key: "key").hasAStrongerModel && Connection(.claudePlan).brain(key: nil).hasAStrongerModel && Connection(.openAI).brain(key: "key").hasAStrongerModel)
        #expect(!chosen.brain(key: "key").hasAStrongerModel && !Connection(.deepSeek).brain(key: "key").hasAStrongerModel && !Connection(.venice).brain(key: "key").hasAStrongerModel)
        #expect(CurrentBrain(Connection(.claude).brain(key: "key")).hasAStrongerModel)
    }

    @Test func aFollowedLineupStaysWithItsAIAndAnOldChoiceStaysChosen() throws {
        let old = CloudModel(id: "claude-sonnet-5-5", name: "Sonnet 5.5", levels: ["low", "high"], alwaysThinks: false), lineup = Lineup(old)
        let connection = Connection(.claude, model: old, lineup: ClaudeBrain.start)
        #expect(try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(connection)) == connection && connection.thinking("high").lineup == ClaudeBrain.start)
        #expect(connection.levels == ["low", "high"] && connection.automatic == ClaudeBrain.start && Connection(.deepSeek, lineup: lineup).lineup == nil)
        let before = Data(#"{"provider":"claude","model":{"id":"claude-sonnet-5-5","name":"Sonnet 5.5","levels":["low","high"],"alwaysThinks":false}}"#.utf8)
        let brain = try #require(try JSONDecoder().decode(Connection.self, from: before).brain(key: "test") as? ClaudeBrain), body = brain.body(TurnInput(instructions: "fixed", text: "now"))
        #expect(body["model"] as? String == "claude-sonnet-5-5" && (body["thinking"] as? [String: Any])?["type"] as? String == "between_tools", "Saved by 1.14.3")
    }
}
