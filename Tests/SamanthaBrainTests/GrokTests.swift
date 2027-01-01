import Foundation
import SamanthaTesting
import Synchronization
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private func listed(_ id: String, sees: Bool = true, _ efforts: String...) -> String {
    #"{"id":"\#(id)","input_modalities":["text"\#(sees ? #","image""# : "")],"capabilities":{"reasoning_effort":[\#(efforts.map { "\"\($0)\"" }.joined(separator: ","))]}}"#
}
private func offered(_ models: String...) -> Offered { Grok.offered(in: Data(#"{"models":[\#(models.joined(separator: ","))]}"#.utf8)) }
private func grok(_ reply: FakeServer.Reply, asked: @escaping @Sendable (URLRequest) -> Void = { _ in }) -> OpenAIBrain {
    OpenAIBrain(events: EventStream(session: FakeServer.session { asked($0); return reply }), access: .grok("test"))
}

@Suite struct GrokTests {
    @Test func theNewestComesFirstAndOnlyModelsThatSeeAndThink() {
        let all = offered(
            listed("grok-4.20", "low", "high"), listed("grok-4.7", "low", "medium", "high", "xhigh"), listed("grok-5-beta", "low", "high"), listed("grok-4.8", sees: false, "low"), listed("grok-4.9"),
            listed("grok-4.7-0309", "low"), listed("grok-imagine-2", "low"), listed("grok-4.5", "none", "low"))
        #expect(all.newest.map(\.name) == ["Grok 5 Beta", "Grok 4.7", "Grok 4.5", "Grok 4.20"], "4.20 came out before 4.5")
        #expect(all.newest.map(\.alwaysThinks) == [true, true, false, true] && all.newest[1] == Grok.start.quick)
        #expect(offered(listed("grok-5-beta", "low"), listed("grok-5", "low")).newest.map(\.name) == ["Grok 5", "Grok 5 Beta"])
    }

    @Test func automaticMovesToTheNewestThatPasses() async {
        let now = offered(listed("grok-4.7", "low", "high"), listed("grok-5", "low", "high"))
        for provider in [Connection.Provider.grok, .grokPlan] {
            #expect(await Connection(provider).following(now, from: Grok.start) { $0.model }.names == "Grok 5")
            #expect(await Connection(provider).following(now, from: Grok.start) { _ in nil }.names == "Grok 4.7")
        }
    }

    @Test func aRequestGoesToXAIWithWhatItTakes() async throws {
        let seen = Mutex<[String]>([]), done = #"{"type":"response.completed","response":{"status":"completed","usage":{"input_tokens":9,"output_tokens":2}}}"#
        let thought = #"{"encrypted_content":"ZW5j","id":"rs_1","summary":[],"type":"reasoning"}"#
        let brain = grok(.init(chunks: [#"data: {"type":"response.output_item.done","item":\#(thought)}"# + "\n\n", "data: \(done)\n\n"])) { request in seen.withLock { $0.append("\(request.url!) \(request.value(forHTTPHeaderField: "Authorization") ?? "")") } }
        #expect(await collect(brain).events == [.thought(.grok(thought)), .usage(Usage(input: 9, cachedInput: 0, output: 2))])
        try await brain.prepare(instructions: "", tools: nil)
        #expect(seen.withLock { $0 } == ["https://api.grok.com/v1/responses Bearer test", "https://api.grok.com/v1/language-models Bearer test"])

        let body = brain.body(actingInput), input = try #require(body["input"] as? [[String: Any]])
        #expect(body["model"] as? String == Grok.start.quick.id && body["reasoning"] as? [String: String] == ["effort": "low"] && body["store"] as? Bool == false)
        #expect(body["include"] as? [String] == ["reasoning.encrypted_content"] && input.first?["role"] as? String == "system" && body["tools"] != nil)
        #expect(OpenAIBrain(access: .key(nil)).body(actingInput)["include"] == nil)
    }

    @Test func refusedRequestsAreNamed() async {
        for (status, message, error) in [
            (400, "Incorrect API key provided. You can obtain an API key from https://console.x.ai.", .keyRejected), (400, "Bad", .failed(status: 400, message: "Bad")), (401, "", .keyRejected),
            (403, "Your team has used all its credits", .noCredit), (403, "No permission", .keyRejected), (429, "reached its monthly spending limit", .noCredit), (429, "Too many requests", .limitReached(retryAfter: nil)),
            (500, "", .unavailable),
        ] as [(Int, String, BrainError)] {
            #expect(await collect(grok(.init(status: status, chunks: [#"{"code":"c","error":"\#(message)"}"#]))).error == error, "\(status) \(message)")
        }
        #expect(await collect(OpenAIBrain(access: .grok(nil))).error == .notConnected)
    }
}
