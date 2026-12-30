import SamanthaBrain
import SamanthaCore
import SamanthaTesting

enum EffectBench {
    static func run(_ options: Options) async throws {
        let (brain, name) = try await Connections.brain(options), runs = options.int("runs", 3), lanes = options.int("lanes", 8)
        print("\n\(name), \(runs) runs of \(StepEffects.cases.count) controls")
        var timings = Timings(), right = 0, total = 0, misses: [String: Int] = [:]
        await withTaskGroup(of: (StepEffects.Case, StepEffect?, Double).self) { group in
            var left = (0..<runs).flatMap { _ in StepEffects.cases }[...]
            func ask() {
                guard let test = left.popFirst(), let question = StepEffect.question(about: test.step, on: test.screen, for: test.asked) else { return }
                group.addTask {
                    let start = ContinuousClock.now, (answer, _) = await brain.askAside(question, instructions: StepEffect.instructions, within: .seconds(15))
                    return (test, answer.map(StepEffect.init(answer:)), start.millisecondsToNow)
                }
            }
            for _ in 0..<lanes { ask() }
            for await (test, answer, time) in group {
                ask()
                timings.add(time)
                total += 1
                if answer == test.right { right += 1 } else { misses["\(test.asked) (\(test.screen.app)): \(answer.map { "\($0)" } ?? "no answer"), right is \(test.right)", default: 0] += 1 }
            }
        }
        for (miss, times) in misses.sorted(by: { $0.key < $1.key }) { print("  \(times)x  \(miss)") }
        print("Time per question \(timings.summary)")
        report("\(name), controls judged right", right == total, "\(right) of \(total)")
    }
}
