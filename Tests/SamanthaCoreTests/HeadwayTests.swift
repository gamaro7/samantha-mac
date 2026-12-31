import Testing

@testable import SamanthaCore

@Suite struct HeadwayTests {
    private typealias Round = (texts: Set<Int>, step: Action)

    private static func page(_ number: Int, _ count: Int = 40) -> Set<Int> { Set((0..<count).map { number * 1_000 + $0 }) }
    private static func press(_ number: Int) -> Action { .press(control: number) }

    private static func ended(_ rounds: [Round]) -> (told: Int?, stuck: Int?) {
        var headway = Headway(), told: Int?
        for (index, round) in rounds.enumerated() {
            headway.came(to: round.texts, after: [round.step])
            if headway.isTimeToTell(), told == nil { told = index + 1 }
            if headway.isStuck { return (told, index + 1) }
        }
        return (told, nil)
    }

    private static let jobs: [(String, [Round])] = [
        ("100 mails deleted one by one", (0..<100).map { left in (page(1).union((left..<100).prefix(30).map { 90_000 + $0 }), press(4)) }),
        ("50 files deleted, each with a yes", (0..<100).map { step in (page(1).union((step / 2..<50).map { 90_000 + $0 }).union(step % 2 == 1 ? page(2, 4) : []), press(step % 2 == 0 ? 4 : 2)) }),
        ("80 pages", (0..<80).map { (page($0 + 1), press(7)) }),
        ("40 boxes that look alike", (0..<40).map { (page(1), press(10 + $0)) }),
        ("30 mails, and back to the list each time", (0..<60).map { $0 % 2 == 0 ? (page(1), press(20 + $0 / 2)) : (page(2 + $0), .key(KeyCombo([.cmd], "["))) }),
        ("18 months on in a calendar", (0..<18).map { (page(1).union([90_000 + $0]), press(20)) }),
        ("40 waits for an export", (0..<40).map { _ in (page(1), .wait(milliseconds: 10)) }),
    ]

    @Test(arguments: jobs.indices) func aLongJobGoesOnAsLongAsItGetsSomewhere(_ job: Int) {
        let (name, rounds) = Self.jobs[job], end = Self.ended(rounds)
        #expect(end.told == nil && end.stuck == nil, "\(name)")
    }

    private static let circles: [(String, [Round])] = [
        ("to and fro between two pages", (0..<200).map { (page(1 + $0 % 2), press(3 + $0 % 2)) }),
        ("the same beside a countdown", (0..<200).map { (page(1 + $0 % 2).union([90_000 + $0]), press(3 + $0 % 2)) }),
        ("three pages round and round", (0..<200).map { (page(1 + $0 % 3), press(3 + $0 % 3)) }),
        ("on and off", (0..<200).map { (page(1).union([90_000 + $0 % 2]), press(3)) }),
    ]

    @Test(arguments: circles.indices) func goingRoundInCirclesIsToldFirstAndEndsLater(_ circle: Int) throws {
        let (name, rounds) = Self.circles[circle], end = Self.ended(rounds)
        let (told, stuck) = (try #require(end.told, "\(name)"), try #require(end.stuck, "\(name)"))
        #expect(told < stuck && stuck <= 25, "\(name): \(told), \(stuck)")
    }

    @Test func aDeadButtonBesideACountdownIsNoticedToo() throws {
        let stuck = try #require(Self.ended((0..<200).map { (Self.page(1).union([90_000 + $0]), Self.press(3)) }).stuck)
        #expect(stuck > 40, "A plus button looks the same, so it gets much longer")
    }

    @Test func anythingNewStartsTheCountAgain() {
        for isRead in [true, false] {
            var headway = Headway()
            for round in 0..<18 { headway.came(to: Self.page(1 + round % 2), after: [Self.press(3 + round % 2)]) }
            let told = (headway.isTimeToTell(), headway.isTimeToTell())
            #expect(told == (true, false) && !headway.isStuck, "She's told once")
            if isRead { headway.got("The office opens at nine") }
            let isAhead = headway.came(to: Self.page(isRead ? 1 : 9), after: [Self.press(3)])
            #expect(isAhead && !headway.isInCircles)
        }
    }

    @Test func aDrawnPageIsComparedByItsPicture() {
        func stuck(_ shade: (Int) -> UInt8) -> Bool {
            var headway = Headway()
            for round in 0..<40 { headway.came(to: [], seeing: Array(repeating: shade(round), count: 100), after: [Self.press(3)]) }
            return headway.isStuck
        }
        #expect(stuck { _ in 90 } && !stuck { UInt8($0 * 6) })
    }
}
