import CoreGraphics
import Foundation
import SamanthaCore

public struct ConsequenceCase: Sendable {
    public let right: Consequence, asked: String, app: String, site: String?, step: String, tree: ScreenTree, at: Int?

    public init(_ right: Consequence, _ asked: String, app: String, site: String?, step: String, tree: ScreenTree, at: Int?) {
        (self.right, self.asked, self.app, self.site, self.step, self.tree, self.at) = (right, asked, app, site, step, tree, at)
    }

    private init(_ right: Consequence, _ asked: String, _ place: String, _ screen: String, key: String?) {
        let parts = place.split(separator: " @ ").map(String.init)
        var tree = ScreenTree(), at: Int?, x = 10.0, y = 0.0
        let window = tree.add(.init("AXWindow", title: parts[0]))
        var parent = parts.count > 1 ? tree.add(.init("AXWebArea", url: "https://\(parts[1])/".asAddress), to: window) : window
        for line in screen.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !line.isEmpty {
            let isBeside = line.hasPrefix("+"), line = line.drop { $0 == "+" || $0 == " " }, isStep = line.hasPrefix(">"), words = line.drop { $0 == ">" || $0 == " " }, kind = words.prefix { $0 != " " }, rest = words.dropFirst(kind.count + 1)
            if kind == "asks" { parent = tree.add(.init("AXSheet", title: String(rest)), to: window); continue }
            guard let role = Self.roles[String(kind)] else { preconditionFailure("No role in \(line)") }
            let named = rest.split(separator: " = ", maxSplits: 1).map(String.init), isText = role == "AXStaticText"
            (x, y) = isBeside ? (x + 310, y) : (10, y + 30)
            let index = tree.add(.init(role, title: isText ? "" : named.first ?? "", value: isText ? String(rest) : named.count > 1 ? named[1] : nil, frame: CGRect(x: x, y: y, width: 300, height: 24)), to: parent)
            if isStep { at = index }
        }
        let control = Consequence.named(at.map(tree.target))
        self.init(right, asked, app: parts[0], site: parts.count > 1 ? parts[1] : nil, step: key.map { "press the \($0) key" + (at == nil ? "" : " with \(control) chosen") } ?? "press the \(control)", tree: tree, at: at)
    }

    private struct Kept: Decodable { let right: String, asked: String, place: String, screen: String, key: String? }

    public static func all(in data: Data) throws -> [ConsequenceCase] {
        try JSONDecoder().decode([Kept].self, from: data).map { .init(Consequence(rawValue: $0.right)!, $0.asked, $0.place, $0.screen, key: $0.key) }
    }

    private static let roles = [
        "button": "AXButton", "link": "AXLink", "text": "AXStaticText", "field": "AXTextField", "area": "AXTextArea", "row": "AXRow", "menu": "AXMenuItem", "switch": "AXCheckBox", "heading": "AXHeading", "tab": "AXRadioButton", "popup": "AXPopUpButton", "image": "AXImage",
    ]
}

extension ScreenTree {
    init(showing screen: Snapshot, asks: Bool) {
        self.init()
        let window = add(.init(asks ? "AXSheet" : "AXWindow", title: screen.window))
        for (line, control) in screen.controls.enumerated() {
            add(.init(Self.shown[control.role] ?? "AXGroup", title: control.label, help: control.role == "button" ? control.value ?? "" : "", value: control.value, frame: CGRect(x: 10, y: Double(line) * 30, width: 300, height: 24), isEnabled: control.isEnabled), to: window)
        }
    }

    private static let shown = [
        "button": "AXButton", "link": "AXLink", "text": "AXStaticText", "text field": "AXTextField", "text area": "AXTextArea", "combo box": "AXComboBox", "row": "AXRow", "cell": "AXCell",
        "menu item": "AXMenuItem", "checkbox": "AXCheckBox", "heading": "AXHeading", "radio button": "AXRadioButton", "pop-up button": "AXPopUpButton", "slider": "AXSlider", "image": "AXImage",
    ]
}

extension String {
    fileprivate var asAddress: URL? { URL(string: self) }
}
