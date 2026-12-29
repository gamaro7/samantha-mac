import Foundation

public struct CloudModel: Codable, Hashable, Sendable {
    public let id: String, name: String, levels: [String], alwaysThinks: Bool

    package init(id: String, name: String, levels: [String], alwaysThinks: Bool) { (self.id, self.name, self.levels, self.alwaysThinks) = (id, name, levels, alwaysThinks) }

    private var kind: String { name.prefix { !$0.isNumber }.trimmingCharacters(in: .whitespaces) }

    static func newestOfEachKind(_ all: [CloudModel], in order: [String]) -> [CloudModel] {
        let newest = Dictionary(all.map { ($0.kind, $0) }) { $0.name.compare($1.name, options: .numeric) == .orderedAscending ? $1 : $0 }
        func place(_ kind: String) -> Int { order.firstIndex(of: kind) ?? order.count }
        return newest.values.sorted { (place($0.kind), $0.kind) < (place($1.kind), $1.kind) }
    }
}
