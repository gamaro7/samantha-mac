public struct PictureLine: Equatable, Sendable {
    public let text: String, top: Double, height: Double
    public init(_ text: String, top: Double, height: Double) { (self.text, self.top, self.height) = (text, top, height) }

    func stays(in lines: [PictureLine]) -> Bool { lines.contains { $0.text == text && abs($0.top - top) <= max($0.height, height) / 2 } }
}

public struct PictureReading: Sendable {
    static let all = "That was all its text down to the end, so what isn't in it isn't further down either."
    private static let step = 0.7, firstLooks = 5, triesBack = 3, nearEnough = 4.0

    public private(set) var lines: [String] = [], distance = 0.0, isWhole = false
    private var home: [PictureLine] = [], last: [PictureLine] = [], fixed: [PictureLine] = [], start = -Double.infinity

    public init() {}

    func told(_ next: Int?) -> String {
        let end = isWhole ? "down to the end" : next.map { "and it goes on. Call read with part \($0) for more" } ?? "and the rest is left out"
        return "\(end). A letter or digit can be wrong.\n" + (lines + (isWhole ? [Self.all] : [])).joined(separator: "\n")
    }

    public func told(as part: Int) -> String {
        lines.isEmpty ? "Nothing more is below this." : "Part \(part) was read from the picture too, from where part \(part - 1) ended \(told(part + 1))"
    }

    public static func pass(
        _ earlier: Self = Self(), height: Double, isolation: isolated (any Actor)? = #isolation, see: () async throws -> [PictureLine], scroll: (Double) async throws -> Void
    ) async throws -> Self {
        var reading = earlier
        reading.lines = []
        for look in 0..<firstLooks where reading.last.isEmpty {
            if look > 0 { try await Task.sleep(for: .milliseconds(400)) }
            _ = reading.add(try await see())
        }
        guard !reading.last.isEmpty else { return reading }
        while reading.lines.reduce(0, { $0 + $1.count + 1 }) < ScreenTree.partLength {
            try Task.checkCancellation()
            try await scroll(height * step)
            var isNew = false
            for _ in 0..<2 where !isNew { isNew = reading.add(try await see(), scrolled: height * step) }
            guard !isNew else { continue }
            reading.end()
            guard reading.distance > 0 else { break }
            try await scroll(-reading.distance)
            for _ in 0..<triesBack {
                guard let rest = reading.wayHome(from: try await see()), abs(rest) > nearEnough else { break }
                try await scroll(-rest)
            }
            break
        }
        return reading
    }

    public mutating func add(_ screen: [PictureLine], scrolled: Double = 0) -> Bool {
        guard !last.isEmpty else {
            (home, last) = (screen, screen)
            return !screen.isEmpty
        }
        let changed = screen.filter { !$0.stays(in: last) }
        guard changed.count > max(1, screen.count / 10) else { return false }
        let pairs = pairs(with: screen, changed, scrolled), moving = Set(pairs.map(\.new.text))
        func isFixed(_ line: PictureLine) -> Bool { !moving.contains(line.text) && line.stays(in: screen) }
        let middle = pairs.isEmpty ? 0 : (pairs[0].old.top + pairs[pairs.count - 1].old.top) / 2
        let seam = pairs.min { abs($0.old.top - middle) < abs($1.old.top - middle) }
        keep(until: seam.map { $0.old.top - $0.old.height / 2 } ?? .infinity, isFixed: isFixed)
        distance += seam.map { $0.old.top - $0.new.top } ?? scrolled
        (last, start) = (screen, seam.map { $0.new.top - $0.new.height / 2 } ?? -.infinity)
        return true
    }

    public mutating func end() {
        let known = fixed
        keep(until: .infinity) { $0.stays(in: known) }
        (last, isWhole) = ([], true)
    }

    private func wayHome(from screen: [PictureLine]) -> Double? {
        let known = Dictionary(grouping: screen, by: \.text).compactMapValues { $0.count == 1 ? $0[0].top : nil }
        let moves = home.filter { !$0.stays(in: fixed) }.compactMap { line in known[line.text].map { line.top - $0 } }.sorted()
        return moves.isEmpty ? nil : moves[moves.count / 2]
    }

    private mutating func keep(until end: Double, isFixed: (PictureLine) -> Bool) {
        for line in last where line.top >= start && line.top < end {
            if isFixed(line) {
                guard !line.stays(in: fixed) else { continue }
                fixed.append(line)
            }
            lines.append(line.text)
        }
    }

    private func pairs(with screen: [PictureLine], _ changed: [PictureLine], _ scrolled: Double) -> [(old: PictureLine, new: PictureLine)] {
        let moves = changed.flatMap { line in last.filter { $0.text == line.text && $0.top > line.top }.map { $0.top - line.top } }
        func matches(_ move: Double) -> [(old: PictureLine, new: PictureLine)] {
            last.compactMap { old in screen.first { $0.text == old.text && abs(old.top - move - $0.top) <= $0.height / 2 }.map { (old, $0) } }
        }
        func score(_ move: Double) -> (Int, Double) { (2 * matches(move).count - last.count { $0.top >= move }, -abs(move - scrolled)) }
        return moves.max { score($0) < score($1) }.map(matches)?.sorted { $0.old.top < $1.old.top } ?? []
    }
}
