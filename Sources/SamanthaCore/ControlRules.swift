public struct ControlRules: Codable, Equatable, Sendable {
    public var asksEveryTime = false
    public var onlyApp: String?
    public var mayRunCommands = false
    public var neverSeen: Set<String> = []
    public var isSlow = false
    public var goesBack = true

    public init() {}
}

extension Action {
    public var acts: Bool {
        switch self {
        case .say, .ask, .done, .ignore, .resume, .look, .find, .wait, .point, .circle, .arrow, .clear, .read, .hover, .history, .until, .face, .learn, .goal, .schedule, .plan, .replan, .unplan, .unlock: false
        default: true
        }
    }

    var onlyLooks: Bool { if case .read = self { true } else if case .find = self { true } else { mayShowMore } }

    public var mayShowMore: Bool {
        switch self {
        case .look, .hover, .scroll, .glide: true
        case .key(let combo): combo.scrolls
        default: false
        }
    }

    var waits: Bool { if case .wait = self { true } else { false } }

    public var isArranging: Bool { if case .window(_, let place) = self { place != .front } else { false } }

    var changes: Bool {
        switch self {
        case .scroll, .glide, .copy, .window, .settings, .cover, .lock, .update: false
        default: acts
        }
    }

    public var touchesTheAppInFront: Bool { if case .open = self { false } else { changes } }
}
