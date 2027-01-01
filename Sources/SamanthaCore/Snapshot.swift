import Foundation

public struct Snapshot: Equatable, Sendable {
    public struct Control: Equatable, Sendable {
        public struct Spot: Equatable, Sendable {
            public let x: Int, y: Int
            public init(x: Int, y: Int) { (self.x, self.y) = (x, y) }
        }

        public let number: Int
        public let role: String
        public let label: String
        public let value: String?
        public let isEnabled: Bool
        public let at: Spot?
        let near: String

        public var opensAList: Bool { ["combo box", "search field"].contains(role) }

        public init(_ number: Int, _ role: String, _ label: String, value: String? = nil, isEnabled: Bool = true, at: Spot? = nil, near: String = "") {
            self.number = number
            self.role = role
            self.label = label
            self.value = value
            self.isEnabled = isEnabled
            self.at = at
            self.near = near
        }
    }

    public struct Tab: Equatable, Sendable {
        let title: String, isInFront: Bool
        public init(_ title: String, isInFront: Bool) {
            (self.title, self.isInFront) = (title.replacing(/\s[-–—]\s[^-–—]+\s[-–—]\s[\d.,]+\s?[KMG]B$/, with: ""), isInFront)
        }
    }

    public struct Page: Equatable, Sendable {
        let title: String, address: String
        public init(title: String, address: String) { (self.title, self.address) = (title, address) }

        func isSame(as other: Page) -> Bool { address.prefix { $0 != "#" } == other.address.prefix { $0 != "#" } }
    }

    static let maxControls = 1_000
    public static let unread = "Controls: not read yet"
    public static let page = "page", option = "option"
    static let oneLine: Set<String> = ["text field", "search field", "combo box"]
    static let maxLabel = 80
    static let maxValue = 200

    public var app: String
    public var window: String
    public var focused: Int?
    public var controls: [Control], listed: [Int] = []
    var unlisted = 0
    var isPartial = false
    public var isMacAsking = false, isInAPageField = false
    public var tabs: [Tab] = [], otherWindows: [String] = [], page: Page?
    public var texts: [Int] = [], copies = 0
    public var textDigest: Int { texts.hashValue }
    public var imageSize: (width: Int, height: Int)? {
        get { size.map { ($0.width, $0.height) } }
        set { size = newValue.map { Size(width: $0.width, height: $0.height) } }
    }
    private var size: Size?
    private struct Size: Equatable, Sendable { let width: Int, height: Int }

    public init(app: String, window: String, focused: Int? = nil, controls: [Control] = []) {
        self.app = app
        self.window = window
        self.focused = focused
        self.controls = controls
    }

    public var count: Int { controls.count + unlisted }

    public var text: String {
        var lines = [place]
        if !tabs.isEmpty { lines.append("Tabs: " + shownTabs) }
        if !named.isEmpty { lines.append("Other windows of this app: " + named.prefix(Self.mostTabs).map(Self.title).joined(separator: ", ")) }
        if isMacAsking { lines.append(SafetyGate.yoursToAnswer + ". Tell them if the task waits for it.") }
        if isPartial { lines.append(Self.partial) }
        if let size { lines.append(Self.screenshot((size.width, size.height))) }
        lines.append(count == 0 ? Self.noControls : "Controls: get their numbers with find")
        lines += controls.filter { $0.number == focused }.map { Self.line($0, isFocused: true) }
        let shown = listed.prefix(Self.mostListed)
        if !listed.isEmpty { lines += [isAList ? Self.listIsOpen : Self.isNewThere] + controls.filter { shown.contains($0.number) && $0.number != focused }.map { Self.line($0) } }
        if shown.count < listed.count { lines.append("\(listed.count - shown.count) more, get them with find") }
        return lines.joined(separator: "\n")
    }

    static let listIsOpen = "List open under the field:", isNewThere = "New under the field:"
    private var isAList: Bool { controls.contains { $0.role == Self.option && listed.contains($0.number) } }
    private static let mostListed = 8

    public var openList: String? {
        guard !listed.isEmpty else { return nil }
        return (isAList ? "This opened a list under the field, and nothing in it is chosen yet. If the field is" : "Something new is under the field, and nothing in it is chosen yet. If it's a list to choose from and the field is")
            + " for a place, a date or another thing to choose, what you wrote doesn't count until you press the right one in that list, so do that now, before the next field. A search for words needs none of them."
    }

    private var entries: [String] { controls.filter { listed.contains($0.number) }.map(\.label) }

    public func mayStillList(_ text: String, since last: Snapshot?) -> Bool {
        guard !listed.isEmpty else { return isInAPageField }
        return entries != last?.entries || !entries.contains { ScreenTree.matches(Words.normalized(text), [$0]) }
    }

    public var given: [Int] { (focused.map { [$0] } ?? []) + listed.prefix(Self.mostListed).filter { $0 != focused } }

    private static let mostTabs = 12, longestTitle = 50
    private static func title(_ text: String) -> String { quote(text, longestTitle) }

    private static let openers: Set<String> = ["tab", "pop-up button", "menu button", "disclosure triangle"]
    public var openable: [String] { controls.filter { Self.openers.contains($0.role) && $0.isEnabled && !$0.label.isEmpty }.map { "\($0.role) \(Self.title($0.label))" } }

    private var named: [String] { otherWindows.filter { !$0.isEmpty } }

    private var shownTabs: String {
        let shown = tabs.enumerated().filter { $0.offset < Self.mostTabs - 1 || $0.element.isInFront || tabs.count == Self.mostTabs }.map(\.element)
        return (shown.map { Self.title($0.title) + ($0.isInFront ? " (in front)" : "") } + (shown.count < tabs.count ? ["and \(tabs.count - shown.count) more"] : [])).joined(separator: ", ")
    }

    private static let newTab = KeyCombo([.cmd], "t")

    public func news(since old: Snapshot?, after steps: [Action] = []) -> String? {
        guard let old, app == old.app, otherWindows.count == old.otherWindows.count else { return nil }
        guard tabs.count == old.tabs.count else { return doubled(old, after: steps) }
        let isStuck = steps.contains(.key(Self.newTab)) && (page ?? old.page) != nil
        let news = [isStuck ? "No new tab opened. The page in front is still in its old tab, so an address typed now takes its place. Call open with the address instead: it gets a tab of its own." : nil, replaced(old), doubled(old, after: steps)]
        return news.contains { $0 != nil } ? news.compactMap { $0 }.joined(separator: " ") : nil
    }

    private func replaced(_ old: Snapshot) -> String? {
        guard let page, let was = old.page, !page.isSame(as: was) else { return nil }
        let place = tabs.firstIndex(where: \.isInFront)
        guard place == old.tabs.firstIndex(where: \.isInFront), place != nil || tabs.count <= 1 else { return nil }
        return "\(Self.title(page.title)) took the place of \(Self.title(was.title)) in the same tab, so \(Self.title(was.title)) isn't open there any more. If the user wants both, call open with \(was.address.cut(to: Self.maxValue))."
    }

    private func doubled(_ old: Snapshot, after steps: [Action]) -> String? {
        guard !steps.isEmpty, page != nil, tabs.count > old.tabs.count || old.page == nil, let name = tabs.first(where: \.isInFront)?.title, !name.isEmpty else { return nil }
        let before = old.tabs.count { $0.title == name }
        guard before > 0, tabs.count(where: { $0.title == name }) > before else { return nil }
        return "Another open tab is called \(Self.title(name)) too. If it's the same page and the user doesn't want it twice, close this one with cmd+w."
    }

    public static func line(_ control: Control, isFocused: Bool = false) -> String {
        var line = "#\(control.number) \(control.role) \(quote(control.label, control.role == "text" ? maxValue : maxLabel))"
        if let value = control.value, !value.isEmpty { line += " = \(quote(value, maxValue))" }
        if !control.near.isEmpty { line += " near \(quote(control.near, maxLabel))" }
        if !control.isEnabled { line += ", greyed out" }
        if isFocused { line += " focused" }
        if let at = control.at { line += " @\(at.x),\(at.y)" }
        return line
    }

    public static func named(_ number: Int, _ label: String) -> String { "#\(number)" + (label.isEmpty ? "" : " “\(label.cut(to: maxLabel))”") }

    static let noControls = "Controls: none found"
    static let noText = "has no text that can be read."
    public static let mostFound = 100
    public static let longestResult = 20_000

    public static func searches(in words: String) -> [String] {
        let parts = words.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.isEmpty ? [words] : parts
    }

    private static let nothingMatches = "Nothing in this window matches"
    static func saysNothing(_ line: String) -> Bool { line.hasPrefix(nothingMatches) }

    public func controls(matching words: String) -> [Control] {
        let wanted = Words.normalized(words)
        guard !wanted.isEmpty else { return [] }
        return controls.filter { ScreenTree.matches(wanted, [$0.label, $0.value ?? "", $0.role == "search field" ? $0.role : ""]) }
    }

    public static func found(_ controls: [Control], of count: Int, focused: Int?, for words: String) -> String {
        guard !controls.isEmpty else { return "\(nothingMatches) “\(words)”." }
        let more = count > controls.count ? ["\(count - controls.count) more match. Use more words."] : []
        return (controls.map { line($0, isFocused: $0.number == focused) } + more).joined(separator: "\n")
    }

    static let partial = "Only part of this window could be read, because the app stopped answering."
    static func screenshot(_ size: (width: Int, height: Int)) -> String { "Screenshot: \(size.width) x \(size.height) pixels" }
    public static func pictureOnly(_ size: (width: Int, height: Int)) -> String { screenshot(size) + "\n" + noControls }

    public var place: String { "App: \(Self.quote(app, Self.maxLabel)), window: \(Self.quote(window, Self.maxLabel))" }

    public static func turn(_ request: String, on screen: String, results: [String] = [], at time: Date? = nil, learned: String = "", goal: String = "", you: String = "", heard: String = "", greeting: String = "", isGoingOn: Bool = false) -> String {
        var parts = time.map { ["Now\n\(LocalTime.now($0))"] } ?? []
        if !you.isEmpty { parts.append("You\n\(you)") }
        if !goal.isEmpty { parts.append("Goal\n\(goal)") }
        if !learned.isEmpty { parts.append("Learned\n\(learned)") }
        parts.append("Screen\n\(screen)")
        if !results.isEmpty { parts.append("Results\n\(results.joined(separator: "\n"))") }
        if !heard.isEmpty { parts.append("Heard\n\(heard)") }
        if !greeting.isEmpty { parts.append("Greeting\n\(greeting)") }
        parts.append("Speak English, whatever the language below")
        parts.append("User said\n\(quote(request, 4_000))" + (isGoingOn ? "\n\(saidOnce)" : ""))
        return parts.joined(separator: "\n\n")
    }

    static let saidOnce = "They said this once, before your steps above, and not again. Go on from your last step, or call done if everything they asked for is done."

    public static func result(of line: String, _ result: String) -> String {
        "\(called(line)): \(result.replacing("\n", with: "\n  "))"
    }

    public static func called(_ line: String) -> String { line.cut(to: 120) }

    public static func did(_ steps: String) -> String { "did \(quote(steps, 8_000))" }

    public static func steps(in line: String) -> String? {
        guard let tokens = CommandParser.tokenize(line), tokens.count == 2, tokens[0] == .word("did"), case .text(let steps) = tokens[1] else { return nil }
        return steps
    }

    public static func openedList(_ options: [String], number: Int) -> String {
        "This opened the list, and nothing is chosen yet. Choose with select #\(number) and one of: \(quote(options.joined(separator: ", "), 600))"
    }

    private static let mostHeld = 20, longestHeld = 370

    public static func holding(_ titles: [String], closestTo name: String) -> String {
        let wanted = Words.normalized(name), titles = titles.filter { !$0.allSatisfy(\.isWhitespace) }
        let whole = titles.filter { $0.unicodeScalars.count <= maxLabel }
            .map { title in (quoted: quote(title, maxLabel), likeness: wanted.count { ScreenTree.matches([$0], [title]) }) }
        var shown: [String] = [], length = 0
        for (title, _) in whole.sorted(by: { $0.likeness > $1.likeness }) where shown.count < mostHeld && length + title.unicodeScalars.count <= longestHeld {
            shown.append(title)
            length += title.unicodeScalars.count + 2
        }
        guard !shown.isEmpty else { return "" }
        return "It has: \(shown.joined(separator: ", "))\(shown.count < titles.count ? ", and \(titles.count - shown.count) more" : "")."
    }

    public static func quote(_ text: String, _ limit: Int) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(text.cut(to: limit)) else { return "\"\"" }
        return String(decoding: data, as: UTF8.self)
            .replacing("\u{2028}", with: "\\u2028").replacing("\u{2029}", with: "\\u2029")
    }
}
