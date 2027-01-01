import Foundation

public enum ActionOutcome: Sendable {
    case done
    case landed(String)
    case text(String)
    case problem(String, hint: String = "")
    case lost(String)
    case doneBefore(String)
    case stopped(isBegun: Bool)
    case question(Question, go: @Sendable () async -> ActionOutcome)
    case weigh(StepToWeigh, go: @Sendable (Weighed) async -> ActionOutcome)
}

extension ActionOutcome {
    public static let changedMeanwhile = "The screen changed while I was looking at it, so I left it."
    public static let messageWent = "The message box is empty now, so the message went."
    public var isDone: Bool { switch self { case .done, .landed, .text: true; default: false } }
}

public struct Question: Hashable, Sendable {
    public private(set) var text: String
    public private(set) var button: String?
    public let detail: String?
    public let yes: String, no: String
    public let isGrave: Bool
    public let isMessage: Bool
    let window: String
    private(set) var step = ""
    private(set) var kind = "do this step"
    private(set) var target = StepTarget()
    private(set) var isCheckedOnADevice = false
    public private(set) var isNameless = false, carriesText = false
    public private(set) var isOffer = false
    private var isReadOut = true
    private var press: String?, facts: [String] = [], isInAWindowThatAsks = false

    public func about(_ step: StepToWeigh) -> Question {
        var question = self
        (question.facts, question.isInAWindowThatAsks) = (step.facts, step.asking == .here)
        return question
    }

    public var canBeNamed: Bool { press != nil }

    public func named(_ words: String?) -> Question {
        guard let words, let press else { return self }
        var question = self
        (question.text, question.button) = (words, press)
        question.target.items.append(words)
        return question
    }

    public var isAboutUpdating: Bool { step == Action.update.line }
    public var needsFaceID: Bool { isGrave || isCheckedOnADevice }

    public init(_ text: String, detail: String? = nil, yes: String, no: String, isGrave: Bool = false, isMessage: Bool = false, window: String = "") {
        (self.text, self.detail, self.yes, self.no, self.isGrave, self.isMessage, self.window) = (text, detail, yes, no, isGrave, isMessage, window)
    }

    public init(before sending: Sending, _ when: String) {
        self.init("Send to \(sending.to) \(when) without asking?", detail: (sending.app.isEmpty ? "Only" : "In \(sending.app), only") + " to \(sending.to), once each time", yes: "Allow", no: "Ask each time")
        (isReadOut, kind) = (false, "let this routine send to them without asking each time")
    }

    private static let longestRead = 240
    private var readable: String? { detail?.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    public func isSameMessage(as other: Question) -> Bool {
        isMessage && other.isMessage && readable != nil && (readable, window, target.people, target.places) == (other.readable, other.window, other.target.people, other.target.places)
    }

    public func isAskedForAgain(by said: String) -> Bool {
        if answer(said) == true { return true }
        let message = StepTarget.words(readable ?? "")
        return !message.isEmpty && !Self.turns(said) && !Self.asks(said) && message.isSubset(of: StepTarget.words(said))
    }

    public var spoken: String {
        (isReadOut ? readable : nil).map { "\(text) It says: \($0.cut(to: Self.longestRead))" } ?? text
    }

    public init(about action: Action, _ risk: Risk, _ c: ActionContext) {
        self.init(asked: action, risk, c)
        (isCheckedOnADevice, isOffer, carriesText) = ([.command, .update, .grant].contains(risk), risk == .cover, risk == .leak)
        (kind, target, press) = (Self.kind(of: action, risk, c), StepTarget(of: action, risk, c), Self.press(action, risk, c))
        switch action {
        case .click: isNameless = !isAbout(c)
        case .press: isNameless = c.isOnASite(c.target) && !isAbout(c)
        default: break
        }
    }

    private func isAbout(_ c: ActionContext) -> Bool {
        let isNamed = c.target.map { !$0.label.isEmpty && !$0.isOnlyABox } ?? false
        return isNamed || detail != nil || c.opening != nil || c.selection?.name.isEmpty == false || isMessage && (c.sentBefore || !c.recipients.isEmpty)
    }

    private init(asked action: Action, _ risk: Risk, _ c: ActionContext) {
        if case .key(let combo) = action, !c.edits(with: combo), case .item(let path) = c.keyMenu {
            self.init(asked: .menu(path), risk, c)
            step = Self.step(of: action, isNamed: true)
            return
        }
        let place = Self.place(c)
        let named = c.named(by: action)
        let label = Self.short(named?.label ?? "")
        let menu: String? = if case .menu(let path) = action { path.last.map(Self.short) } else { nil }
        let thing = menu ?? (label.isEmpty ? nil : label)
        let press = thing.map { "Press “\($0)” \(place)?" }
        let isPress = switch action { case .press, .click, .menu: true; default: false }
        let chosen = c.selection.flatMap { $0.name.isEmpty ? nil : $0.text(Self.short($0.name)) }
        let isGrave = risk.isGrave
        let draft = c.focus.flatMap { $0.isText && !$0.isSecure ? $0.value : nil }.flatMap { $0.isEmpty ? nil : $0 }
        if risk == .send {
            let typed: String? = switch action { case .write(_, let text, _), .type(_, let text): text; default: nil }
            let sending = "Send this\(Self.to(c.recipients)) \(place)?"
            let pressing = isPress && c.recipients.isEmpty && !c.sentBefore ? press : nil
            self.init(pressing ?? (c.sentBefore ? "Send it again?" : sending), detail: typed ?? draft, yes: pressing == nil ? "Send" : Self.button(thing), no: pressing == nil ? "Don’t send" : "Don’t",
                      isGrave: Risk.mentionsMoney(c.said), isMessage: true, window: c.thread)
            return
        }
        switch (risk, action) {
        case (.cover, _): self.init("Cover the screen?", yes: "Cover it", no: "Not now")
        case (.lock, _): self.init("Lock this Mac?", yes: "Lock it", no: "Not now")
        case (.update, _): self.init("Update Samantha now?", yes: "Update", no: "Not now")
        case (.schedule, .plan(_, let text, let asked)):
            self.init("Add “\(Self.short(text))” to your schedule?", detail: asked.time.isEmpty ? nil : [asked.date, asked.time].filter { !$0.isEmpty }.joined(separator: " "), yes: "Add it", no: "Don’t")
            isReadOut = false
        case (.schedule, .unplan): self.init("Delete “\(label)” from your schedule?", yes: "Delete", no: "Keep it")
        case (.schedule, _): self.init("Change “\(label)” on your schedule?", yes: "Change it", no: "Don’t")
        case (.leak, _):
            let address = if case .website(let url)? = c.opening { url.absoluteString } else { draft ?? "" }
            self.init("Open “\(Self.short(address))”? It may carry text from your screen.", yes: "Open", no: "Don’t open")
        case (.erase, .key(let combo)) where ["return", "enter"].contains(combo.key):
            let button = Self.short(c.defaultButton?.label ?? "")
            self.init("Press Return \(place)? It may \(button.isEmpty ? "delete something" : "press “\(button)”").", yes: "Press it", no: "Don’t", isGrave: isGrave)
        case (.erase, .key):
            let isThing = !label.isEmpty && ["row", "cell", "list item", "image", "text", "button"].contains(named?.role)
            self.init("Delete \(chosen ?? (isThing ? "“\(label)”" : "what is selected \(place)"))?", yes: "Delete", no: "Keep it", isGrave: isGrave)
        case (.erase, _) where isPress && chosen != nil: self.init("“\(thing ?? "")” \(place), for \(chosen!)?", yes: "Go ahead", no: "Keep it", isGrave: isGrave)
        case (.erase, .drag): self.init("Drop this on “\(label)”?", yes: "Drop it", no: "Keep it", isGrave: isGrave)
        case (.quit, .key(let combo)) where combo.key == "q": self.init("Quit \(c.app)?", yes: "Quit", no: "Keep it open")
        case (.quit, _) where c.hasUnsavedWork == true: self.init("Close this \(place)? It has unsaved work.", yes: "Close", no: "Keep it open")
        case (.command, .run(let command)): self.init("Run this command?", detail: command, yes: "Run", no: "Don’t run")
        case (.command, .write(_, let text, _)), (.command, .type(_, let text)): self.init("Run this \(place)?", detail: text, yes: "Run", no: "Don’t run")
        case (.command, .open(let name)): self.init("Open “\(Self.short(name))”? It can run something on your Mac.", yes: "Open", no: "Don’t open")
        case (.command, .key): self.init("Press this key \(place)? It can run a command.", yes: "Press it", no: "Don’t")
        case (.anything, .type(_, let text)): self.init("Type this \(place)?", detail: text, yes: "Type it", no: "Don’t")
        case (.anything, .write(_, let text, _)): self.init("Write this \(place)?", detail: text, yes: "Write it", no: "Don’t")
        case (.anything, .select(_, let option)): self.init("Choose “\(Self.short(option))” \(place)?", yes: "Choose it", no: "Don’t")
        case (.anything, .key(let combo)): self.init("Press \(combo.text) \(place)?", yes: "Press it", no: "Don’t")
        case (.anything, .paste): self.init("Paste \(place)?", yes: "Paste", no: "Don’t")
        case (.substitute, .open(let name)):
            let host = if case .website(let url)? = c.opening { url.host() ?? url.absoluteString } else { "its website" }
            self.init("\(Self.short(name)) isn’t installed. Open \(host) instead?", yes: "Open", no: "Don’t open")
        case (_, .open(let name)): self.init("Open “\(Self.short(name))”?", yes: "Open", no: "Don’t open", isGrave: isGrave)
        case (_, .slide(_, let percent)):
            let setting = "Set \(thing.map { "“\($0)”" } ?? "a slider") to \(Action.percent(percent)) \(place)?"
            self.init(risk == .unclear ? setting + " I can’t tell what it does." : setting, yes: "Set it", no: "Don’t", isGrave: isGrave)
        case (.unclear, _): self.init(thing.map { "Press “\($0)” \(place)? I can’t tell what it does." } ?? "Press something \(place)? I can’t tell what it does.", yes: "Press it", no: "Don’t")
        default: self.init(press ?? "Go on \(place)?", yes: Self.button(thing), no: "Don’t", isGrave: isGrave)
        }
        step = Self.step(of: action, isNamed: thing != nil)
    }

    private static func press(_ action: Action, _ risk: Risk, _ c: ActionContext) -> String? {
        guard [.pay, .erase, .send, .grant, .command, .anything].contains(risk), risk != .send || c.recipients.isEmpty && !c.sentBefore else { return nil }
        let control: String? = switch action {
        case .press, .click: c.named(by: action)?.label
        case .menu(let path): path.last
        case .key(let combo):
            if case .item(let path) = c.keyMenu { path.last } else if ["return", "enter"].contains(combo.key) { c.defaultButton?.label ?? "" } else { risk == .erase ? nil : "" }
        default: nil
        }
        guard let control else { return nil }
        if !control.isEmpty { return "Presses “\(short(control))” \(place(c))" }
        guard case .key(let combo) = action else { return nil }
        return "Presses \(KeyCombo(combo.modifiers, combo.key == "enter" ? "return" : combo.key).text.capitalized) \(place(c))"
    }

    private static func place(_ c: ActionContext) -> String { c.site.flatMap { $0.isEmpty ? nil : "on \($0)" } ?? "in \(c.app)" }

    private static func step(of action: Action, isNamed: Bool) -> String {
        switch action {
        case .key(let combo) where combo.key == "enter": Action.key(KeyCombo(combo.modifiers, "return")).line
        case .key, .menu: action.line
        default: isNamed ? String(action.line.prefix { $0 != " " }) : action.line
        }
    }

    private static func kind(of action: Action, _ risk: Risk, _ c: ActionContext) -> String {
        switch (risk, action) {
        case (.send, _): c.sentBefore ? "send the message or the post again" : "send the message or the post"
        case (.substitute, _): "open the website in place of the app"
        case (.erase, _): "delete it"
        case (.quit, .key(let combo)) where combo.key == "q": "close the app"
        case (.quit, _): "close the window"
        case (.command, _): "run the command"
        case (.cover, _): "cover the screen"
        case (.lock, _): "lock this Mac"
        case (.update, _): "update Samantha"
        case (.schedule, .plan): "add it to the schedule"
        case (.schedule, .unplan): "delete it from the schedule"
        case (.schedule, _): "change it on the schedule"
        case (_, .open):
            switch c.opening {
            case .website, .link: "open the website"
            case .document: "open the file"
            case .folder: "open the folder"
            default: "open the app"
            }
        case (_, .type), (_, .write), (_, .paste): "write the text"
        case (_, .select): "choose the option"
        case (_, .slide): "set the slider"
        case (_, .key): "press the key"
        default: "press the button"
        }
    }

    private static func to(_ recipients: [String]) -> String {
        let readable = recipients.filter { $0 != ActionContext.unreadable }
        var names = readable.prefix(1).map(short) + (readable.count > 1 ? ["\(readable.count - 1) more"] : [])
        if readable.count < recipients.count { names.append(ActionContext.unreadable) }
        return names.isEmpty ? "" : " to " + names.joined(separator: " and ")
    }

    private static func button(_ name: String?) -> String { name.flatMap { $0.count <= 18 ? $0 : nil } ?? "Press it" }

    private static func short(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.cut(to: 60)
    }

    private static let yeses: Set<String> = [
        "yes", "yeah", "yep", "yup", "yes please", "sure", "ok", "okay", "do it", "go ahead", "go for it", "please do", "yes do it", "yes go ahead",
        "yes you can", "yeah you can", "sure you can", "yes you may", "yes of course", "yes sure",
        "send it", "yes send it", "run it", "yes run it", "confirm", "correct", "that's right", "absolutely", "of course",
    ]
    private static let noes: Set<String> = [
        "no", "nope", "no thanks", "no thank you", "don't", "do not", "don't do it", "no don't", "don't send it", "don't send", "keep it", "not now",
        "wait", "cancel", "cancel that", "stop", "never mind", "nevermind", "leave it",
    ]

    public static func answer(_ text: String) -> Bool? {
        let words = Words.normalized(text).joined(separator: " ")
        return noes.contains(words) ? false : yeses.contains(words) && !asks(text) ? true : nil
    }

    public static func asks(_ text: String) -> Bool { text.contains("?") }

    public static func agrees(_ text: String) -> Bool {
        let words = Words.normalized(text)
        return answer(text) == true || words.first.map(leadingYeses.contains) == true && words.dropFirst().allSatisfy(agreeing.contains)
    }

    static func turns(_ text: String) -> Bool { !turning.isDisjoint(with: Words.normalized(text)) }

    static func goesOn(_ text: String) -> Bool {
        let words = Set(Words.normalized(text))
        return agrees(text) || !words.isDisjoint(with: goingOn) && words.isSubset(of: goingOn.union(leadingYeses).union(agreeing).union(resuming))
    }

    private static let leadingYeses: Set<String> = ["yes", "yeah", "yep", "yup", "sure", "ok", "okay"]
    static let agreeing: Set<String> = ["you", "can", "please", "go", "ahead", "and", "do", "it", "that", "this", "just", "now", "then"]
    private static let goingOn: Set<String> = ["go", "continue", "proceed", "resume", "carry", "keep", "pick", "finish"]
    private static let resuming: Set<String> = ["on", "going", "up", "where", "left", "off", "with", "the", "rest", "task", "i'm", "done", "thanks"]
    private static let turning: Set<String> = [
        "no", "not", "don't", "dont", "can't", "cant", "won't", "never", "but", "wait", "stop", "cancel", "instead", "except", "only",
    ]

    public func answer(_ text: String) -> Bool? {
        if let plain = Self.answer(text) { return plain }
        guard !Self.asks(text), target.naming(in: text) == .whole else { return nil }
        let clauses = Self.clauses(of: text)
        if clauses.first.map(Self.isYes) == true, clauses.dropFirst().joined().allSatisfy(asked.contains) { return true }
        return clauses.contains(where: orders) && clauses.allSatisfy { orders($0) || Self.isYes($0) } ? true : nil
    }

    func endsInItsOrder(_ text: String) -> Bool { !Self.asks(text) && Self.clauses(of: text).last.map(orders) == true }

    private var asked: Set<String> {
        let step = text.prefixMatch(of: /(?:“[^”]*”|[^“?])*\?/)?.output ?? text[...]
        return Set(Words.normalized(step + " " + yes)).union(Self.agreeing.subtracting(["you", "can"])).subtracting(Self.turning)
    }

    private func orders(_ clause: [String]) -> Bool {
        let press = button ?? text, isPress = press.hasPrefix("Press"), control = isPress ? press.firstMatch(of: /“([^”]+)”/).map { String($0.output.1) } : nil
        let steps = Set(Words.normalized(yes + " " + (control ?? ""))).subtracting(Self.agreeing).union(isPress ? RequestKind.pressing : []).union(isMessage ? ["send"] : [])
        let allowed = asked.union(steps).union(RequestKind.pressing).union(["the", "button"]).subtracting(["then"])
        let order = clause.dropFirst(clause.first == "you" ? 1 : 0).dropLast(clause.last == "then" ? 1 : 0)
        return order.allSatisfy(allowed.contains) && order.contains(where: steps.contains)
    }

    private static func isYes(_ clause: [String]) -> Bool { clause.count == 1 && leadingYeses.contains(clause[0]) }

    static func clauses(of text: String) -> [[String]] {
        let clauses = text.split(separator: /[,!?;:]|\.(?=\s|$)/).map { Words.normalized(String($0)) }.filter { !$0.isEmpty }
        guard let first = clauses.first, first.count > 1, leadingYeses.contains(first[0]) else { return clauses }
        return [[first[0]], Array(first.dropFirst())] + clauses.dropFirst()
    }
}
