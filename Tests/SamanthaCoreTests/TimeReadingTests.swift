import Foundation
import Testing

@testable import SamanthaCore

@Suite struct TimeReadingTests {
    private static let calendar = { var it = Calendar(identifier: .gregorian); it.timeZone = .gmt; return it }()
    private static let now = LocalTime.span(from: "2026-12-29 14:20", to: "2099-01-01", calendar: calendar)!.lowerBound

    private func reading(_ words: String, _ said: String) throws -> TimeReading { try TimeReading(.init(words: words), said: said, at: Self.now, calendar: Self.calendar) }

    private func shown(_ choice: TimeReading.Choice) -> String { "\(LocalTime.short(choice.first, calendar: Self.calendar)) \(choice.timing.repeats)" }

    @Test func anHourWithoutAHalfCanBeEither() throws {
        #expect(try reading("at nine", "Remind me at nine to phone the garage").choices.map(shown) == ["2026-12-30 09:00 once", "2026-12-29 21:00 once"])
        #expect(try reading("at nine tonight", "Remind me at nine tonight to phone the garage").choices.map(shown) == ["2026-12-29 21:00 once"])
    }

    @Test(arguments: [
        ("at 4 p.m.", "Tuesday, 4 p.m., remind me to feed the hens"), ("at 4pm", "4 p.m. today, remind me to feed the hens"), ("7 o'clock tonight", "Tonight at seven o'clock remind me to feed the hens"),
    ])
    func smallWordsAndWaysOfWritingDoNotMatter(_ words: String, _ said: String) throws { #expect(try !reading(words, said).choices.isEmpty) }

    @Test(arguments: [("at five", "Remind me to call Amy"), ("", "Remind me at five to call Amy"), ("tomorrow at five", "Remind me at five to call Amy"), ("two hours", "Remind me to rest for two hours")])
    func wordsTheyDidNotSayOrThatSayNoTimeAreRefused(_ words: String, _ said: String) { #expect(throws: Problem.self) { try reading(words, said) } }

    @Test(arguments: [("Remind me at seven to feed the hens", "at seven"), ("so 17:55 is when you should remind me", "17:55"), ("Alarm, ten past three", "ten past three"), ("Six hours, then tell me to stop", "six hours"), ("Every Monday remind me at noon to feed the two hens", "every monday … at noon"), ("Tomorrow remind me at noon to feed the hens", "tomorrow … at noon")])
    func onlyTheTimeInALongerQuoteCounts(_ said: String, _ expected: String) throws { #expect(try reading(said, said).choices[0].words == expected) }

    @Test(arguments: [
        ("at five before the sun comes up", "Remind me at five to feed the hens before the sun comes up"), ("at five … sun comes up", "Remind me at five to feed the hens before the sun comes up"),
        ("at five", "Remind me at five to put sun cream on the boys"), ("at five", "Remind me at five to book the table where we sat"), ("at five", "Remind me at five to ring the couple who wed in May"),
    ])
    func aWordThatIsAlsoAShortDayIsNoDay(_ words: String, _ said: String) throws {
        let reading = try reading(words, said)
        #expect(reading.choices.map(shown) == ["2026-12-30 05:00 once", "2026-12-29 17:00 once"])
        #expect(!reading.written(for: "Feed the hens", .remind).contains("sunday") && !reading.written(for: "Feed the hens", .remind).contains("saturday") && !reading.written(for: "Feed the hens", .remind).contains("wednesday"))
    }

    @Test(arguments: [
        ("on sun at 9 am", "Call mum on sun at 9 am", "2027-01-03 09:00 once"), ("sat 5pm", "call mum sat 5pm", "2027-01-02 17:00 once"), ("every wed at 7 am", "bins every wed at 7 am", "2026-12-30 07:00 weekly"),
        ("mon-fri 7am", "wake me mon-fri 7am", "2026-12-30 07:00 weekdays"), ("tues morning at 8", "tues morning at 8 remind me to call mum", "2027-01-05 08:00 once"), ("wed-fri at 7 am", "wake me wed-fri at 7 am", "2026-12-30 07:00 weekly"),
    ])
    func shortDaysAreDays(_ words: String, _ said: String, _ expected: String) throws { #expect(try reading(words, said).choices.map(shown).contains(expected)) }

    @Test func aRepeatOfTheThingItselfIsRefusedAlone() { #expect(throws: Problem.self) { try reading("every day", "Remind me at four to take out the washing that runs every day") } }

    @Test func aLengthOfTimeAloneIsFromNow() throws { #expect(try reading("Six hours", "Six hours, then tell me to stop").choices.map(shown) == ["2026-12-29 20:20 once"]) }

    @Test(arguments: [
        ("Remind me at four to take out the washing that runs every day", "every day at four", Timing.Repeat.once), ("Remind me at four to take out the washing that runs every day", "at four … every day", .once),
        ("Remind me at nine to take that pill every day", "every day at nine", .daily), ("Remind me at nine to take my tablets every day", "at nine every day", .daily), ("Remind me at 7 that the bins go out every Monday", "at 7 every Monday", .once),
        ("Every day at nine remind me to take the pills that Amy bought", "Every day at nine", .daily), ("On Mondays, remind me at 6 pm to feed the dog", "On Mondays … at 6 pm", .weekly),
    ])
    func aRepeatInsideAClauseBelongsToWhatItIsAbout(_ said: String, _ words: String, _ repeats: Timing.Repeat) throws { #expect(try reading(words, said).choices[0].timing.repeats == repeats) }

    @Test func aDayFromAnotherPlaceCanBeLeftOut() throws {
        let reading = try reading("on Friday … at seven tonight", "The fair is on Friday, so at seven tonight remind me to wash the car")
        #expect(reading.choices.map(shown).contains("2026-12-29 19:00 once"))
    }

    private func first(_ words: String, _ said: String, event: String = "", date: String = "", time: String = "", _ repeats: Timing.Repeat? = nil, changing old: Timing? = nil) -> String {
        do {
            return shown(try TimeReading(.init(words: words, event: event, date: date, time: time, repeats: repeats), said: said, changing: old, at: Self.now, calendar: Self.calendar).choices[0])
        } catch { return "asks" }
    }

    @Test(arguments: [
        ("ten minutes before that", "The bus leaves at 4:20 pm. Tell me ten minutes before that", "2026-12-29 16:10 once"), ("half an hour before the concert", "The concert is tonight at nine, tell me half an hour before the concert", "2026-12-29 20:30 once"),
        ("the evening before at 7", "Our trip starts on Saturday, remind me the evening before at 7 to pack", "2027-01-01 19:00 once"), ("two hours after that", "Lunch is at 3 pm, two hours after that remind me to walk the dog", "2026-12-29 17:00 once"),
        ("The bus leaves at 4:20 pm. Tell me ten minutes before that", "The bus leaves at 4:20 pm. Tell me ten minutes before that", "2026-12-29 16:10 once"), ("an hour before", "Choir is every Thursday at 8 pm, remind me an hour before", "2026-12-31 19:00 weekly"),
        ("a day before Friday at 10 am", "Tell me a day before Friday at 10 am", "2026-12-31 10:00 once"), ("two hours before my flight", "Remind me two hours before my flight", "asks"),
    ])
    func aTimeCanCountFromAnotherOneTheyNamed(_ words: String, _ said: String, _ expected: String) { #expect(first(words, said) == expected) }

    @Test(arguments: [
        ("two hours before my flight", "2026-12-30 18:25", "2026-12-30 16:25 once"), ("the evening before my flight at 8", "2027-01-05 06:10", "2027-01-04 20:00 once"), ("at sunset", "2026-12-29 17:31", "2026-12-29 17:31 once"),
        ("when the shop opens", "2026-12-30 09:00", "2026-12-30 09:00 once"), ("every day at sunset", "2026-12-29 17:31", "2026-12-29 17:31 daily"), ("an hour before my flight", "2026-12-29 14:40", "asks"), ("at sunset", "today", "asks"),
        ("at 6 pm on Diwali", "2027-10-29 00:00", "2027-10-29 18:00 once"), ("at 6 pm", "2027-10-29 00:00", "2026-12-29 18:00 once"),
    ])
    func aTimeCanCountFromSomethingSheLookedUp(_ words: String, _ event: String, _ expected: String) { #expect(first(words, "Remind me \(words) to call Amy", event: event) == expected) }

    @Test func otherNumbersAndTimesInACopiedSentenceDoNotMatter() throws {
        #expect(first("At 9 pm play the 1905 waltz", "At 9 pm play the 1905 waltz", date: "2026-12-29", time: "21:00", .once) == "2026-12-29 21:00 once")
        let said = "On Friday at noon remind me to send my weekly report", asked = Timing.Asked(words: said, date: "2027-01-01", time: "12:00", repeats: .once)
        #expect(try TimeReading(asked, said: said, at: Self.now, calendar: Self.calendar).chosen(asked).timing.repeats == .once)
        #expect(first("at 8 am every day, not at 9", "Wake me at 8 am every day, not at 9", date: "2026-12-30", time: "08:00", .daily) == "2026-12-30 08:00 daily")
    }

    private static let daily = Timing(from: LocalTime.span(from: "2026-12-30 08:15", to: "2099-01-01", calendar: calendar)!.lowerBound, .daily, calendar: calendar)
    private static let once = Timing(from: LocalTime.span(from: "2026-12-29 17:00", to: "2099-01-01", calendar: calendar)!.lowerBound, calendar: calendar)

    @Test(arguments: [
        ("Make it an hour later", daily, "2026-12-30 09:15 daily"), ("Can it come a quarter of an hour earlier from now on", daily, "2026-12-30 08:00 daily"), ("Move that to tomorrow, same time", once, "2026-12-30 17:00 once"),
        ("ten minutes before nine", daily, "2026-12-30 08:50 daily"), ("on weekdays only", daily, "2026-12-30 08:15 weekdays"),
    ])
    func aChangeKeepsWhatTheyDoNotMention(_ said: String, _ old: Timing, _ expected: String) { #expect(first(said, said, changing: old) == expected) }

    @Test func aChangeNeedsOnlyWhatChanges() throws {
        let reading = try TimeReading(.init(words: "every weekday"), said: "Make it every weekday", changing: Self.daily, at: Self.now, calendar: Self.calendar)
        #expect(try reading.chosen(.init(words: "every weekday", repeats: .weekdays)).timing.clock == "08:15")
        #expect(throws: Problem.self) { try reading.chosen(.init(words: "every weekday", time: "09:15", repeats: .weekdays)) }
    }

    @Test(arguments: [
        ("on Good Friday at 11 am", "2027-03-26 00:00", "2027-03-26 11:00 once"), ("Easter Sunday at 9 am", "2027-03-28 00:00", "2027-03-28 09:00 once"), ("Black Friday at noon", "2027-11-26 00:00", "2027-11-26 12:00 once"),
        ("before the match on Friday at 5 pm", "2027-01-05 18:30", "2027-01-01 17:00 once"),
    ])
    func aWeekdayCanBeADayWithAName(_ words: String, _ event: String, _ expected: String) { #expect(first(words, "Remind me \(words) to call Amy", event: event) == expected) }

    @Test(arguments: [
        ("On Good Friday at 11 am", "2027-03-26", "11:00", true), ("every Diwali at 6 pm", "2027-10-29", "18:00", true), ("Canada Day at 9 am", "2027-07-01", "09:00", true),
        ("on my birthday at 9 am", "2027-05-03", "09:00", true), ("next payday at noon", "2027-01-25", "12:00", true), ("on the bank holiday at noon", "2027-05-03", "12:00", true),
        ("me next Friday at 11 am", "2027-03-26", "11:00", false), ("at 6 pm to call Amy", "2027-03-26", "18:00", false), ("every Friday at 6 pm", "2027-03-26", "18:00", false), ("every other Tuesday at 6 pm", "2027-01-05", "18:00", false),
    ])
    func sheHearsHowADayWithANameIsGivenEachTime(_ words: String, _ date: String, _ time: String, _ isTold: Bool) throws {
        let said = "Remind \(words.hasPrefix("me ") ? "" : words.hasPrefix("Canada") ? "me on " : "me ")\(words)\(words.hasSuffix("Amy") ? "" : " to call Amy")", asked = Timing.Asked(words: words, date: date, time: time, repeats: .monthly)
        let reading = try TimeReading(asked, said: said, at: Self.now, calendar: Self.calendar), hint = "call it again with the same words and give when that is as event"
        #expect(reading.written(for: "Call Amy", .remind).contains(hint) == isTold)
        do throws(Problem) { _ = try reading.chosen(asked); Issue.record("Kept") } catch { #expect(error.text.contains(hint) == isTold) }
        let fitting = try TimeReading(.init(words: words, date: String(shown(reading.choices[0]).prefix(10)), time: time, repeats: reading.choices[0].timing.repeats), said: said, at: Self.now, calendar: Self.calendar)
        #expect(!fitting.written(for: "Call Amy", .remind).contains(hint), "What she gave fits already")
    }

    @Test func otherWordsAboutTimeAreNamed() throws {
        let written = try reading("at seven tonight", "The fair is on Friday, so at seven tonight remind me to wash the car").written(for: "Wash the car", .remind)
        #expect(written.contains("They also said “on friday”"))
        #expect(try !reading("at seven tonight", "At seven tonight remind me to wash the two cars").written(for: "Wash the two cars", .remind).contains("They also said"))
        #expect(written.contains("only told you") && written.range(of: "only told you")!.lowerBound < written.range(of: "Then call it again")!.lowerBound)
        #expect(try !reading("at seven tonight", "Move the car wash to seven tonight").written(for: "Wash the car", nil).contains("only told you"))
    }

    @Test func severalDaysAreOneEntry() throws {
        #expect(try reading("On Mondays and Thursdays at 6 p.m.", "On Mondays and Thursdays at 6 p.m. remind me to stretch").written(for: "Stretch", .remind).contains("repeat weekly: Thursday in the evening, every Monday and Thursday"))
    }

    @Test func onlyWhatTheWordsMeanIsChosen() throws {
        let reading = try reading("at nine", "Remind me at nine to phone the garage")
        #expect(try LocalTime.short(#require(reading.chosen(.init(words: "at nine", date: "2026-12-30", time: "09:00", repeats: .once)).timing.next(after: Self.now, calendar: Self.calendar)), calendar: Self.calendar) == "2026-12-30 09:00")
        for wrong in [Timing.Asked(words: "at nine", date: "2026-12-30", time: "21:00", repeats: .once), .init(words: "at nine", date: "2026-12-30", time: "09:00", repeats: .daily), .init(words: "at nine", date: "", time: "09:00", repeats: .once)] {
            #expect(throws: Problem.self) { try reading.chosen(wrong) }
        }
    }

    @Test func theHalfThatIsMeantIsTheOnlyOneLeft() throws {
        let reading = try reading("at nine", "Remind me at nine to phone the garage")
        func kept(_ date: String, _ time: String, in reading: TimeReading) -> String? { try? reading.chosen(.init(words: "at nine", date: date, time: time, repeats: .once)).timing.clock }
        let evening = reading.taking(.pm), written = evening.written(for: "Phone the garage", .remind)
        #expect(kept("2026-12-29", "21:00", in: evening) == "21:00" && kept("2026-12-30", "09:00", in: evening) == nil && kept("2026-12-30", "09:00", in: reading.taking(.am)) == "09:00")
        #expect(written.contains("- when “at nine”, date 2026-12-29, time 21:00, repeat once: today in the evening\nThey named an hour without its half of the day. This is the half they mean") && !written.contains("09:00"))
        #expect(evening.halfOfTheDay(said: "", about: "", talk: []) == nil && reading.isUnclear.text.contains("9 in the morning or 9 in the evening"))
        #expect(try self.reading("at nine tonight", "Remind me at nine tonight to phone the garage").halfOfTheDay(said: "", about: "", talk: []) == nil)
        let today = try self.reading("today at three", "Remind me today at three to phone the garage")
        #expect(today.choices.map(shown) == ["2026-12-29 15:00 once"] && today.halfOfTheDay(said: "", about: "", talk: []) == nil, "Three in the morning has passed")
    }

    @Test(arguments: [
        ("On Fridays, not on Mondays, at 6 pm remind me to swim", "2027-01-01 18:00 weekly"), ("Remind me on Thursday instead of Friday at 6 pm to swim", "2026-12-31 18:00 once"), ("At 6 pm rather than at 7 pm remind me to swim", "2026-12-29 18:00 once"),
        ("Not at 5 pm, at 6 pm remind me to swim", "2026-12-29 18:00 once"), ("Why not remind me at 6 pm to swim", "2026-12-29 18:00 once"),
    ])
    func whatTheyRuleOutDoesNotCount(_ said: String, _ expected: String) { #expect(first(said, said) == expected) }

    @Test(arguments: [
        ("every Canada Day at 6 pm", "2027-07-01 00:00", "2027-07-01 18:00"), ("every Diwali at 6 pm", "2027-10-29 00:00", "2027-10-29 18:00"), ("every Easter Sunday at 6 pm", "2027-03-28 00:00", "2027-03-28 18:00"),
        ("every payday at 6 pm", "2027-01-25 00:00", "2027-01-25 18:00"), ("two hours before every Diwali party", "2027-10-29 20:00", "2027-10-29 18:00"), ("the evening before every Canada Day at 6 pm", "2027-07-01 00:00", "2027-06-30 18:00"),
        ("every Canada Day", "2027-07-01 18:00", "2027-07-01 18:00"), ("every year on Easter Sunday at 6 pm", "2027-03-28 00:00", "2027-03-28 18:00"), ("yearly at Diwali at 6 pm", "2027-10-29 00:00", "2027-10-29 18:00"),
        ("at 6 pm on Canada Day every year", "2027-07-01 00:00", "2027-07-01 18:00"),
    ])
    func whoeverKnowsTheDayTellsWhetherItsDateChanges(_ words: String, _ event: String, _ first: String) throws {
        let said = "Remind me \(words) to call Amy", reading = try TimeReading(.init(words: words, event: event), said: said, at: Self.now, calendar: Self.calendar)
        #expect(reading.choices.map(shown) == ["\(first) yearly", "\(first) once"] && reading.choices.map(\.isOnlyTheNext) == [false, true])
        #expect(reading.written(for: "Call Amy", .remind).contains("If its date changes, like Easter"))
        let date = String(first.prefix(10)), time = String(first.suffix(5))
        for repeats in [Timing.Repeat.yearly, .once] { #expect(try reading.chosen(.init(words: words, event: event, date: date, time: time, repeats: repeats)).timing.repeats == repeats) }
    }

    @Test func aNamedDayWithAnHourAloneIsAskedAboutItsHalfToo() throws {
        let reading = try TimeReading(.init(words: "every Canada Day at five", event: "2027-07-01 00:00"), said: "Remind me every Canada Day at five to call Amy", at: Self.now, calendar: Self.calendar)
        #expect(reading.choices.count == 4 && reading.halfOfTheDay(said: "", about: "", talk: []) != nil)
        #expect(reading.taking(.pm).choices.map(shown) == ["2027-07-01 17:00 yearly", "2027-07-01 17:00 once"])
    }

    @Test func whatCannotBeKeptAsAWholeIsSaid() throws {
        let words = "every other Tuesday at 6 pm", why = "every day, every weekday", said = "Remind me \(words) to call Amy", reading = try self.reading(words, said)
        #expect(reading.written(for: "Call Amy", .remind).contains("As a whole, “\(words)” can’t be kept. ") && reading.written(for: "Call Amy", .remind).contains(why))
        #expect(try !self.reading("at 6 pm", said).written(for: "Call Amy", .remind).contains("As a whole"))
    }

    @Test func onlyRuledOutWordsAreRefused() {
        #expect(throws: Problem("Not kept. That is when they don’t want it. Copy into when their words that say when they do.")) { try reading("every Friday", "Not every Friday, remind me on Thursdays at 6 pm") }
    }

    @Test(arguments: [
        ("an hour", "Push the call to Amy back by an hour", "2026-12-29 18:00"), ("an hour later", "Push the call to Amy back by an hour", "2026-12-29 18:00"),
        ("ten minutes", "Make it ten minutes earlier", "2026-12-29 16:50"), ("two days", "Move it back by two days", "2026-12-31 17:00"), ("in an hour", "Do it in an hour", "2026-12-29 15:20"),
    ])
    func aMoveKeepsItsDirectionWhenTheQuoteLeavesItOut(_ words: String, _ said: String, _ expected: String) { #expect(first(words, said, changing: Self.five) == "\(expected) once") }

    @Test(arguments: ["at 9 am", "on January the 1st at 9 a.m.", "in ten minutes", "every Friday at 6:30 pm", "tomorrow at noon", "at 18:30", "on 2027-01-04 at 10:15"], [":", ",", "—", " - ", "...", ")", "”"])
    func whatIsWrittenAroundATimeChangesNothing(_ words: String, _ mark: String) throws {
        let plain = try reading(words, "Remind me \(words) to feed the hens").choices.map(shown)
        #expect(try reading(words, "Remind me (\(words)\(mark)feed the hens").choices.map(shown) == plain)
        #expect(try reading("“\(words)\(mark)", "\(words)\(mark)feed the hens").choices.map(shown) == plain)
    }

    @Test func aCountedTimeIsNotKeptWhenTheDateAndTimeGivenAreAnother() throws {
        let reading = try reading("in an hour", "Remind me in an hour to call Amy")
        #expect(throws: Problem.self) { try reading.chosen(.init(words: "in an hour", date: "2026-12-29", time: "18:00", repeats: .once)) }
        for time in ["15:20", "15:18"] { #expect(try shown(reading.chosen(.init(words: "in an hour", date: "2026-12-29", time: time, repeats: .once))) == "2026-12-29 15:20 once") }
        #expect(try shown(reading.chosen(.init(words: "in an hour"))) == "2026-12-29 15:20 once")
    }

    @Test(arguments: [
        ("First thing on weekdays, at half past six", "2026-12-30 06:30 weekdays"), ("First thing tomorrow, at eight", "2026-12-30 08:00 once"), ("Last thing on Sundays, at ten", "2027-01-03 22:00 weekly"),
        ("On the first at eight in the morning", "2027-01-01 08:00 once"),
    ])
    func firstThingIsThePartOfTheDayAndNoDate(_ words: String, _ expected: String) throws { #expect(try reading(words, "\(words), remind me to feed the hens").choices.map(shown) == [expected]) }

    private static let five = Timing(from: LocalTime.span(from: "2026-12-29 17:00", to: "2099-01-01", calendar: calendar)!.lowerBound, calendar: calendar)
    private static let friday = Timing(from: LocalTime.span(from: "2027-01-01 16:00", to: "2099-01-01", calendar: calendar)!.lowerBound, .weekly, on: [.fri], calendar: calendar)

    @Test(arguments: ["every Thursday from now on, not every Friday", "every Thursday", "on Thursdays instead of Fridays from now on"])
    func aRepeatCanMoveToAnotherDay(_ words: String) { #expect(first(words, "Send it \(words == "every Thursday" ? "every Thursday from now on, not every Friday" : words)", changing: Self.friday) == "2026-12-31 16:00 weekly") }
}
