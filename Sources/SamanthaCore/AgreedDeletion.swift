import Foundation

public struct AgreedDeletion: Sendable {
    public let card: Question
    private let place: StepToWeigh.Place, request: UUID

    public init?(_ card: Question, _ step: StepToWeigh, _ kind: Consequence, for request: UUID) {
        guard kind == .deletes, card.button != nil, step.asking == .nowhere else { return nil }
        (self.card, place, self.request) = (card, step.place, request)
    }

    public func leads(to step: StepToWeigh, _ kind: Consequence, for request: UUID) -> Bool {
        kind == .deletes && step.asking == .here && step.place == place && request == self.request
    }

    public static let comparing = """
        An assistant asked its user a question before it deleted something, and the user said yes. Because of that, the app opened a window that asks as well. You are told both questions. Say whether the yes to the first one answers the second one too. The words can be in any language.
        Reply with these three lines only:
        first: what is deleted in the first one, with its name or number and how many, in ten words or fewer
        second: what is deleted in the second one, the same way, and what else happens, or only “this” when it names nothing
        answer: same or more

        same: the same thing with the same name or number, or the second one names nothing, like “this” or “it”. A detail that the first one only left out is nothing new: whose it is, its date or size, which kind of thing it is, that other things stay, or that it is permanent, right away or can't be undone.
        more: a name, a number or a date that differs, more things, something bigger that holds the thing, or something else that happens as well. Also when the first one said that it only goes to the bin and the second one deletes it for good, and whenever you aren't sure.
        """

    public static func both(_ first: String, _ second: String) -> String { "First: \(first)\nSecond: \(second)" }

    public static func isSame(_ answer: String?) -> Bool {
        let answers = (answer ?? "").lowercased().split(whereSeparator: \.isNewline).map { $0.filter { !"*`. \t".contains($0) } }.filter { $0.hasPrefix("answer:") }
        return answers == ["answer:same"]
    }
}

extension Question {
    public func compared(after yes: Question) -> String? { yes.button == nil || button == nil ? nil : AgreedDeletion.both(yes.text, text) }
}
