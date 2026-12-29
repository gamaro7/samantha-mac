import Foundation

public struct Timing: Codable, Equatable, Hashable, Sendable {
    public enum Repeat: String, Codable, CaseIterable, Sendable { case once, daily, weekdays, weekly, monthly, yearly }

    public enum Day: Int, Codable, CaseIterable, Sendable {
        case sun = 1, mon, tue, wed, thu, fri, sat

        public static let week: [Day] = [.mon, .tue, .wed, .thu, .fri, .sat, .sun]
        public static let working: Set<Day> = [.mon, .tue, .wed, .thu, .fri]
        public var name: String { ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][rawValue - 1] }

        static func read(_ text: String) -> Set<Day>? {
            let words = text.lowercased().split { !$0.isLetter }.filter { $0 != "and" }
            let days = words.compactMap { word in allCases.first { word.count > 2 && $0.name.lowercased().hasPrefix(word.hasSuffix("s") ? word.dropLast() : word) || "\($0)" == word.prefix(3) && word.count <= 5 } }
            return days.count == words.count ? Set(days) : nil
        }
    }

    public let year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int
    public let repeats: Repeat
    public let days: Set<Day>

    public init(from date: Date, _ repeats: Repeat = .once, on days: Set<Day> = [], calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
        (year, month, day, hour, minute, second) = (parts.year ?? 0, parts.month ?? 1, parts.day ?? 1, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
        let chosen = days.isEmpty ? Set([parts.weekday.flatMap(Day.init)].compactMap { $0 }) : days
        self.repeats = repeats != .weekly ? repeats : chosen == Day.working ? .weekdays : chosen.count == Day.allCases.count ? .daily : .weekly
        self.days = self.repeats == .weekly ? chosen : []
    }

    public func next(after moment: Date, calendar: Calendar = .current) -> Date? {
        guard let start = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let from = max(start, calendar.startOfDay(for: moment))
        return days(from: start, near: from, calendar).lazy.filter { $0 >= start }.compactMap { at($0, calendar) }.first { $0 > moment }
    }

    private func at(_ day: Date, _ calendar: Calendar) -> Date? { calendar.date(bySettingHour: hour, minute: minute, second: second, of: day, matchingPolicy: .nextTime, repeatedTimePolicy: .first) }

    private func days(from start: Date, near from: Date, _ calendar: Calendar) -> [Date] {
        func ahead(_ range: ClosedRange<Int>) -> [Date] { range.compactMap { calendar.date(byAdding: .day, value: $0, to: from) } }
        func steps(_ unit: Calendar.Component) -> [Date] {
            let passed = calendar.dateComponents([unit], from: start, to: from).value(for: unit) ?? 0
            return (max(0, passed - 1)...passed + 2).compactMap { calendar.date(byAdding: unit, value: $0, to: start) }
        }
        switch repeats {
        case .once: return [start]
        case .daily: return ahead(0...1)
        case .weekdays: return ahead(0...4).filter { isOn(Day.working, $0, calendar) }
        case .weekly: return ahead(0...7).filter { isOn(days, $0, calendar) }
        case .monthly: return steps(.month)
        case .yearly: return steps(.year)
        }
    }

    private func isOn(_ days: Set<Day>, _ date: Date, _ calendar: Calendar) -> Bool { Day(rawValue: calendar.component(.weekday, from: date)).map(days.contains) == true }
}

extension Timing {
    private static let english = Locale(identifier: "en_GB")

    public var clock: String { String(format: "%02d:%02d", hour, minute) }
    public var otherHalf: String { String(format: "%02d:%02d", (hour + 12) % 24, minute) }

    public var often: String {
        switch repeats {
        case .once: return "Once"
        case .daily: return "Every day"
        case .weekdays: return "Every weekday"
        case .weekly: return "Every " + Day.week.filter(days.contains).map(\.name).formatted(.list(type: .and).locale(Self.english))
        case .monthly: return "Every month on the " + (day == 31 ? "last day" : "\(day)\(Self.ending(day))")
        case .yearly: return "Every year on \(day) \(Self.english.calendar.monthSymbols[month - 1])"
        }
    }

    public var oftenInASentence: String { often.prefix(1).lowercased() + often.dropFirst() }

    private static func ending(_ day: Int) -> String { (11...13).contains(day) ? "th" : [1: "st", 2: "nd", 3: "rd"][day % 10] ?? "th" }

    public static func shown(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    public static func day(of date: Date, at now: Date = .now, calendar: Calendar = .current) -> String {
        let away = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        var style = Date.FormatStyle(locale: english, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide)
        if away == 0 { return "today" }
        if away == 1 { return "tomorrow" }
        if away == -1 { return "yesterday" }
        if !(2...6).contains(away) { style = style.day().month(.wide) }
        return (abs(away) > 300 ? style.year() : style).format(date).replacing(",", with: "")
    }

    public static func moment(_ date: Date, at now: Date = .now, calendar: Calendar = .current) -> String { "\(day(of: date, at: now, calendar: calendar)) at \(shown(date))" }
}

extension Timing {
    public struct Asked: Equatable, Sendable {
        public var time = "", minutes: Int?, date = "", days = "", repeats: Repeat?

        public init(time: String = "", minutes: Int? = nil, date: String = "", days: String = "", repeats: Repeat? = nil) {
            (self.time, self.minutes, self.date, self.days, self.repeats) = (time, minutes, date, days, repeats)
        }

        var line: String {
            func field(_ name: String, _ value: String) -> String { value.isEmpty ? "" : " \(name) \(Snapshot.quote(value, .max))" }
            return field("time", time) + (minutes.map { " minutes \($0)" } ?? "") + field("date", date) + field("days", days) + (repeats.map { " repeat \($0.rawValue)" } ?? "")
        }

        public var isEmpty: Bool { self == Asked() }

        public func check(against said: String) throws(Problem) {
            let words = Words.normalized(said), minutes = time.split(separator: ":").last.flatMap { Int($0) }
            func isHour(_ word: String) -> Bool { ["noon", "midday", "midnight", "the"].contains(word) || Words.number([word]) != nil }
            let heard = words.indices.dropLast(3).first { at in
                ["at", "by", "around", "from"].contains(words[at]) && words[at + 2] == "to" && !isHour(words[at + 3]) && Words.number([words[at + 1]]).map { (1...12).contains($0) && 60 - $0 == minutes } == true
            }
            if let heard { throw Problem("“\(words[heard...(heard + 3)].joined(separator: " "))” means \(words[heard + 1]) o’clock, not minutes to the hour, so \(time) is wrong. Give the full hour.") }
            let hours = words.indices.dropLast().filter { ["at", "around"].contains(words[$0]) }.compactMap { at in
                let next = words[(at + 2)...].prefix(2)
                return Self.hour(words[at + 1]).map { (said: words[at + 1], hour: $0, isMinutes: next.first?.hasPrefix("minute") == true || next.count == 2 && next.first == "to" && isHour(next.last!)) }
            }
            guard let given = time.split(separator: ":").first.flatMap({ Int($0) }), let first = hours.first, !words.contains(where: Self.shifting.contains), !hours.contains(where: { $0.isMinutes || $0.hour % 12 == given % 12 }) else { return }
            throw Problem("The user said at \(first.said), so \(time) is wrong. Give the hour they said, or ask when if that is the time of something else.")
        }

        private static let shifting: Set<String> = ["before", "after", "earlier", "later", "early", "ahead", "time", "past", "half", "quarter", "noon", "midday", "midnight"]

        private static func hour(_ word: String) -> Int? {
            (word.wholeMatch(of: /(\d{1,2})(:\d{2})?(am|pm)?/).flatMap { Int($0.1) } ?? Words.number([word])).flatMap { (1...23).contains($0) ? $0 : nil }
        }

        public func changing(_ old: Timing, at now: Date = .now, calendar: Calendar = .current) -> Result<Timing, Problem> {
            var asked = self
            if time.isEmpty { asked.time = old.clock }
            asked.repeats = repeats ?? (days.isEmpty || old.repeats == .once ? old.repeats : .weekly)
            if days.isEmpty, asked.repeats == .weekly { asked.days = old.days.map { "\($0)" }.joined(separator: " ") }
            if date.isEmpty, days.isEmpty, asked.repeats == old.repeats, [.once, .monthly, .yearly].contains(old.repeats) { asked.date = String(format: "%04d-%02d-%02d", old.year, old.month, old.day) }
            let timing = asked.timing(at: now, calendar: calendar)
            guard date.isEmpty, days.isEmpty, asked.repeats == .once, case .failure(Self.passed) = timing else { return timing }
            asked.date = ""
            return asked.timing(at: now, calendar: calendar)
        }

        private static let passed = Problem("That time has passed.")

        public func timing(at now: Date = .now, calendar: Calendar = .current) -> Result<Timing, Problem> {
            guard let named = Day.read(days) else { return .failure(Problem("“\(days)” names no days. Give them like mon wed.")) }
            let repeats = repeats ?? .once
            if let minutes {
                guard minutes > 0 else { return .failure(Problem("minutes has to be more than 0.")) }
                return .success(Timing(from: now.addingTimeInterval(Double(minutes) * 60), repeats, on: named, calendar: calendar))
            }
            guard let clock = time.wholeMatch(of: #/(\d{1,2}):(\d{2})/#), let hour = Int(clock.1), let minute = Int(clock.2), hour < 24, minute < 60 else {
                return .failure(Problem("There is no time. Ask the user for it, then give it like 17:00."))
            }
            guard !date.isEmpty || repeats != .monthly && repeats != .yearly else { return .failure(Problem("Give the date of the first one too.")) }
            guard let day = date.isEmpty ? calendar.startOfDay(for: now) : LocalTime.day(date, calendar: calendar) else { return .failure(Problem("“\(date)” isn’t a date. Give it like 2026-12-24.")) }
            let days = date.isEmpty && repeats == .once ? named : []
            let first = (0...7).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: day) }
                .filter { days.isEmpty || Day(rawValue: calendar.component(.weekday, from: $0)).map(days.contains) == true }
                .compactMap { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: $0) }
                .first { !date.isEmpty || repeats != .once || $0 > now }
            guard let first, repeats != .once || first > now else { return .failure(Self.passed) }
            return .success(Timing(from: first, repeats, on: named, calendar: calendar))
        }
    }
}
