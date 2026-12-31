import SamanthaTesting

@testable import SamanthaCore

extension SafetyGate {
    func settle(_ action: Action, _ c: ActionContext, in tree: ScreenTree = ScreenTree(), at index: Int? = nil) -> Decision {
        let decision = decide(action, c)
        guard decision == .weigh else { return decision }
        var seen = c
        seen.weighed = .brings(StandInLook.consequence(of: Consequence.question(about: action, c, in: tree, at: index)))
        return decide(action, seen)
    }
}
