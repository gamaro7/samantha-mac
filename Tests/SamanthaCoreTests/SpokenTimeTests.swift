import Foundation
import Testing

@testable import SamanthaCore

@Suite struct SpokenTimeTests {
    private static let calendar = { var it = Calendar(identifier: .gregorian); it.timeZone = .gmt; return it }()
    private static let now = moment("2026-12-29 14:20")

    private static func moment(_ text: String) -> Date { LocalTime.span(from: text, to: "2099-01-01", calendar: calendar)!.lowerBound }

    private static func timing(_ words: String, in half: HalfOfTheDay.Half = .pm, changing old: Timing? = nil) -> String {
        do {
            let timing = try SpokenTime.read(words, at: now, calendar: calendar).get().timing(in: half, changing: old, at: now, calendar: calendar)
            let next = timing.next(after: now, calendar: calendar).map { LocalTime.short($0, calendar: calendar) } ?? "never"
            return timing.repeats == .once ? next : "\(next) \(timing.often.lowercased())"
        } catch { return "asks" }
    }

    @Test(arguments: [
        ("at five", "2026-12-29 17:00"), ("at two", "2026-12-30 14:00"), ("half past six", "2026-12-29 18:30"), ("at half six", "2026-12-29 18:30"), ("quarter to three", "2026-12-29 14:45"), ("at 8 o clock", "2026-12-29 20:00"), ("at nineteen hundred hours", "2026-12-29 19:00"),
        ("a quarter past nine in the morning", "2026-12-30 09:15"), ("twenty five to eight tonight", "2026-12-29 19:35"), ("ten minutes past four", "2026-12-29 16:10"), ("six oh five pm", "2026-12-29 18:05"),
        ("at seven forty five a.m.", "2026-12-30 07:45"), ("17:45", "2026-12-29 17:45"), ("5.30 p.m.", "2026-12-29 17:30"), ("5pm", "2026-12-29 17:00"), ("at 1745", "2026-12-29 17:45"),
        ("at noon", "2026-12-30 12:00"), ("twelve noon tomorrow", "2026-12-30 12:00"), ("at midnight", "2026-12-30 00:00"), ("ten to midnight", "2026-12-29 23:50"), ("at midnight tonight", "2026-12-30 00:00"),
        ("tonight at one", "2026-12-30 01:00"), ("tonight at twelve", "2026-12-30 00:00"), ("eight o'clock this evening", "2026-12-29 20:00"), ("quarter to one", "2026-12-30 12:45"),
    ])
    func aTimeOfDayIsReadFromWords(_ words: String, _ expected: String) { #expect(Self.timing(words) == expected) }

    @Test(arguments: [
        ("in twenty minutes", "2026-12-29 14:40"), ("after ten minutes", "2026-12-29 14:30"), ("in half an hour", "2026-12-29 14:50"), ("in three quarters of an hour", "2026-12-29 15:05"), ("in an hour and a half", "2026-12-29 15:50"),
        ("in two and a half hours", "2026-12-29 16:50"), ("in a couple of hours", "2026-12-29 16:20"), ("in 1.5 hours", "2026-12-29 15:50"), ("in two hours and ten minutes", "2026-12-29 16:30"),
        ("ninety minutes from now", "2026-12-29 15:50"), ("in an hour's time", "2026-12-29 15:20"), ("eight hours", "2026-12-29 22:20"), ("half an hour", "2026-12-29 14:50"), ("in two days at nine in the morning", "2026-12-31 09:00"), ("in a week at 15:00", "2027-01-05 15:00"),
    ])
    func aTimeFromNowIsCounted(_ words: String, _ expected: String) { #expect(Self.timing(words) == expected) }

    @Test(arguments: [
        ("tomorrow at quarter past two in the afternoon", "2026-12-30 14:15"), ("the day after tomorrow at 8 am", "2026-12-31 08:00"), ("on Thursday at eight in the morning", "2026-12-31 08:00"),
        ("on the second of February at ten in the morning", "2027-02-02 10:00"), ("March 3rd at 9pm", "2027-03-03 21:00"), ("3 March 2028 at noon", "2028-03-03 12:00"), ("on the twenty-first at 9 am", "2027-01-21 09:00"),
        ("next Monday at 9 am", "2027-01-04 09:00"), ("next week on Thursday at 9 am", "2027-01-07 09:00"), ("Thursday the 31st at 9 am", "2026-12-31 09:00"), ("on Christmas Day at 9 am", "2027-12-25 09:00"), ("Halloween at 6 pm", "2027-10-31 18:00"), ("Valentine’s Day at noon", "2027-02-14 12:00"),
        ("at nine … tomorrow morning", "2026-12-30 09:00"), ("today at four", "2026-12-29 16:00"), ("today at nine", "2026-12-29 21:00"),
        ("on the last day of the month at 9 am", "2026-12-31 09:00"), ("on the last day of February at 9 am", "2027-02-28 09:00"), ("on the last day of the year at 11 pm", "2026-12-31 23:00"), ("the last day of next month at 9 am", "2027-01-31 09:00"),
        ("on the third of next month at noon", "2027-01-03 12:00"), ("on the 5th of May next year at 9 am", "2027-05-05 09:00"), ("later today at 5", "2026-12-29 17:00"), ("at nine on the dot tomorrow morning", "2026-12-30 09:00"), ("five-ish today", "2026-12-29 17:00"),
    ])
    func aDayIsReadFromWords(_ words: String, _ expected: String) { #expect(Self.timing(words) == expected) }

    @Test(arguments: [
        ("every day at 9 am", "2026-12-30 09:00 every day"), ("each evening at nine", "2026-12-29 21:00 every day"), ("daily at 17:00", "2026-12-29 17:00 every day"), ("every night at twelve", "2026-12-30 00:00 every day"),
        ("every weekday at 7 in the morning", "2026-12-30 07:00 every weekday"), ("Monday to Friday at 7 am", "2026-12-30 07:00 every weekday"), ("on Tuesdays and Fridays at six in the evening", "2026-12-29 18:00 every tuesday and friday"),
        ("every Sunday at 9 am", "2027-01-03 09:00 every sunday"), ("nine every Monday morning", "2027-01-04 09:00 every monday"), ("weekends at 10 am", "2027-01-02 10:00 every saturday and sunday"),
        ("once a year, on the ninth of May at 10 am", "2027-05-09 10:00 every year on 9 may"), ("on the first of every month at 8 am", "2027-01-01 08:00 every month on the 1st"), ("every 3rd of March at noon", "2027-03-03 12:00 every year on 3 march"),
        ("every Friday night at eleven", "2027-01-01 23:00 every friday"), ("weekday mornings at 8", "2026-12-30 08:00 every weekday"),
        ("on working days at 7 am", "2026-12-30 07:00 every weekday"), ("each work day at noon", "2026-12-30 12:00 every weekday"), ("during the week at 8 am", "2026-12-30 08:00 every weekday"), ("every weeknight at ten", "2026-12-29 22:00 every weekday"),
        ("from now on at 9 pm", "2026-12-29 21:00 every day"), ("from now on, Mondays at 9 am", "2027-01-04 09:00 every monday"), ("from now on every weekday at 9 am", "2026-12-30 09:00 every weekday"),
        ("on the last day of every month at 6 pm", "2026-12-31 18:00 every month on the last day"), ("every month on the last day at 6 pm", "2026-12-31 18:00 every month on the last day"), ("on the last day of every year at noon", "2026-12-31 12:00 every year on 31 december"),
    ])
    func howOftenIsReadFromWords(_ words: String, _ expected: String) { #expect(Self.timing(words) == expected) }

    @Test(arguments: [
        "", "tomorrow", "in the morning", "every day", "on Friday", "every two hours at nine", "every other Tuesday at 9 am", "the first Monday of the month at 9 am", "every day at 9 am except Sunday", "twice a day at 9 am",
        "at eight and at nine", "every second day at 9 am", "every day at 9 am until Friday", "Tuesday and Friday at 9 am", "next Friday at 9 am", "tomorrow at midnight", "Friday the 31st at 9 am", "around lunch", "after work",
        "every three weeks at 9 am", "next month at 9 am", "this time next week", "for two hours", "from ten to eleven", "at 25:00", "on the 32nd at 9 am", "17:00 in the morning", "a week on Friday at 9 am", "every month on Monday at 9 am",
    ])
    func whatCannotBeReadOrKeptIsAsked(_ words: String) { #expect(Self.timing(words) == "asks") }

    @Test(arguments: [
        ("at six", .am, "2026-12-30 06:00"), ("at six", .pm, "2026-12-29 18:00"), ("at six in the evening", .am, "2026-12-29 18:00"), ("17:00", .am, "2026-12-29 17:00"), ("every Friday at eight", .pm, "2027-01-01 20:00 every friday"),
        ("at twelve", .am, "2026-12-30 00:00"), ("at twelve", .pm, "2026-12-30 12:00"), ("today at five", .am, "asks"),
    ] as [(String, HalfOfTheDay.Half, String)])
    func anOpenHourTakesTheHalfItIsGiven(_ words: String, _ half: HalfOfTheDay.Half, _ expected: String) { #expect(Self.timing(words, in: half) == expected) }

    @Test func aChangeKeepsWhatIsNotSaid() {
        let vitamins = Timing(from: Self.moment("2026-12-29 08:00"), .weekly, on: [.tue, .thu], calendar: Self.calendar), call = Timing(from: Self.moment("2026-12-29 17:00"), calendar: Self.calendar)
        #expect(Self.timing("at nine", in: .am, changing: vitamins) == "2026-12-31 09:00 every tuesday and thursday")
        #expect(Self.timing("to nine", changing: call) == "2026-12-29 21:00")
        #expect(Self.timing("tomorrow", changing: call) == "2026-12-30 17:00")
        #expect(Self.timing("an hour later", changing: call) == "2026-12-29 18:00")
        #expect(Self.timing("back by half an hour", changing: vitamins) == "2026-12-31 08:30 every tuesday and thursday")
        #expect(Self.timing("fifteen minutes earlier", changing: call) == "2026-12-29 16:45")
        #expect(Self.timing("every day", changing: vitamins) == "2026-12-30 08:00 every day")
        #expect(Self.timing("a day later", changing: vitamins) == "asks")
    }
}
