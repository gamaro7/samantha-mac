import ApplicationServices
import Foundation
import SamanthaCore

public struct Reading: Sendable {
    public private(set) var tree = ScreenTree()
    package private(set) var elements: [AXElement] = []
    private var indexes: [AXElement: Int] = [:]
    private var isFull = false
    var isWhole: Bool { tree.isWhole }
    var window: AXElement? { tree.nodes.firstIndex { $0.role == kAXWindowRole }.map { elements[$0] } }

    func index(of element: AXElement) -> Int? { indexes[element] }
    mutating func compare(with known: Set<String>) { tree.known = known }

    var pictures: [AXElement] { tree.nodes.indices.filter { tree.nodes[$0].role == kAXImageRole }.map { elements[$0] } }

    func steady(in part: CGRect) -> (element: AXElement, frame: CGRect)? {
        tree.nodes.indices.first { tree.nodes[$0].role == kAXStaticTextRole && tree.isWeb($0) && !tree.nodes[$0].frame.isEmpty && part.insetBy(dx: 0, dy: 1).contains(tree.nodes[$0].frame) }
            .map { (elements[$0], tree.nodes[$0].frame) }
    }

    private mutating func add(_ element: AXElement, _ node: ScreenTree.Node, to parent: Int?) -> Int {
        let index = tree.add(node, to: parent)
        elements.append(element)
        indexes[element] = index
        return index
    }

    private mutating func find(_ focus: AXElement?, _ button: AXElement?) {
        tree.focused = focus.flatMap { indexes[$0] ?? attach($0) }
        tree.linked = Set((focus?.elements(kAXLinkedUIElementsAttribute) ?? []).compactMap { indexes[$0] })
        tree.defaultButton = button.map { indexes[$0] ?? add($0, Self.node($0), to: elements.isEmpty ? nil : 0) }
    }

    private mutating func attach(_ element: AXElement) -> Int? {
        var missing = [element]
        while missing.count < 60, let parent = missing.last?.parent {
            guard var index = indexes[parent] else {
                missing.append(parent)
                continue
            }
            for element in missing.reversed() { index = add(element, Self.node(element), to: index) }
            return index
        }
        return nil
    }

    public static func window(_ window: AXElement, focus: AXElement?, limit: Int = .max, isFull: Bool = false) -> Reading {
        var reading = Reading()
        reading.isFull = isFull
        reading.fill(from: window, below: nil, limit: limit)
        reading.find(focus, window.element(kAXDefaultButtonAttribute))
        return reading
    }

    static func around(_ element: AXElement, focus: AXElement? = nil) -> Reading {
        var above: [AXElement] = [], next = element.parent
        while let parent = next, above.count < 60 {
            above.append(parent)
            next = parent.role == kAXWindowRole ? nil : parent.parent
        }
        let nodes = above.map { node($0) }
        let edge = nodes.firstIndex { ["AXWindow", "AXWebArea", "AXApplication"].contains($0.role) } ?? nodes.count
        let dialog = nodes[..<edge].firstIndex(where: \.isDialog)
            ?? (edge < nodes.count && nodes[edge].isDialog ? edge : nil)
        let root = dialog ?? min(5, edge - 1)

        var reading = Reading(), parent: Int?
        for level in above.indices.reversed() where level > root { parent = reading.add(above[level], nodes[level], to: parent) }
        reading.fill(from: root >= 0 ? above[root] : element, below: parent, limit: .max)
        if reading.indexes[element] == nil {
            parent = root >= 0 ? reading.indexes[above[root]] : parent
            for level in above.indices.reversed() where level < root { parent = reading.indexes[above[level]] ?? reading.add(above[level], nodes[level], to: parent) }
            _ = reading.add(element, node(element), to: parent)
            reading.tree.isWhole = false
        }
        let button = zip(above, nodes).filter { $0.1.role == kAXWindowRole || $0.1.isDialog }.compactMap { $0.0.element(kAXDefaultButtonAttribute) }.first
        reading.find(focus ?? element, button)
        return reading
    }

    static func chain(_ element: AXElement) -> Reading {
        var chain = [(element, node(element))]
        while chain.last!.1.role != kAXWindowRole, chain.count < 60, let parent = chain.last!.0.parent { chain.append((parent, node(parent))) }
        var reading = Reading(), parent: Int?
        for (element, node) in chain.reversed() { parent = reading.add(element, node, to: parent) }
        reading.tree.focused = parent
        return reading
    }

    private mutating func fill(from root: AXElement, below parent: Int?, limit: Int) {
        var queue = [(element: root, parent: parent, isInPage: false)], next = 0
        while next < queue.count {
            guard next == 0 || elements.count < limit && !Task.isCancelled else { tree.isWhole = false; return }
            let (element, parent, isInPage) = queue[next]
            next += 1
            guard indexes[element] == nil else { continue }
            let node = Self.node(element, isFull: isFull), answers = !node.role.isEmpty || element.answers
            guard answers || next == 1 else { tree.isWhole = false; return }
            let index = add(element, node, to: parent)
            guard answers else { tree.isWhole = false; return }
            let isPage = isInPage || node.role == "AXWebArea", (children, unread) = isPage ? (element.children, 0) : children(of: element, node.role)
            tree.leave(unread, in: index)
            queue += children.map { ($0, index, isPage) }
        }
    }

    private static let mostRows = 300

    private func children(of element: AXElement, _ role: String) -> (found: [AXElement], unread: Int) {
        let names: (visible: String, all: String)? = switch role {
        case kAXTableRole, kAXOutlineRole: (kAXVisibleRowsAttribute, kAXRowsAttribute)
        case kAXListRole, kAXBrowserRole: (kAXVisibleChildrenAttribute, kAXChildrenAttribute)
        default: nil
        }
        guard let names, case let visible = element.elements(names.visible), let first = visible.first else { return (element.children, 0) }
        let count = element.count(names.all), most = Self.mostRows
        guard isFull, visible.count < min(count, most) else { return (visible, max(0, count - visible.count)) }
        let start = count <= most ? 0 : min(first.value(kAXIndexAttribute) as? Int ?? 0, count - most), rows = element.elements(names.all, from: start, upTo: most)
        return rows.count > visible.count ? (rows, max(0, count - rows.count)) : (visible, max(0, count - visible.count))
    }

    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute, kAXPositionAttribute,
        kAXSizeAttribute, kAXEnabledAttribute, kAXURLAttribute,
    ]
    private static let valued: Set<String> = [
        kAXStaticTextRole, "AXHeading", "AXListMarker", kAXTextFieldRole, kAXComboBoxRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXSliderRole,
        kAXIncrementorRole, kAXTextAreaRole,
    ]

    static func isControl(_ element: AXElement) -> Bool {
        var tree = ScreenTree()
        let index = tree.add(node(element))
        return tree.isControl(index)
    }

    private static let longestText = 4_000

    static func node(_ element: AXElement, isFull: Bool = false) -> ScreenTree.Node {
        let values = element.values(attributes)
        func text(_ name: String) -> String { values[name] as? String ?? "" }
        var node = ScreenTree.Node(
            text(kAXRoleAttribute), subrole: text(kAXSubroleAttribute), title: text(kAXTitleAttribute), description: text(kAXDescriptionAttribute),
            placeholder: text("AXPlaceholderValue"), help: text(kAXHelpAttribute), isEnabled: values[kAXEnabledAttribute] as? Bool ?? true,
            url: values[kAXURLAttribute] as? URL)
        if let position = values[kAXPositionAttribute], let size = values[kAXSizeAttribute] { node.frame = AXElement.frame(position, size) ?? .zero }
        guard valued.contains(node.role) else { return node }
        if node.role == kAXSliderRole {
            node.value = Slider(frame: node.frame, values: element.values(Slider.attributes)).at
        } else if node.subrole == kAXSecureTextFieldSubrole {
            return node
        } else if node.role == kAXTextAreaRole, !isFull, (element.value(kAXNumberOfCharactersAttribute) as? Int ?? .max) > longestText {
            node.value = element.text(first: longestText)
        } else {
            let value = element.value(kAXValueAttribute), number = value as? NSNumber
            if node.role == "AXHeading" { (node.value, node.level) = (value as? String, number?.intValue) } else { node.value = value as? String ?? number?.stringValue }
        }
        if node.role != kAXStaticTextRole, node.title.isEmpty, node.description.isEmpty, let title = element.element(kAXTitleUIElementAttribute) {
            node.title = title.text ?? title.label
        }
        return node
    }
}
