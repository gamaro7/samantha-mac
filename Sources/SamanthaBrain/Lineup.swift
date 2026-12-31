import Foundation

package struct Offered: Equatable, Sendable {
    package let newest: [CloudModel], all: [CloudModel]

    package init(newest: [CloudModel] = [], all: [CloudModel] = []) { (self.newest, self.all) = (newest, all) }

    func has(_ model: CloudModel) -> Bool { all.contains { $0.id == model.id && $0.marks == model.marks } }
}

public struct Lineup: Codable, Equatable, Sendable {
    package let quick: CloudModel, thinking: CloudModel, hardest: CloudModel

    package init(quick: CloudModel, thinking: CloudModel, hardest: CloudModel) { (self.quick, self.thinking, self.hardest) = (quick, thinking, hardest) }
    package init(_ only: CloudModel) { self.init(quick: only, thinking: only, hardest: only) }

    var all: [CloudModel] { [quick, thinking, hardest] }
    var hasAStrongerModel: Bool { quick.id != thinking.id }

    package var names: String { quick.name == thinking.name ? quick.name : "\(quick.name), and \(thinking.name) when thinking" }

    func choice(_ input: TurnInput, chosen: String?) -> (model: CloudModel, level: String?) {
        guard let level = input.level(chosen: chosen, of: thinking.levels) else { return (quick, quick.alwaysThinks ? quick.levels.first : nil) }
        let model = chosen != nil && input.needsThinking ? hardest : thinking
        return (model, model.levels.contains(level) ? level : model.levels.last)
    }
}

extension Connection {
    nonisolated(nonsending) package func following(_ offered: Offered, from old: Lineup, passes: nonisolated(nonsending) (Connection) async -> CloudModel?) async -> Lineup {
        guard let start = provider.start else { return old }
        var tried: [String: [CloudModel]] = [:]
        nonisolated(nonsending) func next(_ role: KeyPath<Lineup, CloudModel>, thinks: Bool) async -> CloudModel {
            let now = old[keyPath: role]
            guard let new = provider.newest(start[keyPath: role].kind, in: offered.newest) else { return now }
            guard new.id != now.id else { return new }
            let trial = Connection(provider, level: thinks ? chosen ?? new.levels.first : nil, model: new), name = "\(new.id) \(trial.level ?? "")"
            if tried[name] == nil { tried[name] = [await passes(trial)].compactMap(\.self) }
            return tried[name]?.first ?? (offered.has(now) ? now : new)
        }
        let new = Lineup(quick: await next(\.quick, thinks: false), thinking: await next(\.thinking, thinks: true), hardest: await next(\.hardest, thinks: true))
        return start.quick == start.thinking && new.quick != new.thinking ? old : new
    }
}
