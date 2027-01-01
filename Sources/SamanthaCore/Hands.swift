import Foundation

public protocol Hands: Sendable {
    func prepare() async
    func answer() async -> AssistantAnswer?
    func apps() async -> [String]
    func place() async -> String
    func settle() async -> String?
    func look() async throws -> Snapshot
    func photograph(longEdge: Int) async throws -> Photograph
    func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome
    func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome
    func goBack(after request: UserRequest) async
}

extension Hands {
    public func prepare() async {}
    public func settle() async -> String? { nil }
    public func answer() async -> AssistantAnswer? { nil }
    public func apps() async -> [String] { [] }
}

public struct AssistantAnswer: Equatable, Sendable {
    public let name: String, text: String
    public init(name: String, text: String) { (self.name, self.text) = (name, text) }
}

public struct UserRequest: Sendable, Equatable {
    public enum Place: Sendable { case mac, phone }

    public let id: UUID
    public private(set) var task: UUID
    public private(set) var turn = UUID()
    public private(set) var place: Place
    public private(set) var said: String
    public private(set) var order: String
    public let routine: ActionContext.Routine?
    public init(_ said: String, from place: Place = .mac, routine: ActionContext.Routine? = nil) {
        id = UUID()
        (task, self.place, self.said, order, self.routine) = (id, place, said, said, routine)
    }

    public mutating func isPart(of task: UUID) { self.task = task }

    public mutating func isAlso(from other: Place) {
        turn = UUID()
        if other == .phone { place = .phone }
    }

    public mutating func add(_ words: String, isExtra: Bool = false) {
        said += "\n" + words
        if Question.goesOn(words) { return }
        order = isExtra && !Question.turns(words) || Risk.mentionsMoney(order) ? order + "\n" + words : words
    }
}

public struct Photograph: Sendable {
    public let jpeg: Data
    public let width: Int, height: Int
    public let outline: [UInt8]
    public static let outlineWidth = 64, outlineHeight = 40
    private static let menuBarRows = 2, faintest = 3

    public static func isUnchanged(_ outline: [UInt8], since earlier: [UInt8]) -> Bool {
        outline.count == earlier.count && zip(outline, earlier).dropFirst(menuBarRows * outlineWidth).allSatisfy { abs(Int($0) - Int($1)) <= faintest }
    }

    public init(jpeg: Data, width: Int, height: Int, outline: [UInt8] = []) { (self.jpeg, self.width, self.height, self.outline) = (jpeg, width, height, outline) }
}

public struct AppLost: Error, Equatable, Sendable {
    public let text: String
    public init(_ text: String) { self.text = text }
}

public struct Problem: LocalizedError, Equatable, Sendable {
    public let text: String
    public let hint: String
    public var errorDescription: String? { text }
    public init(_ text: String, hint: String = "") { (self.text, self.hint) = (text, hint) }

    public var outcome: ActionOutcome { .problem(text, hint: hint) }

    public static let moved = Problem("What is at that spot keeps changing, so I left it.")
    public static func noNumber(_ number: Int) -> Problem { Problem("I have no number \(number) for what is there now. Get it with find.") }
    public static func renumbered(_ number: Int, _ label: String, now: Int) -> Problem { Problem("Number \(number) changed when the window did: “\(label)” is #\(now) now.") }
    public static func notAList(_ number: Int, _ label: String) -> Problem {
        Problem("\(Snapshot.named(number, label)) isn't a list I can choose from, so I chose nothing. Use the list's own number, or press this one if it is the option itself or opens a list.")
    }
    public static func greyedOut(_ number: Int, _ label: String) -> Problem {
        Problem(
            "\(Snapshot.named(number, label)) is greyed out, so this likely changed nothing.",
            hint: "Something else has to change first. Do that only if it is part of what the user asked, otherwise tell them what it is. Say it is done only if you see that it changed.")
    }
    public func explained(by cause: Problem?) -> Problem { hint.isEmpty ? Problem(text, hint: cause.map { "\($0.text) \($0.hint)" } ?? "") : self }
    public static func notASlider(_ number: Int) -> Problem { Problem("#\(number) isn't a slider. Press or drag it instead.") }

    public static func notInMenu(_ name: String, below menu: String?, of app: String, holding titles: [String]) -> Problem {
        Problem(menu.map { "I don't see “\(name)” in the \($0) menu." } ?? "\(app) has no \(name) menu.", hint: Snapshot.holding(titles, closestTo: name))
    }

    public static func notInList(_ option: String, holding options: [String]) -> Problem {
        Problem("I don't see “\(option)” in that list.", hint: Snapshot.holding(options, closestTo: option))
    }
    fileprivate static func unseen(_ option: String, holding options: [String]) -> Problem {
        Problem("The user didn't say “\(option)” and you hadn't seen this list, so I chose nothing yet.", hint: Snapshot.holding(options, closestTo: option))
    }
}

public struct SeenList: Sendable {
    private var options: [String] = []

    public init() {}

    public mutating func check(_ option: String, among options: [String], isOpen: Bool, for said: String) throws(Problem) {
        let isKnown = isOpen || self.options == options || Set(Words.normalized(option)).isSubset(of: Words.normalized(said))
        self.options = options
        guard isKnown else { throw .unseen(option, holding: options) }
    }
}
