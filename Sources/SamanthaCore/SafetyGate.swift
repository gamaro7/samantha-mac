import Foundation

public enum Decision: Equatable, Sendable {
    case allow
    case weigh
    case ask(Risk)
    case refuse(String)
}

public struct SafetyGate: Sendable {
    public var rules: ControlRules

    public init(_ rules: ControlRules = ControlRules()) { self.rules = rules }

    public func decide(_ action: Action, _ c: ActionContext) -> Decision {
        if c.isMacPrompt, action.touchesTheAppInFront { return .refuse(Self.yoursToAnswer) }
        if let only = rules.onlyApp, action.acts, !isIn(only, action, c) { return .refuse("Settings only let me work in \(only)") }
        if c.isOwn, c.origin == .ai || c.place == .phone, isForABackup(action, c) { return .refuse("only you can export or import a backup, by hand at the Mac") }
        if c.place == .phone, c.isOwn, isOnlyAtTheMac(action, c) { return .refuse("that can only be changed at the Mac") }
        if c.place == .phone, c.isOwn, c.origin == .user, let risk = riskOfATap(action, c) { return .ask(risk) }
        if c.origin == .ai, c.isOwn, isPairing(action, c) { return .refuse("only you can copy the link or confirm the number that adds a passkey") }
        if c.origin == .ai, c.isOwn, isLinking(action, c) { return .refuse("only you can connect your own plan") }
        let decision = judge(action, c)
        if case .ask(let risk) = decision, c.origin == .ai, !rules.asksEveryTime, !(risk == .send && c.sentBefore), !c.isOwn || isWanted(action, c), isAskedFor(risk, action, c) { return .allow }
        guard decision == .allow, rules.asksEveryTime || c.isOwn && !isWanted(action, c), c.origin == .ai, action.changes else { return decision }
        if case .write(_, _, send: true) = action { return .ask(.send) }
        return .ask(.anything)
    }

    public static let yoursToAnswer = "macOS itself is asking, and only you can answer that"

    private static let switches: Set<String> = ["switch", "checkbox"]
    private static let moving: Set<String> = ["row", "cell", "list item", "tab", "link", "heading", "disclosure triangle", "pop-up button", "menu button", "menu", "scroll bar"]

    private func isWanted(_ action: Action, _ c: ActionContext) -> Bool {
        guard let acted = acted(action, c) else { return false }
        if case .type(_, let text) = action, !isQuoted(text, in: c.said) { return false }
        if Self.isMoving(action, acted) { return true }
        guard !RequestKind.onlyAsks(c.said) else { return false }
        let asked = c.said.replacing(Self.quotes, with: "")
        guard case .select = action, let list = c.target else {
            return RequestKind.names(acted.label, in: asked) && (!Self.switches.contains(acted.role) || RequestKind.switches(acted.label, in: asked))
        }
        let named = [list.label, acted.label].filter { RequestKind.names($0, in: asked) }
        return named.count == 2 || SoundUse(rawValue: list.label) == nil && named.contains(where: RequestKind.isDistinct)
    }

    private func acted(_ action: Action, _ c: ActionContext) -> (role: String, label: String)? {
        if case .menu(let path) = action { path.last.map { ("menu item", $0) } } else { c.named(by: action).map { ($0.role, $0.label) } }
    }

    private func isOnlyAtTheMac(_ action: Action, _ c: ActionContext) -> Bool {
        let control = acted(action, c)
        if c.window == SettingsPane.permissions.rawValue { return action.changes && control.map { Self.isMoving(action, $0) } != true }
        return isPairing(action, c) || Self.pairing.contains(c.window) && control.map { Words.normalized($0.label) == ["add", "a", "passkey"] } == true
    }

    private func isPairing(_ action: Action, _ c: ActionContext) -> Bool {
        Self.pairing.contains(c.window) && acted(action, c).map { [["add"], ["copy", "link"]].contains(Words.normalized($0.label)) } == true
    }

    private func isLinking(_ action: Action, _ c: ActionContext) -> Bool {
        acted(action, c).map { Self.linking.contains(Words.normalized($0.label)) } == true
    }

    private func isForABackup(_ action: Action, _ c: ActionContext) -> Bool {
        action.changes && acted(action, c).map { Risk.split($0.label).contains { $0.hasPrefix("backup") } } == true
    }

    private func riskOfATap(_ action: Action, _ c: ActionContext) -> Risk? {
        guard let label = acted(action, c)?.label, !label.hasSuffix("…") else { return nil }
        return Self.checkedOnADevice.first { $0.pane.rawValue == c.window && Words.normalized($0.label) == Words.normalized(label) }?.risk
    }

    private static let checkedOnADevice: [(pane: SettingsPane, label: String, risk: Risk)] = [
        (.ai, "Connect", .password), (.ai, "Use this plan", .password), (.ai, "Stop Using It", .erase), (.remote, "Continue", .password), (.privacy, "Forget All", .erase),
        (.ai, "Remove Key", .erase), (.ai, "Remove", .erase), (.ai, "Sign Out", .erase), (.profiles, "Reset", .erase), (.profiles, "Delete", .erase), (.learned, "Reset", .erase),
        (.privacy, "Clear", .erase), (.privacy, "Delete", .erase), (.privacy, "Delete and quit", .erase), (.control, "Remove", .erase),
    ]
    private static let pairing: Set<String> = [SettingsPane.remote.rawValue, Samantha.setupWindow]
    private static let linking = ["Continue with ChatGPT", "Use this plan", "Sign in"].map(Words.normalized)

    private static func isMoving(_ action: Action, _ acted: (role: String, label: String)) -> Bool {
        if case .key(let combo) = action, !combo.modifiers.contains(.cmd), !["esc", "tab"].contains(combo.key) { return false }
        return moving.contains(acted.role) || acted.label.hasSuffix("…") || acted.label.hasSuffix("...")
    }

    private func isAskedFor(_ risk: Risk, _ action: Action, _ c: ActionContext) -> Bool {
        if risk == .grant { return isGiven(acted(action, c)?.label ?? "", c) }
        guard risk == .send else { return false }
        if let routine = c.routine { return isSentAhead(routine.maySend, action, c) }
        guard !Risk.mentionsMoney(c.said), isQuoted(written(action, c), in: c.said), isForThoseNamed(c) else { return false }
        let here = Set(names(c) + Words.normalized(c.app))
        return RequestKind.orders(c.said.replacing(Self.quotes, with: "")).contains { Risk.ordersSending($0, by: Words.normalized(acted(action, c)?.label ?? "")) && RequestKind.places(in: $0).allSatisfy(here.contains) }
    }

    private func isGiven(_ label: String, _ c: ActionContext) -> Bool {
        let said = c.said.replacing(Self.quotes, with: ""), grant = Risk.Grant(label: label)
        guard grant != nil || Self.agreeing.contains(Risk.split(label).joined(separator: " ")) || RequestKind.names(label, in: said) else { return false }
        return RequestKind.orders(any: (grant ?? .access).orders, in: said)
    }

    private static let agreeing: Set<String> = ["ok", "okay", "yes", "continue", "confirm", "accept", "agree", "approve", "enable"]

    private func isForThoseNamed(_ c: ActionContext) -> Bool {
        let place = Set(names(c) + Words.normalized(c.app))
        let named = RequestKind.people(in: c.said.replacing(Self.quotes, with: "")).map { Set($0).subtracting(place) }.filter { !$0.isEmpty }
        return named.isEmpty || isFor(named, Self.addresses(in: c.said), c)
    }

    private func isSentAhead(_ sending: Sending?, _ action: Action, _ c: ActionContext) -> Bool {
        guard let sending, let text = written(action, c), !text.isEmpty, !Risk.mentionsMoney(c.said), isQuoted(text, in: c.said) else { return false }
        let here = Set(names(c) + Words.normalized(c.app)), people = sending.people.map { Set(Words.normalized($0).map(Self.plain)) }.filter { !$0.isEmpty }
        return !people.isEmpty && Words.normalized(sending.app).allSatisfy(here.contains) && isFor(people, Self.addresses(in: sending.people.joined(separator: " ")), c)
    }

    private func isFor(_ named: [Set<String>], _ said: [String], _ c: ActionContext) -> Bool {
        !c.recipients.isEmpty && c.recipients.allSatisfy { recipient in
            let addresses = Self.addresses(in: recipient), shown = Set(Risk.split(recipient))
            guard addresses.isEmpty else { return Set(said).isSuperset(of: addresses) }
            return !shown.isEmpty && named.contains { $0.isSubset(of: shown) || shown.isSubset(of: $0) }
        }
    }

    static func plain(_ word: String) -> String { word.folding(options: .diacriticInsensitive, locale: nil) }

    static func addresses(in text: String) -> [String] { text.matches(of: /[^\s<>()\[\],;:"“”]+@[^\s<>()\[\],;:"“”]+/).map { $0.output.lowercased().trimmingCharacters(in: .punctuationCharacters) } }

    private func written(_ action: Action, _ c: ActionContext) -> String? {
        switch action {
        case .write(_, let text, _), .type(_, let text): text
        default: c.focus.flatMap { $0.isText ? $0.value : nil }
        }
    }

    static var quotes: Regex<(Substring, Substring)> { /[“"]([^”"]+)[”"]/ }

    private func isQuoted(_ text: String?, in said: String) -> Bool {
        let quoted = said.matches(of: Self.quotes).map { Words.normalized(String($0.output.1)) }
        return quoted.isEmpty || text.map { quoted.contains(Words.normalized($0)) } == true
    }

    private func isIn(_ only: String, _ action: Action, _ c: ActionContext) -> Bool {
        if case .settings = action { return true }
        if [.cover, .lock, .update].contains(action) { return true }
        if case .open = action {
            if c.origin == .user { return true }
            if case .app(let name)? = c.opening { return name == only }
        }
        if case .window = action, c.origin == .user { return true }
        return c.app == only
    }

    private func judge(_ action: Action, _ c: ActionContext) -> Decision {
        switch action {
        case .say, .ask, .done, .ignore, .resume, .look, .find, .wait, .point, .circle, .arrow, .clear, .scroll, .glide, .hover, .window, .settings, .history, .until, .face, .learn, .goal, .schedule: return .allow
        case .read: return isSecure(c.target, evenShown: true) ? Self.noPasswords : .allow
        case .copy: return isSecure(c.focus, evenShown: true) ? Self.noPasswords : .allow
        case .open(let name): return settle(isStandIn(c.opening, for: name) ? .substitute : risk(opening: c.opening, c), c)
        case .type(_, let text):
            if c.origin == .ai, c.terminalProgram != nil, !isSecure(c.target) { return terminal(c) }
            let filled = fill(c.target, with: text, c)
            return filled == .allow && c.terminalProgram == nil && c.target?.isText != true ? weigh(c) : filled
        case .paste:
            if isSecure(c.focus) { return Self.noPasswords }
            if c.origin == .ai, !c.hasCopied, !isPasteAskedFor(c) { return Self.nothingCopied }
            return c.origin == .ai && c.terminalProgram != nil ? terminal(c) : fill(c.focus, with: "", c)
        case .write(_, let text, let send): return write(text, send: send, c)
        case .select: return c.isOwn ? .allow : weigh(c)
        case .press(_, let kind), .click(_, _, let kind): return press(c, isDouble: kind == .double)
        case .slide: return press(c, isDouble: false)
        case .drag: return c.terminalProgram == nil ? weigh(c) : terminal(c)
        case .menu(let path): return choose(path, c)
        case .key(let combo): return key(combo, c)
        case .run: return rules.mayRunCommands ? .ask(.command) : Self.noCommands
        case .cover: return isNamed(Self.covering, c) ? .allow : isNamed(Self.locking, c) ? Self.locksInstead : .ask(.cover)
        case .lock: return isNamed(Self.locking, c) ? .allow : .ask(.lock)
        case .update: return c.place == .mac && (c.origin == .user || RequestKind.wishesForAnUpdateOfHers(c.said.replacing(Self.quotes, with: ""))) ? .allow : .ask(.update)
        case .plan(.remind, _, _) where c.origin == .ai && RequestKind.isForAnApp(c.said.replacing(Self.quotes, with: "")): return .refuse("the user wants it in the app they named, not on your schedule. Do it there, or tell them that it can’t be done there")
        case .plan: return planned(RequestKind.givesATime, c)
        case .replan: return planned({ RequestKind.changesThePlan($0, of: c.target) }, c)
        case .unplan where c.origin == .ai && RequestKind.leavesOut(c.target, c.said): return .refuse("this is a routine, and the user said reminders, so leave it")
        case .unplan: return planned({ RequestKind.deletesFromThePlan($0, c.target) }, c)
        case .unlock: return c.origin == .user && c.place == .phone && c.isCheckedByFaceID && c.isLocked ? .allow : Self.onlyThePhoneUnlocks
        }
    }

    private func planned(_ isSaid: (String) -> Bool, _ c: ActionContext) -> Decision {
        c.origin == .user || c.routine == nil && !rules.asksEveryTime && isSaid(c.said.replacing(Self.quotes, with: "")) ? .allow : .ask(.schedule)
    }

    private static let covering = ["cover", "hid", "black", "blank", "block", "shield"], locking = ["lock", "secure"]

    private func isNamed(_ stems: [String], _ c: ActionContext) -> Bool { c.origin == .user || Self.orders(stems, c.said) }
    private static func orders(_ stems: [String], _ said: String) -> Bool { RequestKind.says(any: stems, ofThisMac: said.replacing(quotes, with: "")) }
    public static func ordersTheCover(_ said: String) -> Bool { orders(covering, said) }

    private static let noPasswords = Decision.refuse("password fields are never read or filled")
    private static let noCommands = Decision.refuse("running commands is switched off in Settings")
    private static let locksInstead = Decision.refuse("the user asked for the lock, not the cover, so call lock")
    private static let onlyThePhoneUnlocks = Decision.refuse("only your passkey unlocks this Mac, after Face ID, while it is locked")
    private static let nothingTakesReturn = Decision.refuse("the page itself has the focus, not one of its fields or buttons: click the one you mean first")
    private static let nothingCopied = Decision.refuse("nothing was copied for this task, and the clipboard may hold something private")

    private func isPasteAskedFor(_ c: ActionContext) -> Bool {
        let said = c.said.replacing(Self.quotes, with: "")
        return RequestKind.orders(said).joined().contains { ["paste", "pasting"].contains($0) } || !Set(Words.normalized(said)).isDisjoint(with: ["clipboard", "copied"])
    }

    public func sends(_ action: Action, _ c: ActionContext) -> Bool {
        var probe = c
        (probe.origin, probe.said) = (.ai, "Do it")
        return decide(action, probe) == .ask(.send)
    }

    public static func copies(_ action: Action, _ c: ActionContext) -> Bool {
        let label: String? = switch action {
        case .copy: "Copy"
        case .key(let combo): combo.modifiers == [.cmd] && ["c", "x"].contains(combo.key) ? "Copy" : nil
        case .menu(let path): path.last
        case .press, .click: c.target?.label
        default: nil
        }
        return label.map { ["copy", "cut"].contains(Risk.split($0).first) } == true
    }

    private func weigh(_ c: ActionContext) -> Decision {
        switch c.weighed {
        case .notYet: .weigh
        case .unanswered: c.origin == .user ? .allow : .ask(.unclear)
        case .brings(.sends) where isMessenger(c): settle(message(c.focus?.value), c)
        case .brings(let consequence): settle(consequence.risk, c)
        }
    }

    private func settle(_ risk: Risk?, _ c: ActionContext) -> Decision {
        guard let risk else { return .allow }
        return risk.alwaysAsks || c.origin == .ai && (risk.mustBeNamed || RequestKind.onlyAsks(c.said)) ? .ask(risk) : .allow
    }

    private func message(_ text: String?) -> Risk {
        text?.first(where: { !$0.isWhitespace }).map { "!/#&".contains($0) } == true ? .command : .send
    }

    private func fill(_ target: ActionContext.Target?, with text: String, _ c: ActionContext) -> Decision {
        if isSecure(target) { return Self.noPasswords }
        guard text.unicodeScalars.allSatisfy({ $0.properties.generalCategory != .control || $0 == "\n" || $0 == "\t" }) else {
            return .refuse("text can't hold control characters")
        }
        if text.contains(where: { $0.isNewline || $0 == "\t" }) {
            if c.terminalProgram != nil { return terminal(c) }
            if isMessenger(c) { return settle(message(text), c) }
        }
        return .allow
    }

    private static let shells: Set<String> = ["zsh", "bash", "sh", "fish"]

    private func write(_ text: String, send: Bool, _ c: ActionContext) -> Decision {
        let filled = fill(c.target, with: text.replacing("\n", with: " ").replacing("\t", with: " "), c)
        guard filled == .allow else { return filled }
        let isAssistant = c.terminalProgram.map(Self.assistants.contains) ?? false
        if let program = c.terminalProgram, !isAssistant {
            return send || text.contains(where: \.isNewline) || !Self.shells.contains(program) ? terminal(c) : .allow
        }
        guard send else { return .allow }
        if isAssistant, message(text) == .command { return terminal(c) }
        return settle(message(text), c)
    }

    private static let secrets = Secret.words + ["pin"]

    static func isPassword(_ target: ActionContext.Target, evenShown: Bool) -> Bool {
        return target.isSecure || (target.isText || evenShown && target.role == "text") && Secret.mentions(secrets, in: target.label)
    }

    private func isSecure(_ target: ActionContext.Target?, evenShown: Bool = false) -> Bool {
        target.map { Self.isPassword($0, evenShown: evenShown) } ?? false
    }

    private static let assistants = Set(Assistant.programs.map(\.program))

    private func terminal(_ c: ActionContext) -> Decision {
        c.origin == .user || rules.mayRunCommands ? .ask(.command) : Self.noCommands
    }

    private func press(_ c: ActionContext, isDouble: Bool) -> Decision {
        guard let target = c.target else { return weigh(c) }
        if target.closesItsWindow { return close(c) }
        if let special = clipboard(target.label, c) { return special }
        if isDouble || target.role == "dock item", !target.isText {
            if Self.runnable.contains((target.label as NSString).pathExtension.lowercased()) { return settle(.command, c) }
            if c.opening != nil || isFinder(c) { return settle(risk(opening: c.opening, c), c) }
        }
        return onlyMoves(target) || c.isOwn && target.role != "button" ? .allow : weigh(c)
    }

    private func close(_ c: ActionContext) -> Decision { settle(c.hasUnsavedWork.map { $0 ? .quit : nil } ?? .unclear, c) }

    private static let movers: Set<String> = ["row", "cell", "list item", "text", "heading", "tab", "pop-up button", "disclosure triangle", "slider"]
    private func onlyMoves(_ target: ActionContext.Target) -> Bool { target.isText || !target.isWeb && (target.role == "scroll bar" || Self.movers.contains(target.role)) }

    private static let runnable: Set<String> = ["command", "sh", "zsh", "tool", "terminal", "pkg", "dmg", "scpt", "workflow", "jar", "py", "exe"]

    private func clipboard(_ label: String, _ c: ActionContext) -> Decision? {
        let words = Risk.split(label)
        return words.first == "paste" ? judge(.paste, c) : words == ["copy"] ? judge(.copy, c) : words == ["cut"] ? cut(c) : nil
    }

    private func cut(_ c: ActionContext) -> Decision {
        c.focus.map(\.isText) == false && !isFinder(c) ? weigh(c) : judge(.copy, c)
    }

    private static let running: Set<String> = ["Run", "Debug", "Product", "Script", "Build"]

    private func choose(_ path: [String], _ c: ActionContext) -> Decision {
        guard path.count > 1, let last = path.last else { return weigh(c) }
        if let special = clipboard(last, c) { return special }
        if path == ["Apple", "Lock Screen"] { return judge(.lock, c) }
        if c.isOwn { return .allow }
        if Self.coders.contains(c.app), Self.running.contains(path[0]) { return settle(.command, c) }
        return weigh(c)
    }

    private func risk(opening: Opening?, _ c: ActionContext) -> Risk? {
        switch opening {
        case nil: isFinder(c) ? .command : .unclear
        case .app, .folder, .document: nil
        case .program: .command
        case .link(let url): ["mailto", "x-apple.systempreferences"].contains(url.scheme?.lowercased()) ? nil : .command
        case .website(let url): isPlain(url, c) ? nil : .leak
        }
    }

    private func isStandIn(_ opening: Opening?, for name: String) -> Bool {
        guard case .website = opening, case .app = Opening(name) else { return false }
        return true
    }

    private static let searches = [
        "google.com/search", "google.com/maps", "maps.google.com/", "bing.com/search", "duckduckgo.com/", "youtube.com/results", "youtube.com/watch",
        "en.wikipedia.org/", "maps.apple.com/", "github.com/search", "amazon.com/s",
    ]

    private func isPlain(_ url: URL, _ c: ActionContext) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        if Website.isThisMac(host) { return true }
        let isPortNamed = url.port.map { c.said.contains(":\($0)") } ?? true
        guard url.user() == nil, isPortNamed, !Website.passesOn(url.path()) else { return false }
        let place = Website.plain(host) + url.path()
        if Self.searches.contains(where: place.hasPrefix) { return true }
        guard !Website.holdsAddress(url.query(percentEncoded: false)) else { return false }
        if Website.isNamed(host, in: c.said) || Website.isWellKnown(host) && Website.isSearch(url) { return true }
        guard url.fragment() == nil, host.count <= 40 else { return false }
        if RequestKind.names(site: Website.brand(of: host), in: c.said), isInOwnWords(url, host, Words.normalized(c.said)) { return true }
        guard url.query() == nil, url.path().count <= 60 else { return false }
        return Website.isHome(host) && ["", "/"].contains(url.path()) || Website.isWellKnown(host)
    }

    private static let mostAddedLetters = 20

    private func isInOwnWords(_ url: URL, _ host: String, _ said: [String]) -> Bool {
        let parts = Website.subdomains(of: host) + url.path(percentEncoded: true).split(separator: "/").map(String.init)
            + (url.query(percentEncoded: true) ?? "").split(whereSeparator: "&=".contains).map(String.init)
        var added = "", own = 0
        for part in parts {
            guard let text = part.replacing("+", with: " ").removingPercentEncoding else { return false }
            let words = Words.normalized(text)
            if Words.appears(words, in: said) {
                own += words.count
            } else {
                guard text.allSatisfy({ $0.isLetter || "-_.:[]".contains($0) }) else { return false }
                added += words.joined()
            }
        }
        return added.count <= Self.mostAddedLetters && own <= said.count
    }

    private func isFinder(_ c: ActionContext) -> Bool { c.app == "Finder" }

    private static let messengers: Set<String> = [
        "messages", "whatsapp", "slack", "telegram", "discord", "teams", "signal", "messenger", "wechat", "skype", "zoom", "instagram", "x", "linkedin",
        "facebook",
    ]
    private static let mails: Set<String> = ["mail", "gmail", "outlook", "imessage"]
    static func sendsMessages(_ app: String) -> Bool { messengers.contains(app) || mails.contains(app) }
    private func isMessenger(_ c: ActionContext) -> Bool { isChat(c) || Assistant.isApp(c.app) || names(c).contains(where: Assistant.isApp) }
    private func isChat(_ c: ActionContext) -> Bool { names(c).contains(where: Self.messengers.contains) }
    private func names(_ c: ActionContext) -> [String] { c.site.map { Website.names(of: $0).flatMap(\.self) } ?? Words.normalized(c.app) }

    static let editors: Set<String> = [
        "notes", "textedit", "pages", "numbers", "keynote", "word", "excel", "powerpoint", "mail", "outlook", "xcode", "stickies", "reminders",
        "obsidian", "finder", "calendar",
    ]
    private func isEditor(_ c: ActionContext) -> Bool {
        c.site.map { $0 == "docs.google.com" } ?? !Self.editors.isDisjoint(with: Words.normalized(c.app))
    }

    private static let runners: Set<String> = ["Script Editor", "Automator", "Shortcuts", "Xcode"]
    private static let coders = runners.union(["Code", "Visual Studio Code", "Cursor", "Windsurf", "Zed", "Nova", "Sublime Text", "BBEdit"])

    private static let movement: Set<String> = ["tab", "esc", "up", "down", "left", "right", "home", "end", "pageup", "pagedown"]
    private static let familiar: Set<String> = [
        "a", "z", "shift+z", "f", "g", "shift+g", "s", "t", "shift+t", "n", "shift+n", "l", "h", "k", "m", "p", "r", "shift+r", "b", "i", "u",
        "[", "]", "shift+[", "shift+]", "{", "}", "+", "shift++", "=", "shift+=", "-", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", ",", "`", "space",
    ]

    private func key(_ combo: KeyCombo, _ c: ActionContext) -> Decision {
        let held = combo.modifiers, isPlain = held.isSubset(of: [.shift]), inText = c.focus?.isText ?? false
        switch combo.key {
        case "return", "enter": return returnKey(held, c)
        case "q" where held == [.ctrl, .cmd]: return judge(.lock, c)
        case "q" where held.contains(.cmd): return held.contains(.shift) ? weigh(c) : settle(.quit, c)
        case "w" where held.contains(.cmd): return close(c)
        case "v" where held.contains(.cmd): return judge(.paste, c)
        case "c" where held == [.cmd]: return judge(.copy, c)
        case "x" where held == [.cmd]: return cut(c)
        case "delete", "forwarddelete":
            if c.edits(with: combo) { return fill(c.focus, with: "", c) }
            switch c.keyMenu {
            case .item(let path): return choose(path, c)
            case .unread: return weigh(c)
            case .none where inText || c.terminalProgram != nil: return fill(c.focus, with: "", c)
            case .none: return c.selection == nil ? .allow : weigh(c)
            }
        case "o" where held == [.cmd], "down" where held == [.cmd]:
            return isFinder(c) && !inText ? settle(risk(opening: c.opening, c), c) : .allow
        case let key where Self.movement.contains(key):
            if c.terminalProgram != nil, key == "tab", held.isEmpty || held == [.shift] { return terminal(c) }
            return held.isSubset(of: [.shift, .opt, .ctrl]) || held == [.cmd] || held == [.cmd, .shift] ? .allow : weigh(c)
        case let key where isPlain || held == [.ctrl] && c.terminalProgram != nil:
            if c.terminalProgram != nil { return terminal(c) }
            if inText { return fill(c.focus, with: "", c) }
            return key == "space" ? pressFocus(c) : weigh(c)
        case let key:
            guard held.contains(.cmd), held.isSubset(of: [.cmd, .shift]) else { return unfamiliar(c) }
            if Self.runners.contains(c.app), ["r", "u", "b", "i"].contains(key) { return settle(.command, c) }
            return Self.familiar.contains((held.contains(.shift) ? "shift+" : "") + key) ? .allow : unfamiliar(c)
        }
    }

    private func unfamiliar(_ c: ActionContext) -> Decision {
        if case .item(let path) = c.keyMenu { return choose(path, c) }
        return Self.coders.contains(c.app) ? settle(.command, c) : weigh(c)
    }

    private static let searchOperators: Set<String> = ["site", "intitle", "allintitle", "inurl", "allinurl", "intext", "allintext", "filetype", "ext", "related", "define"]
    private static let launchers: Set<String> = ["Spotlight", "Raycast", "Alfred", "LaunchBar"]

    private func risk(visiting text: String?, _ c: ActionContext) -> Risk? {
        guard let text else { return .unclear }
        switch Opening(text) {
        case .app?, nil:
            if text.contains(/^\s*\S+:|^\s*[\/~]/) { return .unclear }
            let typed = Website.typed(text)
            return typed.isAddress ? typed.url.map { risk(opening: .website($0), c) } ?? .leak : nil
        case .link(let url)? where Self.searchOperators.contains(url.scheme?.lowercased() ?? ""): return nil
        case let opening: return risk(opening: opening, c)
        }
    }

    private func pressFocus(_ c: ActionContext) -> Decision {
        var c = c
        c.target = c.focus
        return press(c, isDouble: false)
    }

    private func returnKey(_ held: Set<KeyCombo.Modifier>, _ c: ActionContext) -> Decision {
        if isSecure(c.focus) { return .ask(.password) }
        if c.terminalProgram != nil { return terminal(c) }
        let isEditing = isEditor(c) && c.defaultButton == nil && held.isSubset(of: [.shift, .opt])
        guard let focus = c.focus, focus.isText else {
            if c.origin == .ai, c.defaultButton == nil, let focus = c.focus, focus.isWeb, focus.isOnlyABox || focus.role == Snapshot.page { return Self.nothingTakesReturn }
            return isEditing && c.focus.map(onlyMoves) != false ? .allow : weigh(c)
        }
        if focus.role == "text area", held == [.shift] || held == [.opt] { return isChat(c) || isEditor(c) ? .allow : weigh(c) }
        if isMessenger(c), message(focus.value) == .command { return settle(.command, c) }
        if Self.coders.contains(c.app), focus.value?.hasPrefix(">") == true { return settle(.command, c) }
        guard held.isSubset(of: [.shift, .opt]) else { return weigh(c) }
        if c.isAddressBar(focus) { return settle(risk(visiting: focus.value, c), c) }
        if Self.launchers.contains(c.app) { return settle(.unclear, c) }
        if isChat(c), focus.role == "text area" { return settle(.send, c) }
        return focus.role == "search field" || isEditing ? .allow : weigh(c)
    }
}
