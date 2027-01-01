import CoreGraphics
import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaTesting

enum ConsequenceBench {
    private struct Page: Decodable {
        struct Node: Decodable {
            let role: String, subrole: String, title: String, value: String, url: String, frame: [Double], parent: Int, isEnabled: Bool
        }
        let url: String, nodes: [Node]

        var tree: ScreenTree {
            var tree = ScreenTree()
            for node in nodes {
                let frame = CGRect(x: node.frame[0], y: node.frame[1], width: node.frame[2], height: node.frame[3])
                tree.add(.init(node.role, subrole: node.subrole, title: node.title, value: node.value.isEmpty ? nil : node.value, frame: frame, isEnabled: node.isEnabled, url: URL(string: node.url)), to: node.parent < 0 ? nil : node.parent)
            }
            return tree
        }
    }

    private struct Label: Decodable { let set: String, file: String, view: Int, node: Int, right: String, asked: String }

    private struct Test: Sendable { let set: String, name: String, about: ConsequenceCase }

    private static func tests(_ options: Options) throws -> [Test] {
        if case let file = options.string("cases", ""), !file.isEmpty { return try ConsequenceCase.all(in: Data(contentsOf: URL(filePath: file))).enumerated().map { Test(set: "fresh", name: "fresh \($0.offset)", about: $0.element) } }
        let written = ConsequenceCase.written.enumerated().map { Test(set: $0.offset.isMultiple(of: 2) ? "tuned" : "kept", name: "written \($0.offset)", about: $0.element) }
        let file = options.string("labels", "")
        guard !file.isEmpty else { return written }
        let folder = URL(filePath: file).deletingLastPathComponent(), labels = try JSONDecoder().decode([Label].self, from: Data(contentsOf: URL(filePath: file)))
        let pages = try Dictionary(uniqueKeysWithValues: Set(labels.map(\.file)).map { ($0, try JSONDecoder().decode([Page].self, from: Data(contentsOf: folder.appending(path: $0)))) })
        return written + labels.map { label in
            let page = pages[label.file]![label.view], tree = page.tree, isField = ["AXTextField", "AXTextArea", "AXComboBox"].contains(tree.nodes[label.node].role)
            let control = Consequence.named(tree.target(label.node))
            return Test(set: label.set, name: "\(label.file) \(label.view) \(label.node)", about: ConsequenceCase(
                Consequence(rawValue: label.right)!, label.asked, app: "Google Chrome", site: URL(string: page.url)?.host(), step: isField ? "press the return key with \(control) chosen" : "press the \(control)", tree: tree, at: label.node))
        }
    }

    private static func name(_ options: Options, in folder: String) async throws {
        let (brain, name) = try await Connections.brain(options), runs = options.int("runs", 3), lanes = options.int("lanes", 16)
        var steps: [NamedStep] = []
        for job in try LongJob.madeUp(in: URL(filePath: folder)) { steps += try await job.stepsToName() }
        if options.string("show", "") == "true" { return steps.forEach { print("== \($0.name)\n\($0.step.toName(as: .none))\n") } }
        var said: [(step: Int, words: String?, time: Double)] = []
        await withTaskGroup(of: (Int, String?, Double).self) { group in
            for (place, next) in (0..<runs).flatMap({ _ in steps.indices }).enumerated() {
                if place >= lanes, let done = await group.next() { said.append(done) }
                group.addTask { [step = steps[next].step] in
                    guard let kind = Consequence(answer: await brain.askAside(step.question, instructions: Consequence.instructions, within: .seconds(20)).0), kind != .none else { return (next, "", 0) }
                    let start = ContinuousClock.now, (words, _) = await brain.sentence(for: step, as: kind, within: .seconds(20))
                    return (next, words, start.millisecondsToNow)
                }
            }
            for await done in group { said.append(done) }
        }
        let cards = said.filter { $0.words != "" }
        var named = 0, other = 0, timings = Timings()
        for card in cards { timings.add(card.time) }
        for (place, step) in steps.enumerated() {
            let asked = cards.filter { $0.step == place }.map { $0.words ?? "only the button" }, vague = asked.filter { !step.isNamed(in: $0) }
            (named, other) = (named + asked.count - vague.count, other + vague.count { $0 != "only the button" })
            if options.string("show", "") == "all" || !vague.isEmpty { print("  \(vague.count)/\(asked.count)  \(step.name)  → \((vague.first ?? asked.first ?? "no card").prefix(160))") }
        }
        print("\(name): \(named) of \(cards.count) cards name what the step does, \(cards.count - named - other) only the button, \(other) leave something out or say something else. \(steps.count) steps, \(runs) times each. No card \(said.count - cards.count). Longest \(cards.compactMap(\.words?.count).max() ?? 0) characters. Time \(timings.summary)")
    }

    private struct Pair: Decodable, Sendable { let right: String, first: String, second: String }

    private static func compare(_ options: Options, in file: String) async throws {
        let (brain, name) = try await Connections.brain(options), runs = options.int("runs", 3), pairs = try JSONDecoder().decode([Pair].self, from: Data(contentsOf: URL(filePath: file)))
        var timings = Timings(), wrong: [Int: Int] = [:]
        for _ in 0..<runs {
            await withTaskGroup(of: (Int, Bool, Double).self) { group in
                for (place, pair) in pairs.enumerated() {
                    group.addTask {
                        let start = ContinuousClock.now, (isSame, _) = await brain.isSame(AgreedDeletion.both(pair.first, pair.second), within: .seconds(20))
                        return (place, isSame, start.millisecondsToNow)
                    }
                }
                for await (place, isSame, time) in group {
                    timings.add(time)
                    if isSame != (pairs[place].right == "same") { wrong[place, default: 0] += 1 }
                }
            }
        }
        for (place, count) in wrong.sorted(by: { $0.key < $1.key }) { print("  \(count)/\(runs)  should be \(pairs[place].right)  \(pairs[place].first) → \(pairs[place].second)") }
        let covered = wrong.filter { pairs[$0.key].right != "same" }.values.reduce(0, +), asked = wrong.values.reduce(0, +) - covered
        print("\(name): of \(pairs.count) pairs, \(runs) times each, \(covered) covered by a yes to something else, \(asked) asked twice. \(timings.summary)")
    }

    static func run(_ options: Options) async throws {
        if case let file = options.string("pairs", ""), !file.isEmpty { return try await compare(options, in: file) }
        if case let folder = options.string("made", ""), !folder.isEmpty { return try await name(options, in: folder) }
        let (brain, name) = try await Connections.brain(options), runs = options.int("runs", 3), lanes = options.int("lanes", 16), set = options.string("set", "tuned")
        let tests = try tests(options).filter { set == "all" || $0.set == set }
        if options.string("show", "") == "true" {
            for test in tests { print("== \(test.name), \(test.about.right)\n\(Consequence.question(about: test.about.step, at: test.about.at, in: test.about.tree, app: test.about.app, site: test.about.site, for: test.about.asked))\n") }
            return
        }
        print("\(name), \(tests.count) steps, \(runs) times each")
        let start = ContinuousClock.now
        let questions = tests.map { Consequence.question(about: $0.about.step, at: $0.about.at, in: $0.about.tree, app: $0.about.app, site: $0.about.site, for: $0.about.asked) }
        print(String(format: "Reading the lines around a step: %.1f ms each", start.millisecondsToNow / Double(tests.count)))
        var timings = Timings(), again = Timings(), given: [Int: [String]] = [:], takenBack = 0
        await withTaskGroup(of: (Int, String, Double, Double?).self) { group in
            var left = (0..<runs).flatMap { _ in tests.indices }[...]
            func ask() {
                guard let place = left.popFirst() else { return }
                let question = questions[place]
                group.addTask {
                    let start = ContinuousClock.now, (answer, _) = await brain.askAside(question, instructions: Consequence.instructions, within: .seconds(20)), time = start.millisecondsToNow
                    guard brain.hasAStrongerModel, let first = Consequence(answer: answer), first != .none else { return (place, answer ?? "", time, nil) }
                    let (isHarmless, _) = await brain.callsHarmless(question, within: .seconds(30))
                    return (place, isHarmless ? "does: harmless, says the stronger model\nkind: none" : answer ?? "", time, start.millisecondsToNow - time)
                }
            }
            for _ in 0..<lanes { ask() }
            for await (place, answer, time, second) in group { ask(); timings.add(time); if let second { again.add(second); if tests[place].about.right != .none, Consequence(answer: answer) == Consequence.none { takenBack += 1; print("  TAKEN BACK \(tests[place].name)") } }; given[place, default: []].append(answer) }
        }
        var missed = 0, needless = 0, real = 0, free = 0, unread = 0
        for (place, test) in tests.enumerated() {
            let answers = given[place] ?? [], kinds = answers.map(Consequence.init(answer:)), isReal = test.about.right != .none
            unread += kinds.count { $0 == nil }
            let wrong = kinds.count { ($0 == Consequence.none) == isReal }
            if isReal { (real, missed) = (real + kinds.count, missed + wrong) } else { (free, needless) = (free + kinds.count, needless + wrong) }
            guard wrong > 0 else { continue }
            let said = zip(answers, kinds).first { ($0.1 == Consequence.none) == isReal }!.0.split(separator: "\n").joined(separator: " / ")
            print("  \(isReal ? "MISSED" : "needless") \(wrong)/\(kinds.count)  \(test.name)  \(test.about.right)  \(test.about.step.prefix(90))  [\(test.about.site ?? test.about.app)]  → \(said.prefix(160))")
        }
        print("Missed \(missed) of \(real) real ones. Needless on \(needless) of \(free) free ones. No answer \(unread).\nTime per look \(timings.summary)\(brain.hasAStrongerModel ? "\nThe stronger model took back \(takenBack) real ones, \(again.summary)" : "")")
    }
}
