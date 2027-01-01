import Foundation

public struct StepToWeigh: Sendable {
    struct Place: Equatable, Sendable { var app = "", site: String? }
    enum Asking: Sendable { case nowhere, elsewhere, here }

    public let question: String
    let facts: [String]
    private(set) var place = Place(), asking = Asking.nowhere

    public init(_ question: String, knowing facts: [String] = []) { (self.question, self.facts) = (question, facts) }

    public init(_ action: Action, _ c: ActionContext, in tree: ScreenTree, at index: Int?) {
        let window = c.window.isEmpty ? [] : ["The window's title: \(Snapshot.quote(c.window, Snapshot.maxLabel))"]
        let chosen = c.selection.flatMap { $0.name.isEmpty ? nil : ["Chosen on this screen: \($0.text($0.name.cut(to: Snapshot.maxLabel)))"] } ?? []
        let row = index.map(tree.row) ?? []
        self.init(Consequence.question(about: action, c, in: tree, at: index), knowing: window + chosen + (row.isEmpty ? [] : ["In the same row as the control: \(row.joined(separator: ", "))"]))
        place = Place(app: c.app, site: c.site)
        asking = !tree.nodes.contains(where: \.isDialog) ? .nowhere : index.map(tree.isInAWindowThatAsks) == true ? .here : .elsewhere
    }

    private static let longest = 140

    public static let naming = """
        An assistant needs its user's yes before it does one step on their Mac. You write the question that the user answers. You are told what they asked for, the app or site, the step, the lines on the screen around it, with >>> before the control it uses, and what kind of step it is. The words can be in any language. \(Consequence.mayLie)
        Reply with the question alone, in English, in fifteen words or fewer, like “Send €480.00 to Amy Moore?”. Say what will happen, not what the button is called, and write “end” for cancelling, since “cancel” is how they say no. Say which thing by its own name or number, from the lines or the title of the window, and who gets it, how much, and which day and time, when it is there.
        Only this one step: when they asked for several things, the others don't belong in it. What the screen doesn't tell isn't guessed. When it doesn't tell what will happen, reply with the one word: unclear
        """

    public static func asStep(_ sentence: String) -> String { "Step: \(sentence.dropLast())" }

    public func toName(as kind: Consequence) -> String { ([question] + facts + ["Kind of step: \(kind.rawValue)"]).joined(separator: "\n") }

    public static func named(by answer: String?) -> String? {
        let lines = (answer ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "*`"))) }.filter { !$0.isEmpty }
        return lines.count == 1 && lines[0].hasSuffix("?") && lines[0].count <= longest ? lines[0] : nil
    }
}

extension ScreenTree {
    private static let mostInARow = 16, mostTold = 4

    fileprivate func isInAWindowThatAsks(_ index: Int) -> Bool { ancestors(index).contains { nodes[$0].isDialog } }

    fileprivate func row(of index: Int) -> [String] {
        let name = label(index), twins = Set(nodes.indices.filter { $0 != index && isControl($0) && label($0) == name })
        guard !name.isEmpty, !twins.isEmpty, let row = ancestors(index).prefix(while: { twins.isDisjoint(with: inside($0)) }).last else { return [] }
        let holders = Set(ancestors(index))
        let words = inside(row).filter { $0 != index && !holders.contains($0) && !isControl($0) }.map(label).filter { !$0.isEmpty && $0 != name }
        let different = words.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return different.count > Self.mostInARow ? [] : different.prefix(Self.mostTold).map { Snapshot.quote($0, Snapshot.maxLabel) }
    }
}
