import Foundation

public struct Timing: Codable, Equatable, Hashable, Sendable {
    public enum Repeat: String, Codable, CaseIterable, Sendable { case once, daily, weekdays, weekly, monthly, yearly }

    public enum Day: Int, Codable, CaseIterable, Sendable {
        case sun = 1, mon, tue, wed, thu, fri, sat

        public static let week: [Day] = [.mon, .tue, .wed, .thu, .fri, .sat, .sun]
        public static let working: Set<Day> = [.mon, .tue, .wed, .thu, .fri]
        public var name: String { ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][rawValue - 1] }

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

    public func spoken(first: Date, at now: Date = .now, calendar: Calendar = .current) -> String {
        let clock = Self.spokenClock(first, calendar), day = Self.day(of: first, at: now, calendar: calendar), isNear = ["today", "tomorrow"].contains(day), minutes = Int((first.timeIntervalSince(now) / 60).rounded())
        if repeats != .once { return "\(oftenInASentence) at \(clock), from \(day)" }
        if (1...90).contains(minutes) { return "in \(minutes) minute\(minutes == 1 ? "" : "s"), at \(clock)" }
        if day == "today", calendar.component(.hour, from: first) >= 18 { return "tonight at \(clock.split(separator: " ")[0])" }
        return "\(isNear ? "" : "on ")\(day) at \(clock)"
    }

    static func spokenClock(_ date: Date, _ calendar: Calendar) -> String {
        let hour = calendar.component(.hour, from: date), minute = calendar.component(.minute, from: date)
        if minute == 0, hour % 12 == 0 { return hour == 0 ? "midnight, as that day begins" : "noon" }
        let part = switch hour { case 0..<12: "in the morning"; case 12..<18: "in the afternoon"; default: "in the evening" }
        return "\((hour + 11) % 12 + 1)\(minute == 0 ? "" : String(format: ":%02d", minute)) \(part)"
    }

    public static func moment(_ date: Date, at now: Date = .now, calendar: Calendar = .current) -> String { "\(day(of: date, at: now, calendar: calendar)) at \(shown(date))" }
}

extension Timing {
    public struct Asked: Equatable, Sendable {
        public var words = "", event = "", date = "", time = "", repeats: Repeat?

        public init(words: String = "", event: String = "", date: String = "", time: String = "", repeats: Repeat? = nil) { (self.words, self.event, self.date, self.time, self.repeats) = (words, event, date, time, repeats) }

        var line: String {
            func field(_ name: String, _ value: String) -> String { value.isEmpty ? "" : " \(name) \(Snapshot.quote(value, .max))" }
            return field("when", words) + field("event", event) + field("date", date) + field("time", time) + (repeats.map { " repeat \($0.rawValue)" } ?? "")
        }

        public var isEmpty: Bool { self == Asked() }
    }

    struct Parts: Equatable, Sendable {
        var hour: Int?, minute = 0, minutes: Int?, date: Date?, days: Set<Day> = [], repeats: Repeat?

        func changing(_ old: Timing, at now: Date, _ calendar: Calendar) throws(Problem) -> Timing {
            var parts = self
            if hour == nil { (parts.hour, parts.minute) = (old.hour, old.minute) }
            parts.repeats = repeats ?? (days.isEmpty || old.repeats == .once ? old.repeats : .weekly)
            if days.isEmpty, parts.repeats == .weekly { parts.days = old.days }
            let keepsItsDate = date == nil && days.isEmpty && parts.repeats == old.repeats && [.once, .monthly, .yearly].contains(old.repeats)
            guard keepsItsDate else { return try parts.timing(at: now, calendar) }
            let next = parts
            parts.date = calendar.date(from: DateComponents(year: old.year, month: old.month, day: old.day))
            do throws(Problem) { return try parts.timing(at: now, calendar) } catch {
                guard parts.repeats == .once else { throw error }
                return try next.timing(at: now, calendar)
            }
        }

        func timing(at now: Date, _ calendar: Calendar) throws(Problem) -> Timing {
            let repeats = repeats ?? .once
            if let minutes { return Timing(from: now.addingTimeInterval(Double(minutes) * 60), repeats, on: days, calendar: calendar) }
            guard let hour else { throw Problem("They gave no time of day. Ask them for it.") }
            guard date != nil || repeats != .monthly && repeats != .yearly else { throw Problem("They gave no date for it. Ask them which day it comes.") }
            let from = date ?? calendar.startOfDay(for: now), days = date == nil && repeats == .once ? days : []
            let first = (0...7).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: from) }
                .filter { days.isEmpty || Day(rawValue: calendar.component(.weekday, from: $0)).map(days.contains) == true }
                .compactMap { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: $0) }
                .first { date != nil || repeats != .once || $0 > now }
            guard let first, repeats != .once || first > now else { throw Problem("That time has passed.") }
            return Timing(from: first, repeats, on: self.days, calendar: calendar)
        }
    }
}
