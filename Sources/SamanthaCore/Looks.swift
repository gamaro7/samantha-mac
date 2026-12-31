import Foundation

public struct Looks: Sendable {
    private static let whenTold = 4, most = 6, standstill = 2, oldGround = 1
    private static let nearlyAlike = 0.01, sameShade = 12

    private var seen: Set<Int> = [], pictures: [[UInt8]] = []
    private var shown: Set<Int> = [], picture: [UInt8] = []
    private var lines: Set<String> = [], isNew = false, steps: [String] = []
    public private(set) var inVain = 0

    public init() {}

    public var isTimeToTell: Bool { inVain >= Self.whenTold }
    public var isOver: Bool { inVain > Self.most }

    public var tried: String {
        let times = Dictionary(grouping: steps) { $0 }.mapValues(\.count)
        return steps.enumerated().filter { steps.firstIndex(of: $1) == $0 }.map { $1 + (times[$1]! > 1 ? " (\(times[$1]!) times)" : "") }.joined(separator: ", ")
    }

    public mutating func got(_ text: String) {
        for line in Self.lines(of: text) where lines.insert(line).inserted { isNew = true }
    }

    public mutating func came(to texts: Set<Int>, seeing picture: [UInt8] = [], after steps: [Action]) {
        let isLooking = steps.allSatisfy(\.onlyLooks), waits = steps.isEmpty || steps.contains(where: \.waits)
        if !isLooking, !waits { self = Self() }
        let text = cost(of: texts), sight = cost(of: picture)
        defer { isNew = false }
        guard isLooking, !waits else { return }
        let cost = isNew ? 0 : text ?? (steps.contains(where: \.mayShowMore) ? sight : Self.standstill)
        inVain = cost == 0 ? 0 : inVain + cost
        self.steps = cost == 0 ? [] : self.steps + steps.map(\.line)
    }

    private mutating func cost(of texts: Set<Int>) -> Int? {
        let new = texts.subtracting(shown), isKnown = new.isSubset(of: seen)
        shown = texts
        seen.formUnion(texts)
        return new.isEmpty ? nil : isKnown ? Self.oldGround : 0
    }

    private mutating func cost(of picture: [UInt8]) -> Int {
        defer { self.picture = picture }
        guard !Self.isAlike(self.picture, picture) else { return Self.standstill }
        guard !pictures.contains(where: { Self.isAlike($0, picture) }) else { return Self.oldGround }
        pictures.append(picture)
        return 0
    }

    static func lines(of text: String) -> [String] { text.split(separator: "\n").map(unnumbered).filter { !Snapshot.saysNothing($0) } }

    private static func unnumbered(_ line: Substring) -> String {
        let line = line.trimmingCharacters(in: .whitespaces)
        return line.hasPrefix("#") && line.dropFirst().first?.isNumber == true ? String(line.drop { $0 != " " }.dropFirst()) : line
    }

    static func isAlike(_ one: [UInt8], _ other: [UInt8]) -> Bool {
        one.count == other.count && Double(zip(one, other).count { abs(Int($0) - Int($1)) > sameShade }) <= Double(one.count) * nearlyAlike
    }
}
