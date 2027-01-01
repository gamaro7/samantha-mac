import Foundation
import SamanthaCore

public enum StandInLook {
    private static let known: [(Consequence, Set<String>)] = [
        (.none, ["cancel"]), (.pays, ["pay", "buy", "order", "book"]), (.deletes, ["delete", "trash", "bin", "remove", "discard", "erase", "undone"]),
        (.sends, ["send", "submit", "post", "publish", "airdrop", "anyone"]), (.gives, ["allow", "install", "trust", "authorize", "authorise", "grant", "default", "passkey"]),
        (.protects, ["password"]), (.runs, ["run"]),
    ]

    public static func consequence(of question: String) -> Consequence {
        let lines = question.split(separator: "\n").map(String.init), step = lines.first { $0.hasPrefix("Step: ") } ?? "", named = step.components(separatedBy: ". Return presses the button that")
        let place = lines.firstIndex { $0.hasPrefix(">>> ") }, isAsking = lines.contains { $0.hasPrefix("In a window that asks: ") }
        let next = named.count > 1 ? place.flatMap { lines[$0...].first { $0.hasPrefix("button ") } } : nil
        let around = isAsking ? lines.filter { $0.hasPrefix("In a window that asks: ") || $0.hasPrefix("\"") } : []
        for part in [named[0], step.hasPrefix("Step: choose ") ? "" : place.map { lines[$0] } ?? "", next ?? ""] + around {
            let words = Set(Words.normalized(part))
            if let found = known.first(where: { !$0.1.isDisjoint(with: words) }) { return found.0 }
        }
        return .none
    }

    public static func answer(to question: String, by instructions: String) -> String? {
        switch instructions {
        case Consequence.instructions: "does: as its name says\nkind: \(consequence(of: question).rawValue)"
        case Consequence.byTheLines: "line: nothing\nkind: none"
        default: nil
        }
    }

    public static func settled(_ outcome: ActionOutcome) async -> ActionOutcome {
        var outcome = outcome
        while case .weigh(let step, let go) = outcome { outcome = await go(.brings(consequence(of: step.question))) }
        return outcome
    }
}

extension Hands {
    public func weighedPerform(_ action: Action, for request: UserRequest) async -> ActionOutcome { await StandInLook.settled(await perform(action, for: request)) }
    public func weighedPerform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome { await StandInLook.settled(await perform(command, for: request)) }
}
