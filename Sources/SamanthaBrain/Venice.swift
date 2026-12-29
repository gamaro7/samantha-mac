import Foundation
import Synchronization

enum Venice {
    static let base = URL(string: "https://api.venice.ai/api/v1")!
    static let usual = "DeepSeek Flash Unrestricted", plain = "DeepSeek Flash", usualLevels = ["low", "high", "max"]
    private static let efforts = ["minimal", "low", "medium", "high", "xhigh", "max"]
    private static let kept = Mutex<[String: (model: CloudModel, at: Date)]>([:])

    static func models(key: String?, events: EventStream = EventStream()) async throws -> [CloudModel] {
        guard key != nil else { throw BrainError.notConnected }
        let asked = base.appending(path: "models").appending(queryItems: [URLQueryItem(name: "type", value: "text")])
        return models(in: try await events.check(EventStream.request(asked, nil, key: key), failure: CompatibleBrain.failure))
    }

    static func models(in listed: Data) -> [CloudModel] {
        let all = (try? JSONSerialization.jsonObject(with: listed) as? [String: Any])?["data"] as? [[String: Any]] ?? []
        var dates: [String: Double] = [:]
        let fitting = all.compactMap { listed -> CloudModel? in
            guard let model = model(in: listed) else { return nil }
            dates[model.id] = listed["created"] as? Double
            return model
        }
        func released(_ model: CloudModel) -> Double { dates[model.id] ?? 0 }
        let newest = CloudModel.newestOfEachKind(fitting) { old, new in released(old) == released(new) ? old.isBefore(new) : released(old) < released(new) }
        return CloudModel.withoutReplaced(newest, released: released).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func automatic(in models: [CloudModel]) -> CloudModel? {
        let kept = models.filter { $0.marks?.contains(.isPrivate) == true }
        return kept.first { $0.kind == usual } ?? kept.first { $0.kind == plain } ?? kept.first { $0.marks == [.isPrivate] }
    }

    static func automatic(key: String?, events: EventStream) async throws -> CloudModel {
        guard let key else { throw BrainError.notConnected }
        if let known = kept.withLock({ $0[key] }), known.at.timeIntervalSinceNow > -3_600 { return known.model }
        guard let found = automatic(in: try await models(key: key, events: events)) else { throw BrainError.unavailable }
        kept.withLock { $0[key] = (found, .now) }
        return found
    }

    private static func model(in listed: [String: Any]) -> CloudModel? {
        guard let id = listed["id"] as? String, let about = listed["model_spec"] as? [String: Any], let can = about["capabilities"] as? [String: Any] else { return nil }
        func has(_ name: String, in fields: [String: Any]) -> Bool { fields[name] as? Bool == true }
        guard has("supportsVision", in: can), has("supportsFunctionCalling", in: can), !has("offline", in: about), about["deprecation"] == nil,
            about["availableContextTokens"] as? Int ?? 0 >= LocalModel.leastContext
        else { return nil }

        let name = (about["name"] as? String ?? id).replacing(" E2EE", with: ""), offered = can["reasoningEffortOptions"] as? [String] ?? [], levels = efforts.filter(offered.contains)
        let privacy: CloudModel.Mark = about["privacy"] as? String != "private" ? .isAnonymized : has("supportsTeeAttestation", in: can) || has("supportsE2EE", in: can) ? .isSealed : .isPrivate
        let isUncensored = has("uncensored", in: about) || name.contains(/uncensored|unrestricted|abliterat|obliterat|heretic/.ignoresCase())
        return CloudModel(
            id: id, name: name, levels: levels.isEmpty && has("supportsReasoning", in: can) ? [LocalModel.on] : levels, alwaysThinks: !levels.isEmpty && !offered.contains("none"),
            marks: [privacy] + (isUncensored ? [.isUncensored] : []), longest: about["maxCompletionTokens"] as? Int)
    }
}
