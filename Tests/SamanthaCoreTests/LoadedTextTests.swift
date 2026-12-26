import CoreGraphics
import Testing

@testable import SamanthaCore

struct LoadedTextTests {
    enum Frames: CaseIterable { case visible, whole, clipped }

    struct Site {
        var rows = (1...60).map { ["Message \($0)"] }, head: [String] = [], foot: [String] = [], side: [String] = [], more = ""
        var ready = 60, batch = 0, nearby: Int?, late = 0, short = 1.0, top = 0.0, window = 0.0, frames = Frames.visible, clock = 0
        var drawn = 0..<0, waits = 0, row = 70.0, lost = 0

        static let height = 600.0

        private var end: Double { Double(ready) * row + Double(foot.count + (more.isEmpty ? 0 : 1)) * 30 }
        private var near: Range<Int> {
            guard let nearby else { return 0..<ready }
            let first = min(max(0, Int(top / row) - nearby), ready)
            return first..<max(first, min(ready, Int(((top + Self.height) / row).rounded(.up)) + nearby))
        }

        mutating func start() { drawn = near }

        mutating func scroll(_ distance: Double) {
            if lost > 0 { return lost -= 1 }
            top = min(max(0, top + distance * (distance < 0 ? short : 1)), max(0, end - Self.height))
            waits = late
        }

        mutating func see() -> ScreenTree {
            if clock > 0 { clock += 1 }
            if waits > 0 { waits -= 1 } else {
                if batch > 0, ready < rows.count, top + Self.height > end - 200 { (ready, waits) = (min(rows.count, ready + batch), late) }
                drawn = near
            }
            return tree
        }

        var tree: ScreenTree {
            let view = CGRect(x: 0, y: window, width: 1_000, height: Self.height)
            var tree = ScreenTree()
            let page = tree.add(.init("AXWebArea", title: "Messages", frame: frames == .whole ? CGRect(x: 0, y: window - top, width: 1_000, height: end) : view), to: tree.add(.init("AXWindow", frame: view)))
            func shown(_ frame: CGRect) -> CGRect { frames != .clipped ? frame : frame.intersects(view) ? frame.intersection(view) : CGRect(x: 10, y: frame.minY < view.minY ? view.minY : view.maxY - 1, width: 500, height: 1) }
            func add(_ text: String, _ place: Double) { tree.add(.init("AXStaticText", value: text, frame: shown(CGRect(x: 10, y: window + place, width: 500, height: 20))), to: tree.add(.init("AXGroup"), to: page)) }
            for (place, text) in head.enumerated() { add(text, Double(place) * 30) }
            for (place, text) in side.enumerated() { add(text, Double(place) * 200 - top) }
            if clock > 0 { add("\(clock) seconds ago", 40) }
            for index in drawn {
                let place = Double(index) * row - top
                for (line, text) in rows[index].enumerated() { add(text, place + Double(line) * 22) }
                if row > 200 { tree.add(.init("AXImage", frame: shown(CGRect(x: 10, y: window + place + 80, width: 500, height: row - 100))), to: page) }
            }
            for (place, text) in (foot + (more.isEmpty ? [] : [more])).enumerated() { add(text, Double(ready) * row - top + Double(place) * 30) }
            return tree
        }
    }

    private func readOn(_ site: inout Site) async throws -> (lines: [String], ends: [String]) {
        site.start()
        let first = site.see()
        var text = LoadedText(first, after: 1), lines = first.pageLines, ends: [String] = [], part = 2
        while !text.isOver, part < 12 {
            var told = try await text.readOn(within: .seconds(600), wait: .zero) { site.see() } scroll: { site.scroll($0) }.components(separatedBy: "\n")
            ends.append(told.removeLast())
            if !told.isEmpty { #expect(told.removeFirst() == "Page \"Messages\", part \(part)\(text.isOver ? " of \(part)" : ""):") }
            lines += told
            part += 1
        }
        return (lines, ends)
    }

    private static let end = "Nothing more loads below this. That was all its text down to the end, so what isn't in it isn't further down either."

    @Test(arguments: Frames.allCases)
    func aPageThatIsAllThereSaysNothingNew(frames: Frames) async throws {
        var site = Site(frames: frames)
        let read = try await readOn(&site)
        #expect(read.lines == Array(site.rows.joined()) && read.ends == [Self.end] && site.top == 0)
    }

    @Test(arguments: Frames.allCases, [0, 1, 4])
    func whatLoadsWhileScrollingIsReadOnceAndThePageGoesBack(frames: Frames, late: Int) async throws {
        var site = Site(foot: ["About", "Help", "Terms"], more: "Loading more", ready: 12, batch: 12, late: late, frames: frames)
        let read = try await readOn(&site)
        #expect(read.lines.filter { $0.hasPrefix("Message") } == Array(site.rows.joined()))
        #expect(read.lines.count == 64 && read.ends == [Self.end] && site.top == 0)
    }

    @Test(arguments: Frames.allCases, [0, 3, 16, 25])
    func aListThatKeepsOnlyTheRowsNearbyIsReadWithoutAGap(frames: Frames, nearby: Int) async throws {
        for late in [0, 2] {
            var site = Site(rows: (1...60).map { ["Message \($0)", "Reply", "Like"] }, head: ["Harbour", "Search"], nearby: nearby, late: late, frames: frames)
            let read = try await readOn(&site)
            #expect(read.lines.filter { $0.hasPrefix("Message") } == (1...60).map { "Message \($0)" }, "\(frames), \(nearby) nearby, \(late) late")
            #expect(read.lines.count { $0 == "Reply" } == 60 && site.top == 0)
        }
    }

    @Test(arguments: Frames.allCases)
    func aListWithAnEndBelowItIsNotJumpedOver(frames: Frames) async throws {
        var site = Site(foot: ["About", "Help"], nearby: 20, frames: frames)
        #expect(try await readOn(&site).lines.filter { $0.hasPrefix("Message") } == Array(site.rows.joined()))
    }

    @Test(arguments: Frames.allCases, [0.0, 700, 1_500])
    func thePageGoesBackToWhereItWasAlsoWhenOneScrollFallsShort(frames: Frames, top: Double) async throws {
        for nearby in [nil, 3] {
            var site = Site(head: ["Harbour"], nearby: nearby, short: 0.8, top: top, frames: frames)
            _ = try await readOn(&site)
            #expect(abs(site.top - top) < 1, "\(frames), \(nearby ?? 60) nearby")
        }
    }

    @Test(arguments: Frames.allCases)
    func aScrollThatGetsLostIsNotTheEnd(frames: Frames) async throws {
        var site = Site(ready: 12, batch: 12, frames: frames, lost: 1)
        #expect(try await readOn(&site).lines.count == 60 && site.top == 0)
    }

    @Test func aWindowThatMovesDoesNotCountAsScrolling() async throws {
        var site = Site(ready: 12, batch: 12)
        site.start()
        var text = LoadedText(site.see(), after: 1)
        site.window = 60
        _ = try await text.readOn(within: .seconds(600), wait: .zero) { site.see() } scroll: { site.scroll($0) }
        #expect(site.top == 0 && text.isOver)
    }

    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }

    private static func anySite(_ seed: Int) -> Site {
        var dice = Dice(state: UInt64(seed) &* 7_919)
        for _ in 0..<8 { _ = dice.next() }
        func one<Choice>(of choices: [Choice]) -> Choice { choices.randomElement(using: &dice)! }
        let count = Int.random(in: 5...90, using: &dice), extra = one(of: [[], ["Reply", "Like"], ["Text of", "Reply"], ["2 min ago"]])
        var site = Site(rows: (1...count).map { number in ["Message \(number)"] + extra.map { $0 == "Text of" ? "\($0) \(number)" : $0 } })
        (site.row, site.head, site.foot) = (one(of: [70, 95, 150, 320, 560]), one(of: [[], ["Harbour", "Search"]]), one(of: [[], ["About", "Help", "Terms"]]))
        site.batch = one(of: [0, 0, 4, 12, 25])
        site.ready = site.batch > 0 ? min(count, Int.random(in: 10...30, using: &dice)) : count
        (site.nearby, site.late, site.clock) = (one(of: [nil, nil, 1, 3, 8, 20]), one(of: [0, 0, 1, 2]), one(of: [0, 0, 0, 1]))
        site.frames = one(of: Frames.allCases)
        if one(of: [true, false, false, false]) { site.side = (1...Int(Double(count) * site.row / 200 + 1)).map { "Side \($0)" } }
        site.top = one(of: [0, Double.random(in: 0...2_000, using: &dice)])
        site.scroll(0)
        site.waits = 0
        return site
    }

    @Test(arguments: 1...40)
    func anyPageIsReadWithoutAGapAndGoesBack(seed: Int) async throws {
        var site = Self.anySite(seed)
        let place = site.top, count = site.rows.count, read = try await readOn(&site)
        let numbers = read.lines.filter { $0.hasPrefix("Message") }.compactMap { Int($0.split(separator: " ")[1]) }
        #expect(numbers == Array((numbers.first ?? 0)...count), "\(site)")
        #expect(abs(site.top - place) < 1, "\(site)")
    }

    @Test func aClockIsNoNews() async throws {
        var site = Site(rows: (1...6).map { ["Message \($0)"] }, ready: 6, clock: 1)
        let read = try await readOn(&site)
        #expect(read.lines.count == 7 && read.ends == [Self.end])
    }

    @Test func aPageThatNeverEndsIsReadInParts() async throws {
        let words = String(repeating: "word ", count: 60)
        var site = Site(rows: (1...200).map { ["Message \($0) \(words)"] }, ready: 20, batch: 10)
        let read = try await readOn(&site)
        #expect(read.lines.count == 200 && Set(read.lines).count == 200 && site.top == 0)
        #expect(read.ends.count > 2 && read.ends.first == "It goes on. Call read with part 3 for more." && read.ends.last == Self.end)
    }
}
