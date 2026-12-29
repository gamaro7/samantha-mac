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

    @Test(arguments: [("Remind me at five to call Amy", "16:55"), ("Remind me at five to call Amy", "17:55"), ("Tell me at ten to leave", "09:50"), ("Wake me at 5 to feed the cat", "04:55")])
    func aFullHourIsNotMinutesToTheHour(_ said: String, _ given: String) {
        let problem = #expect(throws: Problem.self) { try Timing.Asked(time: given).check(against: said) }
        #expect(problem?.text.contains(given) == true)
    }

    @Test(arguments: [
        ("Remind me at five to call Amy", "17:00"), ("Remind me at five to five to call Amy", "16:55"), ("Remind me at ten to nine to leave", "20:50"), ("At twenty to six, call Amy", "17:40"), ("Remind me at quarter to six to leave", "17:45"),
        ("Remind me at five to noon to eat", "11:55"), ("Remind me at 16:55 to call Amy", "16:55"), ("Remind me at five fifty five to call Amy", "17:55"), ("Move it to six", "18:00"),
    ])
    func realMinutesToTheHourStay(_ said: String, _ given: String) throws { try Timing.Asked(time: given).check(against: said) }

    @Test(arguments: [
        ("Remind me at seven to start cooking dinner", "17:00"), ("Every day at ten, remind me to go to bed", "20:00"), ("Tell me at 6 to leave", "19:00"), ("Remind me at 8pm to call Amy", "18:00"), ("Remind me about the bins\nAt nine", "20:00"),
    ])
    func theHourIsTheOneTheUserSaid(_ said: String, _ given: String) {
        let problem = #expect(throws: Problem.self) { try Timing.Asked(time: given).check(against: said) }
        #expect(problem?.text.contains(given) == true)
    }

    @Test(arguments: [
        ("Remind me at seven to start cooking dinner", "19:00"), ("Remind me at seven to have breakfast", "07:00"), ("Remind me at five, no, at six", "18:00"), ("Remind me at 9:30 to leave", "09:30"), ("Remind me at 21:30 to leave", "21:30"),
        ("Remind me an hour before the meeting at three", "14:00"), ("The call is at nine London time, so remind me then", "10:00"), ("Remind me at quarter to six that dinner is at eight", "17:45"), ("Remind me at half past six that we eat at eight", "18:30"),
        ("Remind me at noon that the shop closes at six", "12:00"), ("Remind me at twenty past four to look at three offers", "16:20"), ("Remind me at 8pm about the meeting at nine tomorrow", "20:00"), ("Make it an hour later", "18:00"), ("Remind me at midnight", "00:00"), ("Remind me at twelve to eat", "12:00"),
        ("Wake me at five fifteen", "05:15"), ("Remind me at the station at six", "18:00"),
        ("Push the bread reminder back by ten minutes", "15:10"), ("Push it back by ten", "15:10"), ("Remind me by six to leave", "17:30"), ("Remind me around ten minutes to six", "17:50"),
    ])
    func anHourThatFitsStays(_ said: String, _ given: String) throws { try Timing.Asked(time: given).check(against: said) }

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

    private func first(_ asked: Timing.Asked) -> String {
        let now = date("2026-12-29 14:20")
        return switch asked.timing(at: now, calendar: calendar) {
        case .success(let timing): "\(timing.next(after: now, calendar: calendar).map { LocalTime.short($0, calendar: calendar) } ?? "never") \(timing.repeats)"
        case .failure(let problem): problem.text
        }
    }

    @Test func whatIsAskedForBecomesATime() {
        #expect(first(.init(time: "17:00")) == "2026-12-29 17:00 once")
        #expect(first(.init(time: "7:00")) == "2026-12-30 07:00 once")
        #expect(first(.init(minutes: 20)) == "2026-12-29 14:40 once")
        #expect(first(.init(time: "12:00", days: "Monday")) == "2027-01-04 12:00 once")
        #expect(first(.init(time: "12:00", days: "tue")) == "2027-01-05 12:00 once")
        #expect(first(.init(time: "18:00", days: "tue")) == "2026-12-29 18:00 once")
        #expect(first(.init(time: "19:00", days: "wed, sat", repeats: .weekly)) == "2026-12-30 19:00 weekly")
        #expect(first(.init(time: "18:00", date: "2026-12-15", repeats: .monthly)) == "2027-01-15 18:00 monthly")
        #expect(first(.init(time: "09:00", date: "2026-12-29", repeats: .weekdays)) == "2026-12-30 09:00 weekdays")
        #expect(first(.init(time: "10:00", date: "2026-03-03", repeats: .yearly)) == "2027-03-03 10:00 yearly")
    }

    @Test func sameDaysHaveOneName() {
        #expect(first(.init(time: "09:00", days: "mon tue wed thu fri", repeats: .weekly)) == "2026-12-30 09:00 weekdays")
        #expect(first(.init(time: "09:00", days: "Mondays Tuesdays Wednesdays Thursdays Fridays Saturdays Sundays", repeats: .weekly)) == "2026-12-30 09:00 daily")
    }

    @Test func anotherTimeForAOneOffThatHasPassedTodayIsTheNextOne() {
        let now = date("2026-12-29 14:20"), old = Timing(from: date("2026-12-29 17:00"), calendar: calendar)
        func changed(_ asked: Timing.Asked) -> String {
            switch asked.changing(old, at: now, calendar: calendar) {
            case .success(let timing): timing.next(after: now, calendar: calendar).map { LocalTime.short($0, calendar: calendar) } ?? "never"
            case .failure(let problem): problem.text
            }
        }
        #expect(changed(.init(time: "18:00")) == "2026-12-29 18:00")
        #expect(changed(.init(time: "08:00")) == "2026-12-30 08:00")
        #expect(changed(.init(time: "08:00", date: "2026-12-29")) == "That time has passed.")
    }

    @Test func whatCantBeATimeSaysWhy() {
        #expect(first(.init()) == "There is no time. Ask the user for it, then give it like 17:00.")
        #expect(first(.init(time: "25:00")) == "There is no time. Ask the user for it, then give it like 17:00.")
        #expect(first(.init(minutes: 0)) == "minutes has to be more than 0.")
        #expect(first(.init(time: "09:00", date: "2026-12-29")) == "That time has passed.")
        #expect(first(.init(time: "09:00", date: "2027-02-30")) == "“2027-02-30” isn’t a date. Give it like 2026-12-24.")
        #expect(first(.init(time: "09:00", days: "someday")) == "“someday” names no days. Give them like mon wed.")
        #expect(first(.init(time: "09:00", repeats: .monthly)) == "Give the date of the first one too.")
    }
}
