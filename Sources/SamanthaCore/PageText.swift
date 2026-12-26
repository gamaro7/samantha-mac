import CoreGraphics
import Foundation

extension ScreenTree {
    public struct Read: Equatable, Sendable {
        public let text: String, parts: Int
        public var isEmpty = false

        public func with(_ picture: PictureReading) -> String {
            guard !picture.lines.isEmpty else { return text }
            let end = picture.isWhole ? "down to the end" : "and it goes on. Call read again to go on from there"
            return "\(text) This was read from its picture, from what was on the screen \(end). A letter or digit can be wrong.\n" + picture.lines.joined(separator: "\n")
        }
    }

    public struct Found: Equatable, Sendable { public let index: Int, line: String?, under: String }

    struct Piece: Sendable {
        let text: String, index: Int
        var isPressable = false, isExtra = false, startsCell = false
    }

    struct Line: Sendable {
        var pieces: [Piece], mark = "", level: Int? = nil

        var text: String { mark + Self.join(pieces.map { ($0.isPressable ? "[\($0.text)]" : $0.text, $0.startsCell) }) }
        var plain: String { Self.join(pieces.filter { !$0.isExtra }.map { ($0.text, $0.startsCell) }) }

        private static func join(_ parts: [(text: String, startsCell: Bool)]) -> String {
            parts.reduce(into: "") { line, part in
                let isTight = line.last?.isWhitespace != false || part.text.first.map { $0.isWhitespace || ",.;:!?)".contains($0) } != false
                line += (part.startsCell && !line.isEmpty ? " | " : isTight ? "" : " ") + part.text
            }.trimmingCharacters(in: .whitespaces)
        }
    }

    static let partLength = 16_000
    static let leftOut = "The menus and edges of the page are left out. Use find to look in them."
    private static let mostTexts = 20

    private func lines(of index: Int) -> [Line] {
        var writer = PageWriter(self)
        writer.write(index)
        return writer.lines
    }

    public func text(of index: Int) -> String {
        if isField(index) { return valueShown(index) ?? "" }
        let text = lines(of: index).map(\.plain).filter { !$0.isEmpty }.joined(separator: "\n")
        return text.isEmpty ? label(index) : text
    }

    public func read(_ index: Int? = nil, part: Int = 1) -> Read {
        guard let index else { return readAll(part) }
        let lines = nodes[index].level != nil ? section(index) : isField(index) ? Self.lines(valueShown(index) ?? "", index) : lines(of: index)
        return Self.read(lines, title: "", part, or: label(index).isEmpty ? "It \(Snapshot.noText)" : label(index), notes: isWhole ? [] : [Snapshot.partial])
    }

    private func readAll(_ part: Int) -> Read {
        let page = pageInFront, root = page ?? 0
        guard nodes.indices.contains(root) else { return Read(text: "It \(Snapshot.noText)", parts: 1, isEmpty: true) }
        let all = lines(of: root), main = page.flatMap(main), title = "\(page == nil ? "Window" : "Page") \(Snapshot.quote(label(root), Snapshot.maxLabel))"
        let isMost = main.map { Self.length($0) * 2 >= Self.length(all) } == true, bare = sheets.count { lines(of: $0).isEmpty }
        guard bare == 0 || bare * 2 < sheets.count else { return Read(text: "\(title) has pages without text that can be read.", parts: 1, isEmpty: true) }
        let notes = (isMost && main!.count < all.count ? [Self.leftOut] : []) + (isWhole ? [] : [Snapshot.partial]) + (bare == 0 ? [] : ["\(bare) of its \(sheets.count) pages have no text that can be read."])
        return Self.read(isMost ? main! : all, title: title, part, or: "\(title) \(Snapshot.noText)", notes: notes)
    }

    private var pageInFront: Int? {
        let pages = nodes.indices.filter { nodes[$0].role == "AXWebArea" }
        return pages.first { !nodes[$0].frame.isEmpty && !isSmall($0) } ?? pages.first { nodes[$0].frame.isEmpty && !nodes[$0].children.isEmpty }
    }
    private var sheets: [Int] { nodes.indices.filter { nodes[$0].role == "AXPage" } }
    public var readArea: CGRect? {
        let holder = sheets.first.flatMap { ancestors($0).first { nodes[$0].role == "AXScrollArea" } }
        return [pageInFront, holder, nodes.indices.first].lazy.compactMap { $0 }.map { nodes[$0].frame }.first { !$0.isEmpty }
    }

    private func isSmall(_ page: Int) -> Bool {
        func size(_ index: Int) -> CGFloat { nodes[index].frame.width * nodes[index].frame.height }
        return size(page) < size(0) / 2
    }

    private func main(of page: Int) -> [Line]? { nodes.indices.first { nodes[$0].subrole == "AXLandmarkMain" && ancestors($0).contains(page) }.map(lines) }

    private func section(_ heading: Int) -> [Line] {
        let all = lines(of: ancestors(heading).last ?? heading)
        guard let start = all.firstIndex(where: { $0.pieces.first?.index == heading }), let level = all[start].level else { return lines(of: heading) }
        return [all[start]] + all[(start + 1)...].prefix { $0.level.map { $0 > level } ?? true }
    }

    private static func length(_ lines: [Line]) -> Int { lines.reduce(0) { $0 + $1.text.count } }

    static func lines(_ text: String, _ index: Int) -> [Line] { text.split(whereSeparator: \.isNewline).map { Line(pieces: [Piece(text: String($0), index: index)]) } }

    private static func parts(_ lines: [Line]) -> [[Line]] {
        var parts: [[Line]] = [[]], length = 0
        for line in lines {
            if length + line.text.count > partLength, !parts[parts.count - 1].isEmpty {
                let moved = parts[parts.count - 1].count > 1 && parts[parts.count - 1].last?.level != nil ? [parts[parts.count - 1].removeLast()] : []
                parts.append(moved)
                length = Self.length(moved)
            }
            parts[parts.count - 1].append(line)
            length += line.text.count + 1
        }
        return parts
    }

    private static func short(_ line: Line) -> [Line] {
        guard line.text.count > partLength, let index = line.pieces.first?.index else { return [line] }
        var rest = line.text[...], lines: [Line] = []
        while !rest.isEmpty {
            lines.append(Line(pieces: [Piece(text: String(rest.prefix(partLength)), index: index)]))
            rest = rest.dropFirst(partLength)
        }
        return lines
    }

    private static func read(_ lines: [Line], title: String, _ part: Int, or nothing: String, notes: [String]) -> Read {
        guard !lines.isEmpty else { return Read(text: ([nothing] + notes).joined(separator: "\n"), parts: 1, isEmpty: true) }
        let parts = parts(lines.flatMap(short))
        guard parts.indices.contains(part - 1) else { return Read(text: "There \(parts.count == 1 ? "is only 1 part" : "are only \(parts.count) parts").", parts: parts.count) }
        let place = parts.count == 1 ? "" : "part \(part) of \(parts.count)"
        let head = [title, title.isEmpty ? place.prefix(1).uppercased() + place.dropFirst() : place].filter { !$0.isEmpty }.joined(separator: ", ")
        let next = parts.indices.dropFirst(part).map { number in
            let headings = parts[number].filter { $0.level != nil }.prefix(20).map { $0.plain.cut(to: Snapshot.maxLabel) }
            return "part \(number + 1)" + (headings.isEmpty ? "" : ": " + headings.joined(separator: ", "))
        }
        let after = next.isEmpty ? [] : ["Still to read, \(next.joined(separator: "; "))"]
        return Read(text: ((head.isEmpty ? [] : [head + ":"]) + parts[part - 1].map(\.text) + after + notes).joined(separator: "\n"), parts: parts.count)
    }

    public func found(_ words: String) -> [Found] {
        let wanted = Words.normalized(words), controls = controls(matching: words)
        guard !wanted.isEmpty, !nodes.isEmpty else { return [] }
        let known = Set(controls)
        var heading = "", texts: [Found] = []
        for line in lines(of: 0) {
            let loose = line.pieces.filter { !$0.isPressable && !$0.isExtra }
            if Self.matches(wanted, line.pieces.map(\.text)), let piece = loose.first(where: { piece in wanted.contains { Self.matches([$0], [piece.text]) } }),
                known.isDisjoint(with: ancestors(piece.index)), !SafetyGate.isPassword(target(piece.index), evenShown: true) {
                texts.append(Found(index: piece.index, line: Self.excerpt(line.plain, around: wanted), under: heading))
            }
            if line.level != nil { heading = line.plain }
        }
        return controls.map { Found(index: $0, line: nil, under: "") } + texts.prefix(Self.mostTexts)
    }

    private static func excerpt(_ line: String, around wanted: [String]) -> String {
        guard line.count > Snapshot.maxValue, let spot = wanted.compactMap({ line.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive])?.lowerBound }).min() else { return line }
        let start = line.index(spot, offsetBy: -Snapshot.maxValue / 4, limitedBy: line.startIndex) ?? line.startIndex
        return (start == line.startIndex ? "" : "…") + line[start...]
    }
}

private struct PageWriter {
    private enum Step {
        case visit(Int, depth: Int), item(Int, depth: Int), row(Int, depth: Int), unread(Int), end, endList
    }

    private let tree: ScreenTree
    private(set) var lines: [ScreenTree.Line] = []
    private var pieces: [ScreenTree.Piece] = [], mark = ""
    private static let longestRow = 500

    init(_ tree: ScreenTree) { self.tree = tree }

    mutating func write(_ root: Int) {
        var steps = [Step.visit(root, depth: 0)]
        while let step = steps.popLast() {
            switch step {
            case .visit(let index, let depth): steps += visit(index, depth).reversed()
            case .item(let index, let depth):
                flush()
                mark = String(repeating: "  ", count: depth) + "- "
                steps += [.end, .visit(index, depth: depth + 1)]
            case .row(let index, let depth): steps += row(index, depth).reversed()
            case .unread(let index): add("(\(tree.nodes[index].unread) more rows aren't here. Scroll the list to get them.)", index)
            case .end: flush()
            case .endList:
                flush()
                mark = ""
            }
        }
        flush()
    }

    private mutating func flush() {
        let line = ScreenTree.Line(pieces: pieces, mark: mark)
        pieces = []
        guard line.pieces.contains(where: { !$0.text.allSatisfy(\.isWhitespace) }) else { return }
        lines.append(line)
        mark = ""
    }

    private mutating func add(_ text: String, _ index: Int, isPressable: Bool = false, isExtra: Bool = false) {
        guard !text.isEmpty else { return }
        if let last = pieces.last.map({ tree.nodes[$0.index].frame }), case let next = tree.nodes[index].frame, !last.isEmpty, !next.isEmpty, next.minY >= last.maxY { flush() }
        pieces.append(.init(text: text, index: index, isPressable: isPressable, isExtra: isExtra))
    }

    private mutating func visit(_ index: Int, _ depth: Int) -> [Step] {
        let node = tree.nodes[index], role = tree.role(index)
        func inside() -> [Step] { node.children.map { .visit($0, depth: depth) } }
        switch node.role {
        case "AXHeading":
            flush()
            let label = tree.label(index)
            if !label.isEmpty { lines.append(.init(pieces: [.init(text: label, index: index)], mark: mark + String(repeating: "#", count: node.level ?? 2) + " ", level: node.level ?? 2)) }
            mark = ""
            return []
        case "AXStaticText":
            add(node.value ?? node.title, index)
            return []
        case "AXImage" where !node.description.isEmpty:
            add(node.description, index)
            return []
        case "AXListMarker":
            let marker = [node.value ?? "", tree.label(index)].map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
            if let last = marker.last, marker.contains(where: { $0.isLetter || $0.isNumber }) {
                mark = String(repeating: "  ", count: max(0, depth - 1)) + marker + (last.isLetter || last.isNumber ? ". " : " ")
            }
            return []
        case "AXList": return [.end] + node.children.map { .item($0, depth: depth) } + [.endList] + (node.unread > 0 ? [.unread(index), .end] : [])
        case "AXTable", "AXOutline", "AXGrid":
            let rows = node.children.compactMap { child -> Step? in
                switch tree.nodes[child].role {
                case "AXRow": .row(child, depth: depth)
                case "AXColumn": nil
                default: .visit(child, depth: depth)
                }
            }
            return [.end] + rows + [.end] + (node.unread > 0 ? [.unread(index), .end] : [])
        default: break
        }
        if tree.isField(index) {
            flush()
            let label = tree.label(index), value = ScreenTree.lines(tree.valueShown(index) ?? "", index).map(\.plain)
            for text in value.isEmpty ? [label] : [label.isEmpty ? value[0] : "\(label): \(value[0])"] + value.dropFirst() { pieces.append(.init(text: text, index: index, isExtra: true)); flush() }
            return []
        }
        if tree.isControl(index), !tree.holdsBlocks(index) {
            let name = tree.label(index), state = tree.valueShown(index) ?? ""
            add(state.isEmpty ? name : "\(name): \(state)", index, isPressable: true, isExtra: tree.innerText(index).isEmpty)
            return []
        }
        return node.subrole.hasSuffix("StyleGroup") ? inside() : [.end] + inside() + [.end]
    }

    private mutating func row(_ index: Int, _ depth: Int) -> [Step] {
        flush()
        var cells: [[ScreenTree.Piece]] = []
        for cell in tree.nodes[index].children {
            var writer = PageWriter(tree)
            writer.write(cell)
            var found = writer.lines.flatMap(\.pieces)
            if found.isEmpty { found = [.init(text: "", index: cell)] }
            found[0].startsCell = true
            cells.append(found)
        }
        while cells.last?.allSatisfy({ $0.text.isEmpty }) == true { cells.removeLast() }
        let line = ScreenTree.Line(pieces: cells.flatMap { $0 }, mark: mark)
        guard line.text.count <= Self.longestRow else { return [.visit(index, depth: depth), .end] }
        pieces = line.pieces
        flush()
        return []
    }
}
