import SamanthaControl
import SamanthaCore
import SamanthaTesting

extension Computer {
    func weighedPerform(_ actions: [Action], for request: UserRequest) async -> ActionOutcome { await StandInLook.settled(await perform(actions, for: request)) }
}
