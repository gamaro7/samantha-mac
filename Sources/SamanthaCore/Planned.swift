import Foundation

public struct Sending: Codable, Equatable, Hashable, Sendable {
    public let people: [String], app: String

    public init(people: [String], app: String) { (self.people, self.app) = (people, app) }

    public var to: String { people.count < 3 ? people.joined(separator: " and ") : people.dropLast().joined(separator: ", ") + " and " + people.last! }
}

extension RequestKind {
    private static let reminding = ["remind", "wake", "nudge", "poke", "alert", "notif", "alarm", "shout"]
    private static let days: Set<String> = Set(Timing.Day.allCases.flatMap { [$0.name.lowercased(), $0.name.lowercased() + "s"] })
    private static let spans: Set<String> = Set(["second", "minute", "hour", "day", "week", "weekday", "weekend", "month", "year"].flatMap { [$0, $0 + "s"] })
    private static let parts: Set<String> = ["morning", "afternoon", "evening", "night", "lunchtime"]
    private static let halves = parts.union(["tonight", "noon", "midday", "midnight", "nightly"])
    private static let soon: Set<String> = ["tomorrow", "tonight", "noon", "midday", "midnight", "o'clock"]
    private static let often: Set<String> = ["daily", "weekly", "monthly", "yearly", "hourly", "weekdays"]
    private static let rough: Set<String> = ["a", "an", "half", "one", "couple", "few"]
    private static let questioning = questionStarts.union(["what's", "who's", "when's", "where's", "how's", "is", "are", "was", "were", "do", "does", "did", "has", "have"])
    private static let planning = ["remind", "alarm"] + everything, everything = ["routine", "schedule"], all: Set<String> = ["all", "every", "both"]
    static let routine = "routine"
    private static let changing: Set<String> = [
        "move", "change", "pause", "unpause", "resume", "push", "make", "turn", "switch", "set", "edit", "rename", "put", "bring", "shift", "delay", "postpone", "snooze", "reschedule",
        "update", "start", "stop", "enable", "disable", "mute", "skip", "swap", "have", "do",
    ]
    private static let deleting: Set<String> = ["delete", "cancel", "remove", "scrap", "rid", "stop", "drop", "clear", "erase", "kill", "forget", "bin"]
    private static let unneeded: [[String]] = ["need", "want"].flatMap { verb in ["don't", "dont", "no longer"].map { Words.normalized("\($0) \(verb)") } }
    private static let itself: Set<String> = ["it", "that", "them", "this", "one"]
    private static let longestBareTime = 6
    private static let repeating = Set(Timing.Day.allCases.map { $0.name.lowercased() + "s" }).union(["weekends", "mornings", "evenings", "nights", "nightly", "regularly", "repeat", "repeating"])
    private static let keeping: Set<String> = ["put", "add", "write", "save", "note", "enter", "log", "make", "create", "book"]
    private static let toldOf = [["tell", "me"], ["let", "me", "know"]]
    private static let joining: Set<String> = ["the", "and", "for", "with", "that", "this", "what", "what's", "out", "off", "from", "into", "your", "his", "her", "our", "their"]

    static func isATime(_ word: String) -> Bool { days.contains(word) || spans.contains(word) || parts.contains(word) || soon.contains(word) }

    private static func isQuestion(_ sentence: String) -> Bool {
        let words = Words.normalized(sentence).drop { fillers.contains($0) && !Words.politely.contains($0) }
        if words.first.map(Words.politely.contains) == true, words.dropFirst().first == "you" { return false }
        return sentence.contains("?") || words.first.map(questioning.contains) == true
    }

    private static func names(_ stems: [String], _ words: [String]) -> Bool { words.contains { stems.contains(where: $0.hasPrefix) } }

    private static func repeats(_ words: [String]) -> Bool {
        words.contains(where: often.contains) || words.indices.contains { i in
            ["every", "each"].contains(words[i]) && words[(i + 1)...].prefix(3).contains(where: isATime)
        }
    }

    private static func namesAClock(_ words: [String], after leads: Set<String> = ["at", "by", "to", "around", "until"]) -> Bool {
        words.contains { soon.contains($0) || $0.wholeMatch(of: /\d{1,2}(am|pm)/) != nil } || words.indices.contains { i in
            let next = words[(i + 1)...]
            guard let first = next.first else { return false }
            return switch words[i] {
            case _ where leads.contains(words[i]): ["half", "quarter"].contains(first) || Words.number([first]).map { $0 < 60 } == true && !next.dropFirst().prefix(2).contains(where: spans.contains)
            case "in": (rough.contains(first) || Words.number([first]) != nil) && next.prefix(6).contains(where: spans.contains)
            default: false
            }
        }
    }

    public static func asksToDelete(_ request: String) -> Bool { names(["delet", "eras", "trash", "empty", "wipe"], Words.normalized(request)) }

    public static func saysHowOften(_ request: String) -> Bool { repeats(Words.normalized(request.replacing(SafetyGate.quotes, with: ""))) }

    public static func mayRepeat(_ request: String) -> Bool { saysHowOften(request) || Words.normalized(request).contains(where: repeating.contains) }

    public static func saysWhichHalf(_ request: String) -> Bool {
        Words.normalized(request).contains { halves.contains($0) || halves.contains(String($0.dropLast())) } || request.lowercased().contains(/\b(\d{1,2}(:\d{2})? ?[ap]\.? ?m\b|(1[3-9]|2[0-3]):\d{2})/)
    }

    static func isForAnApp(_ request: String) -> Bool {
        let all = Words.normalized(request), isForReminders = Words.appears(["reminders", "app"], in: all)
        return (isForReminders || !names(planning + reminding, all) && !toldOf.contains { Words.appears($0, in: all) }) && orders(request) { words in
            guard let verb = words.firstIndex(where: keeping.contains) else { return false }
            return words.indices.dropFirst(verb + 1).contains { at in
                let app = words[(at + 1)...].drop(while: ["my", "the", "our"].contains).first
                return ["in", "into", "on", "to"].contains(words[at]) && app.map(SafetyGate.editors.contains) == true
            }
        }
    }

    static func givesATime(_ request: String) -> Bool {
        sentences(of: request).contains { sentence in
            let words = Words.normalized(sentence), isReminding = names(reminding, words), isRepeated = repeats(words)
            guard !isQuestion(sentence) || isReminding || isRepeated && ["every", "each"].contains(words.first) else { return false }
            return isRepeated || namesAClock(words) || isReminding && (words.contains(where: days.contains) || namesAClock(words, after: ["for"]))
        }
    }

    private static func telling(_ words: some Sequence<String>) -> [String] { words.filter { $0.count > 2 && !isATime($0) && !joining.contains($0) } }

    package static func areAlike(_ one: String, _ other: String) -> Bool {
        let (one, other) = (Words.normalized(one), Words.normalized(other))
        return !Set(telling(one.dropFirst())).isDisjoint(with: telling(other.dropFirst())) || calls(one, other) || calls(other, one)
    }

    private static func calls(_ words: [String], _ entry: String) -> Bool { calls(words, Words.normalized(entry)) }

    private static func calls(_ words: [String], _ entry: [String]) -> Bool {
        let name = telling(entry)
        return !name.isEmpty && name.allSatisfy(words.contains)
    }

    private static func orders(_ request: String, _ isMeant: ([String]) -> Bool) -> Bool { sentences(of: request).contains { !isQuestion($0) && isMeant(Words.normalized($0)) } }

    private static func means(_ entry: ActionContext.Target?, _ words: [String]) -> Bool { names(entry?.role == routine ? everything : planning, words) || calls(words, entry?.label ?? "") }

    private static func putsOff(_ words: [String]) -> Bool {
        guard let at = Words.firstIndex(of: ["me", "again"], in: words) else { return false }
        let when = Array(words[(at + 2)...])
        return when.first.map { ["at", "in", "by", "around", "on"].contains($0) || isATime($0) } == true && namesAClock(when)
    }

    static func leavesOut(_ entry: ActionContext.Target?, _ request: String) -> Bool {
        let words = Words.normalized(request)
        return entry?.role == routine && words.contains(where: all.contains) && !names(everything, words) && names(planning, words)
    }

    static func changesThePlan(_ request: String, of entry: ActionContext.Target?) -> Bool {
        orders(request) { words in
            words.count <= longestBareTime && namesAClock(words) || putsOff(words) || words.contains(where: changing.contains) && (means(entry, words) || words.contains(where: itself.contains) && namesAClock(words))
        }
    }

    static func deletesFromThePlan(_ request: String, _ entry: ActionContext.Target?) -> Bool {
        orders(request) { words in
            means(entry, words) && (words.contains(where: deleting.contains) || unneeded.contains { Words.appears($0, in: words) })
        }
    }

    public static func message(in request: String) -> Sending? {
        let said = request.replacing(SafetyGate.quotes, with: ""), words = Words.tokens(said), plain = words.map { SafetyGate.plain($0.word) }
        guard !Risk.mentionsMoney(said) else { return nil }
        let found = people(in: said).compactMap { name in Words.firstIndex(of: name, in: plain).map { ($0, $0 + name.count) } }.sorted { $0.0 < $1.0 }
        guard let last = found.last else { return nil }
        let app = words.indices.dropFirst(last.1).first { ["in", "on", "via", "using", "with"].contains(words[$0 - 1].word) && SafetyGate.sendsMessages(words[$0].word) }
        let addresses = SafetyGate.addresses(in: said)
        return Sending(people: found.map { from, to in
            let shown = String(said[words[from].range.lowerBound..<words[to - 1].range.upperBound])
            return addresses.first { $0.hasPrefix(shown.lowercased()) } ?? shown
        }, app: app.map { String(said[words[$0].range]) } ?? "")
    }
}

public enum ReminderAnswer: Equatable, Sendable {
    case done, later(minutes: Int)

    public static let usual = Self.later(minutes: 10)
    private static let did: Set<String> = [
        "done", "it's done", "all done", "i did it", "i did", "did it", "i've done it", "already done", "i already did", "i already did it", "done already", "dismiss", "dismiss it", "yes done", "okay done", "ok done", "done thanks", "done thank you",
    ]
    private static let heard: Set<String> = ["okay", "ok", "thanks", "thank you", "okay thanks", "okay thank you", "ok thanks", "got it", "okay got it", "yes", "yes thanks", "will do", "i will", "right"]
    private static let postponing: Set<String> = ["later", "snooze", "not now", "remind me later", "a bit later", "remind me again later", "snooze it"]
    private static let around: Set<String> = ["remind", "me", "again", "in", "snooze", "for", "it", "please", "more", "another", "about", "okay", "ok", "give", "ask", "tell", "and", "then", "the"]
    private static let units = ["minute": 1, "hour": 60]

    public static func parse(_ text: String, isForHer: Bool) -> ReminderAnswer? {
        let words = Words.normalized(text), plain = words.joined(separator: " ")
        if did.contains(plain) || isForHer && heard.contains(plain) { return .done }
        if postponing.contains(plain) { return usual }
        guard let at = words.firstIndex(where: { units[$0.hasSuffix("s") ? String($0.dropLast()) : $0] != nil }), let unit = units[words[at].hasSuffix("s") ? String(words[at].dropLast()) : words[at]] else { return nil }
        let count = words[..<at].filter { !around.contains($0) }, rest = Array(words[(at + 1)...]).filter { !around.contains($0) }
        guard let minutes = minutes(count, unit) else { return nil }
        return rest.isEmpty ? .later(minutes: minutes) : rest == ["a", "half"] && count.count == 1 && unit == 60 ? .later(minutes: minutes + 30) : nil
    }

    private static func minutes(_ count: [String], _ unit: Int) -> Int? {
        switch count {
        case ["a"], ["an"]: unit
        case ["half", "an"], ["half", "a"], ["half"]: unit == 60 ? 30 : nil
        case ["a", "few"], ["few"]: unit == 1 ? 5 : nil
        case ["a", "couple", "of"], ["couple", "of"]: 2 * unit
        default: Words.number(count).flatMap { (1...1_440).contains($0 * unit) ? $0 * unit : nil }
        }
    }
}
