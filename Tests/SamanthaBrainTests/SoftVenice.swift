import Foundation
import SamanthaTesting
import Synchronization
@testable import SamanthaBrain

final class SoftVenice: Sendable {
    private static let fields: Set = [
        "model", "messages", "stream", "stream_options", "max_completion_tokens", "temperature", "reasoning", "reasoning_effort", "tools", "tool_choice", "venice_parameters",
    ]
    static let word = "PELICAN"

    private let list: Data, refused = Mutex<[String]>([]), asked = Mutex(0)

    init(_ list: Data) { self.list = list }

    var refusals: [String] { refused.withLock { $0 } }
    var count: Int { asked.withLock { $0 } }

    func brain(_ model: CloudModel?, level: String? = nil, key: String = "right") -> CompatibleBrain {
        CompatibleBrain(.venice(model), level: level, events: EventStream(session: FakeServer.session { [self] in reply(to: $0) }), key: key)
    }

    private func reply(to request: URLRequest) -> FakeServer.Reply {
        guard request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer right") == true else { return .init(status: 401, chunks: [#"{"error":"Authentication failed"}"#]) }
        switch request.url?.path() {
        case "/api/v1/models": return .init(body: [list])
        case "/api/v1/api_keys/rate_limits": return .init(chunks: [#"{"data":{"accessPermitted":true}}"#])
        case "/api/v1/chat/completions":
            asked.withLock { $0 += 1 }
            let sent = (try? JSONSerialization.jsonObject(with: SoftOpenAI.body(request))) as? [String: Any] ?? [:]
            guard let problem = problem(in: sent) else { return Self.answer(to: sent) }
            refused.withLock { $0.append(problem) }
            return .init(status: 400, chunks: [#"{"error":"\#(problem)"}"#])
        default: return .init(status: 404, chunks: [#"{"error":"Not found"}"#])
        }
    }

    private static func answer(to sent: [String: Any]) -> FakeServer.Reply {
        func calling(_ tool: String, _ arguments: String) -> FakeServer.Reply {
            .init(chunks: [
                chunk(#""reasoning_content":"hm""#), chunk(#""tool_calls":[{"index":0,"id":"c1","type":"function","function":{"name":"\#(tool)","arguments":"\#(arguments)"}}]"#),
                chunk("", #""tool_calls""#, usage: #"{"prompt_tokens":7000,"completion_tokens":9,"prompt_tokens_details":{"cached_tokens":0}}"#), "data: [DONE]\n\n",
            ])
        }
        let answers = (sent["messages"] as? [[String: Any]] ?? []).filter { $0["role"] as? String == "tool" }.count
        if sent["tools"] != nil, sent["tool_choice"] == nil, answers == 0 { return calling("find", #"{\"words\":\"search\"}"#) }
        if sent["tools"] != nil, sent["tool_choice"] == nil, answers == 1 { return calling("type", #"{\"control\":1,\"text\":\"\#(word)\"}"#) }
        return .init(chunks: [chunk(#""content":"Done.""#), chunk("", #""stop""#), "data: [DONE]\n\n"])
    }

    private func problem(in sent: [String: Any]) -> String? {
        let all = ((try? JSONSerialization.jsonObject(with: list)) as? [String: Any])?["data"] as? [[String: Any]] ?? []
        guard let about = all.first(where: { $0["id"] as? String == sent["model"] as? String })?["model_spec"] as? [String: Any], let can = about["capabilities"] as? [String: Any] else { return "no such model" }
        let efforts = can["reasoningEffortOptions"] as? [String] ?? [], reasoning = sent["reasoning"] as? [String: Any], extra = (sent["venice_parameters"] as? [String: Any])
        if let unknown = Set(sent.keys).subtracting(Self.fields).first { return "unknown field \(unknown)" }
        if extra?["include_venice_system_prompt"] as? Bool != false { return "Venice adds its own words" }
        if sent["stream"] as? Bool != true || (sent["stream_options"] as? [String: Bool]) != ["include_usage": true] { return "stream" }
        if !(1...(about["maxCompletionTokens"] as? Int ?? .max)).contains(sent["max_completion_tokens"] as? Int ?? 0) { return "max_completion_tokens" }
        if let warmth = sent["temperature"], (warmth as? Double).map({ (0...2).contains($0) }) != true { return "temperature" }
        if let effort = sent["reasoning_effort"] as? String, !efforts.contains(effort) { return "\(effort) isn’t one of its efforts" }
        if let reasoning, can["supportsReasoning"] as? Bool != true || Set(reasoning.keys) != ["enabled"] || !(reasoning["enabled"] is Bool) { return "reasoning" }
        if reasoning?["enabled"] as? Bool != true, sent["reasoning_effort"] == nil, !efforts.isEmpty, !efforts.contains("none") { return "it always thinks" }
        if let choice = sent["tool_choice"], choice as? String != "none" { return "tool_choice" }
        for tool in sent["tools"] as? [[String: Any]] ?? [] {
            let function = tool["function"] as? [String: Any]
            guard tool["type"] as? String == "function", function?["name"] is String, function?["description"] is String, function?["parameters"] is [String: Any] else { return "tools" }
        }
        return Self.problem(in: sent["messages"] as? [[String: Any]] ?? [])
    }

    private static func problem(in messages: [[String: Any]]) -> String? {
        var open: Set<String> = []
        guard messages.first?["role"] as? String == "system", messages.last?["role"] as? String == "user" else { return "no question" }
        for message in messages {
            let role = message["role"] as? String, content = message["content"], words = content as? String
            if role != "tool", !open.isEmpty { return "a tool call without its answer" }
            switch role {
            case "system": if words?.isEmpty != false { return "system" }
            case "user": if words?.isEmpty != false, !(content as? [[String: Any]] ?? []).contains(where: { $0["type"] as? String == "text" }) || (content as? [[String: Any]])?.allSatisfy(isPart) != true { return "user" }
            case "assistant":
                let calls = message["tool_calls"] as? [[String: Any]] ?? []
                if words?.isEmpty != false, calls.isEmpty { return "assistant with neither words nor calls" }
                for call in calls {
                    let function = call["function"] as? [String: Any], given = (function?["arguments"] as? String).map { Data($0.utf8) }
                    guard call["type"] as? String == "function", let id = call["id"] as? String, function?["name"] is String, let given, (try? JSONSerialization.jsonObject(with: given)) is [String: Any] else { return "tool_calls" }
                    open.insert(id)
                }
            case "tool": if words == nil || open.remove(message["tool_call_id"] as? String ?? "") == nil { return "an answer to no call" }
            default: return "role"
            }
        }
        return nil
    }

    private static func isPart(_ part: [String: Any]) -> Bool {
        if part["type"] as? String == "text" { return (part["text"] as? String)?.isEmpty == false }
        let picture = part["image_url"] as? [String: Any]
        return part["type"] as? String == "image_url" && (picture?["url"] as? String)?.hasPrefix("data:image/jpeg;base64,") == true && ["auto", "low", "high", "original"].contains(picture?["detail"] as? String)
    }
}
