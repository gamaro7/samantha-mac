import Foundation

enum Grok {
    static let base = URL(string: "https://api.grok.com/v1")!
    static let start = Lineup(CloudModel(id: "grok-4.7", name: "Grok 4.7", levels: ["low", "medium", "high", "xhigh"], alwaysThinks: true))

    private static var named: Regex<(Substring, Substring, Substring?)> { /grok-(\d+(?:\.\d+)?)(-beta)?/ }

    static func offered(in listed: Data) -> Offered {
        let all = (Child.fields(listed)?["models"] as? [[String: Any]] ?? []).compactMap { model -> CloudModel? in
            let efforts = (model["capabilities"] as? [String: Any])?["reasoning_effort"] as? [String] ?? []
            guard let id = model["id"] as? String, (model["input_modalities"] as? [String])?.contains("image") == true else { return nil }
            return Self.model(id, efforts: efforts)
        }
        return newest(all)
    }

    static func model(_ id: String, efforts: [String]) -> CloudModel? {
        let levels = CloudModel.efforts.filter(efforts.contains)
        guard let parts = id.wholeMatch(of: named)?.output, !levels.isEmpty else { return nil }
        return CloudModel(id: id, name: "Grok \(parts.1)\(parts.2 == nil ? "" : " Beta")", levels: levels, alwaysThinks: !efforts.contains("none"))
    }

    static func newest(_ all: [CloudModel]) -> Offered {
        func version(_ model: CloudModel) -> Double { model.id.wholeMatch(of: named).flatMap { Double($0.output.1) } ?? 0 }
        let each = Dictionary(all.map { ($0.id, $0) }) { first, _ in first }.values
        return Offered(newest: each.sorted { version($0) == version($1) ? $1.isBefore($0) : version($0) > version($1) }, all: all)
    }

    static func failure(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let message = Child.fields(body)?["error"] as? String ?? ""
        switch status {
        case 400 where message.contains("API key"): return .keyRejected
        case 403, 429: if ["credits", "spending limit"].contains(where: message.contains) { return .noCredit }
        default: break
        }
        return status == 403 ? .keyRejected : .http(status, message: message, retryAfter: EventStream.retryAfter(response))
    }
}
