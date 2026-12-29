import Foundation
import NaturalLanguage

public struct TimeReading: Equatable, Sendable {
    public struct Choice: Equatable, Sendable {
        public let timing: Timing, first: Date, isOnlyTheNext: Bool
        let words: String, half: HalfOfTheDay.Half?, isAnHourAlone: Bool
    }

    public private(set) var choices: [Choice]
    private var hasTakenAHalf = false
    private let isCounted: Bool, aboutTheThing: String, objection: String, namedDay: String, others: [String], old: Timing?, now: Date, calendar: Calendar

    public init(_ asked: Timing.Asked, said: String, changing old: Timing? = nil, at now: Date = .now, calendar: Calendar = .current) throws(Problem) {
        let event = LocalTime.moment(asked.event, calendar: calendar)
        guard event != nil || asked.event.isEmpty else { throw Problem("Not kept. event is a date with a time, like 2026-12-24 18:30.") }
        let ear = Ear(heard: SpokenTime.words(said), old: old, event: event, now: now, calendar: calendar), quote = ear.withItsDirection(try ear.quoted(asked.words)), wordings = ear.wordings(of: quote)
        var choices: [Choice] = [], first: Ear.Meaning?, problem: Problem?
        for wording in wordings {
            do throws(Problem) {
                let meaning = try ear.meaning(of: wording), isFirst = first == nil && problem == nil
                for choice in meaning.choices where isFirst || Self.fits(choice, asked, old, calendar) {
                    if !choices.contains(where: { $0.first == choice.first && $0.timing.repeats == choice.timing.repeats }) { choices.append(choice) }
                }
                if first == nil, !choices.isEmpty { first = meaning }
            } catch { problem = problem ?? error }
        }
        guard let first else { throw Problem("Not kept. \((problem ?? Problem("That time has passed.")).text)") }
        (self.choices, isCounted, aboutTheThing) = (choices, first.isCounted, first.aboutTheThing)
        (objection, others) = (ear.objection(to: asked.words), ear.mentions(besides: first.places))
        (self.old, self.now, self.calendar) = (old, now, calendar)
        let isSettled = asked.date.isEmpty || event != nil || !objection.isEmpty || choices.contains { Self.fits($0, asked, old, calendar) }
        namedDay = isSettled || !ear.mayNameADay(quote) ? "" : "If “\(asked.words)” names a day or a thing of its own, like Good Friday, a match or sunset, call it again with the same words and give when that is as event, like 2026-12-25 00:00. Look it up first only if you don’t know it."
    }

    private static func fits(_ choice: Choice, _ asked: Timing.Asked, _ old: Timing?, _ calendar: Calendar) -> Bool {
        let at = LocalTime.short(choice.first, calendar: calendar).split(separator: " "), time = asked.time.count == 4 ? "0" + asked.time : asked.time
        func isSo(_ given: String, _ meant: Substring) -> Bool { given == meant || given.isEmpty && old != nil }
        return isSo(asked.date, at[0]) && isSo(time, at[1]) && (asked.repeats == nil || asked.repeats == old?.repeats || asked.repeats == choice.timing.repeats)
    }

    public var meaning: String { isCounted ? choices[0].words : list }

    public func chosen(_ asked: Timing.Asked) throws(Problem) -> Choice {
        if isCounted, asked.date.isEmpty, asked.time.isEmpty { return choices[0] }
        let given = LocalTime.moment("\(asked.date) \(asked.time)", calendar: calendar)
        let fitting = choices.filter { choice in Self.fits(choice, asked, old, calendar) || isCounted && given.map { abs($0.timeIntervalSince(choice.first)) <= Self.whileSheThinks } == true }
        guard let match = fitting.first, fitting.count == 1 || !asked.date.isEmpty && !asked.time.isEmpty else {
            throw Problem("Not kept. \(asked.line.dropFirst()) don’t belong together. Their words can only mean:\n\(([list] + hints).joined(separator: "\n"))\nCall it again with one of these, or with their other words if you copied the wrong ones.")
        }
        return match
    }

    private static let whileSheThinks: TimeInterval = 5 * 60

    private var hints: [String] { [objection, namedDay].filter { !$0.isEmpty } }

    private var bothHalves: [Choice]? { choices.lazy.map { one in choices.filter { $0.half != nil && $0.words == one.words && $0.timing.repeats == one.timing.repeats } }.first { $0.count == 2 } }

    public func halfOfTheDay(said: String, about: String, talk: [String]) -> HalfOfTheDay? {
        guard let both = bothHalves else { return nil }
        let isAlone = both[0].isAnHourAlone, times = (isAlone ? both.sorted { $0.first < $1.first } : both).compactMap { choice in
            choice.half.map { HalfOfTheDay.Time(half: $0, clock: clock(choice), shown: shown(choice)) }
        }
        return HalfOfTheDay(said: said, about: about, talk: talk, times: times, isAnHourAlone: isAlone, now: "It is \(LocalTime.now(now, calendar: calendar)), \(part(of: now)).")
    }

    public func taking(_ half: HalfOfTheDay.Half) -> TimeReading {
        var reading = self
        reading.choices.removeAll { choice in choice.half != nil && choice.half != half && choices.contains { $0.words == choice.words && $0.half == half } }
        reading.hasTakenAHalf = true
        return reading
    }

    public var isUnclear: Problem {
        let clocks = bothHalves?.map { Timing.spokenClock($0.first, calendar) } ?? []
        return Problem("Not kept. By that people can mean \(clocks.joined(separator: " or ")), and nothing they said tells which. Ask them which of the two.")
    }

    private func day(_ choice: Choice) -> String { String(LocalTime.short(choice.first, calendar: calendar).prefix(10)) }

    private func clock(_ choice: Choice) -> String { String(LocalTime.short(choice.first, calendar: calendar).suffix(5)) }

    public func asked(_ timing: Timing, as asked: Timing.Asked) -> Timing.Asked {
        let first = timing.next(after: now, calendar: calendar).map { LocalTime.short($0, calendar: calendar).split(separator: " ").map(String.init) } ?? ["", ""]
        return Timing.Asked(words: asked.words, date: first[0], time: first[1], repeats: timing.repeats)
    }

    public func written(for text: String, _ errand: Errand?) -> String {
        var lines = ["Not kept yet, so that you can think it through once."]
        if errand != nil { lines.append("If they only told you about it and didn’t ask for this, stop here: answer them, and offer it if it helps.") }
        lines += ["What their words can mean:", list]
        if hasTakenAHalf { lines.append("They named an hour without its half of the day. This is the half they mean, so take it and don’t ask them.") }
        if choices.count > 1 { lines.append("Take the one they mean, and don’t ask them.") }
        if choices.contains(where: \.isOnlyTheNext) { lines.append("They want it every time that day comes. If it has the same date each year, like a national day, take repeat yearly. If its date changes, like Easter, or it comes more than once a year, take repeat once: only the next one can be kept, and they hear that from the app.") }
        if Set(choices.map(\.words)).count > 1 { lines.append("The words differ because a day they name can be the day of something else they tell you about, like a trip or a match. If they want this on that day itself, like leaving for it or wishing someone luck, keep that day in when. If they want it before, like getting something ready or handing it in, leave that day out of when.") }
        lines += hints
        if !aboutTheThing.isEmpty { lines.append("“\(aboutTheThing)” tells about the thing itself, not when they want this, so it is left out of when. Keep it in text.") }
        if !others.isEmpty { lines.append("They also said \(others.map { "“\($0)”" }.formatted(.list(type: .and).locale(Locale(identifier: "en_GB")))). If that says when they want this too, add it to when. If it tells about something else, leave it out.") }
        switch errand {
        case .remind: lines.append("Kind remind means that they do it and you only tell them. If you do it for them on this Mac, it is do.")
        case .act: lines.append("Kind do means that you do it on this Mac, or find it out for them, and text is what they asked for in their own words. If they do it themselves and only want to be told, also when they say have me or make me, it is remind.")
        case nil: break
        }
        return (lines + ["Then call it again with that date, time and repeat."]).joined(separator: "\n")
    }

    private var list: String {
        choices.map { choice in
            "- when “\(choice.words)”, date \(day(choice)), time \(clock(choice)), repeat \(choice.timing.repeats.rawValue): \(shown(choice))"
        }.joined(separator: "\n")
    }

    private func shown(_ choice: Choice) -> String {
        "\(Timing.day(of: choice.first, at: now, calendar: calendar)) \(part(of: choice.first))\(choice.timing.repeats == .once ? "" : ", \(choice.timing.oftenInASentence)")"
    }

    private func part(of date: Date) -> String {
        switch calendar.component(.hour, from: date) {
        case 0..<5: "in the night"
        case 5..<12: "in the morning"
        case 12..<18: "in the afternoon"
        case 18..<22: "in the evening"
        default: "late in the evening"
        }
    }
}

private struct Ear {
    struct Meaning { let choices: [TimeReading.Choice], isCounted: Bool, aboutTheThing: String, places: [Range<Int>] }

    let heard: [String], old: Timing?, event: Date?, now: Date, calendar: Calendar
    private let ruledOut: [Range<Int>]

    init(heard: [String], old: Timing?, event: Date?, now: Date, calendar: Calendar) {
        (self.heard, self.old, self.event, self.now, self.calendar) = (heard, old, event, now, calendar)
        ruledOut = heard.indices.compactMap { at in
            guard at == 0 || heard[at - 1] != "why", let opener = [["not"], ["instead", "of"], ["rather", "than"]].first(where: heard[at...].starts(with:)) else { return nil }
            let start = at + opener.count
            return (start..<min(start + SpokenTime.longestMention, heard.count)).reversed().first { last in
                guard !SpokenTime.isFiller(heard[last]), case .success(let time) = SpokenTime.read(Array(heard[start...last]), at: now, calendar: calendar) else { return false }
                return time.isOneThing
            }.map { at..<($0 + 1) }
        }
    }

    private func read(_ words: some Sequence<String>) -> Result<SpokenTime, Problem> { SpokenTime.read(Array(words), namesAnEvent: event != nil, at: now, calendar: calendar) }

    private func isEnough(_ words: some Sequence<String>) -> Bool {
        guard case .success(let time) = read(words) else { return false }
        return time.clock != nil || time.minutes != nil || time.offset != nil || event != nil || old != nil && (time.shift != nil || time.date != nil || !time.days.isEmpty || time.repeats != nil)
    }

    private func mentions(in words: [String], isLoose: Bool = false) -> [[String]] { SpokenTime.mentions(in: words, isLoose: isLoose, at: now, calendar: calendar) }

    func mentions(besides places: [Range<Int>]) -> [String] {
        heard.indices.split { at in (places + ruledOut).contains { $0.contains(at) } }.flatMap { mentions(in: Array(heard[$0])) }.map { $0.joined(separator: " ") }
    }

    func quoted(_ quote: String) throws(Problem) -> [String] {
        var left = heard, words: [String] = []
        for word in SpokenTime.words(quote) {
            if let at = left.firstIndex(where: { isSame($0, word) }) {
                words.append(left.remove(at: at))
            } else if !SpokenTime.isFiller(word) {
                throw Problem("Not kept. They didn’t say “\(word)”. Copy into when only their own words that say when. If they gave no time at all, ask them for it.")
            }
        }
        guard !words.isEmpty else { throw Problem("Not kept. when is empty. Copy their own words that say when. If they gave no time at all, ask them for it.") }
        return words
    }

    private static let directions: Set<String> = ["back", "forward", "by", "later", "earlier", "sooner"]

    func withItsDirection(_ quote: [String]) -> [String] {
        let bare = quote.filter { !Self.directions.contains($0) }
        guard old != nil, let place = Words.firstIndex(of: bare, in: heard) else { return quote }
        let start = heard[..<place].lastIndex { !Self.directions.contains($0) }.map { $0 + 1 } ?? 0
        let end = heard[(place + bare.count)...].firstIndex { !Self.directions.contains($0) } ?? heard.count
        let whole = Array(heard[start..<end])
        return if case .success(let time) = read(whole), time.shift != nil { whole } else { quote }
    }

    private func isSame(_ one: String, _ other: String) -> Bool { one == other || Words.number([one]).map { $0 == Words.number([other]) } == true }

    func objection(to quote: String) -> String {
        guard SpokenTime.words(quote).count <= SpokenTime.longestMention, let problem = SpokenTime.objection(to: quote, namesAnEvent: event != nil, at: now, calendar: calendar) else { return "" }
        return "As a whole, “\(quote)” can’t be kept. \(problem.text)"
    }

    func mayNameADay(_ quote: [String]) -> Bool {
        let before = runs(quote).first.flatMap { $0.lowerBound > 0 ? heard[$0.lowerBound - 1] : nil }
        return SpokenTime.mayNameADay((before.map { [$0] } ?? []) + quote, at: now, calendar: calendar)
    }

    func wordings(of quote: [String]) -> [[String]] {
        let quote = ruledOut.reduce(quote) { left, place in
            Words.firstIndex(of: Array(heard[place]), in: left).map { Array(left[..<$0] + left[($0 + place.count)...]) } ?? left
        }
        var found: [[String]] = []
        func add(_ words: [String]) { if !found.contains(words) { found.append(words) } }
        if case .success = read(quote) { add(quote) }
        for isLoose in [false, true] {
            let parts = mentions(in: quote, isLoose: isLoose).prefix(Self.mostMentions)
            for chosen in (1..<max(1, 1 << parts.count)).sorted(by: { $0.nonzeroBitCount > $1.nonzeroBitCount }) {
                let words = parts.enumerated().filter { chosen & (1 << $0.offset) != 0 }.flatMap(\.element)
                if isEnough(words) { add(words) }
            }
        }
        return (found.isEmpty ? [quote] : found).flatMap(withWhatItCountsFrom)
    }

    private static let mostMentions = 5

    private func withWhatItCountsFrom(_ words: [String]) -> [[String]] {
        guard event == nil, case .success(let time) = read(words), time.needsTheEvent else { return [words] }
        let places = runs(words), rest = heard.indices.split { at in places.contains { $0.contains(at) } }.flatMap { mentions(in: Array(heard[$0]), isLoose: true) }
        let whole = rest.map { $0 + words }.filter { if case .success(let time) = read($0) { !time.needsTheEvent } else { false } }
        return whole.isEmpty ? [words] : whole
    }

    func meaning(of wording: [String]) throws(Problem) -> Meaning {
        let runs = wanted(runs(wording)), isCountedFromIt = if case .success(let time) = read(wording) { time.offset != nil } else { false }
        let (kept, aboutTheThing) = isCountedFromIt ? (runs, "") : withoutClauses(runs)
        guard !runs.isEmpty else { throw Problem("That is when they don’t want it. Copy into when their words that say when they do.") }
        guard !kept.isEmpty else { throw Problem("“\(aboutTheThing)” tells about the thing itself, not when they want this. If they gave no time at all, ask them for it.") }
        let quotes = [kept] + (kept.count > 1 && !isCountedFromIt ? kept.filter { isWhole(heard[$0]) }.map { [$0] } : [])
        var choices: [TimeReading.Choice] = [], problem: Problem?, isCounted = false
        for (place, runs) in quotes.enumerated() {
            let words = runs.map { heard[$0].joined(separator: " ") }.joined(separator: " … ")
            do throws(Problem) {
                if let first = runs.first, runs.count == 1, first.lowerBound > 0, heard[first.lowerBound - 1] == "for", SpokenTime.isDuration(words) { throw Problem("“for \(words)” says how long it lasts, not when it starts. If they gave no time at all, ask them for it.") }
                let time = try read(runs.flatMap { heard[$0] }).get(), isOpen = time.clock?.isOpen == true
                if place == 0 { isCounted = time.minutes != nil || time.shift != nil }
                for half in isOpen ? [HalfOfTheDay.Half.am, .pm] : [.pm] {
                    do throws(Problem) {
                        let timing = try time.timing(in: half, changing: old, event: event, at: now, calendar: calendar)
                        guard let first = timing.next(after: now, calendar: calendar) else { continue }
                        for timing in time.isEveryTimeItComes ? [Timing(from: first, .yearly, calendar: calendar), Timing(from: first, calendar: calendar)] : [timing] where !choices.contains(where: { $0.first == first && $0.timing.repeats == timing.repeats }) {
                            choices.append(.init(timing: timing, first: first, isOnlyTheNext: time.isEveryTimeItComes && timing.repeats == .once, words: words, half: isOpen ? half : nil, isAnHourAlone: old == nil && event == nil && time.isAnHourAlone))
                        }
                    } catch { problem = problem ?? error }
                }
            } catch { problem = problem ?? error }
        }
        guard !choices.isEmpty else { throw problem ?? Problem("That time has passed.") }
        return Meaning(choices: choices, isCounted: isCounted, aboutTheThing: aboutTheThing, places: kept + (aboutTheThing.isEmpty ? [] : runs))
    }

    private func wanted(_ runs: [Range<Int>]) -> [Range<Int>] {
        let left = runs.flatMap { run -> [Range<Int>] in heard.indices[run].split { at in ruledOut.contains { $0.contains(at) } } }
        return left == runs ? runs : left.filter { !SpokenTime.isOnlyFillers(heard[$0]) }
    }

    private func runs(_ quote: [String]) -> [Range<Int>] {
        var runs: [Range<Int>] = [], at = 0
        while at < quote.count {
            guard let run = (1...(quote.count - at)).reversed().lazy.compactMap({ length in Words.firstIndex(of: Array(quote[at..<(at + length)]), in: heard).map { $0..<($0 + length) } }).first else { break }
            if !SpokenTime.isOnlyFillers(heard[run]) || run.count == quote.count { runs.append(run) }
            at += run.count
        }
        return runs
    }

    private func isWhole(_ words: ArraySlice<String>) -> Bool { if case .success(let time) = read(words) { time.clock != nil || time.minutes != nil } else { false } }

    private static let openers: Set<String> = ["that", "which", "who", "whose", "when", "where", "because", "if", "while", "before", "after", "since"]
    private static let repeating: Set<String> = ["every", "each", "daily", "weekly", "monthly", "yearly"]

    private func withoutClauses(_ runs: [Range<Int>]) -> (kept: [Range<Int>], clause: String) {
        let clock = runs.first { isWhole(heard[$0]) }
        let left = runs.filter { run in
            guard let clock else { return heard[run].contains(where: Self.repeating.contains) && isInAClause(heard[..<run.lowerBound]) }
            return run.lowerBound >= clock.upperBound && isInAClause(heard[clock.upperBound..<run.lowerBound])
        }
        guard let first = left.first else { return (runs, runs.contains { heard[$0].contains(where: Self.repeating.contains) } ? "" : repeatInAClause) }
        let opener = heard[..<first.lowerBound].lastIndex(where: Self.openers.contains) ?? first.lowerBound
        return (runs.filter { !left.contains($0) }, heard[opener..<first.upperBound].joined(separator: " "))
    }

    private var repeatInAClause: String {
        guard let at = heard.firstIndex(where: Self.repeating.contains), let opener = heard[..<at].lastIndex(where: Self.openers.contains), isInAClause(heard[opener..<at]) else { return "" }
        return heard[opener..<min(at + (["every", "each"].contains(heard[at]) ? 2 : 1), heard.count)].joined(separator: " ")
    }

    private func isInAClause(_ words: ArraySlice<String>) -> Bool {
        let text = words.joined(separator: " "), tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        var isOpen = false, isInside = false
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace]) { tag, range in
            if isOpen, tag == .verb { isInside = true }
            if Self.openers.contains(String(text[range])) { isOpen = true }
            return true
        }
        return isInside
    }
}
