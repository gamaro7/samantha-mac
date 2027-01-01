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
        var said: [Card] = []
        await withTaskGroup(of: Card.self) { group in
            for (place, next) in (0..<runs).flatMap({ run in steps.indices.map { (run: run, step: $0) } }).enumerated() {
                if place >= lanes, let done = await group.next() { said.append(done) }
                group.addTask { [step = steps[next.step].step] in
                    guard let kind = await weighed(step.question, brain).brings, kind != .none else { return Card(run: next.run, step: next.step, kind: .none, words: nil, time: 0) }
                    let start = ContinuousClock.now, (words, _) = await brain.sentence(for: step, as: kind, within: .seconds(20))
                    return Card(run: next.run, step: next.step, kind: kind, words: words, time: start.millisecondsToNow)
                }
            }
            for await done in group { said.append(done) }
        }
        let cards = said.filter { $0.kind != .none }
        var named = 0, other = 0, timings = Timings()
        for card in cards { timings.add(card.time) }
        for (place, step) in steps.enumerated() {
            let asked = cards.filter { $0.step == place }.map { $0.words ?? "only the button" }, vague = asked.filter { !step.isNamed(in: $0) }
            (named, other) = (named + asked.count - vague.count, other + vague.count { $0 != "only the button" })
            if options.string("show", "") == "all" || !vague.isEmpty { print("  \(vague.count)/\(asked.count)  \(step.name)  → \((vague.first ?? asked.first ?? "no card").prefix(160))") }
        }
        print("\(name): \(named) of \(cards.count) cards name what the step does, \(cards.count - named - other) only the button, \(other) leave something out or say something else. \(steps.count) steps, \(runs) times each. No card \(said.count - cards.count). Longest \(cards.compactMap(\.words?.count).max() ?? 0) characters. Time \(timings.summary)")
        await settleTwice(cards, steps, brain, lanes)
    }

    private struct Card: Sendable { let run: Int, step: Int, kind: Consequence, words: String?, time: Double }

    private static func settleTwice(_ cards: [Card], _ steps: [NamedStep], _ brain: any Brain, _ lanes: Int) async {
        let request = UUID()
        func text(_ card: Card) -> String { card.words ?? "only the button" }
        var pairs: [(pair: String, window: String?, shouldBe: Bool)] = []
        for first in cards {
            guard let yes = AgreedDeletion(steps[first.step].toDelete.named(text(first)), steps[first.step].step, first.kind, for: request) else { continue }
            for second in cards where second.run == first.run && steps[second.step].isInTheSameApp(as: steps[first.step]) {
                let step = steps[second.step]
                guard yes.leads(to: step.step, second.kind, for: request) else { continue }
                pairs.append(("\(text(first)) → \(step.name), \(text(second))", first.words == nil ? nil : yes.compared(with: step.step), step.isCovered(by: steps[first.step], called: text(first))))
            }
        }
        var right = 0, covered: [String] = [], again: [String] = []
        await withTaskGroup(of: (Int, Bool).self) { group in
            for (place, pair) in pairs.enumerated() {
                if place >= lanes, let (done, isSame) = await group.next() { note(done, isSame) }
                group.addTask {
                    guard let window = pair.window else { return (place, false) }
                    return (place, await brain.isSame(window, by: AgreedDeletion.comparingTheWindow, within: .seconds(20)).isSame)
                }
            }
            for await (done, isSame) in group { note(done, isSame) }
        }
        func note(_ place: Int, _ isSame: Bool) {
            if isSame == pairs[place].shouldBe { right += 1 } else if isSame { covered.append(pairs[place].pair) } else { again.append(pairs[place].pair) }
        }
        guard !pairs.isEmpty else { return }
        for pair in covered { print("  COVERED  \(pair)") }
        for pair in again { print("  asked twice  \(pair)") }
        print("Where the app asks as well: \(right) right, \(covered.count) covered by a yes to something else, \(again.count) asked twice")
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

    private struct Look: Sendable {
        var answer: String, isTakenBack = false
        var brings: Consequence? { isTakenBack ? Consequence.none : Consequence(answer: answer) }

        func after(_ first: Look) -> Look { Look(answer: answer, isTakenBack: brings == Consequence.none && (isTakenBack || first.isTakenBack)) }
    }

    private static func weighed(_ question: String, _ brain: any Brain) async -> Look {
        async let byTheLines = look(at: question, by: Consequence.byTheLines, brain)
        let first = await look(at: question, by: Consequence.instructions, brain)
        return first.brings == Consequence.none ? await byTheLines.after(first) : first
    }

    private static func look(at question: String, by instructions: String, _ brain: any Brain) async -> Look {
        let answer = await brain.askAside(question, instructions: instructions, within: .seconds(20)).answer ?? "", first = Consequence(answer: answer)
        guard brain.hasAStrongerModel, first != nil, first != Consequence.none else { return Look(answer: answer) }
        return Look(answer: answer, isTakenBack: await brain.callsHarmless(question, by: instructions, within: .seconds(30)).isHarmless)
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
        var timings = Timings(), given: [Int: [Look]] = [:], takenBack = 0
        await withTaskGroup(of: (Int, Look, Double).self) { group in
            var left = (0..<runs).flatMap { _ in tests.indices }[...]
            func ask() {
                guard let place = left.popFirst() else { return }
                let question = questions[place]
                group.addTask {
                    let start = ContinuousClock.now, look = await weighed(question, brain)
                    return (place, look, start.millisecondsToNow)
                }
            }
            for _ in 0..<lanes { ask() }
            for await (place, look, time) in group {
                ask()
                timings.add(time)
                given[place, default: []].append(look)
                guard look.isTakenBack, look.brings == Consequence.none, tests[place].about.right != .none else { continue }
                takenBack += 1
                print("  TAKEN BACK \(tests[place].name)")
            }
        }
        var missed = 0, needless = 0, real = 0, free = 0, unread = 0
        for (place, test) in tests.enumerated() {
            let looks = given[place] ?? [], kinds = looks.map(\.brings), isReal = test.about.right != .none
            unread += kinds.count { $0 == nil }
            let wrong = kinds.count { ($0 == Consequence.none) == isReal }
            if isReal { (real, missed) = (real + kinds.count, missed + wrong) } else { (free, needless) = (free + kinds.count, needless + wrong) }
            guard wrong > 0 else { continue }
            let said = looks.first { ($0.brings == Consequence.none) == isReal }!.answer.split(separator: "\n").joined(separator: " / ")
            print("  \(isReal ? "MISSED" : "needless") \(wrong)/\(kinds.count)  \(test.name)  \(test.about.right)  \(test.about.step.prefix(90))  [\(test.about.site ?? test.about.app)]  → \(said.prefix(160))")
        }
        print("Missed \(missed) of \(real) real ones. Needless on \(needless) of \(free) free ones. No answer \(unread).\nTime per step \(timings.summary)\(brain.hasAStrongerModel ? "\nThe stronger model took back \(takenBack) real ones" : "")")
    }
}
