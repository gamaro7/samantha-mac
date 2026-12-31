import CoreGraphics
import Foundation

public struct ScreenTree: Sendable {
    public struct Node: Equatable, Sendable {
        public var role: String
        public var subrole: String
        public var title: String
        public var description: String
        public var placeholder: String
        var help: String
        public var value: String?
        public var frame: CGRect
        var isEnabled: Bool
        var url: URL?
        public var level: Int?
        public fileprivate(set) var unread: Int
        package fileprivate(set) var parent: Int?
        fileprivate(set) var children: [Int] = []

        public init(
            _ role: String, subrole: String = "", title: String = "", description: String = "", placeholder: String = "", help: String = "",
            value: String? = nil, frame: CGRect = .zero, isEnabled: Bool = true, url: URL? = nil, level: Int? = nil, unread: Int = 0
        ) {
            (self.role, self.subrole, self.title, self.description) = (role, subrole, title, description)
            (self.placeholder, self.help, self.value, self.frame) = (placeholder, help, value, frame)
            (self.isEnabled, self.url, self.level, self.unread) = (isEnabled, url, level, unread)
        }

        public var isDialog: Bool { ScreenTree.dialogs.contains(role) || ScreenTree.dialogs.contains(subrole) }
    }

    private static let dialogs: Set<String> = ["AXSheet", "AXPopover", "AXDialog", "AXSystemDialog", "AXApplicationDialog", "AXApplicationAlertDialog", "AXApplicationAlert"]

    public private(set) var nodes: [Node] = []
    public var focused: Int?, linked: Set<Int> = [], known: Set<String>?
    public var defaultButton: Int?
    public var isWhole = true

    public init() {}

    @discardableResult
    public mutating func add(_ node: Node, to parent: Int? = nil) -> Int {
        var node = node
        (node.parent, node.children) = (parent, [])
        nodes.append(node)
        if let parent { nodes[parent].children.append(nodes.count - 1) }
        return nodes.count - 1
    }

    public mutating func leave(_ count: Int, in index: Int) { nodes[index].unread = count }

    func ancestors(_ index: Int) -> [Int] {
        var found: [Int] = [], next = nodes[index].parent
        while let parent = next { (found, next) = (found + [parent], nodes[parent].parent) }
        return found
    }

    private static let roles = [
        "AXButton": "button", "AXLink": "link", "AXTextField": "text field", "AXTextArea": "text area", "AXComboBox": "combo box",
        "AXCheckBox": "checkbox", "AXRadioButton": "radio button", "AXPopUpButton": "pop-up button", "AXMenuButton": "menu button",
        "AXSlider": "slider", "AXIncrementor": "stepper", "AXDisclosureTriangle": "disclosure triangle", "AXMenuItem": "menu item",
        "AXMenuBarItem": "menu", "AXRow": "row", "AXCell": "cell", "AXImage": "image", "AXHeading": "heading", "AXStaticText": "text",
        "AXColorWell": "color", "AXScrollBar": "scroll bar", "AXDateField": "date", "AXTimeField": "time", "AXGroup": "group",
    ]
    private static let subroles = [
        "AXSearchField": "search field", "AXSwitch": "switch", "AXToggle": "switch", "AXTabButton": "tab", "AXCloseButton": "button",
        "AXApplicationDockItem": "button", "AXFolderDockItem": "button", "AXMinimizedWindowDockItem": "button", "AXDocumentDockItem": "dock item",
    ]

    public func role(_ index: Int) -> String {
        let node = nodes[index]
        if node.role == "AXWebArea" { return Snapshot.page }
        if node.role == "AXComboBox", holdsAField(index) { return "group" }
        if ["AXTextField", "AXComboBox"].contains(node.role), node.subrole.isEmpty, isInSearchArea(index) { return "search field" }
        if node.role == "AXTextField", node.subrole.isEmpty, holder(of: index) != nil { return "combo box" }
        if isOption(index) { return Snapshot.option }
        return Self.subroles[node.subrole] ?? Self.roles[node.role] ?? node.role.replacing("AX", with: "").lowercased()
    }

    private func holdsAField(_ box: Int) -> Bool {
        var inside = nodes[box].children
        while let next = inside.popLast() {
            if ["AXTextField", "AXComboBox"].contains(nodes[next].role) { return true }
            if nodes[next].role != "AXList" { inside += nodes[next].children }
        }
        return false
    }

    private func holder(of field: Int) -> Int? {
        guard ["AXTextField", "AXComboBox"].contains(nodes[field].role) else { return nil }
        return ancestors(field).first { nodes[$0].role == "AXComboBox" }
    }

    private func isOption(_ index: Int) -> Bool {
        nodes[index].role == "AXStaticText" && list(of: index) != nil && isWeb(index)
    }

    private func list(of entry: Int) -> Int? {
        var above = nodes[entry].parent
        while let group = above, nodes[group].role == "AXGroup", ["", "AXApplicationGroup"].contains(nodes[group].subrole) { above = nodes[group].parent }
        return above.flatMap { isListToChooseFrom($0) ? $0 : nil }
    }

    private func isListToChooseFrom(_ index: Int) -> Bool { nodes[index].role == "AXList" && nodes[index].subrole.isEmpty }

    private func listed(_ options: [Int]) -> [Int] {
        guard let focused else { return [] }
        if role(focused) == Snapshot.option { return options.filter { list(of: $0) == list(of: focused) } }
        guard ActionContext.Target.textRoles.contains(role(focused)) else { return [] }
        let name = label(focused), own = nodes.indices.filter { index in
            isListToChooseFrom(index) && ([nodes[index].title, nodes[index].description].contains(name) || !linked.isDisjoint(with: [index] + ancestors(index)))
        }
        guard own.isEmpty, linked.isEmpty else { return options.filter { list(of: $0).map(own.contains) == true } }
        return Dictionary(grouping: options, by: list).values.filter { entries in
            hangs(entries, on: focused) && known.map { known in entries.contains { !known.contains(label($0)) } } != false
        }.joined().sorted()
    }

    private func hangs(_ entries: [Int], on field: Int) -> Bool {
        let field = nodes[field].frame, list = entries.map { nodes[$0].frame }.reduce(CGRect.null) { $0.union($1) }
        return list.minX < field.maxX && list.maxX > field.minX && max(list.minY - field.maxY, field.minY - list.maxY) <= 3 * field.height
    }

    public var allLabels: Set<String> { Set(nodes.indices.map(label)) }

    public var isInAPageField: Bool { focused.map { Snapshot.oneLine.contains(role($0)) && isWeb($0) } ?? false }

    private func news(in area: CGRect) -> [Int] {
        guard let known, let focused, isInAPageField else { return [] }
        let field = nodes[focused].frame, roles = Self.pressable.union(Self.texts)
        let new = nodes.indices.filter { index in
            let frame = nodes[index].frame
            return frame.minX < field.maxX && frame.maxX > field.minX && frame.minY >= field.midY && frame.height >= 4 && frame.intersects(area)
                && roles.contains(role(index)) && !label(index).isEmpty && !known.contains(label(index)) && pressed(index) == index && isWeb(index)
        }
        var found: [Int] = [], end = field.maxY
        for index in new.sorted(by: { nodes[$0].frame.minY < nodes[$1].frame.minY }) where nodes[index].frame.minY - end <= 3 * field.height {
            end = max(end, nodes[index].frame.maxY)
            if !ancestors(index).contains(where: found.contains) { found.append(index) }
        }
        return found
    }

    private func isInSearchArea(_ index: Int) -> Bool {
        let above = ancestors(index).prefix(8).prefix { !isArea($0) && !nodes[$0].isDialog }
        return above.contains { nodes[$0].subrole == "AXLandmarkSearch" }
    }

    private static let pressable: Set<String> = [
        "button", "link", "checkbox", "switch", "radio button", "tab", "pop-up button", "menu button", "disclosure triangle", "menu item", "menu",
        "color", "stepper", Snapshot.option,
    ]
    private static let fields = ActionContext.Target.textRoles.union(["slider"])
    private static let movesAlone: Set<String> = ["AXSlider", "AXProgressIndicator", "AXLevelIndicator", "AXBusyIndicator"]
    private static let texts: Set<String> = ["text", "heading"], written = texts.union([Snapshot.option])

    func innerText(_ index: Int, limit: Int = 2_000) -> String {
        var words: [String] = [], length = 0, queue = nodes[index].children[...]
        while let next = queue.popFirst(), length < limit {
            let node = nodes[next]
            let isText = Self.written.contains(role(next)) || role(index) == "row" && node.role == "AXTextField" && node.subrole != "AXSecureTextField"
            let text = isText ? node.value ?? node.title : node.role == "AXImage" ? node.description : ""
            if text.isEmpty { queue = node.children[...] + queue } else { words.append(text); length += text.count }
        }
        return words.joined(separator: " ")
    }

    private func names(_ index: Int) -> [String] {
        let node = nodes[index], role = role(index)
        var names = node.title.count == 1 && node.description.count > 1 ? [node.description, node.title] : [node.title, node.description]
        if Self.written.contains(role) { names.insert(node.value ?? "", at: 0) }
        if !Self.fields.contains(role), role != "text" { names.append(innerText(index)) }
        if let holder = holder(of: index) { names += [nodes[holder].title, nodes[holder].description] }
        names += [node.placeholder, node.help, node.url.map(\.lastPathComponent) ?? ""]
        if let special = ["AXCloseButton": "Close", "AXMinimizeButton": "Minimize", "AXZoomButton": "Zoom", "AXFullScreenButton": "Full screen"][node.subrole] {
            names.insert(special, at: 0)
        }
        return names.map { Self.withoutIcons($0).split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }
    }

    private static func withoutIcons(_ name: String) -> String {
        String(String.UnicodeScalarView(name.unicodeScalars.filter { $0.properties.generalCategory != .privateUse }))
    }

    public func label(_ index: Int) -> String { names(index).first ?? "" }

    private func isBlank(_ index: Int) -> Bool { Self.roles[nodes[index].role] == nil && Self.subroles[nodes[index].subrole] == nil }

    public func pressedTarget(_ pressed: Int) -> ActionContext.Target? { isBlank(pressed) ? nil : target(pressed) }

    private func isArea(_ index: Int) -> Bool { ["AXWindow", "AXWebArea", "AXApplication"].contains(nodes[index].role) }

    public func isWeb(_ index: Int) -> Bool { nodes[index].role == "AXWebArea" || ancestors(index).contains { nodes[$0].role == "AXWebArea" } }

    public var hasPage: Bool { nodes.contains { $0.role == "AXWebArea" } }

    public var page: URL? { nodes.first { $0.role == "AXWebArea" }?.url }

    public func pressed(_ index: Int) -> Int {
        if Self.pressable.contains(role(index)) || Self.fields.contains(role(index)) { return index }
        for above in ancestors(index).prefix(8) {
            if isArea(above) || nodes[above].isDialog { break }
            if Self.pressable.contains(role(above)) { return above }
        }
        return index
    }

    public func isInField(_ index: Int) -> Bool { ([index] + ancestors(index)).contains { ActionContext.Target.textRoles.contains(role($0)) } }

    public func isControl(_ index: Int) -> Bool { Self.pressable.contains(role(index)) || Self.fields.contains(role(index)) }

    public func landing(_ index: Int) -> String {
        let pressed = pressed(index), role = role(pressed), label = label(pressed)
        let isPlain = isWeb(pressed) && (role == "image" || Self.texts.contains(role))
        let name = if !label.isEmpty { "\(role) \(Snapshot.quote(label, Snapshot.maxLabel))" } else if isBlank(pressed) { "a spot with no name" } else { ("aeiou".contains(role.prefix(1)) ? "an " : "a ") + role }
        return "on " + name + (isPlain ? ", which is no link or button" : "")
    }

    public func target(_ index: Int) -> ActionContext.Target {
        let role = role(index), isField = Self.fields.contains(role)
        let label = isField ? names(index).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ") : label(index)
        var target = ActionContext.Target(role, label, isSecure: nodes[index].subrole == "AXSecureTextField", isWeb: isWeb(index))
        if isField, !SafetyGate.isPassword(target, evenShown: true) { target.value = nodes[index].value }
        target.isOnlyABox = role == "group" && !hasOwnName(index) && inside(index).contains(where: isControl)
        target.closesItsWindow = nodes[index].subrole == "AXCloseButton"
        return target
    }

    private func hasOwnName(_ index: Int) -> Bool {
        let node = nodes[index]
        return [node.title, node.description, node.placeholder, node.help].contains { !Self.withoutIcons($0).allSatisfy(\.isWhitespace) }
    }

    private static let enough = 8_000

    private func texts(in group: Int, except left: Int? = nil) -> String {
        var found: [String] = [], length = 0, queue = nodes[group].children[...]
        while let next = queue.popFirst(), length <= Self.enough {
            guard next != left else { continue }
            if Self.texts.contains(role(next)) {
                found.append(label(next))
                length += found.last!.count + 1
            } else if !isControl(next) {
                queue = nodes[next].children[...] + queue
            }
        }
        return String(found.joined(separator: " ").prefix(Self.enough))
    }

    public func defaultButton(from index: Int?) -> Int? {
        if let defaultButton { return defaultButton }
        guard let index, isWeb(index), submits(index) || isInDialog(index) else { return nil }
        let above = Set(ancestors(index))
        for group in ancestors(index).prefix(8) where nodes[group].role != "AXWindow" {
            let buttons = inside(group).filter { role($0) == "button" && nodes[$0].isEnabled }
            let own = buttons.filter { button in !ancestors(button).contains { nodes[$0].role == "AXRow" && !above.contains($0) } }
            if !buttons.isEmpty { return own.count == 1 ? own[0] : nil }
        }
        return nil
    }

    private func submits(_ index: Int) -> Bool { Self.fields.union(["checkbox", "switch", "radio button", "pop-up button"]).contains(role(index)) }

    private func isInDialog(_ index: Int) -> Bool { nodes[index].isDialog || ancestors(index).prefix { !isArea($0) }.contains { nodes[$0].isDialog } }

    private func inside(_ group: Int) -> [Int] {
        var found: [Int] = [], queue = nodes[group].children[...]
        while let next = queue.popFirst() {
            found.append(next)
            queue = nodes[next].children[...] + queue
        }
        return found
    }

    public var addressees: [String] {
        nodes.indices.flatMap { index -> [String] in
            guard Self.fields.contains(role(index)), let first = Words.normalized(label(index)).first, ["to", "cc", "bcc"].contains(first) else { return [] }
            let value = nodes[index].value ?? innerText(index)
            let names = value.split { ",;\n\u{FFFC}".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return value.contains("\u{FFFC}") ? names + [ActionContext.unreadable] : names
        }
    }

    var namedInMessageFields: [String] {
        nodes.indices.filter { Self.fields.contains(role($0)) }.flatMap(names).flatMap(Conversation.people(writingIn:)).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    static let messageWords: Set<String> = [
        "message", "mensagem", "mensaje", "nachricht", "messaggio", "reply", "prompt", "ask", "chat", "compose", "comment", "body", "anything", "follow", "composer", "answer",
    ]
    private static let otherWords: Set<String> = [
        "search", "find", "filter", "address", "url", "subject", "to", "cc", "bcc", "title", "name", "editor", "terminal", "replace", "rename", "command",
    ]

    public func messageField() -> Int? {
        func score(_ index: Int) -> Int? {
            let node = nodes[index], role = role(index)
            guard ["text area", "text field", "combo box"].contains(role), node.isEnabled, node.frame.width >= 40, node.frame.height >= 10 else { return nil }
            let target = target(index), first = Words.normalized(target.label), words = Set(first)
            guard !SafetyGate.isPassword(target, evenShown: true), first.first != "terminal" else { return nil }
            if !words.isDisjoint(with: Self.messageWords) { return role == "text area" ? 5 : 4 }
            return words.isDisjoint(with: Self.otherWords) && (first.isEmpty || index == focused) ? 0 : nil
        }
        let found = nodes.indices.compactMap { index in score(index).map { (index: index, score: $0, bottom: nodes[index].frame.maxY) } }
        if let named = found.filter({ $0.score > 0 }).max(by: { ($0.score, $0.bottom) < ($1.score, $1.bottom) }) { return named.index }
        if let focused, found.contains(where: { $0.index == focused }) { return focused }
        return found.count == 1 ? found[0].index : nil
    }

    public func file(_ index: Int) -> URL? {
        if let url = nodes[index].url, url.isFileURL { return url }
        for other in inside(index) + ancestors(index).prefix(3) {
            if let url = nodes[other].url, url.isFileURL { return url }
        }
        return nil
    }

    public func control(_ index: Int, number: Int, map: ScreenMap?, line: String? = nil, near: String = "") -> Snapshot.Control {
        let frame = nodes[index].frame, spot = frame.isEmpty ? nil : map?.pixel(CGPoint(x: frame.midX, y: frame.midY))
        return Snapshot.Control(number, role(index), line ?? label(index), value: valueShown(index), isEnabled: nodes[index].isEnabled, at: spot.map { .init(x: $0.x, y: $0.y) }, near: near)
    }

    public func textsApart(_ controls: [Int]) -> [Int: String] {
        let alike = Dictionary(grouping: controls) { [role($0), label($0)] }.values.filter { $0.count > 1 }
        return alike.reduce(into: [:]) { found, same in
            let paths = same.map { [$0] + ancestors($0) }
            let holders = paths.joined().reduce(into: [Int: Int]()) { $0[$1, default: 0] += 1 }
            for (index, path) in zip(same, paths) {
                guard let branch = path.prefix(while: { holders[$0] == 1 }).last else { continue }
                var text = branch == index ? "" : texts(in: branch, except: index)
                if text.isEmpty, let siblings = nodes[branch].parent.map({ nodes[$0].children }), let place = siblings.firstIndex(of: branch) {
                    let before = siblings[..<place].reversed().prefix { holders[$0] == nil && !isControl($0) }.reversed()
                    text = before.map { Self.texts.contains(role($0)) ? label($0) : texts(in: $0) }.filter { !$0.isEmpty }.joined(separator: " ")
                }
                found[index] = text
            }
        }
    }

    public func controls(matching words: String) -> [Int] {
        let wanted = Words.normalized(words)
        guard !wanted.isEmpty else { return [] }
        return nodes.indices.filter { index in
            let role = role(index)
            guard Self.pressable.contains(role) || Self.fields.contains(role) || ["row", "cell", "image", Snapshot.page].contains(role) && !label(index).isEmpty else { return false }
            return Self.matches(wanted, [label(index), valueShown(index) ?? "", role == "search field" ? role : ""])
        }
    }

    public static func matches(_ wanted: [String], _ parts: [String]) -> Bool {
        let words = Words.normalized(parts.joined(separator: " "))
        return wanted.allSatisfy { part in words.contains { $0.hasPrefix(part) } }
    }

    public func snapshot(app: String, window: String, area: CGRect, map: ScreenMap? = nil) -> (snapshot: Snapshot, order: [Int]) {
        let top = nodes.indices.last { nodes[$0].role == "AXSheet" }
        var strong: [Int] = [], weak: [Int] = [], places: [Int: Int] = [:], texts: [Int] = []
        var queue = top.map { [$0] } ?? nodes.indices.filter { nodes[$0].parent == nil }.reversed()
        while let next = queue.popLast() {
            let role = role(next), frame = nodes[next].frame
            places[next] = places.count
            if next == focused || frame.width >= 4 && frame.height >= 4 && frame.intersects(area) {
                let value = Self.movesAlone.contains(nodes[next].role) ? "" : nodes[next].value ?? ""
                for part in [nodes[next].title, nodes[next].description, value] where !part.isEmpty { texts.append(part.hashValue) }
                if Self.pressable.contains(role) || Self.fields.contains(role) {
                    let isName = role == "text field" && next != focused && ancestors(next).prefix(3).contains { self.role($0) == "row" }
                    if !isName { strong.append(next) }
                } else if ["row", "cell", "image"].contains(role), !label(next).isEmpty, !isInside(next, weak.last) {
                    weak.append(next)
                }
            }
            if !Self.pressable.contains(role) { queue += nodes[next].children.reversed() }
        }
        let page = top == nil ? nodes.firstIndex { $0.role == "AXWebArea" } : nil, room = Snapshot.maxControls - (page == nil ? 0 : 1)
        let onPage = strong.filter(isWeb), around = strong.filter { !isWeb($0) }
        let pageRoom = max(room - around.count, min(onPage.count, room / 2))
        var chosen = Array(around.prefix(room - min(pageRoom, onPage.count)) + onPage.prefix(pageRoom))
        chosen += weak.prefix(room - chosen.count)
        if let focused, strong.contains(focused), !chosen.contains(focused) { chosen[chosen.count - 1] = focused }
        chosen.sort { places[$0]! < places[$1]! }
        if let page { chosen.append(page) }
        let options = chosen.filter { self.role($0) == Snapshot.option }
        chosen = chosen.filter { !options.contains($0) } + options
        let marked = listed(options), list = marked.isEmpty ? news(in: area) : marked
        chosen += list.filter { !chosen.contains($0) }
        let controls = chosen.enumerated().map { control($1, number: $0 + 1, map: map) }
        let number = focused.flatMap(chosen.firstIndex(of:)).map { $0 + 1 }
        var snapshot = Snapshot(app: app, window: window, focused: number, controls: controls)
        snapshot.unlisted = strong.count + weak.count - chosen.count + (page == nil ? 0 : 1)
        snapshot.isPartial = !isWhole
        snapshot.listed = list.compactMap(chosen.firstIndex(of:)).map { $0 + 1 }.sorted()
        snapshot.isInAPageField = isInAPageField
        snapshot.tabs = nodes.indices.filter { nodes[$0].subrole == "AXTabButton" && !isWeb($0) }.map { .init(label($0), isInFront: nodes[$0].value == "1") }
        snapshot.page = nodes.firstIndex { $0.role == "AXWebArea" }.flatMap { page in nodes[page].url.flatMap { Website.isOnTheWeb($0) ? .init(title: label(page), address: $0.absoluteString) : nil } }
        snapshot.texts = texts
        return (snapshot, chosen)
    }

    private func isInside(_ index: Int, _ other: Int?) -> Bool { other.map(ancestors(index).contains) ?? false }

    public func control(at point: CGPoint, inside index: Int) -> Int? {
        guard !isWeb(index) else { return nil }
        let area = nodes[index].frame, isEmpty = nodes[index].children.isEmpty
        return nodes.indices.filter { found in
            isControl(found) && !label(found).isEmpty && nodes[found].frame.contains(point) && area.contains(nodes[found].frame)
                && (isEmpty || isInside(found, index))
        }.min { nodes[$0].frame.width * nodes[$0].frame.height < nodes[$1].frame.width * nodes[$1].frame.height }
    }

    public func shown(at spot: CGPoint?, on index: Int) -> Int {
        func size(_ found: Int) -> CGFloat { nodes[found].frame.width * nodes[found].frame.height }
        let page = ancestors(index).filter { isArea($0) || nodes[$0].role == "AXScrollArea" }.map(size).min()
        guard let spot, label(index).isEmpty, page.map({ size(index) < $0 / 2 }) != false else { return index }
        let holders = Set(ancestors(index))
        return nodes.indices.filter { !holders.contains($0) && role($0) != "group" && !isArea($0) && nodes[$0].frame.contains(spot) && !label($0).isEmpty }.min { size($0) < size($1) } ?? index
    }

    func isField(_ index: Int) -> Bool { Self.fields.contains(role(index)) }

    func holdsBlocks(_ index: Int) -> Bool { inside(index).contains { ["AXHeading", "AXList", "AXTable"].contains(nodes[$0].role) } }

    func valueShown(_ index: Int) -> String? {
        switch role(index) {
        case "checkbox", "switch", "radio button", "tab": nodes[index].value.flatMap { ["1": "on", "0": "off", "2": "mixed"][$0] }
        case "pop-up button", "slider", "stepper": nodes[index].value
        default: target(index).value
        }
    }
}
