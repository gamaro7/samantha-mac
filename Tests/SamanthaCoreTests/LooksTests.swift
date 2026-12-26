import Testing

@testable import SamanthaCore

@Suite struct LooksTests {
    private var looks = Looks()
    private let down = Action.scroll(control: nil, .down, pixels: 600), up = Action.scroll(control: nil, .up, pixels: 600), read = Action.read(control: nil), find = Action.find("speed")
    private static let blank = [UInt8](repeating: 240, count: 2_560), page: Set = [1, 2, 3]

    private static func lines(from first: Int) -> Set<Int> { Set(first..<first + 10) }
    private static func picture(_ scrolled: Int) -> [UInt8] { blank.indices.map { ($0 / 64 + scrolled) % 5 == 0 ? 40 : 240 } }

    private mutating func scroll(_ places: [(at: Int, inVain: Int)]) {
        var last = 0
        looks.came(to: Self.lines(from: last), after: [])
        for (at, inVain) in places {
            looks.came(to: Self.lines(from: at), after: [at < last ? up : down])
            #expect(looks.inVain == inVain, "from \(last) to \(at)")
            last = at
        }
    }

    @Test mutating func scrollingUpAndDownTheSameAreaBringsNothingNew() {
        scroll([(8, 0), (16, 0), (8, 1), (0, 2), (8, 3), (16, 4)])
        #expect(looks.isTimeToTell && !looks.isOver && looks.tried == "scroll up 600 (2 times), scroll down 600 (2 times)")
        for at in [8, 0, 8] { looks.came(to: Self.lines(from: at), after: [up]) }
        #expect(looks.isOver)
    }

    @Test mutating func scrollingByOtherDistancesBringsNothingNewEither() {
        scroll([(9, 0), (16, 0), (7, 1), (1, 2), (12, 3), (3, 4), (14, 5), (5, 6), (11, 7)])
        #expect(looks.isOver)
    }

    @Test mutating func aLongPageMayBeScrolledToItsEndAndSomeOfTheWayBack() {
        scroll((1...20).map { ($0 * 8, 0) } + (1...6).map { (160 - $0 * 8, $0) })
        #expect(!looks.isOver)
        looks.came(to: Self.lines(from: 200), after: [down])
        #expect(looks.inVain == 0)
    }

    @Test mutating func stayingAtTheEndBringsNothingNew() {
        scroll([(8, 0), (8, 2), (8, 4), (8, 6)])
        #expect(looks.isTimeToTell && !looks.isOver)
        looks.came(to: Self.lines(from: 8), after: [down])
        #expect(looks.isOver)
    }

    @Test mutating func aPageWithoutTextIsToldApartByItsPicture() {
        looks.came(to: Self.page, seeing: Self.picture(0), after: [])
        for (scrolled, inVain) in [(1, 0), (2, 0), (2, 2), (1, 3), (0, 4), (3, 0), (3, 2)] {
            looks.came(to: Self.page, seeing: Self.picture(scrolled), after: [down])
            #expect(looks.inVain == inVain, "\(scrolled)")
        }
    }

    @Test mutating func aClockOrACursorIsNoNewPicture() {
        var later = Self.picture(0)
        for index in 60..<64 { later[index] = 120 }
        looks.came(to: Self.page, seeing: Self.picture(0), after: [])
        looks.came(to: Self.page, seeing: later, after: [.look])
        #expect(looks.inVain == 2)
    }

    @Test mutating func aNewPictureIsNoAnswerToASearch() {
        looks.came(to: Self.page, seeing: Self.picture(0), after: [])
        looks.came(to: Self.page, seeing: Self.picture(1), after: [find])
        #expect(looks.inVain == 2)
    }

    @Test mutating func onlyWordsNotGivenBeforeAreNew() {
        looks.came(to: Self.page, after: [])
        for (words, inVain) in [
            ("#4 link “Speed”", 0), ("#9 link “Speed”", 2), ("Nothing in this window matches “fast”.", 4), ("#4 link “Speed”\n#5 text “Twice as fast”", 0), ("Twice as fast", 0), ("Twice as fast", 2),
        ] {
            looks.got(words)
            looks.came(to: Self.page, after: [find])
            #expect(looks.inVain == inVain, "\(words)")
        }
    }

    @Test mutating func whatChangesSomethingStartsOver() {
        looks.came(to: Self.page, after: [])
        for _ in 0..<4 { looks.came(to: Self.page, after: [read]) }
        looks.came(to: Self.page, after: [.press(control: 1)])
        #expect(looks.inVain == 0 && looks.tried.isEmpty)
        looks.came(to: Self.page, after: [read])
        #expect(looks.inVain == 2)
    }

    @Test(arguments: [("cmd+down", 6), ("pagedown", 6), ("end", 6), ("down", 0), ("cmd+s", 0), ("space", 0)])
    mutating func keysThatOnlyScrollCountToo(_ key: String, _ inVain: Int) throws {
        let press = Action.key(try #require(KeyCombo(key)))
        looks.came(to: Self.page, seeing: Self.blank, after: [])
        for _ in 0..<3 { looks.came(to: Self.page, seeing: Self.blank, after: [press]) }
        #expect(looks.inVain == inVain)
    }

    @Test mutating func waitingForSomethingIsNotLookingInVain() {
        looks.came(to: Self.page, after: [])
        for _ in 0..<12 { looks.came(to: Self.page, after: [.wait(milliseconds: 5_000)]) }
        #expect(looks.inVain == 0)
    }
}
