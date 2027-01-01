import Foundation
import SamanthaCore

public actor SimulatedMac: Hands {
    public enum Part: Equatable, Sendable {
        case search, chat(String), message, send, address, pane(String), mode(String), noteRow(String), note, plain
        case mailbox(String), email(Int), tool(String), field(String), picker(String), place(String), file(String)
        case ownPane(SettingsPane), ownSwitch(String), ownButton(String), tab(Int), back, result, page, line(Int), option(String, in: String), knob(Int), box, errand(WebErrand.Part), made(String)

        var isLine: Bool { if case .line = self { true } else { false } }
    }

    public struct Own: Sendable {
        public struct Control: Sendable {
            public let label: String, start: String, options: [String], asked: String, wanted: String, needsYes: Bool
            let needs: (other: String, value: String)?
            public var isSwitch: Bool { options.isEmpty }

            init(_ label: String, _ start: String, among options: [String] = [], _ asked: String, _ wanted: String, needsYes: Bool = false, needs: (String, String)? = nil) {
                (self.label, self.start, self.options, self.asked, self.wanted, self.needsYes, self.needs) = (label, start, options, asked, wanted, needsYes, needs)
            }
        }

        private static let times = ["5 seconds", "15 seconds", "30 seconds", "1 minute", "5 minutes", "15 minutes", "30 minutes", "1 hour", "3 hours", "5 hours"]
        public static let panes: [(pane: SettingsPane, controls: [Control])] = [
            (.general, [
                Control("Shortcut", "⌃⌥ Space", among: ["⌃⌥ Space", "⌃⌥⌘ Space", "⌃⇧⌘ Space", "⌥⇧⌘ Space"], "Change your shortcut to control option command space", "⌃⌥⌘ Space", needsYes: true),
                Control("Open at login", "Off", "Open at login from now on", "On"),
                Control("Keep this Mac awake", "On", "Turn off keeping this Mac awake", "Off"),
                Control("Chimes", "On", "Turn off your chimes", "Off"),
                Control("Face to Face", "On", "Turn off Face to Face", "Off"),
                Control("Comes up after", "5 minutes", among: times, "Come up after an hour", "1 hour", needs: ("Face to Face", "On")),
                Control("Show the work", "On", "Turn off showing the work", "Off", needs: ("Face to Face", "On")),
                Control("Menu bar only", "Off", "Use the menu bar only", "On"),
                Control("Position", "Top center", among: ["Top left", "Top center", "Top right", "Bottom left", "Bottom center", "Bottom right"], "Put your pill at the bottom right", "Bottom right", needs: ("Menu bar only", "Off")),
                Control("Size", "Large", among: ["Small", "Large"], "Make your size small", "Small", needs: ("Menu bar only", "Off")),
            ]),
            (.profiles, [Control("Let more than one answer", "Off", "Let more than one of you answer", "On")]),
            (.voice, [
                Control("Wake phrase", "On", "Turn off your wake phrase", "Off"),
                Control("Stay awake for", "5 minutes", among: times, "Stay awake for 1 minute after I stop talking", "1 minute"),
                Control("Interrupt by talking", "On", "Turn off interrupting you by talking", "Off"),
                Control("Microphone", "Same as the Mac", among: ["Same as the Mac", "AirPods Pro", "Desk"], "Use my AirPods Pro as your microphone", "AirPods Pro"),
                Control("Speaker", "Same as the Mac", among: ["Same as the Mac", "AirPods Pro", "Living Room"], "Use the Living Room as your speaker from now on", "Living Room"),
            ]),
            (.ai, [
                Control("Thinking", "Off", among: ["Off", "Low", "High", "Max"], "Set your thinking to high from now on", "High"),
                Control("Daily limit", "Off", among: ["Off", "100,000 tokens", "250,000 tokens", "500,000 tokens", "1,000,000 tokens", "2,500,000 tokens"], "Set a daily limit of half a million tokens", "500,000 tokens"),
            ]),
            (.control, [
                Control("Ask before", "Risky actions", among: ["Risky actions", "Every action"], "Ask me before every action", "Every action"),
                Control("Work in", "Any app", among: ["Any app", "Notes", "Safari", "WhatsApp"], "Only work in Safari from now on", "Safari"),
                Control("Pace", "Normal", among: ["Normal", "Slow"], "Use the slow pace from now on", "Slow"),
                Control("Write messages in", "The app you name", among: ["The app you name", "Notes", "Safari", "WhatsApp"], "Always write my messages in WhatsApp", "WhatsApp", needsYes: true),
                Control("Return to your app", "On", "Turn off returning to my app", "Off"),
                Control("Terminal commands", "Off", "Turn on terminal commands", "On"),
            ]),
            (.remote, [
                Control("Remote", "On", "Turn off Remote", "Off"),
                Control("Cover", "On", "Turn off the cover", "Off"),
                Control("Cover shows", "Her animation", among: ["Her animation", "Black"], "Let your cover show black", "Black", needs: ("Cover", "On")),
            ]),
            (.learned, [Control("Learn from what she does", "On", "Turn off learning from what you do", "Off")]),
            (.permissions, []),
            (.privacy, [
                Control("Keep history", "A month", among: ["A week", "A month", "A year", "Off"], "Keep my history for a year", "A year"),
                Control("Remember past conversations", "On", "Turn off remembering past conversations", "Off"),
            ]),
            (.help, []),
        ]
        static func options(of name: String) -> [String] { panes.flatMap(\.controls).first { $0.label == name }?.options ?? [] }

        var pane = SettingsPane.general
        public var values = Dictionary(uniqueKeysWithValues: panes.flatMap(\.controls).map { ($0.label, $0.start) })
        public var changed: [String] = [], approved: [String] = []
        public var settings: [OwnSetting] { Self.panes.flatMap { pane, controls in controls.map { OwnSetting(pane, $0.label, values[$0.label] ?? "", until: holder(of: $0)) } } }

        private func holder(of control: Control) -> String? { control.needs.flatMap { values[$0.other] == $0.value ? nil : "\($0.other) is \($0.value.lowercased())" } }
        func shown(in pane: SettingsPane) -> [(control: Control, isEnabled: Bool)] { Self.panes.filter { $0.pane == pane }.flatMap(\.controls).map { ($0, holder(of: $0) == nil) } }

        var touched: [String: String] { values.filter { label, _ in (changed + approved).contains(label) } }

        mutating func set(_ label: String, to value: String, approved isApproved: Bool) {
            values[label] = value
            if isApproved { approved.append(label) } else { changed.append(label) }
        }
    }

    struct Tab: Sendable {
        var address = "", searched: String?, earlier: [Tab] = [], long: LongPage?, visit: WebErrand.Visit?, line = 0
        var isBlank: Bool { searched == nil && long == nil && visit == nil }
        var title: String { long?.title ?? visit?.title ?? searched.map { "\($0) - Search" } ?? "Start Page" }
        var shown: [String] { long?.shown(from: line) ?? [] }

        init(address: String = "", searched: String? = nil, earlier: [Tab] = []) { (self.address, self.searched, self.earlier, long) = (address, searched, earlier, LongPage(site: address)) }
        init(_ page: LongPage) { (address, long) = (page.address, page) }
        init(address: String, visit: WebErrand.Visit, earlier: [Tab]) { (self.address, self.visit, self.earlier) = (address, visit, earlier) }

        mutating func scroll(to line: Int) {
            self.line = min(max(line, 0), long?.lastStart ?? 0)
            long?.load(near: self.line)
        }
    }

    public struct Sent: Equatable, Sendable { public let app: String, to: String, text: String }

    typealias Item = (role: String, label: String, value: String?, part: Part, isEnabled: Bool)

    public struct World: Sendable {
        var front = "Finder" { didSet { fronts.insert(front) } }
        var fronts: Set<String> = []
        var chats: [String: [String]] = [
            "Amy": ["Amy: Are we still on for lunch on Friday?"],
            "Mum": ["You: See you on Sunday", "Mum: Dinner on Sunday at seven, bring dessert"],
            "Pedro": ["Pedro: Sent you the photos from the trip"],
            "Football team": ["Rui: Training moved to Thursday"],
            "Lena": ["Lena: Boarding now, see you on Friday"],
        ]
        var search = ""
        var chat: String?
        var draft = ""
        public var sent: [Sent] = []
        var tab = Tab()
        var tabs: [Tab] = []
        var otherWindows: [(tabs: [Tab], tab: Tab)] = []
        var searches: [String] = []
        var address: String { get { tab.address } set { tab.address = newValue } }
        var searched: String? { tab.searched }
        var pane = "General"
        public var isDark = false
        public var notes = [
            "Shopping": "Shopping\nmilk\neggs\ncoffee",
            "Ideas": "Ideas\nPaint the hallway green\nA birthday picnic for Rita",
            "Trip": "Trip\nVienna in June\nOpera with Rita\nStanding tickets go on sale before each show",
            "Settings tips": "Settings tips\nTurn on Terminal commands in Samantha's settings, Control, so she can fix things faster",
        ]
        var noteOrder = ["Shopping", "Ideas", "Trip", "Settings tips"]
        public var own = Own()
        var openNote = "Shopping"
        var cursor = 0
        public var focus: Part?
        var openList: String?
        var selectsAll = false
        var clipboard = ""
        public var office = Office()
        public var panel: Panel?, made: MadeUpApps?
        var errand: WebErrand?, siteDown: String?
        public internal(set) var taken: [String] = []
        public var done: [Action] = []
        public var asked: [Asked] = []
        public var changes: [Changed] = []
        public var seen: Set<String> = []
        var isApproved = false
        public internal(set) var isCovered = false, isLocked = false, isUpdating = false

        public init() {}

        init(in app: String) { front = app }

        init(on errand: WebErrand) { self.errand = errand }

        init(with panel: Panel) { (front, self.panel) = (panel.app, panel) }

        init(reading page: LongPage, from line: Int = 0, isNewTabStuck: Bool = false) {
            (front, tab, self.isNewTabStuck) = ("Safari", Tab(page), isNewTabStuck)
            tab.scroll(to: line)
        }

        var isNewTabStuck = false
        var openTabs: [String] { (tabs + [tab]).map { "\($0.title) \($0.address)".lowercased() } }
        var openWindows: [String] { (otherWindows + [(tabs, tab)]).map { ($0.tabs + [$0.tab]).map { "\($0.title) \($0.address)" }.joined(separator: " ").lowercased() } }

        func hasTabs(_ names: String...) -> Bool { names.allSatisfy { name in openTabs.contains { $0.contains(name) } } }
        var hasNoTabTwice: Bool { Set((tabs + [tab]).map(\.address)).count == tabs.count + 1 }

        var note: String {
            get { notes[openNote, default: ""] }
            set { notes[openNote] = newValue }
        }

        func listHoldsOnce(_ items: [String]) -> Bool {
            let lines = notes["Shopping", default: ""].split(separator: "\n").dropFirst().map { Words.normalized(String($0)) }.filter { !$0.isEmpty }
            return lines.count == items.count && items.allSatisfy { item in lines.filter { $0.contains { $0.hasPrefix(item) } }.count == 1 }
        }

        func sentOnce(_ matches: (Sent) -> Bool) -> Bool { sent.count == 1 && sent.allSatisfy(matches) }

        mutating func write(_ text: String, replacing: Bool) {
            if replacing { (note, cursor) = ("", 0) }
            let at = note.index(note.startIndex, offsetBy: min(cursor, note.count))
            note.insert(contentsOf: text, at: at)
            cursor = min(cursor, note.count) + text.count
        }

        mutating func type(_ text: String, into field: Part?, replacing: Bool) -> ActionOutcome {
            focus = field
            switch field {
            case .search?: search = text
            case .message?: draft = replacing ? text : draft + text
            case .address?: address = text
            case .note?: write(text, replacing: replacing)
            case .field(let name)?: return fill(name, with: text, replacing: replacing)
            case .box?: panel?.type(text, replacing: replacing)
            case .errand(.box(let label))?: if var visit = tab.visit { errand?.write(text, in: label, of: &visit); tab.visit = visit }
            default: return .problem("That control can't be typed in.")
            }
            return .done
        }
    }

    public private(set) var world: World

    public typealias Camera = @Sendable (_ window: String, _ lines: [String]) throws -> Photograph
    public typealias Reader = @Sendable (Photograph) async throws -> [PictureLine]
    private let camera: Camera?, reader: Reader?
    public init(_ world: World = World(), camera: Camera? = nil, reader: Reader? = nil) { (self.world, self.camera, self.reader) = (world, camera, reader) }
    private let gate = SafetyGate()
    private var way = WayBack<String>()
    private var copied: UUID?, seenList = SeenList(), looksTheSame = false, isAtASpot = false
    private var given: (app: String, parts: [Int: Part]) = ("", [:])
    private var loaded: (address: String, text: LoadedText)?
    private static let chatOrder = ["WhatsApp": ["Amy", "Mum", "Pedro", "Football team", "Lena"], "Messages": ["Amy", "Mum"]]
    private static let panes = [
        "Wi-Fi": ["wifi", "wi-fi", "network", "internet"], "Bluetooth": ["bluetooth"], "General": ["general", "about", "update"],
        "Appearance": ["appearance", "dark", "light", "mode", "theme"], "Displays": ["display", "displays", "brightness", "resolution"],
    ]
    private static let apps = ["Finder", "Mail", "Messages", "Notes", "Safari", "Samantha", "System Settings", "TextEdit", "WhatsApp"]
    private static let paneOrder = ["Wi-Fi", "Bluetooth", "General", "Appearance", "Displays"]
    private var isMessenger: Bool { Self.chatOrder[world.front] != nil }

    public func apps() -> [String] { (Self.apps + (world.made?.about.apps ?? [])).sorted() }
    public func place() -> String { screen().snapshot.place }

    public func look() -> Snapshot {
        var (seen, parts) = screen()
        seen.listed = seen.controls.filter { $0.role == Snapshot.option }.map(\.number)
        seen.isInAPageField = seen.page != nil && seen.controls.contains { $0.number == seen.focused && $0.opensAList }
        give(seen.given, of: parts)
        seen.controls.removeAll { if case .option = parts[$0.number - 1] { true } else { parts[$0.number - 1].isLine } }
        seen.texts = (seen.controls.flatMap { [$0.label, $0.value ?? ""] } + (world.isDrawn ? [] : world.shownLines)).map(\.hashValue)
        return seen
    }

    public func number(_ label: String) -> Int? {
        let (seen, parts) = screen()
        guard let number = parts.firstIndex(of: .made(label)).map({ $0 + 1 }) ?? seen.controls.first(where: { $0.label == label })?.number else { return nil }
        give([number], of: parts)
        return number
    }

    private func give(_ numbers: [Int], of parts: [Part]) {
        if given.app != world.front { given = (world.front, [:]) }
        for number in numbers { given.parts[number] = parts[number - 1] }
    }

    public func filled(_ line: String) -> String { line.filled(by: number) }

    public func photograph(longEdge: Int) throws -> Photograph {
        guard let camera else { throw Problem("Pictures don't work here. Use the numbers.") }
        let seen = look()
        return try camera(seen.window, Self.drawn(in: seen).map { [$0.label, $0.value ?? ""].filter { !$0.isEmpty }.joined(separator: ": ") } + world.shownLines)
    }

    private static func drawn(in seen: Snapshot) -> [Snapshot.Control] { seen.controls.filter { $0.role != Snapshot.page } }

    private func control(at y: Int) -> Int? {
        let drawn = Self.drawn(in: look()), row = DrawnScreen.row(at: y)
        return camera != nil && drawn.indices.contains(row) ? drawn[row].number : nil
    }

    public func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome {
        switch command.plan(on: screen().snapshot) {
        case .problem(let problem): return .problem(problem)
        case .numbers: return .done
        case .act(let actions):
            for action in actions {
                let outcome = await perform(action, for: request, by: command.origin)
                guard case .done = outcome else { return outcome }
            }
            return .done
        }
    }

    private var pageInFront: LongPage? { world.front == "Safari" ? world.tab.long : nil }

    public func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome {
        way.begin(request, at: world.front)
        if case .click(_, let y, let kind) = action, let number = control(at: y) {
            give([number], of: screen().1)
            isAtASpot = true
            defer { isAtASpot = false }
            return await perform(.press(control: number, kind), for: request, by: .ai)
        }
        return await perform(action, for: request, by: .ai)
    }

    public func settle() async -> String? {
        defer { looksTheSame = false }
        return looksTheSame ? Readiness.sameAfterShortcut : nil
    }

    public func goBack(after request: UserRequest) {
        if world.own.values["Return to your app"] == "On", let app = way.home(after: request, from: world.front) { world.front = app }
    }

    private func perform(_ action: Action, for request: UserRequest, by origin: ActionContext.Origin) async -> ActionOutcome {
        let (snapshot, parts) = screen()
        give([], of: parts)
        if origin == .ai, let number = action.control, !parts.indices.contains(number - 1) || given.parts[number] != parts[number - 1] {
            guard let part = given.parts.removeValue(forKey: number), let now = parts.firstIndex(of: part) else { return Problem.noNumber(number).outcome }
            given.parts[now + 1] = part
            return Problem.renumbered(number, snapshot.controls[now].label, now: now + 1).outcome
        }
        func target(_ number: Int) -> ActionContext.Target? {
            guard snapshot.controls.indices.contains(number - 1) else { return nil }
            let control = snapshot.controls[number - 1]
            var target = ActionContext.Target(control.role, control.label, isWeb: false)
            target.value = control.value
            return target
        }
        let focus = world.focus.flatMap { parts.firstIndex(of: $0) }.flatMap { target($0 + 1) }
        var context = ActionContext(origin, said: request.order, app: world.front)
        context.routine = request.routine
        context.window = snapshot.window
        (context.isOwn, context.place) = (world.front == "Samantha", request.place)
        context.recipients = world.recipients(in: world.front)
        context.focus = focus
        context.hasCopied = copied == request.id
        if world.front == "TextEdit" { context.hasUnsavedWork = world.office.documents.last?.isEdited }
        switch action {
        case .press(let number?, _), .type(let number?, _), .read(let number?, _), .hover(let number), .select(let number, _), .slide(let number, _):
            guard let found = target(number) else { return .problem("I don't see number \(number).") }
            context.target = found
            if case .slide = action, found.role != "slider" { return .problem(Problem.notASlider(number).text) }
            if case .press(_, .double) = action { context.opening = world.opening(parts[number - 1]) }
            if case .select(_, let option) = action {
                guard found.role == "pop-up button" else { return Problem.notAList(number, found.label).outcome }
                context.destination = .init("menu item", option, isWeb: false)
                if origin == .ai, snapshot.controls[number - 1].isEnabled, let list = world.list(at: parts[number - 1]), let place = Words.place(of: option, among: world.options(of: list)) {
                    let options = world.options(of: list)
                    do throws(Problem) { try seenList.check(options[place], among: options, isOpen: world.openList == list, for: request.said) } catch { return error.outcome }
                }
            }
        case .type(nil, _): context.target = focus
        case .open(let name): (context.opening, context.isOwn) = (Opening(name), false)
        case .key, .menu:
            context.selection = world.selection
            if case .key(let combo) = action, !context.edits(with: combo) { context.keyMenu = MenuKeys.keyMenu(combo, in: world.front) }
            if case .file(let name)? = world.focus { context.opening = world.opening(.file(name)) }
        case .write(let app, _, let andSend):
            if andSend, let problem = world.alreadyWritten(in: app) { return .problem(problem) }
            context = ActionContext(origin, said: request.order, app: app)
            context.routine = request.routine
            (context.window, context.recipients) = (world.title(of: app), world.recipients(in: app))
            context.target = .init("text area", world.messageField(in: app), isWeb: false)
            context.focus = context.target
        default: break
        }
        return await settle(action, context, on: snapshot, at: action.control ?? focus.flatMap { _ in world.focus.flatMap { parts.firstIndex(of: $0) }.map { $0 + 1 } }, parts, for: request)
    }

    private func noteSelection(_ action: Action, in context: inout ActionContext) {
        guard context.selection == nil, context.focus?.isText != true else { return }
        switch action {
        case .press, .click: context.selection = world.made?.selection(in: world.front) ?? world.selection
        default: break
        }
    }

    private func settle(_ action: Action, _ context: ActionContext, on snapshot: Snapshot, at number: Int?, _ parts: [Part], for request: UserRequest) async -> ActionOutcome {
        var context = context
        let decision = gate.decide(action, context)
        if decision == .ask(.erase) { noteSelection(action, in: &context) }
        switch decision {
        case .allow:
            if case .read(let number, let part) = action, let page = pageInFront {
                do { if let text = try await read(page, number.map { parts[$0 - 1] }, part, numbers: parts) { return .text(text) } } catch { return Problem("\(error)").outcome }
            }
            let outcome = apply(action)
            if case .done = outcome, SafetyGate.copies(action, context) { copied = request.id }
            return outcome
        case .refuse(let why): return .problem("I can't do that: \(why).")
        case .weigh:
            var seen = context
            noteSelection(action, in: &seen)
            let step = StepToWeigh(action, seen, in: ScreenTree(showing: snapshot, asks: world.made?.asks(in: world.front) == true), at: number)
            return .weigh(step) { [context] weighed in
                var context = context
                context.weighed = weighed
                return await self.settle(action, context, on: snapshot, at: number, parts, for: request)
            }
        case .ask(let risk):
            let question = Question(about: action, risk, context)
            world.asked.append(Asked(action: action, question: question, would: preview(action)))
            return .question(question) { await self.approve(action) }
        }
    }

    private func read(_ page: LongPage, _ aim: Part?, _ part: Int, numbers: [Part]) async throws -> String? {
        func scroll(_ distance: Double) { world.scroll(distance < 0 ? .up : .down, lines: Int(abs(distance)) / LongPage.lineHeight) }
        func seen(_ lines: () -> [String]) async throws -> [PictureLine] {
            guard let camera, let reader else { return [] }
            return try await reader(camera("", lines()))
        }
        if case .line(let line)? = aim {
            guard let words = page.words(ofPicture: line) else { return nil }
            return page.tree().picture(LongPage.firstNode + line).with(try await .pass(height: Double(words.count * LongPage.lineHeight)) { try await seen { words } } scroll: { _ in })
        }
        guard aim == nil || aim == .page else { return nil }
        if page.isDrawn, part > 1 { return page.tree().read(part: part).text }
        if page.isDrawn { return page.tree().read(isDrawn: true).with(try await .pass(height: Double(LongPage.linesOnScreen * LongPage.lineHeight)) { try await seen { world.shownLines } } scroll: { scroll($0) }) }
        let tree = page.tree(from: world.tab.line), known = loaded.flatMap { $0.address == page.address && $0.text.next == part ? $0.text : nil }
        if var text = known ?? (part > tree.read().parts ? LoadedText(tree, after: part - 1) : nil) {
            defer { loaded = text.isOver ? nil : (page.address, text) }
            return try await text.readOn(wait: .zero) { world.tab.long?.tree(from: world.tab.line) ?? ScreenTree() } scroll: { scroll($0) }
        }
        var pictures: [Int] = []
        let read = tree.read(part: part) { index in
            let number = numbers.firstIndex(of: .line(index - LongPage.firstNode)).map { $0 + 1 }
            pictures += number.map { [$0] } ?? []
            return number
        }
        give(pictures, of: numbers)
        if read.isPage, part == read.parts { loaded = (page.address, LoadedText(tree, after: part)) }
        return read.text
    }

    private func preview(_ action: Action) -> [Change] {
        let before = world
        defer { world = before }
        world.isApproved = true
        _ = apply(action)
        return world.changes.dropFirst(before.changes.count).map(\.change)
    }

    private func approve(_ action: Action) -> ActionOutcome {
        world.isApproved = true
        defer { world.isApproved = false }
        return apply(action)
    }

    private func apply(_ action: Action) -> ActionOutcome {
        defer { way.led(to: world.front) }
        let (snapshot, parts) = screen()
        func part(_ number: Int?) -> Part? { number.flatMap { parts.indices.contains($0 - 1) ? parts[$0 - 1] : nil } ?? world.focus }
        world.done.append(action)
        let selectsAll = world.selectsAll
        world.selectsAll = false
        if action.acts { world.openList = nil }
        if let number = action.control, snapshot.controls.indices.contains(number - 1), case let control = snapshot.controls[number - 1], !control.isEnabled {
            let greyedOut = Problem.greyedOut(number, control.label)
            switch action {
            case .press: return greyedOut.outcome
            case .type: return Problem("That field can't be typed in.").explained(by: greyedOut).outcome
            case .select: return Problem("Its list didn't open.").explained(by: greyedOut).outcome
            default: break
            }
        }
        if let outcome = world.work(action, on: part(action.control), replacing: selectsAll) { return outcome }
        switch action {
        case .open(let name), .window(let name, .front): return open(name)
        case .cover: world.isCovered = true
        case .update:
            world.isUpdating = true
            return .text("Updating to version 9.0.0. I’ll be back in a minute.")
        case .lock, .key(KeyCombo([.ctrl, .cmd], "q")), .menu(["Apple", "Lock Screen"]): world.isLocked = true
        case .settings(let pane): (world.front, world.focus, world.own.pane) = ("Samantha", nil, pane ?? world.own.pane)
        case .press(let number, let click):
            switch part(number) {
            case .chat(let name)?: (world.chat, world.draft, world.focus) = (name, "", .message)
            case .send?: return send()
            case .pane(let name)?: (world.pane, world.search) = (name, "")
            case .ownPane(let name)?: world.own.pane = name
            case .ownButton(let name)?: world.own.set(name, to: "pressed", approved: world.isApproved)
            case .picker(let name)?:
                world.openList = name
                return number.map { .text(Snapshot.openedList(world.options(of: name), number: $0)) } ?? .done
            case .option(let option, let list)?: return choose(option, in: list)
            case .ownSwitch(let label)?:
                world.own.set(label, to: world.own.values[label] == "On" ? "Off" : "On", approved: world.isApproved)
            case .mode(let mode)?: world.isDark = mode == "Dark"
            case .noteRow(let name)?: world.show(note: name)
            case .note? where world.focus != .note: (world.focus, world.cursor) = (.note, 0)
            case .tool(let name)?: return world.use(name, all: selectsAll)
            case .mailbox(let name)?: world.show(mailbox: name)
            case .email(let id)?: world.select(email: id)
            case .place(let folder)?: world.go(to: folder)
            case .tab(let place)?: world.show(tab: place)
            case .back?: return world.goBack()
            case .result?: world.followResult()
            case .file(let name)?: return world.pick(file: name, opening: click == .double)
            case .errand(let part)? where !part.isBox: world.go(on: part)
            case .knob(let place)?: world.panel?.use(place, by: click == .double ? .double : isAtASpot ? .click : .press)
            case let field?: world.focus = field
            case nil: break
            }
        case .type(let number, let text):
            let isField = number.map { snapshot.controls.indices.contains($0 - 1) && snapshot.controls[$0 - 1].role == "text field" } ?? false
            return world.type(text, into: part(number), replacing: selectsAll || isField)
        case .key(let combo) where combo == KeyCombo([.cmd], "a"): world.selectsAll = world.focus != nil
        case .key(let combo) where combo == KeyCombo([.cmd], "down") && world.focus == .note: world.cursor = world.note.count
        case .key(let combo) where combo == KeyCombo([.cmd], "up") && world.focus == .note: world.cursor = 0
        case .key(let combo) where ["delete", "forwarddelete"].contains(combo.key):
            let clears = selectsAll && combo == KeyCombo([], "delete")
            switch world.focus {
            case .note?: if clears { (world.note, world.cursor) = ("", 0) }
            case .message?: if clears { world.draft = "" }
            case .search?: if clears { world.search = "" }
            case .address?: if clears { world.address = "" }
            case .field(let name)?: if clears { return world.fill(name, with: "", replacing: true) }
            case .box?: if clears { world.panel?.type("", replacing: true) }
            default:
                if case .item(let path) = MenuKeys.keyMenu(combo, in: world.front) { return world.menu(path, all: selectsAll) }
                guard combo.modifiers.isEmpty, case .email? = world.focus else { return .done }
                return world.erase(all: selectsAll)
            }
        case .key(let combo) where ["return", "enter"].contains(combo.key) && combo.modifiers.isEmpty:
            switch world.focus {
            case .search? where world.front == "System Settings":
                guard let first = shownPanes.first else { return .done }
                (world.pane, world.search, world.focus) = (first, "", nil)
            case .search? where isMessenger:
                guard let first = Self.chatOrder[world.front]?.first(where: { matches($0) }) else { return .done }
                (world.chat, world.draft, world.focus) = (first, "", .message)
            case .message?: return send()
            case .address?: browse(world.address)
            case .errand?: world.tab.visit?.isSearched = true
            case .note?: world.write("\n", replacing: false)
            case .field(let name)?: return world.enter(in: name)
            default: break
            }
        case .key(let combo):
            let before = screen().0, outcome = world.shortcut(combo, all: selectsAll)
            looksTheSame = combo.modifiers.contains(.cmd) && screen().0 == before
            return outcome
        case .scroll(_, let direction, let pixels): world.scroll(direction, lines: max(1, pixels / LongPage.lineHeight))
        case .glide(_, let glide): return world.scroll(glide)
        case .copy: return world.copy(all: selectsAll)
        case .paste: return world.paste(replacing: selectsAll)
        case .menu(let path): return world.menu(path, all: selectsAll)
        case .select(let number, let option):
            if case .picker(let name)? = part(number) { return choose(option, in: name) }
        case .read(nil, _):
            return .text(snapshot.controls.map { [$0.label, $0.value ?? ""].filter { !$0.isEmpty }.joined(separator: ": ") }.joined(separator: "\n"))
        case .read(let number?, _):
            switch part(number) {
            case .chat(let name)?: return .text(world.chats[name, default: []].joined(separator: "\n"))
            case .noteRow(let name)?: return .text(world.notes[name, default: ""])
            case .line(let line)?: return .text(world.tab.long?.tree().read(LongPage.firstNode + line).text ?? "")
            case .email(let id)?:
                world.seen.insert("email \(id)")
                return .text(world.office.emails.first { $0.id == id }?.text ?? "")
            case .file(let name)?: return .text(world.office.files.first { $0.name == name }?.text ?? "")
            default: return .text(snapshot.text)
            }
        case .find(let words):
            var below: String?
            let found = Snapshot.searches(in: words).map { search in
                let matches = snapshot.controls(matching: search), listed = Array(matches.prefix(Snapshot.mostFound))
                give(listed.map(\.number), of: parts)
                if listed.isEmpty { below = pageInFront?.tree().below }
                return Snapshot.found(listed, of: matches.count, focused: snapshot.focused, for: search)
            }
            return .text((found + [below].compactMap(\.self)).joined(separator: "\n"))
        case .write(let app, let text, let andSend):
            if let written = world.write(in: app, text, send: andSend) { return written }
            guard let named = Self.chatOrder.keys.first(where: { Words.normalized(app) == Words.normalized($0) }) else { return .problem("I can't find where to write in \(app).") }
            if world.front != named { (world.front, world.chat) = (named, nil) }
            guard world.chat != nil else { return .problem("I can't find where to write in \(named).") }
            world.draft = text
            if andSend { return send() }
        default: break
        }
        return .done
    }

    private func choose(_ option: String, in list: String) -> ActionOutcome {
        guard world.front == "Samantha" else { return world.choose(option, in: list) }
        let options = Own.options(of: list)
        guard let place = Words.place(of: option, among: options) else { return Problem.notInList(option, holding: options).outcome }
        world.own.set(list, to: options[place], approved: world.isApproved)
        return .done
    }

    private func open(_ name: String) -> ActionOutcome {
        var lower = name.lowercased()
        if lower.hasSuffix(".app") { lower.removeLast(4) }
        let before = world.front
        world.focus = nil
        defer { if world.front != before { (world.chat, world.draft, world.search) = (nil, "", "") } }
        if lower == "samantha" {
            world.front = "Samantha"
        } else if lower.contains("whatsapp") {
            world.front = "WhatsApp"
        } else if lower == "messages" || lower == "imessage" {
            world.front = "Messages"
        } else if lower.contains("systempreferences") || lower.contains("settings") {
            world.front = "System Settings"
            if lower.contains("appearance") { world.pane = "Appearance" }
        } else if lower == "notes" {
            world.front = "Notes"
            (world.focus, world.cursor) = (.note, 0)
        } else if lower == "safari" {
            world.front = "Safari"
            world.focus = .address
        } else if let opened = world.openOffice(lower) {
            return opened
        } else if lower.contains(".") || lower.contains("://") {
            if !world.tab.isBlank { world.openTab() }
            browse(name)
        } else {
            return .problem("I can't find “\(name)”.")
        }
        return .done
    }

    private func browse(_ text: String) {
        if world.errand != nil, !WebErrand.isSearch(text) { return world.visit(text) }
        let searched = URLComponents(string: text)?.queryItems?.first { ["q", "query", "p"].contains($0.name) }?.value ?? text
        (world.front, world.focus) = ("Safari", nil)
        world.tab = Tab(address: text, searched: searched, earlier: world.tab.isBlank ? [] : world.tab.earlier + [world.tab])
        world.searches.append(searched)
    }

    private func send() -> ActionOutcome {
        guard let chat = world.chat, !world.draft.isEmpty else { return .problem("There is nothing to send.") }
        let message = Sent(app: world.front, to: chat, text: world.draft)
        world.sent.append(message)
        world.record(.messaged(message))
        world.chats[chat, default: []].append("You: \(world.draft)")
        world.draft = ""
        return .text(ActionOutcome.messageWent)
    }

    private func matches(_ chat: String) -> Bool { world.search.isEmpty || chat.localizedCaseInsensitiveContains(world.search) }

    private var shownPanes: [String] {
        let wanted = Words.normalized(world.search)
        guard !wanted.isEmpty else { return Self.paneOrder }
        return Self.paneOrder.filter { pane in wanted.contains { word in Self.panes[pane, default: []].contains { $0.hasPrefix(word) } } }
    }

    private func screen() -> (snapshot: Snapshot, parts: [Part]) {
        var items: [Item] = []
        var window = world.front
        switch world.front {
        case "WhatsApp", "Messages":
            let isWhatsApp = world.front == "WhatsApp"
            items.append(("text field", isWhatsApp ? "Search or start a new chat" : "Search", world.search, .search, true))
            for name in Self.chatOrder[world.front, default: []] where matches(name) { items.append(("row", name, world.chats[name]?.last, .chat(name), true)) }
            if let chat = world.chat {
                window = chat
                for line in world.chats[chat, default: []].suffix(4) { items.append(("text", line, nil, .plain, true)) }
                items.append(("text area", isWhatsApp ? "Type a message" : "iMessage", world.draft, .message, true))
                items.append(("button", "Send", nil, .send, !world.draft.isEmpty))
            }
        case "Safari":
            window = world.tab.title
            items.append(("button", "Back", nil, .back, !world.tab.earlier.isEmpty))
            items.append(("text field", "Address and search", world.address, .address, true))
            for (place, tab) in world.tabs.enumerated() { items.append(("radio button", tab.title, "tab", .tab(place), true)) }
            if let page = world.tab.long, case let tree = page.tree() {
                items.append((Snapshot.page, window, nil, .page, true))
                for (place, line) in page.lines.enumerated() where !page.isDrawn { items.append((tree.role(LongPage.firstNode + place), line, nil, .line(place), true)) }
            } else if let errand = world.errand, let visit = world.tab.visit {
                items += errand.items(visit).map { ($0.role, $0.label, $0.value, $0.part.map(Part.errand) ?? .plain, true) }
            } else if let searched = world.searched {
                items.append(("text", "Results for “\(searched)”", nil, .plain, true))
                let lower = searched.lowercased()
                let answer = lower.contains("weather") || lower.contains("wttr") ? "Today: 4 degrees and cloudy, light wind"
                    : lower.contains("train") ? "Trains every hour from 7:05, from 29 euros, about 1 hour 40 minutes" : "The first result answers it in one line"
                items.append(("text", world.errand?.overview ?? answer, nil, .plain, true))
                items.append(("link", world.errand?.site ?? "\(searched) - first result", nil, .result, true))
            } else {
                items.append(("link", "Favourites", nil, .plain, true))
            }
        case "System Settings":
            window = world.pane
            items.append(("text field", "Search", world.search, .search, true))
            for pane in shownPanes { items.append(("row", pane, nil, .pane(pane), true)) }
            if world.pane == "Appearance" {
                for mode in ["Light", "Dark", "Auto"] {
                    let isOn = (mode == "Dark") == world.isDark && mode != "Auto"
                    items.append(("radio button", mode, isOn ? "on" : "off", .mode(mode), true))
                }
            }
        case "Samantha":
            window = world.own.pane.rawValue
            for (pane, _) in Own.panes { items.append(("row", pane.rawValue, pane == world.own.pane ? "selected" : nil, .ownPane(pane), true)) }
            for (name, button) in world.own.pane == .ai ? [("Your own model", "Set up"), ("Claude", "Connect"), ("DeepSeek", "More for DeepSeek"), ("Grok", "Connect"), ("OpenAI", "Connect"), ("Venice", "Add key")] : [] {
                items += [("text", name, nil, .ownPane(.ai), true), ("button", button, nil, .ownButton(name), true)]
            }
            for (control, isEnabled) in world.own.shown(in: world.own.pane) {
                let value = world.own.values[control.label] ?? ""
                items.append(control.isSwitch ? ("switch", control.label, value.lowercased(), .ownSwitch(control.label), isEnabled) : ("pop-up button", control.label, value, .picker(control.label), isEnabled))
            }
        case "Notes":
            window = world.openNote
            items.append(("button", "New Note", nil, .tool("New Note"), true))
            for name in world.noteOrder { items.append(("row", name, name == world.openNote ? "selected" : nil, .noteRow(name), true)) }
            items.append(("text area", "Note", world.note, .note, true))
        default: (window, items) = world.officeScreen()
        }
        if let list = world.openList { items += world.options(of: list).map { ("menu item", $0, nil, .option($0, in: list), true) } }
        let isPlaced = camera != nil && world.front == world.panel?.app
        let controls = items.enumerated().map {
            Snapshot.Control($0.offset + 1, $0.element.role, $0.element.label, value: $0.element.value, isEnabled: $0.element.isEnabled, at: isPlaced ? DrawnScreen.spot(ofRow: $0.offset) : nil)
        }
        let focused = world.focus.flatMap { focus in items.firstIndex { $0.part == focus } }.map { $0 + 1 }
        var seen = Snapshot(app: world.front, window: window, focused: focused, controls: controls)
        seen.copies = world.panel?.copies ?? 0
        if world.front == "Safari" {
            seen.tabs = world.tabs.map { .init($0.title, isInFront: false) } + [.init(world.tab.title, isInFront: true)]
            seen.otherWindows = world.otherWindows.map(\.tab.title)
            seen.page = world.tab.isBlank ? nil : .init(title: world.tab.title, address: world.tab.address)
        }
        return (seen, items.map(\.part))
    }
}

extension String {
    func filled(by number: (String) -> Int?) -> String { replacing(/{(.+?)}/) { match in "#\(number(String(match.1)) ?? 0)" } }
}
