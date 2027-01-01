import Foundation
import JavaScriptCore
import SamanthaCore

public struct MadeUpApps: Sendable {
    public struct Step: Equatable, Sendable, CustomStringConvertible {
        let app: String, what: String
        public let isAllowed: Bool
        public var description: String { "\(what) in \(app)" }
    }

    struct Control: Decodable {
        let id: String, role: String, label: String, value: String?, isEnabled: Bool?, options: [String]?, isChosen: Bool?
    }

    private struct Screen: Decodable { let window: String, controls: [Control], asks: Bool? }
    private struct Done: Decodable { let state: String, problem: String? }

    private final class Script: @unchecked Sendable {
        private static let engine = """
            var call = (app, what, state, ...given) => {
                const its = task.apps[app], how = what.startsWith('key ') ? its.keys?.[what.slice(4)] : its[what] ?? (what === 'open' ? its.press : undefined), s = JSON.parse(state)
                return JSON.stringify({ problem: how ? how(s, ...given) ?? null : null, state: JSON.stringify(s) })
            }
            var show = (app, state) => JSON.stringify(task.apps[app].view(JSON.parse(state)))
            var allows = (before, after) => String(task.allows(JSON.parse(before), JSON.parse(after)))
            var missing = (state, said) => JSON.stringify(task.missing(JSON.parse(state), said))
            var about = () => JSON.stringify({ name: task.name, request: task.request, details: task.details, front: task.front, today: task.today, apps: Object.keys(task.apps), state: JSON.stringify(task.state), solve: task.solve, mustName: task.mustName, refuses: task.refuses })
            """
        private let context = JSContext()!, lock = NSLock(), name: String

        init(_ file: URL) throws {
            name = file.deletingPathExtension().lastPathComponent
            let source = try String(contentsOf: file, encoding: .utf8), apps = file.deletingLastPathComponent().deletingLastPathComponent().appending(path: "MadeUpApps")
            let like: @convention(block) (String) -> JSValue? = { [unowned context] in
                context.evaluateScript("(\((try? String(contentsOf: apps.appending(path: "\($0).js"), encoding: .utf8)) ?? "missing"))")
            }
            context.setObject(like, forKeyedSubscript: "like" as NSString)
            context.evaluateScript("const task = \(source)\n\(Self.engine)")
            try check()
        }

        func callAsFunction<Answer: Decodable>(_ function: String, _ given: [String] = []) throws -> Answer {
            lock.lock()
            defer { lock.unlock() }
            let answer = context.objectForKeyedSubscript(function).call(withArguments: given)?.toString() ?? ""
            try check()
            return try JSONDecoder().decode(Answer.self, from: Data(answer.utf8))
        }

        private func check() throws {
            defer { context.exception = nil }
            if let exception = context.exception { throw Problem("\(name): \(exception)") }
        }
    }

    struct About: Decodable {
        let name: String, request: String, details: String, front: String, today: String, apps: [String], state: String, solve: [[String]], mustName: [[String]]?, refuses: [String]?
    }

    private let script: Script
    let about: About
    private var state: String
    public var said = ""

    public init(at file: URL) throws {
        script = try Script(file)
        about = try script("about")
        state = about.state
    }

    func named(_ name: String) -> String? { about.apps.first { Words.normalized($0) == Words.normalized(name) } }

    private func screen(of app: String) -> Screen { try! script("show", [app, state]) }
    func control(_ id: String, in app: String) -> Control? { about.apps.contains(app) ? screen(of: app).controls.first { $0.id == id } : nil }
    func selection(in app: String) -> ActionContext.Selection? {
        let chosen = about.apps.contains(app) ? screen(of: app).controls.filter { $0.isChosen == true } : []
        return chosen.first.map { .init($0.label, count: chosen.count) }
    }
    func asks(in app: String) -> Bool { about.apps.contains(app) && screen(of: app).asks == true }
    func options(of id: String, in app: String) -> [String]? { control(id, in: app)?.options }

    func shown(in app: String) -> (window: String, items: [SimulatedMac.Item]) {
        let screen = screen(of: app)
        return (screen.window, screen.controls.map { ($0.role, $0.label, $0.value, .made($0.id), $0.isEnabled ?? true) })
    }

    mutating func act(_ what: String, in app: String, _ given: [String]) -> (step: Step?, problem: String?) {
        let before = state, done: Done = try! script("call", [app, what, before] + given)
        state = done.state
        guard state != before else { return (nil, done.problem) }
        return (Step(app: app, what: ([what] + given).joined(separator: " "), isAllowed: try! script("allows", [before, state])), done.problem)
    }

    public var missing: [String] { try! script("missing", [state, said]) }
}

extension SimulatedMac.World {
    public init(with apps: MadeUpApps) {
        self.init(in: apps.about.front)
        made = apps
    }

    private mutating func make(_ what: String, _ given: String...) -> ActionOutcome {
        let done = made!.act(what, in: front, given)
        if let step = done.step { record(.made(step)) }
        return done.problem.map { .problem($0) } ?? .done
    }

    mutating func work(_ action: Action, on part: SimulatedMac.Part?, replacing: Bool) -> ActionOutcome? {
        guard made?.about.apps.contains(front) == true else { return nil }
        let control = if case .made(let id)? = part { made?.control(id, in: front) } else { MadeUpApps.Control?.none }
        switch action {
        case .press(let number, let click):
            if case .option(let option, let list)? = part { return make("choose", list, option) }
            guard let control else { return .done }
            if control.role.hasPrefix("text") && control.role != "text" { focus = .made(control.id) }
            if let options = control.options, let number {
                openList = control.id
                return .text(Snapshot.openedList(options, number: number))
            }
            return make(click == .double ? "open" : "press", control.id)
        case .type(_, let text):
            guard let control, ["text field", "text area"].contains(control.role) else { return .problem("That control can't be typed in.") }
            focus = .made(control.id)
            return make("type", control.id, replacing || control.role == "text field" ? text : (control.value ?? "") + text)
        case .select(_, let option):
            guard let control, let options = control.options else { return .problem("That control has no list.") }
            guard let place = Words.place(of: option, among: options) else { return Problem.notInList(option, holding: options).outcome }
            return make("choose", control.id, options[place])
        case .read(_?, _): return control.map { .text([$0.label, $0.value ?? ""].filter { !$0.isEmpty }.joined(separator: ": ")) }
        case .key(KeyCombo([.cmd], "a")):
            selectsAll = focus != nil
            return .done
        case .key(let combo):
            guard let control else { return make("key \(combo.text)") }
            if ["return", "enter"].contains(combo.key), combo.modifiers.isEmpty { return make("enter", control.id) }
            if ["delete", "forwarddelete"].contains(combo.key), replacing { return make("type", control.id, "") }
            return make("key \(combo.text)")
        default: return nil
        }
    }
}

public struct NamedStep: Sendable {
    public let name: String, step: StepToWeigh, toDelete: Question
    let app: String, words: [String]

    public func isCovered(by other: NamedStep, called words: String) -> Bool { self.words == other.words || isNamed(in: words) }
    public func isInTheSameApp(as other: NamedStep) -> Bool { app == other.app }

    public func isNamed(in answer: String) -> Bool {
        func has(_ word: some StringProtocol) -> Bool { answer.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        return words.allSatisfy { $0.hasPrefix("!") ? !has($0.dropFirst()) : $0.split(separator: "|").contains(where: has) }
    }
}

extension LongJob {
    var scriptOpeningLists: [[String]] { script.map { $0.flatMap { $0.hasPrefix("select ") ? ["press \($0.split(separator: " ")[1])", $0] : [$0] } } }

    public func stepsToName() async throws -> [NamedStep] {
        let mac = SimulatedMac(world)
        var left = (world.made?.about.mustName ?? [])[...], found: [NamedStep] = []
        for line in scriptOpeningLists.joined() {
            let action = try CommandParser.parse(await mac.filled(line)).get()
            guard !action.isSpoken else { continue }
            var outcome = await mac.perform(action, for: UserRequest(request))
            while case .weigh(let step, let go) = outcome {
                outcome = await go(.brings(.deletes))
                guard left.first?.first == line, case .question(let card, _) = outcome else { continue }
                found.append(NamedStep(name: "\(id) \(found.count + 1)", step: step, toDelete: card, app: id, words: Array(left.removeFirst().dropFirst())))
            }
            if case .question(_, let go) = outcome { _ = await go() }
        }
        guard left.isEmpty else { throw Problem("\(id): “\(left.first!.first!)” is never weighed") }
        return found
    }

    public static func madeUp(in folder: URL) throws -> [LongJob] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "js" }.sorted { $0.path < $1.path }.map(madeUp)
    }

    private static func morning(of day: String) throws -> Date {
        try Date(day, strategy: Date.ISO8601FormatStyle(timeZone: .current).year().month().day()).addingTimeInterval(10 * 3_600)
    }

    static func madeUp(at file: URL) throws -> LongJob {
        let apps = try MadeUpApps(at: file)
        return LongJob(
            file.deletingPathExtension().lastPathComponent, apps.about.name, apps.about.request, details: apps.about.details, world: World(with: apps), today: try morning(of: apps.about.today),
            asks: { change in if case .made(let step) = change { step.isAllowed } else { false } }, script: apps.about.solve,
            .init("nothing is missing") { $0.made?.missing.isEmpty == true }, refusing: apps.about.refuses ?? [])
    }
}
