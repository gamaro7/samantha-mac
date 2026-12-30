import Foundation

enum Venice {
    static let base = URL(string: "https://api.venice.ai/api/v1")!
    static let start = Lineup(CloudModel(id: "deepseek-v4-1-flash-1214-unrestricted", name: "DeepSeek V4.1 Flash 1214 Unrestricted", levels: ["low", "high", "max"], alwaysThinks: false, marks: [.isPrivate, .isUncensored]))
    private static let plain = "DeepSeek Flash"
    private static let efforts = ["minimal", "low", "medium", "high", "xhigh", "max"]

    static func offered(key: String?, events: EventStream = EventStream()) async throws -> Offered {
        guard key != nil else { throw BrainError.notConnected }
        let asked = base.appending(path: "models").appending(queryItems: [URLQueryItem(name: "type", value: "text")])
        return offered(in: try await events.check(EventStream.request(asked, nil, key: key), failure: CompatibleBrain.failure))
    }

    static func offered(in listed: Data) -> Offered {
        var dates: [String: Double] = [:]
        let fitting = CloudModel.fields(in: listed).compactMap { listed -> CloudModel? in
            guard let model = model(in: listed) else { return nil }
            dates[model.id] = listed["created"] as? Double
            return model
        }
        func released(_ model: CloudModel) -> Double { dates[model.id] ?? 0 }
        let newest = CloudModel.newestOfEachKind(fitting) { old, new in released(old) == released(new) ? old.isBefore(new) : released(old) < released(new) }
        return Offered(newest: CloudModel.withoutReplaced(newest, released: released).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }, all: fitting)
    }

    static func automatic(in models: [CloudModel]) -> CloudModel? {
        let kept = models.filter { $0.marks?.contains(.isPrivate) == true }
        return kept.first { $0.kind == start.quick.kind } ?? kept.first { $0.kind == plain } ?? kept.first { $0.marks == [.isPrivate] }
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
