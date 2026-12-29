import Foundation

public struct SpokenTime: Equatable, Sendable {
    public struct Clock: Equatable, Sendable { public var hour: Int, minute: Int, isOpen: Bool }

    public struct Shift: Equatable, Sendable { public var minutes = 0, days = 0 }

    public fileprivate(set) var clock: Clock?, minutes: Int?, shift: Shift?, offset: Shift?, date: Date?, days: Set<Timing.Day> = [], repeats: Timing.Repeat?, isFromNowOn = false, namesSomethingElse = false, isEveryTimeItComes = false

    public static func read(_ text: String, namesAnEvent: Bool = false, at now: Date = .now, calendar: Calendar = .current) -> Result<SpokenTime, Problem> {
        read(words(text), namesAnEvent: namesAnEvent, at: now, calendar: calendar)
    }

    static func read(_ words: [String], namesAnEvent: Bool = false, at now: Date, calendar: Calendar) -> Result<SpokenTime, Problem> {
        var reader = Reader(words, namesAnEvent, now, calendar)
        do throws(Problem) { return .success(try reader.read()) } catch { return .failure(error) }
    }

    static func objection(to text: String, namesAnEvent: Bool, at now: Date, calendar: Calendar) -> Problem? {
        var reader = Reader(words(text), namesAnEvent, now, calendar)
        do throws(Problem) { _ = try reader.read() } catch { return error == reader.unread ? nil : error }
        return nil
    }

    var isOneThing: Bool { (clock != nil || minutes != nil) != (date != nil || !days.isEmpty || repeats != nil) }

    var isAnHourAlone: Bool { clock != nil && offset == nil && date == nil && days.isEmpty && [nil, .once].contains(repeats) && !isFromNowOn }

    var needsTheEvent: Bool { offset.map { $0.minutes != 0 ? clock == nil : date == nil && days.isEmpty } == true }

    public func timing(in half: HalfOfTheDay.Half, changing old: Timing? = nil, event: Date? = nil, at now: Date = .now, calendar: Calendar = .current) throws(Problem) -> Timing {
        if let shift, let old { return try moved(old, by: shift, calendar).changing(old, at: now, calendar) }
        guard shift == nil else { throw Problem("Those words only move something that is planned already.") }
        if let offset {
            var thing = self
            thing.offset = nil
            if needsTheEvent {
                guard let event else { throw Problem("Those words count from something else. Find out when that is, and give it as event.") }
                thing.date = calendar.startOfDay(for: event)
                if offset.minutes != 0 { thing.clock = Clock(event, calendar) }
            }
            return try thing.timing(in: half, event: event, at: now, calendar: calendar).counted(by: offset, changing: date == nil && days.isEmpty && event == nil ? old : nil, at: now, calendar)
        }
        if clock == nil, minutes == nil, let event {
            var thing = self
            (thing.clock, thing.date) = (Clock(event, calendar), date ?? (repeats == nil && days.isEmpty ? calendar.startOfDay(for: event) : nil))
            return try thing.timing(in: half, changing: old, at: now, calendar: calendar)
        }
        if let event, namesSomethingElse, clock != nil, date == nil, days.isEmpty || repeats == nil && days.map(\.rawValue) == [calendar.component(.weekday, from: event)] {
            var thing = self
            (thing.date, thing.days) = (calendar.startOfDay(for: event), [])
            return try thing.timing(in: half, changing: old, at: now, calendar: calendar)
        }
        let isOngoing = isFromNowOn && date == nil && days.isEmpty && [nil, .once].contains(old?.repeats)
        var parts = Timing.Parts(minutes: minutes, date: date, days: days, repeats: repeats ?? (isOngoing ? .daily : nil))
        if let clock { (parts.hour, parts.minute) = (clock.isOpen ? clock.hour % 12 + (half == .am ? 0 : 12) : clock.hour, clock.minute) }
        if let old { return try parts.changing(old, at: now, calendar) }
        return try parts.timing(at: now, calendar)
    }

    private func moved(_ old: Timing, by shift: Shift, _ calendar: Calendar) throws(Problem) -> Timing.Parts {
        guard let from = calendar.date(from: DateComponents(year: old.year, month: old.month, day: old.day, hour: old.hour, minute: old.minute)),
            let day = calendar.date(byAdding: .day, value: shift.days, to: from), let to = calendar.date(byAdding: .minute, value: shift.minutes, to: day)
        else { throw Problem("That time can’t be moved like that.") }
        guard old.repeats == .once || calendar.isDate(from, inSameDayAs: to) else { throw Problem("That would move it to another day. Ask them for the new time and days.") }
        let time = calendar.dateComponents([.hour, .minute], from: to)
        return Timing.Parts(hour: time.hour, minute: time.minute ?? 0, date: old.repeats == .once ? calendar.startOfDay(for: to) : nil)
    }
}

extension SpokenTime.Clock {
    init(_ date: Date, _ calendar: Calendar) { self.init(hour: calendar.component(.hour, from: date), minute: calendar.component(.minute, from: date), isOpen: false) }
}

extension Timing {
    func counted(by offset: SpokenTime.Shift, changing old: Timing?, at now: Date, _ calendar: Calendar) throws(Problem) -> Timing {
        guard let from = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)), let day = calendar.date(byAdding: .day, value: offset.days, to: from),
            let to = calendar.date(byAdding: .minute, value: offset.minutes, to: day), let away = calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day
        else { throw Problem("That time can’t be counted.") }
        switch repeats {
        case .once:
            if let old, old.repeats != .once { return try Parts(hour: calendar.component(.hour, from: to), minute: calendar.component(.minute, from: to)).changing(old, at: now, calendar) }
            guard to > now else { throw Problem("That time has passed.") }
            return Timing(from: to, calendar: calendar)
        case .weekdays, .weekly:
            let moved = (repeats == .weekdays ? Day.working : days).compactMap { Day(rawValue: (($0.rawValue - 1 + away) % 7 + 7) % 7 + 1) }
            return Timing(from: to, .weekly, on: Set(moved), calendar: calendar)
        case .daily: return Timing(from: to, .daily, calendar: calendar)
        case .monthly, .yearly:
            guard away == 0 else { throw Problem("That can’t repeat like that. Ask them for the exact date and time.") }
            return Timing(from: to, repeats, calendar: calendar)
        }
    }
}

extension SpokenTime {
    static func words(_ text: String) -> [String] { Reader.words(text) }

    static func mayNameADay(_ words: [String], at now: Date, calendar: Calendar) -> Bool {
        func isUnread(_ words: [String]) -> Bool {
            var reader = Reader(words, false, now, calendar)
            do throws(Problem) { _ = try reader.read() } catch { return error == reader.unread }
            return false
        }
        let words = words.filter { $0 != "the" }
        return words.indices.dropFirst().contains { at in
            Reader.leadsToADay.contains(words[at - 1]) && isUnread([words[at]]) || Reader.weekday(words[at]) != nil && isUnread(Array(words[(at - 1)...at]))
        }
    }

    static func isFiller(_ word: String) -> Bool { Reader.fillers.contains(word) }

    static func isOnlyFillers(_ words: ArraySlice<String>) -> Bool { words.allSatisfy(isFiller) }

    static func isDuration(_ text: String) -> Bool { if case .success(let time) = read(text) { time.minutes != nil && !text.hasPrefix("in ") } else { false } }

    static func mentions(in words: [String], isLoose: Bool = false, at now: Date, calendar: Calendar) -> [[String]] {
        var found: [[String]] = [], at = 0
        while at < words.count {
            let canOpen = !isFiller(words[at]) || opening.contains(words[at])
            let longest = !canOpen ? nil : (at + 1...min(at + longestMention, words.count)).reversed().first { end in
                guard case .success(let time) = read(Array(words[at..<end]), at: now, calendar: calendar) else { return false }
                if time.shift != nil || time.offset != nil { return true }
                guard !isFiller(words[end - 1]) else { return false }
                return isLoose && (time.clock != nil || time.minutes != nil) || time.date != nil || !time.days.isEmpty || time.repeats != nil || time.minutes != nil && words[at] == "in" || time.clock.map { !$0.isOpen || ["at", "by"].contains(words[at]) } == true
            }
            if let longest { found.append(Array(words[at..<longest])) }
            at = longest ?? at + 1
        }
        return found
    }

    static let longestMention = 12
    private static let opening: Set<String> = ["at", "in", "on", "by", "from", "around", "about", "this"]
}

private struct Reader {
    private enum Part { case early, late, evening, night }
    private enum Unit { case minutes(Int), days(Int), months(Int) }

    static let fillers: Set<String> = ["at", "on", "by", "around", "about", "the", "of", "in", "for", "this", "coming", "please", "sharp", "exactly", "starting", "from", "and", "to", "just", "repeating", "instead", "or", "so", "early", "late", "later", "o'clock", "dot", "ish", "roughly", "approximately", "precisely", "latest", "when", "it's"]
    private static let units: [String: Unit] = [
        "minute": .minutes(1), "min": .minutes(1), "hour": .minutes(60), "hr": .minutes(60), "day": .days(1), "week": .days(7), "fortnight": .days(14), "month": .months(1), "year": .months(12),
    ]
    private static let parts: [String: Part] = ["am": .early, "morning": .early, "pm": .late, "afternoon": .late, "arvo": .late, "evening": .evening, "night": .night]
    private static let ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth", "eighteenth", "nineteenth", "twentieth"]
    private static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
    private static let feasts = [
        ("christmas eve", 12, 24), ("christmas day", 12, 25), ("christmas", 12, 25), ("boxing day", 12, 26), ("new years eve", 12, 31), ("new years day", 1, 1), ("valentines day", 2, 14), ("st patricks day", 3, 17),
        ("saint patricks day", 3, 17), ("halloween", 10, 31), ("bonfire night", 11, 5),
    ].map { (name: $0.split(separator: " ").map(String.init), month: $1, day: $2) }
    private static let howOften = Problem("It can come once, every day, every weekday, on named days of the week, every month or every year on a date, and nothing else. Tell the user, and ask which they want.")
    private static let twoTimes = Problem("Those words name more than one time. Give the words for one, and keep one entry for each.")

    private let now: Date, calendar: Calendar, all: [String]
    private var mayNameMore: Bool
    private var at = 0, found = SpokenTime(), part: Part?, isMidnight = false, isPlural = false, isWeekend = false, isNext = false, isNextWeek = false, isNextMonth = false, isLastDay = false, every = false
    private var day: Int?, month: Int?, year: Int?

    init(_ words: [String], _ namesAnEvent: Bool, _ now: Date, _ calendar: Calendar) { (all, mayNameMore, self.now, self.calendar) = (words, namesAnEvent, now, calendar) }

    static func words(_ text: String) -> [String] {
        let plain = text.lowercased().replacing("’", with: "'").replacing(/\b([ap])\.? ?m\b\.?/) { "\($0.1)m" }
            .replacing(/(\d)([ap]m)\b/) { "\($0.1) \($0.2)" }.replacing(/\b(\d{1,2})\.(\d{2})\b/) { "\($0.1):\($0.2)" }.replacing(/\bo'? clock\b/, with: "o'clock")
            .replacing(/([a-z]+)\s?[-–]\s?([a-z]+)/) { Self.namesADay($0.1) && Self.namesADay($0.2) ? "\($0.1) to \($0.2)" : "\($0.1) \($0.2)" }
        let words = plain.matches(of: /\d+(?:[:.\/-]\d+)+|[\p{L}\p{N}]+(?:'\p{L}+)*/).map { String($0.output) }
        return words.indices.compactMap { i in
            if i > 0, words[i] == "thing", Self.ofTheDay[words[i - 1]] != nil, !startsAThing(words, i - 1) { return nil }
            if words.indices.contains(i + 1), words[i + 1] == "thing", let part = Self.ofTheDay[words[i]], !startsAThing(words, i) { return part }
            guard let day = Self.shortDays[words[i]] else { return words[i] }
            return isADay(words, i) ? day.name.lowercased() : words[i]
        }
    }

    private static let ofTheDay = ["first": "morning", "last": "night"]

    private static func startsAThing(_ words: [String], _ i: Int) -> Bool { i > 0 && leadsToAWord.subtracting(["in"]).contains(words[i - 1]) }

    private static let shortDays: [String: Timing.Day] = Dictionary(uniqueKeysWithValues: Timing.Day.allCases.map { ("\($0)", $0) } + [("tues", .tue), ("weds", .wed), ("thur", .thu), ("thurs", .thu)])
    static let leadsToADay: Set<String> = ["on", "this", "next", "every", "each", "last", "by", "until", "till", "from"]
    private static let otherWords: Set<String> = ["sun", "sat", "wed"]
    private static let leadsToAWord: Set<String> = ["the", "a", "my", "your", "our", "i", "we", "you", "he", "she", "they", "who", "in"]

    private static func namesADay(_ word: Substring) -> Bool { shortDays[String(word)] != nil || weekday(String(word)) != nil }

    private static func isADay(_ words: [String], _ i: Int) -> Bool {
        guard otherWords.contains(words[i]) else { return true }
        if i > 0, leadsToADay.contains(words[i - 1]) { return true }
        if i > 0, leadsToAWord.contains(words[i - 1]) { return false }
        guard words.indices.contains(i + 1) else { return true }
        let next = words[i + 1]
        return fillers.contains(next) || parts[next] != nil || namesADay(next[...]) || month(next) != nil || next.first?.isNumber == true || Words.number([next]) != nil
    }

    mutating func read() throws(Problem) -> SpokenTime {
        while at < all.count {
            if try relative() { continue }
            if try often() { continue }
            if try named() { continue }
            if dated() { continue }
            if try clocked() { continue }
            if let part = Self.parts[singular(at)] {
                try take(part)
                continue
            }
            guard mayNameMore || Self.fillers.contains(all[at]) else { throw unread }
            if !Self.fillers.contains(all[at]) { found.namesSomethingElse = true }
            at += 1
        }
        return try finished()
    }

    var unread: Problem { Problem("“\(all[at...].prefix(4).joined(separator: " "))” can’t be read as a time. If it names something else, like a holiday, a match or sunset, call it again with the same words and give when that is as event, like 2026-12-25 00:00. Look it up first only if you don’t know it. If they said when in other words too, give those. Else don’t try again: ask them for the day and the time.") }

    private func word(_ ahead: Int = 0) -> String { all.indices.contains(at + ahead) ? all[at + ahead] : "" }

    private func singular(_ i: Int) -> String {
        guard all.indices.contains(i) else { return "" }
        let word = all[i].hasSuffix("'s") ? String(all[i].dropLast(2)) : all[i]
        return word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word
    }

    private mutating func take(_ phrase: String...) -> Bool {
        guard all[at...].starts(with: phrase) else { return false }
        at += phrase.count
        return true
    }

    private mutating func take(_ part: Part) throws(Problem) {
        guard self.part == nil || self.part == part || part == .evening || part == .night else { throw Self.twoTimes }
        if word().hasSuffix("s"), !["am", "pm"].contains(word()) { isPlural = true }
        if at > 0, all[at - 1] == "this" { found.date = today }
        self.part = part
        at += 1
    }

    private var today: Date { calendar.startOfDay(for: now) }

    private func ahead(_ days: Int) -> Date? { calendar.date(byAdding: .day, value: days, to: today) }

    static func weekday(_ word: String) -> Timing.Day? {
        Timing.Day.allCases.first { [$0.name.lowercased(), $0.name.lowercased() + "s"].contains(word) }
    }

    private static func month(_ word: String) -> Int? { months.firstIndex { $0 == word || word.count >= 3 && word.count <= 4 && $0.hasPrefix(word) }.map { $0 + 1 } }

    private func number(from i: Int) -> (value: Int, length: Int)? {
        for length in [2, 1] where i + length <= all.count { if let value = Words.number(all[i..<(i + length)]) { return (value, length) } }
        return nil
    }

    private func ordinal(from i: Int) -> (value: Int, length: Int)? {
        guard all.indices.contains(i) else { return nil }
        if let digits = all[i].wholeMatch(of: /(\d{1,2})(st|nd|rd|th)/).flatMap({ Int($0.1) }) { return (digits, 1) }
        if let one = Self.ordinals.firstIndex(of: all[i]) { return (one + 1, 1) }
        if all[i] == "thirtieth" { return (30, 1) }
        guard let ten = ["twenty": 20, "thirty": 30][all[i]], all.indices.contains(i + 1), let one = Self.ordinals.prefix(9).firstIndex(of: all[i + 1]) else { return nil }
        return (ten + one + 1, 2)
    }

    private func duration(from start: Int) -> (shift: SpokenTime.Shift, months: Int, end: Int)? {
        var i = start, minutes = 0, days = 0, months = 0, last: Unit?
        func isHalf(_ i: Int) -> Bool { all[min(i, all.count)...].starts(with: ["and", "a", "half"]) }
        func add(_ unit: Unit, _ quarters: Int) -> Bool {
            switch unit {
            case .minutes(let one) where one * quarters % 4 == 0: minutes += one * quarters / 4
            case .days(let one) where one * quarters % 4 == 0: days += one * quarters / 4
            case .months(let one) where one * quarters % 4 == 0: months += one * quarters / 4
            default: return false
            }
            last = unit
            return true
        }
        while i < all.count {
            let from = i
            if last != nil, all[i] == "and" { i += 1 }
            var quarters: Int?
            let rest = all[i...]
            for (phrase, value) in [("three quarters of an", 3), ("three quarters of a", 3), ("a quarter of an", 1), ("quarter of an", 1), ("half an", 2), ("half a", 2), ("a couple of", 8), ("a couple", 8), ("a few", 20), ("an", 4), ("a", 4)] {
                let phrase = phrase.split(separator: " ").map(String.init)
                if rest.starts(with: phrase) { (quarters, i) = (value, i + phrase.count); break }
            }
            if quarters == 20, singular(i) != "minute" { return nil }
            if quarters == nil, let number = number(from: i) {
                (quarters, i) = (number.value * 4, i + number.length)
                if isHalf(i) { (quarters, i) = (quarters! + 2, i + 3) }
            } else if quarters == nil, let halves = all[i].wholeMatch(of: /(\d+)[.:]5/).flatMap({ Int($0.1) }) {
                (quarters, i) = (halves * 4 + 2, i + 1)
            }
            guard let quarters, let unit = Self.units[singular(i)], add(unit, quarters) else {
                guard last != nil else { return nil }
                i = from
                break
            }
            i += 1
            if isHalf(i), add(unit, 2) { i += 3 }
        }
        return last == nil ? nil : (.init(minutes: minutes, days: days), months, i)
    }

    private mutating func counted(by days: Int, _ minutes: Int = 0) throws(Problem) -> Bool {
        let isAfter = word() == "after"
        guard isAfter || word() == "before", found.offset == nil else { return false }
        at += 1
        found.offset = isAfter ? .init(minutes: minutes, days: days) : .init(minutes: -minutes, days: -days)
        if ["that", "it", "then", "this"].contains(word()) { at += 1 } else { mayNameMore = true }
        return true
    }

    private mutating func relative() throws(Problem) -> Bool {
        if ["day", "morning", "afternoon", "evening", "night"].contains(word()), ["before", "after"].contains(word(1)), word(2) != "tomorrow" {
            if let part = Self.parts[word()] { try take(part) } else { at += 1 }
            return try counted(by: 1)
        }
        let start = at, isBack = take("back"), isForward = !isBack && take("forward"), lead = ["in", "by", "after"].contains(word()) ? word() : ""
        guard let (shift, months, end) = duration(from: lead.isEmpty ? at : at + 1) else { at = start; return false }
        at = end
        if lead.isEmpty, months == 0, try counted(by: shift.days, shift.minutes) { return true }
        if word() == "time" { at += 1 }
        let isLater = isBack || take("later") || take("back"), isEarlier = isForward || !isLater && (take("earlier") || take("sooner") || take("forward"))
        if lead == "by" || isLater || isEarlier {
            guard months == 0, isLater || isEarlier else { at = start; throw unread }
            found.shift = isEarlier ? .init(minutes: -shift.minutes, days: -shift.days) : shift
            return true
        }
        guard ["in", "after"].contains(lead) || take("from", "now") || take("from", "today") || start == 0 && at == all.count else { at = start; return false }
        guard found.minutes == nil, found.date == nil, found.clock == nil || shift.minutes == 0 else { throw Self.twoTimes }
        if shift.minutes > 0, shift.days == 0, months == 0 { found.minutes = shift.minutes; return true }
        guard shift.minutes == 0, let day = calendar.date(byAdding: DateComponents(month: months, day: shift.days), to: today) else { throw unread }
        found.date = day
        return true
    }

    private mutating func often() throws(Problem) -> Bool {
        let steady: [String: Timing.Repeat] = ["daily": .daily, "weekly": .weekly, "monthly": .monthly, "yearly": .yearly, "annually": .yearly, "weekday": .weekdays, "weekdays": .weekdays, "workdays": .weekdays]
        if let repeats = steady[word()] { at += 1; return try comes(repeats) }
        if ["hourly", "fortnightly", "biweekly", "twice", "times", "alternate", "except", "until", "till", "unless"].contains(word()) { throw Self.howOften }
        if take("nightly") { part = .night; return try comes(.daily) }
        if take("from", "now", "on") { found.isFromNowOn = true; return true }
        if weekdays() { return try comes(.weekdays) }
        let isOnceA = word() == "once" && ["a", "every", "per", "each"].contains(word(1))
        if !isOnceA, take("once") { return try comes(.once) }
        guard isOnceA || ["every", "each"].contains(word()) else { return false }
        at += isOnceA ? 2 : 1
        _ = take("single")
        if ["other", "second", "third", "few", "hour", "minute", "half"].contains(word()), ordinal(from: at) == nil || Self.weekday(word(1)) != nil || Self.units[singular(at + 1)] != nil { throw Self.howOften }
        if let number = number(from: at), Self.units[singular(at + number.length)] != nil { throw Self.howOften }
        if take("weekday") || weekdays() { return try comes(.weekdays) }
        if let repeats = ["day": Timing.Repeat.daily, "week": .weekly, "month": .monthly, "year": .yearly][word()] { at += 1; return try comes(repeats) }
        if Self.parts[word()] != nil { return try comes(.daily) }
        every = Self.weekday(word()) != nil || word() == "weekend" || ordinal(from: at) != nil || Self.month(word()) != nil || number(from: at) != nil || word() == "last" || feast != nil
        guard every || mayNameMore else { throw unread }
        found.isEveryTimeItComes = !every
        return true
    }

    private var feast: (name: [String], month: Int, day: Int)? { Self.feasts.first { all[at...].prefix($0.name.count).map { $0.replacing("'", with: "") } == $0.name } }

    private mutating func weekdays() -> Bool {
        if ["weeknight", "weeknights"].contains(word()) { (part, at) = (.evening, at + 1); return true }
        if ["workday", "workdays"].contains(word()) { at += 1; return true }
        let isNamed = ["working", "work", "business", "week"].contains(word()) && singular(at + 1) == "day"
        if isNamed { at += 2 }
        return isNamed || take("during", "the", "week")
    }

    private mutating func comes(_ repeats: Timing.Repeat) throws(Problem) -> Bool {
        guard found.repeats == nil || found.repeats == repeats else { throw Self.howOften }
        found.repeats = repeats
        return true
    }

    private mutating func named() throws(Problem) -> Bool {
        func set(_ date: Date?) throws(Problem) { guard found.date == nil || found.date == date else { throw Self.twoTimes }; found.date = date }
        if take("day", "after", "tomorrow") { try set(ahead(2)); return true }
        if take("same", "time") || take("usual", "time") { return true }
        if take("today") { try set(today); return true }
        if take("tomorrow") { try set(ahead(1)); return true }
        if take("tonight") { try set(today); part = .night; return true }
        if take("next", "week") { isNextWeek = true; return true }
        if take("next", "month") { isNextMonth = true; return true }
        if take("next", "year") { year = calendar.component(.year, from: now) + 1; return true }
        if word() == "next", Self.weekday(word(1)) != nil { at += 1; isNext = true }
        if singular(at) == "weekend" {
            if word().hasSuffix("s") { isPlural = true }
            (found.days, isWeekend, at) = (found.days.union([.sat, .sun]), true, at + 1)
            return true
        }
        guard let first = Self.weekday(word()) else { return false }
        if word().hasSuffix("days") { isPlural = true }
        at += 1
        found.days.insert(first)
        guard ["to", "through", "thru"].contains(word()), let last = Self.weekday(word(1)) else { return true }
        let week = Timing.Day.week + Timing.Day.week, from = week.firstIndex(of: first)!, to = week[(from + 1)...].firstIndex(of: last)!
        (found.days, isPlural, at) = (found.days.union(week[from...to]), true, at + 2)
        return true
    }

    private mutating func dated() -> Bool {
        if let feast {
            (month, day, at) = (feast.month, feast.day, at + feast.name.count)
            return true
        }
        if take("last", "day") {
            isLastDay = true
            guard take("of") else { return true }
            if ["every", "each"].contains(word()) { every = true }
            if ["the", "this", "every", "each"].contains(word()), ["month", "year"].contains(word(1)) {
                if word(1) == "year" { month = 12 }
                at += 2
            } else if let named = Self.month(word()) {
                (month, at) = (named, at + 1)
                takeYear()
            }
            return true
        }
        if let iso = LocalTime.day(word(), calendar: calendar) { (found.date, at) = (iso, at + 1); return true }
        if let month = Self.month(word()) {
            let skip = word(1) == "the" ? 2 : 1
            guard self.month == nil, let day = ordinal(from: at + skip) ?? number(from: at + skip), (1...31).contains(day.value) else { return false }
            (self.month, self.day, at) = (month, day.value, at + skip + day.length)
            takeYear()
            return true
        }
        let isOrdinal = ordinal(from: at) != nil
        guard day == nil, let day = ordinal(from: at) ?? number(from: at), (1...31).contains(day.value) else { return false }
        let next = at + day.length, skip = all.indices.contains(next) && all[next] == "of" ? 1 : 0
        let month = all.indices.contains(next + skip) ? Self.month(all[next + skip]) : nil
        if let month {
            (self.day, self.month, at) = (day.value, month, next + skip + 1)
            takeYear()
            return true
        }
        guard isOrdinal, all.indices.contains(next) == false || Self.weekday(all[next]) == nil && Self.units[singular(next)] == nil && all[next] != "thing" else { return false }
        (self.day, at) = (day.value, next)
        if take("of", "the", "month") || take("of", "this", "month") { return true }
        return true
    }

    private mutating func takeYear() {
        guard let year = Int(word()), (2_000...2_199).contains(year) else { return }
        (self.year, at) = (year, at + 1)
    }

    private func hour(from i: Int) -> (clock: SpokenTime.Clock, length: Int)? {
        guard all.indices.contains(i) else { return nil }
        if ["noon", "midday"].contains(all[i]) { return (.init(hour: 12, minute: 0, isOpen: false), 1) }
        if all[i] == "midnight" { return (.init(hour: 0, minute: 0, isOpen: false), 1) }
        guard let number = number(from: i), number.value < 24 else { return nil }
        if number.value == 12, all.indices.contains(i + 1), ["noon", "midday", "midnight"].contains(all[i + 1]) { return hour(from: i + 1).map { ($0.clock, 2) } }
        return (.init(hour: number.value, minute: 0, isOpen: (1...12).contains(number.value)), number.length)
    }

    private func pastOrTo() -> (clock: SpokenTime.Clock, end: Int)? {
        var i = at, minutes = 0
        if word() == "half" {
            (minutes, i) = (30, at + 1)
            if let hour = hour(from: i), hour.clock.isOpen { return (.init(hour: hour.clock.hour, minute: 30, isOpen: true), i + hour.length) }
        } else if word() == "quarter" || word() == "a" && word(1) == "quarter" {
            (minutes, i) = (15, word() == "a" ? at + 2 : at + 1)
        } else if let number = number(from: at), (1...59).contains(number.value) {
            (minutes, i) = (number.value, at + number.length)
            if all.indices.contains(i), singular(i) == "minute" { i += 1 }
        } else {
            return nil
        }
        guard all.indices.contains(i), let hour = hour(from: i + 1) else { return nil }
        let isPast = ["past", "after"].contains(all[i]), isTo = ["to", "before", "til", "till"].contains(all[i]) || minutes == 15 && all[i] == "of"
        guard isPast || isTo else { return nil }
        let total = (hour.clock.hour * 60 + (isPast ? minutes : -minutes) + 1_440) % 1_440
        let shown = hour.clock.isOpen && total < 60 ? total + 720 : total
        return (.init(hour: shown / 60, minute: shown % 60, isOpen: hour.clock.isOpen), i + 1 + hour.length)
    }

    private mutating func clocked() throws(Problem) -> Bool {
        let isFrom = at > 0 && all[at - 1] == "from"
        if let (clock, end) = pastOrTo() {
            guard !isFrom else { throw Self.twoTimes }
            at = end
            return try set(clock)
        }
        if let digits = word().wholeMatch(of: /(\d{1,2}):(\d{2})/) ?? word().wholeMatch(of: /(\d{1,2})(\d{2})/), let hour = Int(digits.1), let minute = Int(digits.2), hour < 24, minute < 60 {
            at += 1
            if word() == "hours" { at += 1 }
            return try set(.init(hour: hour, minute: minute, isOpen: (1...12).contains(hour) && !digits.1.hasPrefix("0")))
        }
        if let hundred = number(from: at), hundred.value < 24, all[(at + hundred.length)...].starts(with: ["hundred", "hours"]) {
            at += hundred.length + 2
            return try set(.init(hour: hundred.value, minute: 0, isOpen: false))
        }
        guard case (var clock, let length)? = hour(from: at), Self.units[singular(at + length)] == nil else { return false }
        if all[at + length - 1] == "midnight" { isMidnight = true }
        at += length
        if ["oh", "o"].contains(word()), let minute = number(from: at + 1), minute.value < 10 {
            (clock.minute, at) = (minute.value, at + 1 + minute.length)
        } else if let minute = number(from: at), (10...59).contains(minute.value), Self.units[singular(at + minute.length)] == nil, !all.indices.contains(at + minute.length) || Self.month(all[at + minute.length]) == nil, ordinal(from: at) == nil {
            (clock.minute, at) = (minute.value, at + minute.length)
        }
        return try set(clock)
    }

    private mutating func set(_ clock: SpokenTime.Clock) throws(Problem) -> Bool {
        guard found.clock == nil, found.minutes == nil else { throw Self.twoTimes }
        found.clock = clock
        return true
    }

    private mutating func finished() throws(Problem) -> SpokenTime {
        if isNextMonth { try settleNextMonth() }
        if isLastDay { try settleLastDay() }
        if found.repeats == .yearly, found.namesSomethingElse, found.date == nil, day == nil { (found.repeats, found.isEveryTimeItComes) = (nil, true) }
        if every || isPlural || found.isFromNowOn && (day != nil || !found.days.isEmpty) { try settleRepeat() }
        if isNextWeek || isNext { try settleNext() }
        if let day { try settleDate(day) }
        let isWeekly = found.repeats == .weekly
        guard found.days.isEmpty || isWeekly || [nil, .once].contains(found.repeats) else { throw Self.howOften }
        guard found.days.count < 2 || isWeekly || isWeekend else { throw Problem("They named more than one day. If they mean every week, give their words that say so, else ask them, or keep one entry for each day.") }
        if let date = found.date, let named = found.days.first, !isWeekly {
            guard found.days.contains(where: { $0.rawValue == calendar.component(.weekday, from: date) }) else {
                throw Problem("\(LocalTime.day(date, calendar: calendar)) isn’t a \(named.name). Ask the user which day they mean.")
            }
            found.days = []
        }
        if found.clock == nil, part != nil, found.minutes == nil { part = nil }
        try settleHalf()
        return found
    }

    private mutating func settleRepeat() throws(Problem) {
        let repeats: Timing.Repeat = !found.days.isEmpty ? .weekly : month != nil ? .yearly : day != nil ? .monthly : .daily
        guard found.repeats == nil || found.repeats == repeats || repeats == .daily else { throw Self.howOften }
        found.repeats = found.repeats ?? repeats
    }

    private mutating func settleNextMonth() throws(Problem) {
        guard month == nil, day != nil || isLastDay, let next = calendar.date(byAdding: .month, value: 1, to: now) else { throw Self.noDay }
        (month, year) = (calendar.component(.month, from: next), calendar.component(.year, from: next))
    }

    private mutating func settleLastDay() throws(Problem) {
        guard day == nil, found.days.isEmpty, found.date == nil else { throw Self.twoTimes }
        let isMonthly = month == nil && (every || found.repeats == .monthly), from = calendar.dateComponents([.year, .month], from: now)
        for step in 0..<24 {
            guard let first = calendar.date(from: DateComponents(year: from.year, month: from.month! + (isMonthly ? -step : step))), let length = calendar.range(of: .day, in: .month, for: first)?.count else { continue }
            let parts = calendar.dateComponents([.year, .month], from: first)
            guard month == nil || month == parts.month, year == nil || year == parts.year, !isMonthly || length == 31 else { continue }
            if isMonthly { (found.date, found.repeats, every) = (calendar.date(byAdding: .day, value: length - 1, to: first), .monthly, false) } else { (day, month, year) = (length, parts.month, every ? nil : parts.year) }
            return
        }
        throw Self.noDay
    }

    private static let noDay = Problem("They gave no exact day. Ask them for it.")

    private mutating func settleNext() throws(Problem) {
        guard found.days.count == 1, let named = found.days.first, let index = Timing.Day.week.firstIndex(of: named), let now = Timing.Day(rawValue: calendar.component(.weekday, from: now)), let place = Timing.Day.week.firstIndex(of: now) else {
            throw Self.noDay
        }
        guard isNextWeek || index <= place, let date = ahead(index - place + 7) else {
            let days = [index - place, index - place + 7].compactMap(ahead).map { LocalTime.day($0, calendar: calendar) }.joined(separator: " or ")
            throw Problem("“next \(named.name)” can be \(days). Ask the user which.")
        }
        found.date = date
    }

    private mutating func settleDate(_ day: Int) throws(Problem) {
        let from = calendar.dateComponents([.year, .month], from: now)
        for step in 0..<(month == nil ? 12 : 9 * 12) {
            let index = (from.month! - 1) + step, year = from.year! + index / 12, month = index % 12 + 1
            guard self.month == nil || self.month == month, self.year == nil || self.year == year else { continue }
            let parts = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: year, month: month, day: day)
            guard parts.isValidDate, let date = calendar.date(from: parts), date >= today else { continue }
            guard found.date == nil else { throw Self.twoTimes }
            found.date = date
            return
        }
        throw Problem("That date doesn’t come. Ask the user which day they mean.")
    }

    private mutating func settleHalf() throws(Problem) {
        guard var clock = found.clock else { return }
        let isNight = part == .night || part == .evening
        guard isNight || !isMidnight || found.date == nil && found.days.isEmpty else { throw Problem("Midnight can be the start or the end of that day. Ask the user which.") }
        if clock.isOpen, let part {
            let early = clock.hour % 12
            clock.hour = switch part {
            case .early: early
            case .late: early + 12
            case .evening: early == 0 ? 0 : early + 12
            case .night: early < 5 ? early : early + 12
            }
            clock.isOpen = false
        } else if let part, part == .early && clock.hour >= 12 || part == .late && clock.hour < 12 {
            throw Problem("Those words don’t fit together. Ask the user which time they mean.")
        }
        if isNight, clock.hour < 5 {
            found.date = found.date.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
            found.days = Set(found.days.compactMap { Timing.Day(rawValue: $0.rawValue % 7 + 1) })
        }
        found.clock = clock
    }
}
