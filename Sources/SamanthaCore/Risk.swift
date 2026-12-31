import Foundation

public enum Risk: Equatable, Sendable {
    case send
    case leak
    case grant
    case erase, pay
    case password
    case quit
    case substitute
    case command
    case cover, lock
    case update
    case schedule
    case unclear
    case anything

    public var isGrave: Bool { self == .erase || self == .pay || self == .password }
    var alwaysAsks: Bool { isGrave || self == .command || self == .substitute }
    var mustBeNamed: Bool { self == .leak || self == .send || self == .grant }
}

extension Risk {
    nonisolated(unsafe) static let price =
        /\p{Sc}\s?\d|\d\s?\p{Sc}|\b(?:USD|EUR|GBP|JPY|CNY|INR|CHF|CAD|AUD|NZD|SEK|NOK|DKK|PLN|CZK|HUF|RON|BRL|MXN|KRW|Rs\.?|Fr\.)\s?\d|\d\s?(?:USD|EUR|GBP|JPY|CNY|INR|CHF|CAD|AUD|NZD|SEK|NOK|DKK|PLN|CZK|HUF|RON|BRL|MXN|KRW|zł|kr|Kč|TL|лв|руб|грн|元|円|원)(?!\p{L})/
    private static let money: Set<String> = [
        "money", "euro", "euros", "dollar", "dollars", "pound", "pounds", "cash", "bitcoin", "bucks", "cents", "pay", "payment", "kroner", "kronor", "zloty", "złoty",
        "rupee", "rupees", "yen", "francs",
    ]

    static func mentionsMoney(_ text: String) -> Bool { text.contains(price) || text.contains(where: \.isCurrencySymbol) || split(text).contains(where: money.contains) }

    static func split(_ text: String) -> [String] {
        let isCode = !text.contains(" ") && (text.first?.isLowercase == true || text.hasSuffix("Button") || text.hasSuffix("Icon"))
        var spaced = ""
        for scalar in unmasked(text).precomposedStringWithCompatibilityMapping.unicodeScalars where !scalar.properties.isDefaultIgnorableCodePoint {
            if isCode, scalar.properties.isUppercase, let last = spaced.unicodeScalars.last, last.properties.isLowercase { spaced += " " }
            spaced.unicodeScalars.append(scalar)
        }
        return Words.normalized(folded(spaced))
    }

    private static func unmasked(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).map { word in
            word.allSatisfy { !$0.isLetter || $0.isASCII || lookalikes[$0] != nil } ? String(word.map { lookalikes[$0] ?? $0 }) : String(word)
        }.joined(separator: " ")
    }

    private static let lookalikes: [Character: Character] = [
        "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "у": "y", "х": "x", "і": "i", "ј": "j", "ѕ": "s", "ԁ": "d", "ӏ": "l", "һ": "h", "ԛ": "q", "ԝ": "w",
        "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "С": "C", "Т": "T", "Х": "X", "У": "Y", "І": "I", "Ј": "J", "Ѕ": "S",
        "α": "a", "ο": "o", "ν": "v", "ρ": "p", "ι": "i", "κ": "k", "Α": "A", "Β": "B", "Ε": "E", "Ζ": "Z", "Η": "H", "Ι": "I", "Κ": "K", "Μ": "M",
        "Ν": "N", "Ο": "O", "Ρ": "P", "Τ": "T", "Υ": "Y", "Χ": "X",
    ]

    static func ordersSending(_ clause: [String], by label: [String]) -> Bool {
        sendingAnywhere.contains { Words.appears($0, in: clause) } || sendingFirst.contains { clause.starts(with: $0) }
            || sharing.contains { clause.starts(with: $0) && Words.appears($0, in: label) }
    }

    private static let sendingAnywhere = phrases([
        "send", "submit", "tweet", "enviar", "submeter", "responder", "envoyer", "repondre", "soumettre", "senden", "absenden", "antworten", "invia", "rispondi",
        "wyślij", "odpowiedz", "verzenden", "versturen", "verstuur", "beantwoorden", "skicka", "gönder", "yanıtla", "отправить", "ответить", "надіслати",
    ])
    private static let sendingFirst = phrases(["post", "reply", "comment"])
    private static let sharing = phrases([
        "share", "publish", "upload", "call", "dial", "invite", "repost", "retweet", "sign up", "register", "rsvp", "unsubscribe",
        "merge", "deploy", "push",
    ])

    private static func phrases(_ list: [String]) -> [[String]] { list.map { folded($0).split(separator: " ").map(String.init) } }
    private static func folded(_ text: String) -> String { text.folding(options: .diacriticInsensitive, locale: nil) }

    enum Grant: CaseIterable {
        case access, install, standard

        fileprivate var labels: [[String]] {
            switch self {
            case .access: phrases(["allow", "always allow", "authorize", "authorise", "grant", "permit", "trust"])
            case .install: phrases(["install"])
            case .standard: phrases(["make default", "set as default", "set default", "use as default", "make this the default"])
            }
        }

        var orders: [[String]] {
            switch self {
            case .access: phrases(["allow", "authorize", "authorise", "grant", "permit", "trust", "approve", "let", "permission", "access", "accept", "enable", "turn on", "switch on"])
            case .install: phrases(["install", "get", "add", "set up", "download", "update"])
            case .standard: phrases(["default"])
            }
        }

        init?(label: String) {
            let words = split(label)
            guard let grant = Self.allCases.first(where: { $0.labels.contains { words.starts(with: $0) } }) else { return nil }
            self = grant
        }
    }
}
