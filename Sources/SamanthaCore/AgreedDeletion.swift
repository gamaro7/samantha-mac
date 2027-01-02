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

    private static let before = "An assistant asked its user a question before it deleted something, and the user said yes. Because of that, the app opened a window that asks as well."

    public static let comparing = """
        \(before) You are told both questions. Say whether the yes to the first one answers the second one too. The words can be in any language.
        \(answering)
        """

    public static let comparingTheWindow = """
        \(before) You are told the question, which is the first one, and then what stands in the window, which is the second one, with >>> before the button that the assistant would use. Say whether the yes to the first one covers what that button does too. The words can be in any language. \(Consequence.mayLie)
        \(answering)
        """

    private static let answering = """
        Reply with these three lines only:
        first: what is deleted in the first one, with its name or number and how many, in ten words or fewer
        second: what is deleted in the second one, the same way, and what else happens, or only “this” when it names nothing
        answer: same or more

        same: the same thing with the same name or number, or the second one names nothing, like “this” or “it”. A detail that the first one only left out is nothing new: whose it is, its date, how big it is in bytes or minutes, which kind of thing it is, that other things stay, or that it is permanent, right away or can't be undone.
        more: a name, a number or a date that differs, more things, something bigger that holds the thing, what is in the thing or belongs to it when the first one didn't say that it goes too, like the files in a folder, or something else that happens as well. Also when the first one said that it only goes to the bin and the second one deletes it for good, and whenever you aren't sure.
        """

    public func compared(with step: StepToWeigh) -> String? { step.windowThatAsks.map { "First: \(card.text)\nSecond, what stands in the window:\n\($0)" } }

    public static func both(_ first: String, _ second: String) -> String { "First: \(first)\nSecond: \(second)" }

    public static func isSame(_ answer: String?) -> Bool { ShortAnswer.word(in: answer) == "same" }
}

extension Question {
    public func compared(after yes: Question) -> String? { yes.button == nil || button == nil ? nil : AgreedDeletion.both(yes.text, text) }
}
