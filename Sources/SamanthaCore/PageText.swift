import CoreGraphics
import Foundation

extension ScreenTree {
    public struct Read: Equatable, Sendable {
        public let text: String, parts: Int
        public var isEmpty = false, isPage = false

        public func with(_ picture: PictureReading, next: Int? = nil) -> String {
            guard !picture.lines.isEmpty else { return text }
            return "\(text)\(isEmpty ? " This" : "\nThe rest of what it shows has no text of its own. It") was read from its picture, from what was on the screen \(picture.told(next))"
        }
    }

    public struct Found: Equatable, Sendable { public let index: Int, line: String?, under: String }

    struct Piece: Sendable {
        let text: String, index: Int
        var isPressable = false, isExtra = false, startsCell = false, isPicture = false

        func shown(_ number: (Int) -> Int?) -> String {
            guard isPicture, let number = number(index) else { return isPressable ? "[\(text)]" : text }
            return "(picture #\(number)\(text.isEmpty ? "" : " \(Snapshot.quote(text, Snapshot.maxLabel))"))"
        }
    }

    struct Line: Sendable {
        var pieces: [Piece], mark = "", level: Int? = nil

        var text: String { text { _ in nil } }
        var hasText: Bool { pieces.contains { !$0.text.allSatisfy(\.isWhitespace) } }

        func text(_ number: (Int) -> Int?) -> String { mark + Self.join(pieces.map { ($0.shown(number), $0.startsCell) }.filter { !$0.0.isEmpty || $0.1 }) }
        var plain: String { Self.join(pieces.filter { !$0.isExtra }.map { ($0.text, $0.startsCell) }) }

        private static func join(_ parts: [(text: String, startsCell: Bool)]) -> String {
            parts.reduce(into: "") { line, part in
                let isTight = line.last?.isWhitespace != false || part.text.first.map { $0.isWhitespace || ",.;:!?)".contains($0) } != false
                line += (part.startsCell && !line.isEmpty ? " | " : isTight ? "" : " ") + part.text
            }.trimmingCharacters(in: .whitespaces)
        }
    }

    static let partLength = 16_000
    static let pictures = "A picture's own words aren't in this text. Call read with its number to get them."
    private static func only(_ parts: Int) -> String { "There \(parts == 1 ? "is only 1 part" : "are only \(parts) parts")." }
    private static func goesOn(at part: Int) -> String { "If the page should go on below this, call read with part \(part)." }
    public var below: String? {
        let read = read()
        return read.isPage ? Self.goesOn(at: read.parts + 1) : nil
    }
    static let leftOut = "The menus and edges of the page are left out. Use find to look in them."
    public func picture(_ index: Int) -> Read { Read(text: "The picture \(Snapshot.quote(label(index), Snapshot.maxLabel)) \(Snapshot.noText)", parts: 1, isEmpty: true) }

    public func text(before index: Int) -> Int? {
        let pieces = pageInFront.map { lines(of: $0).flatMap(\.pieces) } ?? []
        return pieces.firstIndex { $0.index == index }.flatMap { pieces[..<$0].last { nodes[$0.index].role == "AXStaticText" }?.index }
    }

    private static let mostTexts = 20, fewestDrawn = 3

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

    public func read(_ index: Int? = nil, part: Int = 1, isDrawn: Bool = false, number: (Int) -> Int? = { _ in nil }) -> Read {
        guard let index else { return readAll(part, isDrawn, number) }
        let lines = nodes[index].level != nil ? section(index) : isField(index) ? Self.lines(valueShown(index) ?? "", index) : lines(of: index)
        return Self.read(lines, title: "", part, or: label(index).isEmpty ? "It \(Snapshot.noText)" : label(index), notes: isWhole ? [] : [Snapshot.partial], number)
    }

    var pageTitle: String { "Page \(Snapshot.quote(pageInFront.map(label) ?? "", Snapshot.maxLabel))" }
    var pageLines: [String] { pageInFront.map { body(of: $0).lines.map(\.text) } ?? [] }

    private func body(of page: Int) -> (lines: [Line], isPart: Bool) {
        let all = lines(of: page)
        guard let main = main(of: page), Self.length(main) * 2 >= Self.length(all) else { return (all, false) }
        return (main, main.count < all.count)
    }

    public func drawn(among writing: [CGRect]) -> CGRect? {
        guard let inside = readArea else { return nil }
        let known = nodes.indices.filter(hasWords).map { nodes[$0].frame }
        let drawn = writing.filter { box in !known.contains { Self.size($0.intersection(box)) > Self.size(box) * 0.3 } }
        guard drawn.count >= Self.fewestDrawn, drawn.count * 2 >= writing.count, let first = drawn.map(\.minY).min(), case let top = max(first - 4, inside.minY) else { return nil }
        return CGRect(x: inside.minX, y: top, width: inside.width, height: inside.maxY - top)
    }

    private func hasWords(_ index: Int) -> Bool {
        if nodes[index].role == "AXStaticText" { return !(nodes[index].value ?? nodes[index].title).isEmpty }
        return isField(index) ? nodes[index].value?.isEmpty == false : isControl(index) && !label(index).isEmpty
    }

    private static func size(_ box: CGRect) -> CGFloat { box.isNull ? 0 : box.width * box.height }

    private func readAll(_ part: Int, _ isDrawn: Bool, _ number: (Int) -> Int?) -> Read {
        let page = pageInFront, root = page ?? 0
        guard nodes.indices.contains(root) else { return Read(text: "It \(Snapshot.noText)", parts: 1, isEmpty: true) }
        let (lines, isPart) = body(of: root), title = page == nil ? "Window \(Snapshot.quote(label(root), Snapshot.maxLabel))" : pageTitle
        let bare = sheets.count { !self.lines(of: $0).contains(where: \.hasText) }
        guard bare == 0 || bare * 2 < sheets.count else { return Read(text: "\(title) has pages without text that can be read.", parts: 1, isEmpty: true) }
        let notes = (isPart ? [Self.leftOut] : []) + (isWhole ? [] : [Snapshot.partial]) + (bare == 0 ? [] : ["\(bare) of its \(sheets.count) pages have no text that can be read."])
        return Self.read(lines, title: title, part, or: "\(title) \(Snapshot.noText)", notes: notes, number, isPage: page != nil, isDrawn: isDrawn)
    }

    var pageInFront: Int? {
        let pages = nodes.indices.filter { nodes[$0].role == "AXWebArea" }
        return pages.first { !nodes[$0].frame.isEmpty && !isSmall($0) } ?? pages.first { nodes[$0].frame.isEmpty && !nodes[$0].children.isEmpty }
    }
    private var sheets: [Int] { nodes.indices.filter { nodes[$0].role == "AXPage" } }
    public var readArea: CGRect? {
        let holder = sheets.first.flatMap { ancestors($0).first { nodes[$0].role == "AXScrollArea" } }
        return [pageInFront, holder, nodes.indices.first].lazy.compactMap { $0 }.map { nodes[$0].frame.intersection(nodes[0].frame) }.first { !$0.isEmpty }
    }

    private func isSmall(_ page: Int) -> Bool {
        Self.size(nodes[page].frame) < Self.size(nodes[0].frame) / 2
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

    private static func read(_ lines: [Line], title: String, _ part: Int, or nothing: String, notes: [String], _ number: (Int) -> Int?, isPage: Bool = false, isDrawn: Bool = false) -> Read {
        guard lines.contains(where: \.hasText) else { return Read(text: part > 1 ? only(1) : ([nothing] + notes).joined(separator: "\n"), parts: 1, isEmpty: true) }
        let parts = parts(lines.flatMap(short))
        guard parts.indices.contains(part - 1) else { return Read(text: only(parts.count), parts: parts.count, isPage: isPage) }
        let place = parts.count == 1 ? "" : "part \(part) of \(parts.count)"
        let head = [title, title.isEmpty ? place.prefix(1).uppercased() + place.dropFirst() : place].filter { !$0.isEmpty }.joined(separator: ", ")
        let next = parts.indices.dropFirst(part).map { number in
            let headings = parts[number].filter { $0.level != nil }.prefix(20).map { $0.plain.cut(to: Snapshot.maxLabel) }
            return "part \(number + 1)" + (headings.isEmpty ? "" : ": " + headings.joined(separator: ", "))
        }
        let after = next.isEmpty ? isPage && !isDrawn ? [goesOn(at: part + 1)] : [] : ["Still to read, \(next.joined(separator: "; "))"]
        let hasPictures = parts[part - 1].contains { $0.pieces.contains { $0.isPicture && number($0.index) != nil } }, shown = parts[part - 1].map { $0.text(number) }.filter { !$0.isEmpty }
        return Read(text: ((head.isEmpty ? [] : [head + ":"]) + shown + after + (hasPictures ? [Self.pictures] : []) + notes).joined(separator: "\n"), parts: parts.count, isPage: isPage)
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
    private static let longestRow = 500, narrowestPicture = 200.0, lowestPicture = 40.0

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
        guard line.hasText || line.pieces.contains(where: \.isPicture) else { return }
        lines.append(line)
        mark = ""
    }

    private mutating func add(_ text: String, _ index: Int, isPressable: Bool = false, isExtra: Bool = false, isPicture: Bool = false) {
        guard !text.isEmpty || isPicture else { return }
        if let last = pieces.last.map({ tree.nodes[$0.index].frame }), case let next = tree.nodes[index].frame, !last.isEmpty, !next.isEmpty, next.minY >= last.maxY { flush() }
        pieces.append(.init(text: text, index: index, isPressable: isPressable, isExtra: isExtra, isPicture: isPicture))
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
        case "AXImage":
            add(node.description, index, isPicture: node.frame.width >= Self.narrowestPicture && (node.frame.height >= Self.lowestPicture || node.frame.height == 0))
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
