import Foundation

public struct CloudModel: Codable, Hashable, Sendable {
    public enum Mark: String, Codable, CaseIterable, Sendable { case isPrivate = "Private", isSealed = "TEE", isAnonymized = "Anonymized", isUncensored = "Uncensored" }

    public let id: String, name: String, levels: [String], alwaysThinks: Bool, marks: [Mark]?, longest: Int?, thinkingOff: String?

    package init(id: String, name: String, levels: [String], alwaysThinks: Bool, marks: [Mark]? = nil, longest: Int? = nil, thinkingOff: String? = nil) {
        (self.id, self.name, self.levels, self.alwaysThinks, self.marks, self.longest, self.thinkingOff) = (id, name, levels, alwaysThinks, marks, longest, thinkingOff)
    }

    package var thinkingAlways: CloudModel { CloudModel(id: id, name: name, levels: levels, alwaysThinks: true, marks: marks, longest: longest) }

    package var title: String { ([name] + (marks ?? []).map(\.rawValue)).joined(separator: " · ") }

    static let efforts = ["minimal", "low", "medium", "high", "xhigh", "max"]
    private static let early: Set<Substring> = ["Preview", "Beta"]

    private var words: [Substring] { name.split { " -()".contains($0) } }
    private var released: String { words.filter { !Self.early.contains($0) }.joined(separator: " ") }

    var isEarly: Bool { words.contains(where: Self.early.contains) }

    var kind: String {
        let kept = words.filter { !Self.early.contains($0) && $0.wholeMatch(of: /[A-Za-z]?\d+(\.\d+)*/) == nil }
        return kept.map { $0.replacing(/^([A-Za-z]{2,})\d+(\.\d+)*$/) { String($0.output.1) } }.joined(separator: " ")
    }

    private var family: Substring { kind.prefix { $0 != " " } }

    private var version: [Int] {
        let numbered = words.lazy.filter { $0.last?.uppercased() != "B" }.compactMap { $0.wholeMatch(of: /[A-Za-z]*(\d{1,2}(\.\d+)*)[A-Za-z]?/) }
        return numbered.first?.output.1.split(separator: ".").compactMap { Int($0) } ?? []
    }

    private func isNewerAndPlainer(than other: CloudModel) -> Bool {
        kind.contains(" ") && other.kind.hasPrefix(kind + " ") && other.version.lexicographicallyPrecedes(version)
    }

    static func fields(in listed: Data) -> [[String: Any]] { (try? JSONSerialization.jsonObject(with: listed) as? [String: Any])?["data"] as? [[String: Any]] ?? [] }

    func isBefore(_ other: CloudModel) -> Bool {
        let order = released.compare(other.released, options: .numeric)
        return order == .orderedSame ? isEarly && !other.isEarly : order == .orderedAscending
    }

    static func newestOfEachKind(_ all: [CloudModel], isOlder: (CloudModel, CloudModel) -> Bool = { $0.isBefore($1) }) -> [CloudModel] {
        Array(Dictionary(all.map { ([$0.kind, $0.marks?.contains(.isSealed) == true ? "TEE" : ""], $0) }) { isOlder($0, $1) ? $1 : $0 }.values)
    }

    static func newestOfEachKind(_ all: [CloudModel], in order: [String]) -> [CloudModel] {
        func place(_ kind: String) -> Int { order.firstIndex(of: kind) ?? order.count }
        return newestOfEachKind(all).sorted { (place($0.kind), $0.kind) < (place($1.kind), $1.kind) }
    }

    static func newestGeneration(of all: [CloudModel], andAlways kinds: [String]) -> [CloudModel] {
        let latest = all.compactMap(\.version.first).max()
        return newestOfEachKind(all, in: kinds).filter { kinds.contains($0.kind) || $0.version.first == latest }
    }

    static func withoutReplaced(_ all: [CloudModel], released: (CloudModel) -> Double) -> [CloudModel] {
        let families = Dictionary(grouping: all.filter { !$0.version.isEmpty }, by: \.family)
        return all.filter { model in
            guard let own = model.version.first, let family = families[model.family], let newest = family.compactMap(\.version.first).max() else { return true }
            let arrived = family.filter { $0.version.first == newest }.map(released).min() ?? 0
            return !(own < newest && released(model) <= arrived) && !all.contains { $0.isNewerAndPlainer(than: model) && released(model) <= released($0) }
        }
    }
}
