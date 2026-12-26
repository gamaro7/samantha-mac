import Testing

@testable import SamanthaCore

struct PictureReadingTests {
    private static let page = (1...60).map { "Line \($0) of the scanned letter" }

    private func screen(_ page: [String], from top: Double, height: Double = 600, head: [String] = [], foot: [String] = [], beside: [String] = []) -> [PictureLine] {
        let start = Double(head.count) * 30, end = height - Double(foot.count) * 30
        let shown = page.enumerated().map { PictureLine($0.element, top: Double($0.offset) * 30 - top + start, height: 20) }.filter { $0.top > start - 20 && $0.top < end }
        func fixed(_ lines: [String], from place: Double) -> [PictureLine] { lines.enumerated().map { PictureLine($0.element, top: Double($0.offset) * 30 + place, height: 20) } }
        let clean = shown.map { $0.top < start || $0.top + 20 > end ? PictureLine("~" + $0.text.dropFirst(3), top: $0.top, height: 20) : $0 }
        return (fixed(head, from: 0) + clean + fixed(foot, from: end) + fixed(beside, from: 0)).sorted { $0.top < $1.top }
    }

    private func readAll(_ page: [String], step: Double, height: Double = 600, head: [String] = [], foot: [String] = [], beside: [String] = []) -> PictureReading {
        var reading = PictureReading(), top = 0.0
        let end = max(0, Double((page.count + head.count + foot.count) * 30) - height)
        while reading.add(screen(page, from: top, height: height, head: head, foot: foot, beside: beside), scrolled: step) { top = min(top + step, end) }
        reading.end()
        return reading
    }

    @Test(arguments: [90, 260, 410, 420, 431, 443, 505])
    func everyLineComesOnce(step: Double) {
        #expect(readAll(Self.page, step: step).lines == Self.page)
    }

    @Test(arguments: [260, 377, 400])
    func barsThatStayAreReadOnce(step: Double) {
        #expect(readAll(Self.page, step: step, head: ["Letters", "Page 1 of 1"], foot: ["Accept cookies"]).lines == ["Letters", "Page 1 of 1"] + Self.page + ["Accept cookies"])
    }

    @Test func aColumnThatStaysIsReadOnce() {
        let lines = readAll(Self.page, step: 415, beside: ["Inbox", "Sent", "Drafts"]).lines
        #expect(lines.filter(Self.page.contains) == Self.page)
        #expect(lines.count == Self.page.count + 3)
    }

    @Test func wordsThatComeBackAreKept() {
        let page = (1...40).flatMap { ["Shoe \($0)", "Buy now"] }
        #expect(readAll(page, step: 420).lines == page)
    }

    @Test func aPageThatFitsIsReadOnce() {
        let reading = readAll(["Closed", "Back at noon"], step: 420)
        #expect(reading.lines == ["Closed", "Back at noon"])
        #expect(reading.distance == 0)
    }

    @Test func itKnowsHowFarItWent() {
        #expect(readAll(Self.page, step: 420).distance == 1_200)
    }

    private func read(_ screens: [[PictureLine]]) -> (lines: [String], areNew: [Bool]) {
        var reading = PictureReading()
        let areNew = screens.map { reading.add($0, scrolled: 420) }
        reading.end()
        return (reading.lines, areNew)
    }

    @Test func aLineReadDifferentlyDoesNotStopIt() {
        let second = screen(Self.page, from: 420).map { $0.text.hasPrefix("Line 16 ") ? PictureLine("Lino 16 of the scanned letter", top: $0.top, height: 20) : $0 }
        let read = read([screen(Self.page, from: 0), second])
        #expect(read.areNew == [true, true])
        #expect(read.lines == Array(Self.page.prefix(34)))
    }

    @Test func aScreenWithNothingInCommonIsAllNew() {
        let first = screen(["First sheet"], from: 0), second = screen(["Second sheet", "Signed by Amy"], from: 0), read = read([first, first, second])
        #expect(read.areNew == [true, false, true])
        #expect(read.lines == ["First sheet", "Second sheet", "Signed by Amy"])
    }

    @Test func aWindowWithoutWordsGivesNone() {
        var reading = PictureReading()
        let hasWords = reading.add([])
        #expect(!hasWords && reading.lines.isEmpty)
    }

    @Test(arguments: [0, 19, 68, 300]) func aLongDrawingIsReadInPartsAndPutBackWhereItWas(short: Double) async throws {
        let page = (1...900).map { "Row \($0) of a long drawn letter" }
        var reading = PictureReading(), top = 0.0, parts: [[String]] = [], missing = short
        repeat {
            reading = try await .pass(reading, height: 600) { screen(page, from: top) } scroll: { distance in
                top = min(max(0, top + distance + (distance < 0 ? missing : 0)), Double(page.count * 30) - 600)
                if distance < 0 { missing = 0 }
            }
            parts.append(reading.lines)
            #expect(reading.isWhole || parts.last!.reduce(0) { $0 + $1.count + 1 } >= ScreenTree.partLength)
        } while !reading.isWhole && parts.count < 9
        #expect(parts.count == 2 && parts.flatMap(\.self) == page && top <= 4, "Also when a browser leaves out some of the long way back")
        #expect(reading.told(as: 2).hasPrefix("Part 2 was read from the picture too, from where part 1 ended down to the end."))
    }
}
