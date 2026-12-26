import CoreGraphics

public struct LoadedText: Sendable {
    private enum News { case none, more, torn }
    private struct Stop: Sendable { var tree: ScreenTree, place = 0.0 }
    private struct Change { var new: [String] = [], replaced = 0 }

    private static let mostLooks = 10, triesBack = 10, firstStep = 0.4, step = 0.8

    public private(set) var isOver = false, next: Int
    private let home: Stop
    private var last: Stop, joined: Stop, known: [String], lines: [String] = [], still: Set<String> = [], restless = 0, patience = 1
    private var isFull: Bool { lines.reduce(0) { $0 + $1.count + 1 } >= ScreenTree.partLength }

    public init(_ tree: ScreenTree, after part: Int) {
        (home, next) = (Stop(tree: tree), part + 1)
        (last, joined, known) = (home, home, tree.pageLines)
    }

    public mutating func readOn(
        within longest: Duration = .seconds(15), wait: Duration = .milliseconds(300), isolation: isolated (any Actor)? = #isolation, see: () async throws -> ScreenTree, scroll: (Double) async throws -> Void
    ) async throws -> String {
        guard let height = last.tree.readArea.map({ Double($0.height) }) else { throw Problem("It isn't there any more.") }
        let end = ContinuousClock.now + longest
        var isFirst = true, step = 0.0
        while !isOver, !isFull, .now < end {
            if !isFirst {
                step = last.tree.step(upTo: height * (still.isEmpty && last.place == 0 ? Self.firstStep : Self.step), leavingOut: still)
                try await scroll(step)
            }
            var news = News.none, measured: Double?, moved = 0.0, now = last
            for look in 0..<Self.mostLooks where news == .none && (look == 0 || !isFirst && (moved < 1 || look < patience || now.tree.isBlank(leavingOut: still))) {
                if look == Self.mostLooks / 2, !isFirst, moved < 1 {
                    try await scroll(step)
                    step *= 2
                }
                if look > 0 { try await Task.sleep(for: wait) }
                now.tree = try await see()
                measured = now.tree.moved(since: last.tree, leavingOut: still) ?? measured
                moved = measured ?? (isFirst ? 0 : step)
                now.place = last.place + moved
                news = add(now.tree, hasMoved: abs(moved) >= 1, isFar: now.place - joined.place > height, isFirst: isFirst)
            }
            if moved >= 1 { still.formUnion(now.tree.still(since: last.tree)) }
            last = now
            switch news {
            case .none: isOver = !isFirst && moved < 1
            case .more: joined = now
            case .torn:
                try await goBack(to: joined, height * Self.step, wait, see, scroll)
                patience *= 3
            }
            isFirst = false
        }
        if isOver { try await goBack(to: home, height * Self.step, wait, see, scroll) }
        defer { (lines, next) = ([], next + 1) }
        let after = isOver ? "Nothing more loads below this. \(PictureReading.all)" : "It goes on. Call read with part \(next + 1) for more."
        return ((lines.isEmpty ? [] : ["\(home.tree.pageTitle), part \(next)\(isOver ? " of \(next)" : ""):"]) + lines + [after]).joined(separator: "\n")
    }

    private mutating func goBack(
        to stop: Stop, _ step: Double, _ wait: Duration, _ see: () async throws -> ScreenTree, _ scroll: (Double) async throws -> Void, isolation: isolated (any Actor)? = #isolation
    ) async throws {
        for _ in 0..<Self.triesBack where abs(last.place - stop.place) >= 1 {
            try await scroll(stop.place - last.place)
            var distance: Double?
            for look in 0..<Self.mostLooks where look < 1 || last.tree.isBlank(leavingOut: still) || look < max(3, patience) && (distance == nil || !isOver && isElsewhere(than: stop.tree)) {
                if look > 0 { try await Task.sleep(for: wait) }
                last.tree = try await see()
                distance = last.tree.moved(since: stop.tree, leavingOut: still)
            }
            last.place = stop.place + (distance ?? (last.tree.isAbove(stop.tree, leavingOut: still) ? -step : step))
        }
    }

    private mutating func add(_ tree: ScreenTree, hasMoved: Bool, isFar: Bool, isFirst: Bool) -> News {
        let now = tree.pageLines, change = Self.change(from: known, to: now)
        if isFirst, !hasMoved { restless = max(restless, change.replaced) }
        if isFar, change.replaced > restless { return .torn }
        guard !now.isEmpty, change.new.count > (hasMoved && !tree.isBlank(leavingOut: still) ? restless : change.replaced) else { return .none }
        known = now
        lines += change.new
        return .more
    }

    private func isElsewhere(than old: ScreenTree) -> Bool { Self.change(from: old.pageLines, to: last.tree.pageLines).new.count > restless }

    private static func change(from old: [String], to now: [String]) -> Change {
        let shared = once(in: old).intersection(once(in: now)), order = now.filter(shared.contains).difference(from: old.filter(shared.contains))
        let anchors = shared.subtracting(order.insertions.map(line))
        func pieces(_ lines: [String]) -> [ArraySlice<String>] { lines.split(omittingEmptySubsequences: false, whereSeparator: anchors.contains) }
        return zip(pieces(old), pieces(now)).reduce(into: Change()) { change, piece in
            let between = piece.1.difference(from: piece.0)
            change.new += between.insertions.map(line)
            change.replaced += min(between.insertions.count, between.removals.count)
        }
    }

    private static func once(in lines: [String]) -> Set<String> { Set(Dictionary(grouping: lines) { $0 }.filter { $0.value.count == 1 }.keys) }

    private static func line(_ change: CollectionDifference<String>.Change) -> String {
        switch change { case .insert(_, let line, _), .remove(_, let line, _): line }
    }
}

extension ScreenTree {
    private var inPage: [Int] {
        var found: [Int] = [], rest = pageInFront.map { [$0] } ?? []
        while let next = rest.popLast() {
            found.append(next)
            rest += nodes[next].children
        }
        return found
    }

    private var once: [String: Int] {
        Dictionary(grouping: inPage.filter { nodes[$0].role == "AXStaticText" }) { nodes[$0].value ?? "" }.compactMapValues { $0.count == 1 ? $0[0] : nil }
    }

    private var places: [String: CGRect] {
        let top = nodes.first?.frame.minY ?? 0
        return once.compactMapValues { nodes[$0].isInView ? nodes[$0].frame.offsetBy(dx: 0, dy: -top) : nil }
    }

    private func moves(since old: ScreenTree) -> [String: Double] {
        let before = old.places
        return places.reduce(into: [:]) { moves, place in
            if let was = before[place.key], was.height == place.value.height { moves[place.key] = was.minY - place.value.minY }
        }
    }

    func moved(since old: ScreenTree, leavingOut still: Set<String>) -> Double? {
        let moves = moves(since: old).filter { !still.contains($0.key) }.values, stayed = moves.count { abs($0) < 1 }
        if let most = moves.max(), abs(most) >= 1 { return most }
        if stayed > 0 { return stayed * 2 < old.places.keys.count { !still.contains($0) } ? nil : 0 }
        return nodes.map(\.frame) == old.nodes.map(\.frame) && pageLines == old.pageLines ? 0 : nil
    }

    func step(upTo most: Double, leavingOut still: Set<String>) -> Double {
        guard let view = readArea, let top = nodes.first?.frame.minY else { return most }
        let last = places.filter { !still.contains($0.key) && $0.value.maxY <= view.maxY - top }.values.map(\.minY).max() ?? 0, step = last - (view.minY - top) - 10
        return step < most / 3 ? most : min(step, most)
    }

    func isAbove(_ old: ScreenTree, leavingOut still: Set<String>) -> Bool {
        func shown(_ tree: ScreenTree) -> String? {
            guard let view = tree.readArea, let top = tree.nodes.first?.frame.minY else { return nil }
            return tree.places.filter { !still.contains($0.key) && $0.value.maxY > view.minY - top && $0.value.minY < view.maxY - top }.min { $0.value.minY < $1.value.minY }?.key
        }
        guard let here = shown(self), let there = shown(old) else { return false }
        return [once, old.once].contains { order in order[here].flatMap { here in order[there].map { here < $0 } } == true }
    }

    func isBlank(leavingOut still: Set<String>) -> Bool {
        guard let view = readArea else { return false }
        return !inPage.contains { index in
            let node = nodes[index], isShown = node.isInView && node.frame.maxY > view.midY && node.frame.minY < view.maxY
            return isShown && (node.role == "AXStaticText" && !still.contains(node.value ?? "") || node.role == "AXImage")
        }
    }

    func still(since old: ScreenTree) -> Set<String> { Set(moves(since: old).filter { abs($0.value) < 1 }.keys) }
}

private extension ScreenTree.Node {
    var isInView: Bool { !frame.isEmpty && frame.height > 1 }
}
