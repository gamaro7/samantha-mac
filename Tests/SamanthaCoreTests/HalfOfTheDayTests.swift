import Foundation
import Testing
@testable import SamanthaCore

@Suite struct HalfOfTheDayTests {
    private static let calendar = Calendar(identifier: .gregorian)
    private static let now = LocalTime.span(from: "2026-12-29 21:15", to: "2099-01-01", calendar: calendar)!.lowerBound

    private func question(_ words: String, _ said: String, about: String = "", talk: [String] = []) throws -> HalfOfTheDay {
        try #require(try TimeReading(.init(words: words), said: said, at: Self.now, calendar: Self.calendar).halfOfTheDay(said: said, about: about, talk: talk))
    }

    @Test func anHourAloneIsAskedWithTheNextTimeFirst() throws {
        let asked = try question("at twelve", "Remind me at twelve to go to bed", talk: ["They: “I’m so tired”"])
        #expect(asked.text.hasPrefix("""
            It is Tuesday 2026-12-29 21:15, in the evening.
            Said just before:
            They: “I’m so tired”
            They said: “Remind me at twelve to go to bed”
            It can mean:
            - 00:00, tomorrow in the night, the next time the clock shows it
            - 12:00, tomorrow in the afternoon
            """))
        #expect(asked.instructions.contains("An hour alone mostly means the next time"))
    }

    @Test func anHourWithADayOrARepeatHasNoNextTime() throws {
        for (words, said, times) in [
            ("On Friday at seven", "On Friday at seven remind me of the table", ["- 07:00, Friday in the morning", "- 19:00, Friday in the evening"]),
            ("every weekday at seven", "Every weekday at seven remind me to make lunch", ["- 07:00, tomorrow in the morning, every weekday", "- 19:00, tomorrow in the evening, every weekday"]),
        ] {
            let asked = try question(words, said, about: "It is about “Call Amy”.")
            #expect(!asked.instructions.contains("the next time") && asked.text.contains("It is about “Call Amy”.\nIt can mean:\n\(times.joined(separator: "\n"))\n\nReply"), "\(asked.text)")
        }
    }

    @Test(arguments: [
        ([95, 95], nil), ([95, 90, 97], .am), ([5, 0, 10], .pm), ([60, 64, 90], .am), ([55, 60, 70], nil), ([95, 95, 10], nil), ([50, 50, 50], nil),
        ([95, 95, 10, 95, 95, 95], .am), ([95, 5, 5, 5, 5, 5], .pm), ([95, 95, 10, 10, 95, 95], nil), ([95, 95, 10, 95], .am), ([95, 10, 10, 95], nil),
    ] as [([Int], HalfOfTheDay.Half?)])
    func threeThatAgreeSettleItOrAllButOneOfMore(_ shares: [Int], _ half: HalfOfTheDay.Half?) throws {
        var asked = try question("at twelve", "Remind me at twelve to go to bed")
        for share in shares { asked.count("00:00: \(share)\n12:00: \(100 - share)") }
        #expect(asked.meant == half && asked.isAnswered)
    }

    @Test(arguments: [("why: bed\n0:00: about 90 of 100\n12:00: 10", true), ("**12:00**: 10\n**00:00**: 90", true), ("00:00: 95\n12:00: 95", false), ("midnight", false), ("", false), ("12:00: 5", false)])
    func onlyAnAnswerThatAddsUpCounts(_ answer: String, _ counts: Bool) throws {
        var asked = try question("at twelve", "Remind me at twelve to go to bed")
        for _ in 0..<HalfOfTheDay.answers { asked.count(answer) }
        #expect(asked.isAnswered == counts && asked.meant == (counts ? .am : nil))
    }
}
