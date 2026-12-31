import Foundation

public struct Headway: Sendable {
    private static let apart = 12, nearlyTheSame = 3, whenTold = 4.0, most = 10.0, oneStepOnly = 0.2

    private struct Place: Sendable {
        let texts: Set<Int>, picture: [UInt8]

        func isNearly(_ other: Place) -> Bool {
            texts.symmetricDifference(other.texts).count <= nearlyTheSame && (!texts.isEmpty || Looks.isAlike(picture, other.picture))
        }
    }

    private var places: [Place] = [], seen: Set<Int> = [], lines: Set<String> = [], isNew = false
    private var known: Set<String> = [], recent: [Set<String>] = []
    private var inVain = 0.0, wasTold = false

    public init() {}

    public var isInCircles: Bool { inVain >= Self.whenTold }
    public var isStuck: Bool { inVain >= Self.most }

    public mutating func isTimeToTell() -> Bool {
        guard isInCircles, !wasTold else { return false }
        wasTold = true
        return true
    }

    public mutating func got(_ text: String) {
        for line in Looks.lines(of: text) where lines.insert(line).inserted { isNew = true }
    }

    @discardableResult
    public mutating func came(to texts: Set<Int>, seeing picture: [UInt8] = [], after steps: [Action]) -> Bool {
        guard !steps.contains(where: \.waits) else { return false }
        let place = Place(texts: texts, picture: picture), did = Set(steps.map(\.line))
        let wasHere = places.dropLast(Self.apart - 1).contains(where: place.isNearly)
        let isAhead = isNew || !wasHere || !did.isSubset(of: known)
        recent = recent.suffix(Self.apart) + [did]
        let isOneStep = recent.reduce(into: Set<String>()) { $0.formUnion($1) }.count == 1 && !texts.isSubset(of: seen)
        inVain = isAhead ? 0 : inVain + (isOneStep ? Self.oneStepOnly : 1)
        if isAhead { wasTold = false }
        places.append(place)
        seen.formUnion(texts)
        known.formUnion(did)
        isNew = false
        return isAhead
    }
}
