import CoreGraphics
import Foundation
import Testing

@testable import SamanthaCore

@Suite struct PageTextTests {
    private indirect enum Thing {
        case text(String), heading(Int, String), link(String), button(String), list([[Thing]]), table([[String]]), group([Thing]), part(String, [Thing]), field(String, String)
        case image(String), numbered([String])
    }

    private static let window = CGRect(x: 0, y: 0, width: 1_000, height: 800)

    private func page(_ things: [Thing], title: String = "Harbour Museum", pageFrame: CGRect = window, outside: [Thing] = []) -> ScreenTree {
        var tree = ScreenTree(), line = 0.0
        func frame() -> CGRect { line += 1; return CGRect(x: 10, y: line * 30, width: 400, height: 20) }
        func add(_ thing: Thing, to parent: Int) {
            switch thing {
            case .text(let text): tree.add(.init("AXStaticText", value: text, frame: frame()), to: parent)
            case .heading(let level, let text):
                let heading = tree.add(.init("AXHeading", frame: frame(), level: level), to: parent)
                tree.add(.init("AXStaticText", value: text, frame: frame()), to: heading)
            case .link(let name): tree.add(.init("AXStaticText", value: name, frame: frame()), to: tree.add(.init("AXLink", title: name, frame: frame()), to: parent))
            case .button(let name): tree.add(.init("AXButton", title: name, frame: frame()), to: parent)
            case .field(let name, let value): tree.add(.init("AXTextField", title: name, value: value, frame: frame()), to: parent)
            case .image(let about): tree.add(.init("AXImage", description: about, frame: frame()), to: parent)
            case .group(let inner): let group = tree.add(.init("AXGroup", frame: frame()), to: parent); inner.forEach { add($0, to: group) }
            case .part(let subrole, let inner): let group = tree.add(.init("AXGroup", subrole: subrole, frame: frame()), to: parent); inner.forEach { add($0, to: group) }
            case .list(let items):
                let list = tree.add(.init("AXList", frame: frame()), to: parent)
                for item in items { let group = tree.add(.init("AXGroup", frame: frame()), to: list); item.forEach { add($0, to: group) } }
            case .numbered(let items):
                let list = tree.add(.init("AXList", frame: frame()), to: parent)
                for (place, item) in items.enumerated() {
                    let group = tree.add(.init("AXGroup", frame: frame()), to: list)
                    tree.add(.init("AXListMarker", value: "\(place + 1). ", frame: frame()), to: group)
                    add(.text(item), to: group)
                }
            case .table(let rows):
                let table = tree.add(.init("AXTable", frame: frame()), to: parent)
                for row in rows {
                    let holder = tree.add(.init("AXRow", frame: frame()), to: table)
                    for cell in row { add(.text(cell), to: tree.add(.init("AXCell", frame: frame()), to: holder)) }
                }
                tree.add(.init("AXColumn", frame: frame()), to: table)
            }
        }
        let top = tree.add(.init("AXWindow", title: title, frame: Self.window))
        outside.forEach { add($0, to: top) }
        let web = tree.add(.init("AXWebArea", title: title, frame: pageFrame), to: top)
        things.forEach { add($0, to: web) }
        return tree
    }

    private static let visit: [Thing] = [
        .heading(1, "Visit us"), .group([.text("The museum is by the water.")]), .heading(2, "Opening hours"),
        .table([["Day", "Hours"], ["Monday", "Closed"], ["Tuesday", "10 to 17"]]), .heading(2, "Getting here"),
        .list([[.text("Tram 3")], [.text("Bus 21"), .list([[.text("Not on Sunday")]])]]), .numbered(["Buy a ticket", "Go up"]),
    ]

    @Test func aPageKeepsItsShape() {
        #expect(
            page(Self.visit).read().text == """
                Page "Harbour Museum":
                # Visit us
                The museum is by the water.
                ## Opening hours
                Day | Hours
                Monday | Closed
                Tuesday | 10 to 17
                ## Getting here
                - Tram 3
                - Bus 21
                  - Not on Sunday
                1. Buy a ticket
                2. Go up
                If the page should go on below this, call read with part 2.
                """)
    }

    @Test func aHeadingSaysItsWordsAndNotItsLevel() {
        let tree = page([.heading(2, "Opening hours")]), heading = tree.nodes.firstIndex { $0.role == "AXHeading" }!
        #expect(tree.label(heading) == "Opening hours" && tree.text(of: heading) == "Opening hours")
    }

    @Test func aParagraphStaysOneLineAndWhatCanBePressedIsMarked() {
        var tree = ScreenTree()
        let row = CGRect(x: 0, y: 0, width: 300, height: 40), web = tree.add(.init("AXWebArea", title: "Plans", frame: Self.window)), paragraph = tree.add(.init("AXGroup", frame: row), to: web)
        tree.add(.init("AXStaticText", value: "See the ", frame: row), to: paragraph)
        tree.add(.init("AXStaticText", value: "guide", frame: row), to: tree.add(.init("AXLink", frame: row), to: paragraph))
        tree.add(.init("AXStaticText", value: ", or ", frame: row), to: paragraph)
        tree.add(.init("AXStaticText", value: "write", frame: row), to: tree.add(.init("AXGroup", subrole: "AXStrongStyleGroup", frame: row), to: paragraph))
        tree.add(.init("AXStaticText", value: "to us", frame: row), to: paragraph)
        tree.add(.init("AXStaticText", value: "Below", frame: row.offsetBy(dx: 0, dy: 60)), to: paragraph)
        tree.add(.init("AXCheckBox", title: "Weekly news", value: "1", frame: row), to: web)
        #expect(tree.read().text == "Page \"Plans\":\nSee the [guide], or write to us\nBelow\n[Weekly news: on]\nIf the page should go on below this, call read with part 2.")
        #expect(tree.read(isDrawn: true).text == "Page \"Plans\":\nSee the [guide], or write to us\nBelow\n[Weekly news: on]", "A drawing is read to its end at once")
        #expect(tree.read(part: 2, isDrawn: true).text == "There is only 1 part.")
        #expect(tree.text(of: paragraph) == "See the guide, or write to us\nBelow")
    }

    @Test func onlyTheMainContentUnlessItIsTheSmallerPart() {
        let menu = Thing.part("AXLandmarkNavigation", [.link("Shop"), .link("Jobs")]), article = Thing.group([.text(String(repeating: "The harbour froze over in 1709. ", count: 10))])
        let marked = page([menu, .part("AXLandmarkMain", [.heading(1, "Winter"), article])]).read()
        #expect(marked.text.contains("# Winter") && !marked.text.contains("Jobs") && marked.text.contains(ScreenTree.leftOut))
        let misused = page([.part("AXLandmarkMain", [.text("Loading")]), article]).read()
        #expect(misused.text.contains("froze over") && misused.text.contains("Loading") && !misused.text.contains(ScreenTree.leftOut))
        let plain = page([menu, article]).read()
        #expect(plain.text.contains("[Jobs]") && plain.text.contains("froze over"))
    }

    @Test func aSmallPageInAWindowIsReadWithTheWindow() {
        let mail = page([.text("Dear Amy")], title: "Inbox", pageFrame: CGRect(x: 0, y: 0, width: 300, height: 300), outside: [.text("3 messages")])
        #expect(mail.read().text == "Window \"Inbox\":\n3 messages\nDear Amy")
    }

    @Test func aLongPageComesInPartsThatNameWhatFollows() {
        let long = page((1...9).flatMap { [Thing.heading(2, "Chapter \($0)"), .group([.text(String(repeating: "word ", count: 1_000))])] })
        let first = long.read(), second = long.read(part: 2)
        #expect(first.parts == second.parts && first.parts > 1)
        #expect(first.text.hasPrefix("Page \"Harbour Museum\", part 1 of \(first.parts):") && first.text.contains("part 2: Chapter "))
        #expect(second.text.hasPrefix("Page \"Harbour Museum\", part 2 of \(first.parts):") && !second.text.contains("Chapter 1\n"))
        let all = (1...first.parts).map { long.read(part: $0).text }.joined(separator: "\n")
        #expect((1...9).allSatisfy { all.contains("## Chapter \($0)\n") })
        #expect(long.read(part: first.parts + 1).text == "There are only \(first.parts) parts.")
        #expect(long.below == "If the page should go on below this, call read with part \(first.parts + 1).")
        #expect((1...first.parts).allSatisfy { Snapshot.quote(long.read(part: $0).text, .max).count < Snapshot.longestResult }, "No part may be cut on its way to the AI")
    }

    @Test func aHeadingIsReadWithWhatStandsUnderIt() {
        let tree = page(Self.visit), hours = tree.nodes.indices.first { tree.label($0) == "Opening hours" && tree.nodes[$0].role == "AXHeading" }!
        #expect(tree.read(hours).text == "## Opening hours\nDay | Hours\nMonday | Closed\nTuesday | 10 to 17")
        let top = tree.nodes.indices.first { tree.label($0) == "Visit us" }!
        #expect(tree.read(top).text.hasSuffix("2. Go up"))
    }

    @Test func wordsInPlainTextAreFoundWithTheirHeading() {
        let tree = page(Self.visit + [.group([.link("Water taxi")]), .group([.text("Bring water,"), .link("buy water here"), .text(String(repeating: "and walk ", count: 60) + "to the tower.")])])
        let found = tree.found("water")
        #expect(found.map { tree.label($0.index) } == ["Water taxi", "buy water here", "The museum is by the water.", "Bring water,"], "Controls first, and a link alone in its line only once")
        #expect(found.map(\.line).prefix(3) == [nil, nil, "The museum is by the water."] && found.map(\.under) == ["", "", "Visit us", "Getting here"])
        #expect(tree.found("tower").first?.line.map { $0.hasPrefix("…") && $0.hasSuffix("to the tower.") } == true, "A long line is shown around the words")
        #expect(tree.found("opening").map(\.index).map(tree.role) == ["heading"])
        #expect(tree.found("tuesday 17").map(\.index).map(tree.role) == ["row"], "The words may stand in two cells of one row")
        #expect(tree.found("zeppelin").isEmpty && tree.found("").isEmpty)
    }

    @Test func passwordsAreNeverWritten() {
        var tree = page([.field("Name", "Amy")])
        tree.add(.init("AXTextField", subrole: "AXSecureTextField", title: "Password", value: "zebra-7"), to: 1)
        tree.add(.init("AXTextField", title: "Password", value: "zebra-8"), to: 1)
        #expect(tree.read().text.contains("Name: Amy") && !tree.read().text.contains("zebra"))
        #expect(!tree.text(of: 0).contains("zebra") && tree.found("zebra").isEmpty)
    }

    @Test func whatIsMissingIsSaid() {
        #expect(page([]).read().text == "Page \"Harbour Museum\" has no text that can be read.")
        var tree = page([.text("Half")])
        tree.isWhole = false
        #expect(tree.read().text.hasSuffix(Snapshot.partial))
        var list = page([], title: "Files")
        let table = list.add(.init("AXTable", frame: Self.window, unread: 40), to: 1)
        list.add(.init("AXStaticText", value: "a.txt"), to: list.add(.init("AXRow"), to: table))
        #expect(list.read().text.contains("a.txt\n(40 more rows aren't here. Scroll the list to get them.)"))
    }

    @Test func aVeryDeepPageIsRead() {
        var tree = ScreenTree(), parent = tree.add(.init("AXWebArea", title: "Deep"))
        for _ in 0..<20_000 { parent = tree.add(.init("AXGroup"), to: parent) }
        tree.add(.init("AXStaticText", value: "The bottom"), to: parent)
        #expect(tree.read().text.contains("\nThe bottom\n"))
    }

    @Test(arguments: [ScreenTree.Node("AXListMarker", value: "1. "), .init("AXListMarker", value: "1"), .init("AXListMarker", description: "1. ", value: "")])
    func theNumberOfAListIsKeptInEveryBrowser(marker: ScreenTree.Node) {
        var tree = ScreenTree()
        let web = tree.add(.init("AXWebArea", title: "Rules", frame: Self.window)), item = tree.add(.init("AXGroup"), to: tree.add(.init("AXList"), to: web))
        tree.add(marker, to: item)
        tree.add(.init("AXStaticText", value: "Wear a helmet"), to: item)
        #expect(tree.read(part: 1).text.contains("\n1. Wear a helmet"))
    }

    @Test func aPageWithoutASizeYetIsStillThePage() {
        let tree = page([.text("Doors open at nine")], pageFrame: .zero, outside: [.button("Reload")])
        let text = tree.read(part: 1).text
        #expect(text.contains("Page") && text.contains("Doors open at nine") && !text.contains("Reload"))
        #expect(tree.readArea?.isEmpty == false)
    }

    @Test(arguments: [(3, 0, true), (3, 1, true), (4, 2, true), (4, 3, false), (3, 3, false)])
    func aDocumentIsReadFromItsPictureWhenHalfItsPagesHaveNoText(pages: Int, written: Int, isEmpty: Bool) {
        var tree = ScreenTree()
        let window = tree.add(.init("AXWindow", title: "Scan.pdf", frame: Self.window)), area = CGRect(x: 200, y: 50, width: 700, height: 700)
        let document = tree.add(.init("AXGroup"), to: tree.add(.init("AXScrollArea", frame: area), to: window))
        for page in 0..<pages {
            let sheet = tree.add(.init("AXPage"), to: document)
            if page < written { tree.add(.init("AXStaticText", value: "Line of page \(page + 1)"), to: sheet) }
        }
        let read = tree.read()
        #expect(read.isEmpty == isEmpty && tree.readArea == area)
        #expect(read.text.contains("1 of its 4 pages have no text") == (pages == 4 && written == 3))
    }

    private func chart(width: Double = 600, height: Double = 400) -> ScreenTree {
        var tree = ScreenTree()
        let web = tree.add(.init("AXWebArea", title: "Report", frame: Self.window), to: tree.add(.init("AXWindow", title: "Report", frame: Self.window)))
        for (role, words, top, size) in [("AXStaticText", "Sales in May", 20.0, 20.0), ("AXImage", "Chart", 60, height), ("AXStaticText", "They grew.", 700, 20)] {
            let frame = CGRect(x: 10, y: top, width: role == "AXImage" ? width : 300, height: size)
            tree.add(role == "AXImage" ? .init(role, description: words, frame: frame) : .init(role, value: words, frame: frame), to: tree.add(.init("AXGroup"), to: web))
        }
        return tree
    }

    @Test func aBigPictureOnAPageHasANumberToReadItsWordsWith() {
        let tree = chart(), text = tree.read { tree.nodes[$0].role == "AXImage" ? 12 : nil }.text
        #expect(text == """
            Page "Report":
            Sales in May
            (picture #12 "Chart")
            They grew.
            If the page should go on below this, call read with part 2.
            A picture's own words aren't in this text. Call read with its number to get them.
            """)
        #expect(tree.read().text.contains("\nChart\n") && !tree.read().text.contains("own words"))
    }

    @Test(arguments: [(120.0, 400.0, false), (600, 24, false), (600, 0, true), (600, 400, true)])
    func anIconHasNoNumberButAPictureBelowTheScreenDoes(width: Double, height: Double, hasNumber: Bool) {
        #expect(chart(width: width, height: height).read { _ in 5 }.text.contains("picture #5") == hasNumber)
    }

    @Test func theTextBeforeAPictureIsFound() {
        let tree = chart(), picture = tree.nodes.firstIndex { $0.role == "AXImage" }!
        #expect(tree.text(before: picture).map { tree.nodes[$0].value } == "Sales in May")
        #expect(tree.text(before: tree.nodes.firstIndex { $0.value == "Sales in May" }!) == nil)
    }

    private static func rows(_ count: Int, from top: Double) -> [CGRect] { (0..<count).map { CGRect(x: 40, y: top + Double($0) * 40, width: 500, height: 18) } }

    private func editor() -> ScreenTree {
        page([.text("Harbour sheet"), .button("File"), .button("Edit"), .field("Search", "crane")])
    }

    @Test func aDocumentThatDrawsItsOwnTextIsReadFromItsPictureBelowItsToolbar() {
        let tree = editor(), toolbar = tree.nodes.filter { ["AXStaticText", "AXButton", "AXTextField"].contains($0.role) }.map(\.frame)
        #expect(tree.drawn(among: toolbar + Self.rows(12, from: 200)) == CGRect(x: 0, y: 196, width: 1_000, height: 604))
    }

    @Test func aPageWithItsOwnTextIsNotReadFromItsPicture() {
        let tree = page((1...12).map { .text("Line \($0)") }), texts = tree.nodes.filter { $0.role == "AXStaticText" }.map(\.frame)
        #expect(tree.drawn(among: texts) == nil)
        #expect(tree.drawn(among: texts + Self.rows(5, from: 500)) == nil)
        #expect(editor().drawn(among: Self.rows(2, from: 300)) == nil)
    }

    @Test func whatIsReadOnTheScreenIsCutToTheWindow() {
        let tree = page([.text("Tall")], pageFrame: CGRect(x: 0, y: -900, width: 1_000, height: 4_200))
        #expect(tree.readArea == Self.window)
    }
}
