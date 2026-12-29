import Foundation
import Testing
@testable import SamanthaCore

struct TimingTests {
    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private let calendar = Self.calendar("Europe/London")

    private func date(_ text: String, _ calendar: Calendar? = nil) -> Date {
        let parts = text.split { !$0.isNumber }.compactMap { Int($0) }, calendar = calendar ?? self.calendar
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4]))!
    }

    private func times(_ timing: Timing, after start: String, _ count: Int, _ calendar: Calendar? = nil) -> [String] {
        let calendar = calendar ?? self.calendar
        var at = date(start, calendar), found: [String] = []
        while found.count < count, let next = timing.next(after: at, calendar: calendar) {
            found.append(LocalTime.short(next, calendar: calendar))
            at = next
        }
        return found
    }

    @Test func onceComesOnceAndNeverAgain() {
        let timing = Timing(from: date("2026-12-29 17:00"), calendar: calendar)
        #expect(times(timing, after: "2026-12-29 14:20", 3) == ["2026-12-29 17:00"])
        #expect(times(timing, after: "2026-12-29 17:00", 1).isEmpty)
    }

    @Test func repeatsFollowTheirDays() {
        #expect(times(Timing(from: date("2026-12-29 15:00"), .daily, calendar: calendar), after: "2026-12-29 14:20", 3) == ["2026-12-29 15:00", "2026-12-30 15:00", "2026-12-31 15:00"])
        #expect(times(Timing(from: date("2026-12-29 09:00"), .weekdays, calendar: calendar), after: "2026-12-31 14:20", 3) == ["2027-01-01 09:00", "2027-01-04 09:00", "2027-01-05 09:00"])
        #expect(times(Timing(from: date("2026-12-29 19:00"), .weekly, on: [.wed, .sat], calendar: calendar), after: "2026-12-29 14:20", 3) == ["2026-12-30 19:00", "2027-01-02 19:00", "2027-01-06 19:00"])
        #expect(times(Timing(from: date("2026-12-29 09:00"), .weekly, calendar: calendar), after: "2026-12-29 09:00", 2) == ["2027-01-05 09:00", "2027-01-12 09:00"])
    }

    @Test func aRepeatWaitsForItsFirstDay() {
        #expect(times(Timing(from: date("2027-02-01 09:00"), .daily, calendar: calendar), after: "2026-12-29 14:20", 2) == ["2027-02-01 09:00", "2027-02-02 09:00"])
        #expect(times(Timing(from: date("2027-03-03 10:00"), .yearly, calendar: calendar), after: "2026-12-29 14:20", 2) == ["2027-03-03 10:00", "2028-03-03 10:00"])
    }

    @Test func theLastDayOfAMonthStaysTheLastDay() {
        let timing = Timing(from: date("2026-12-31 18:00"), .monthly, calendar: calendar)
        #expect(times(timing, after: "2026-12-31 18:00", 4) == ["2027-01-31 18:00", "2027-02-28 18:00", "2027-03-31 18:00", "2027-04-30 18:00"])
        #expect(times(timing, after: "2027-02-28 18:00", 1) == ["2027-03-31 18:00"])
        #expect(times(Timing(from: date("2028-02-29 08:00"), .yearly, calendar: calendar), after: "2028-02-29 08:00", 4) == ["2029-02-28 08:00", "2030-02-28 08:00", "2031-02-28 08:00", "2032-02-29 08:00"])
    }

    @Test func clocksChangingNeitherSkipsNorDoublesADay() {
        #expect(times(Timing(from: date("2027-03-26 01:30"), .daily, calendar: calendar), after: "2027-03-26 12:00", 3) == ["2027-03-27 01:30", "2027-03-28 02:00", "2027-03-29 01:30"])
        #expect(times(Timing(from: date("2027-10-29 01:30"), .daily, calendar: calendar), after: "2027-10-30 12:00", 2) == ["2027-10-31 01:30", "2027-11-01 01:30"])
    }

    @Test func aTimeIsTheClocksWhereverTheMacIs() {
        let timing = Timing(from: date("2026-12-29 09:00"), .daily, calendar: calendar), tokyo = Self.calendar("Asia/Tokyo")
        #expect(times(timing, after: "2026-12-30 08:00", 1, tokyo) == ["2026-12-30 09:00"])
    }

    @Test func everyRepeatGoesOnForTenYearsWithoutAGap() {
        let start = date("2026-12-31 02:30"), end = date("2036-12-31 02:30"), longest: [Timing.Repeat: Double] = [.daily: 1.1, .weekdays: 3.1, .weekly: 7.1, .monthly: 31.1, .yearly: 366.1]
        for zone in ["Europe/London", "America/New_York", "Asia/Kathmandu", "Australia/Lord_Howe", "America/Sao_Paulo"] {
            let calendar = Self.calendar(zone)
            for (repeats, days) in longest {
                let timing = Timing(from: date("2026-12-31 02:30", calendar), repeats, calendar: calendar)
                var at = start, count = 0
                while at < end, let next = timing.next(after: at, calendar: calendar) {
                    #expect(next > at && next.timeIntervalSince(at) <= days * 86_400, "\(zone) \(repeats) after \(at)")
                    (at, count) = (next, count + 1)
                }
                #expect(at >= end && count >= 10, "\(zone) \(repeats) stopped at \(at)")
            }
        }
    }

    private func first(_ parts: Timing.Parts) -> String {
        let now = date("2026-12-29 14:20")
        do throws(Problem) {
            let timing = try parts.timing(at: now, calendar)
            return "\(timing.next(after: now, calendar: calendar).map { LocalTime.short($0, calendar: calendar) } ?? "never") \(timing.repeats)"
        } catch { return error.text }
    }

    private func day(_ text: String) -> Date { date(text + " 00:00") }

    @Test func partsBecomeATime() {
        #expect(first(.init(hour: 17)) == "2026-12-29 17:00 once")
        #expect(first(.init(hour: 7)) == "2026-12-30 07:00 once")
        #expect(first(.init(minutes: 20)) == "2026-12-29 14:40 once")
        #expect(first(.init(hour: 12, days: [.mon])) == "2027-01-04 12:00 once")
        #expect(first(.init(hour: 12, days: [.tue])) == "2027-01-05 12:00 once")
        #expect(first(.init(hour: 18, days: [.tue])) == "2026-12-29 18:00 once")
        #expect(first(.init(hour: 19, days: [.wed, .sat], repeats: .weekly)) == "2026-12-30 19:00 weekly")
        #expect(first(.init(hour: 18, date: day("2026-12-15"), repeats: .monthly)) == "2027-01-15 18:00 monthly")
        #expect(first(.init(hour: 9, date: day("2026-12-29"), repeats: .weekdays)) == "2026-12-30 09:00 weekdays")
        #expect(first(.init(hour: 10, date: day("2026-03-03"), repeats: .yearly)) == "2027-03-03 10:00 yearly")
    }

    @Test func sameDaysHaveOneName() {
        #expect(first(.init(hour: 9, days: Timing.Day.working, repeats: .weekly)) == "2026-12-30 09:00 weekdays")
        #expect(first(.init(hour: 9, days: Set(Timing.Day.allCases), repeats: .weekly)) == "2026-12-30 09:00 daily")
    }

    @Test func anotherTimeForAOneOffThatHasPassedTodayIsTheNextOne() throws {
        let now = date("2026-12-29 14:20"), old = Timing(from: date("2026-12-29 17:00"), calendar: calendar)
        func changed(_ parts: Timing.Parts) throws -> String? { try parts.changing(old, at: now, calendar).next(after: now, calendar: calendar).map { LocalTime.short($0, calendar: calendar) } }
        #expect(try changed(.init(hour: 18)) == "2026-12-29 18:00")
        #expect(try changed(.init(hour: 8)) == "2026-12-30 08:00")
        #expect(throws: Problem("That time has passed.")) { try changed(.init(hour: 8, date: day("2026-12-29"))) }
    }

    @Test func whatCantBeATimeSaysWhy() {
        #expect(first(.init()) == "They gave no time of day. Ask them for it.")
        #expect(first(.init(hour: 9, date: day("2026-12-29"))) == "That time has passed.")
        #expect(first(.init(hour: 9, repeats: .monthly)) == "They gave no date for it. Ask them which day it comes.")
    }

    @Test(arguments: [
        ("2026-12-29 17:00", Timing.Repeat.once, "today at 5 in the afternoon"), ("2026-12-29 14:40", .once, "in 20 minutes, at 2:40 in the afternoon"), ("2026-12-30 08:05", .once, "tomorrow at 8:05 in the morning"),
        ("2026-12-31 12:00", .once, "on Thursday at noon"), ("2027-03-03 21:30", .once, "on Wednesday 3 March at 9:30 in the evening"), ("2026-12-29 21:15", .once, "tonight at 9:15"), ("2026-12-30 09:00", .weekdays, "every weekday at 9 in the morning, from tomorrow"),
        ("2027-01-01 18:00", .monthly, "every month on the 1st at 6 in the evening, from Friday"), ("2026-12-29 14:21", .once, "in 1 minute, at 2:21 in the afternoon"),
    ])
    func aTimeIsSaidAsPeopleSayIt(_ at: String, _ repeats: Timing.Repeat, _ expected: String) {
        #expect(Timing(from: date(at), repeats, calendar: calendar).spoken(first: date(at), at: date("2026-12-29 14:20"), calendar: calendar) == expected)
    }
}
