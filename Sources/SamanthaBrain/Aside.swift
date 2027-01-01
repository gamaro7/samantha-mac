import Foundation
import SamanthaCore

extension Brain {
    public func askAside(_ text: String, instructions: String, thinksHard: Bool = false, within limit: Duration, clock: Timekeeper = Timekeeper()) async -> (answer: String?, used: Usage) {
        var input = TurnInput(instructions: instructions, text: text)
        (input.isAside, input.thinksHard) = (true, thinksHard)
        let reading = Task { [input] in await wholeAnswer(to: input, within: limit, clock) }
        let watch = Task {
            try await clock.sleep(limit)
            reading.cancel()
        }
        defer { watch.cancel() }
        return await withTaskCancellationHandler { await reading.value } onCancel: { reading.cancel() }
    }

    public func callsHarmless(_ step: String, by instructions: String, within limit: Duration, clock: Timekeeper = Timekeeper()) async -> (isHarmless: Bool, used: Usage) {
        guard hasAStrongerModel else { return (false, Usage()) }
        return await withTaskGroup(of: (answer: String?, used: Usage).self) { looks in
            for _ in 0..<2 { looks.addTask { await askAside(step, instructions: instructions, thinksHard: true, within: limit, clock: clock) } }
            var isHarmless = true, all = Usage()
            for await (answer, used) in looks {
                all.add(used)
                guard isHarmless, Consequence(answer: answer) != Consequence.none else { continue }
                isHarmless = false
                looks.cancelAll()
            }
            return (isHarmless, all)
        }
    }

    public func sentence(for step: StepToWeigh, as kind: Consequence, within limit: Duration, clock: Timekeeper = Timekeeper()) async -> (words: String?, used: Usage) {
        var (answer, used) = await askAside(step.toName(as: kind), instructions: StepToWeigh.naming, within: limit, clock: clock)
        guard let words = StepToWeigh.named(by: answer) else { return (nil, used) }
        let heard = await askAside(StepToWeigh.asStep(words), instructions: Consequence.instructions, within: limit, clock: clock)
        used.add(heard.used)
        guard Consequence(answer: heard.answer) != kind else { return (words, used) }
        let told = await askAside(StepToWeigh.asked(words, as: kind), instructions: StepToWeigh.checking, thinksHard: true, within: limit, clock: clock)
        used.add(told.used)
        return (StepToWeigh.tells(told.answer) ? words : nil, used)
    }

    public func isSame(_ both: String, by instructions: String = AgreedDeletion.comparing, within limit: Duration, clock: Timekeeper = Timekeeper()) async -> (isSame: Bool, used: Usage) {
        let (answer, used) = await askAside(both, instructions: instructions, thinksHard: hasAStrongerModel, within: limit, clock: clock)
        return (AgreedDeletion.isSame(answer), used)
    }

    private func wholeAnswer(to input: TurnInput, within limit: Duration, _ clock: Timekeeper) async -> (answer: String?, used: Usage) {
        var answer = "", counted: Usage?, hasBegun = false, isWhole = true
        do {
            for try await event in turn(input, patience: limit, clock: clock) {
                hasBegun = true
                switch event {
                case .text(let text): answer += text
                case .usage(let usage): counted = usage
                case .refused: isWhole = false
                case .thinking, .thought: break
                }
            }
        } catch { isWhole = false }
        let used = counted ?? (hasBegun ? Usage(brokenOff: input, after: answer.utf8.count) : Usage())
        return (isWhole && !Task.isCancelled && !answer.isEmpty ? answer : nil, used)
    }
}
