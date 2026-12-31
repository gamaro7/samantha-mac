import CoreGraphics
import Foundation
import Testing

@testable import SamanthaCore

private func tree(_ build: (inout ScreenTree) -> Void) -> ScreenTree {
    var tree = ScreenTree()
    build(&tree)
    return tree
}

private let seen = CGRect(x: 10, y: 10, width: 80, height: 20)
private let window = CGRect(x: 0, y: 0, width: 800, height: 600)

private func node(_ role: String, _ title: String = "", about: String = "", value: String? = nil, subrole: String = "", frame: CGRect = seen) -> ScreenTree.Node {
    .init(role, subrole: subrole, title: title, description: about, value: value, frame: frame)
}

@Suite struct ScreenTreeTests {
    private let gate = SafetyGate()

    private func context(_ tree: ScreenTree, _ said: String = "", app: String = "Google Chrome", isBrowser: Bool = true, window: String = "") -> ActionContext {
        ActionContext(.ai, said: said, app: app, isBrowser: isBrowser, window: window, page: nil, tree: tree)
    }
    private func press(_ index: Int, _ tree: ScreenTree) -> Decision {
        gate.settle(.press(control: 1), context(choosing: index, tree), in: tree, at: tree.pressed(index))
    }

    @Test func numbersWhatCanBeUsed() {
        let screen = tree {
            let top = $0.add(node("AXWindow", "Inbox", frame: window))
            let bar = $0.add(node("AXToolbar", frame: window), to: top)
            let reply = $0.add(node("AXButton", about: "Reply"), to: bar)
            $0.add(node("AXImage", about: "arrow"), to: reply)
            $0.add(node("AXStaticText", value: "3 messages"), to: top)
            $0.focused = $0.add(node("AXTextField", value: "amy", subrole: "AXSearchField"), to: top)
            $0.add(node("AXCheckBox", "Unread only", value: "1"), to: top)
            $0.add(node("AXButton", "Below the window", frame: CGRect(x: 0, y: 900, width: 80, height: 20)), to: top)
            let row = $0.add(node("AXRow"), to: top)
            $0.add(node("AXStaticText", value: "Lunch on Friday?"), to: $0.add(node("AXCell"), to: row))
        }
        let (snapshot, order) = screen.snapshot(app: "Mail", window: "Inbox", area: window)
        #expect(snapshot.controls.map { "\($0.number) \($0.role) \($0.label) \($0.value ?? "")" } == [
            "1 button Reply ", "2 search field  amy", "3 checkbox Unread only on", "4 row Lunch on Friday? ",
        ])
        #expect(snapshot.focused == 2)
        #expect(order.count == 4)
    }

    @Test func allTheTextInTheWindowIsDigestedSoAChangeShows() {
        func screen(_ step: String, below: String = "Below") -> Snapshot {
            tree {
                let top = $0.add(node("AXWindow", "Setup", frame: window))
                $0.add(node("AXStaticText", value: step), to: top)
                $0.add(node("AXButton", "Continue"), to: top)
                $0.add(node("AXStaticText", value: below, frame: CGRect(x: 0, y: 900, width: 80, height: 20)), to: top)
            }.snapshot(app: "Installer", window: "Setup", area: window).snapshot
        }
        #expect(screen("Step 1 of 3").text == screen("Step 2 of 3").text)
        #expect(screen("Step 1 of 3").textDigest != screen("Step 2 of 3").textDigest)
        #expect(screen("Step 1 of 3").textDigest == screen("Step 1 of 3", below: "Out of sight").textDigest)
    }

    @Test func whatMovesOnItsOwnIsNoChangeOnTheScreen() {
        func playing(_ at: String, title: String = "Song") -> Snapshot {
            tree {
                let top = $0.add(node("AXWindow", "Player", frame: window))
                $0.add(node("AXStaticText", value: title), to: top)
                $0.add(node("AXSlider", "Seek slider", value: at), to: top)
                $0.add(node("AXProgressIndicator", "Loading", value: at), to: top)
            }.snapshot(app: "Music", window: "Player", area: window).snapshot
        }
        #expect(playing("51.4%").textDigest == playing("51.8%").textDigest, "A playing track's slider or a progress bar moves by itself")
        #expect(playing("51.4%").textDigest != playing("51.4%", title: "Next song").textDigest)
    }

    @Test func aBusyPageLeavesRoomForTheBrowsersTabs() {
        let prices = Snapshot.maxControls * 5 / 2, tabs = Snapshot.maxControls / 2 + 2, room = Snapshot.maxControls - 1
        let screen = tree {
            let top = $0.add(node("AXWindow", "Prices", frame: window))
            $0.add(node("AXButton", "Back"), to: top)
            let page = $0.add(node("AXWebArea", "Prices", frame: window), to: top)
            for number in 1...prices { $0.add(node("AXLink", "Price \(number)"), to: page) }
            let strip = $0.add(node("AXTabGroup", frame: window), to: top)
            for number in 1...tabs { $0.add(node("AXRadioButton", "Tab \(number)", value: "0", subrole: "AXTabButton"), to: strip) }
        }
        let snapshot = screen.snapshot(app: "Brave Browser", window: "Prices", area: window).snapshot, labels = snapshot.controls.map(\.label)
        #expect(snapshot.controls.count == Snapshot.maxControls)
        #expect(labels.contains("Back") && labels.contains("Tab 1") && labels.contains("Tab \(room - room / 2 - 1)") && !labels.contains("Tab \(room - room / 2)"))
        #expect(labels.filter { $0.hasPrefix("Price ") }.count == room / 2)
        #expect(snapshot.controls.last?.role == Snapshot.page)
        #expect(snapshot.unlisted == 1 + prices + tabs - room)
        #expect(snapshot.count == 2 + prices + tabs)
    }

    @Test func eachControlSaysWhereItIsInThePicture() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXButton", "Send", frame: CGRect(x: 100, y: 50, width: 40, height: 20)), to: top)
            $0.add(node("AXButton", "Off screen", frame: CGRect(x: 790, y: 590, width: 40, height: 40)), to: top)
        }
        let map = ScreenMap(area: window, scale: 2, longEdge: 1_600)
        let snapshot = screen.snapshot(app: "Mail", window: "", area: CGRect(x: 0, y: 0, width: 900, height: 700), map: map).snapshot
        #expect(snapshot.controls.map(\.at) == [.init(x: 240, y: 120), nil])
        #expect(Snapshot.line(snapshot.controls[0]) == "#1 button \"Send\" @240,120")
        #expect(screen.snapshot(app: "Mail", window: "", area: window).snapshot.controls.allSatisfy { $0.at == nil })
    }

    @Test func aSmallPageKeepsEverything() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let page = $0.add(node("AXWebArea", "Shop", frame: window), to: top)
            for number in 1...30 { $0.add(node("AXLink", "Item \(number)"), to: page) }
            for number in 1...80 { $0.add(node("AXRadioButton", "Tab \(number)", subrole: "AXTabButton"), to: top) }
        }
        let snapshot = screen.snapshot(app: "Safari", window: "Shop", area: window).snapshot
        #expect(snapshot.controls.filter { $0.label.hasPrefix("Item ") }.count == 30)
        #expect(snapshot.controls.filter { $0.label.hasPrefix("Tab ") }.count == 80)
        #expect(snapshot.unlisted == 0 && snapshot.count == 111)
    }

    @Test func aPointOnAnEmptyStripFindsTheTabUnderIt() {
        var hit = 0, first = 0, card = 0, inside = 0
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let strip = $0.add(node("AXTabGroup", frame: CGRect(x: 86, y: 33, width: 600, height: 40)), to: top)
            first = $0.add(node("AXRadioButton", "WhatsApp", subrole: "AXTabButton", frame: CGRect(x: 86, y: 33, width: 38, height: 40)), to: strip)
            $0.add(node("AXRadioButton", "Gmail", subrole: "AXTabButton", frame: CGRect(x: 124, y: 33, width: 38, height: 40)), to: strip)
            hit = $0.add(node("AXGroup", frame: CGRect(x: 86, y: 33, width: 600, height: 40)), to: top)
            $0.add(node("AXButton", "Far away", frame: CGRect(x: 90, y: 300, width: 38, height: 40)), to: top)
            card = $0.add(node("AXGroup", frame: CGRect(x: 0, y: 200, width: 400, height: 200)), to: top)
            inside = $0.add(node("AXButton", "Inside", frame: CGRect(x: 10, y: 210, width: 60, height: 30)), to: card)
            $0.add(node("AXButton", "Beside", frame: CGRect(x: 5, y: 205, width: 20, height: 20)), to: top)
        }
        #expect(screen.control(at: CGPoint(x: 100, y: 50), inside: hit) == first)
        #expect(screen.control(at: CGPoint(x: 100, y: 310), inside: hit) == nil)
        #expect(screen.control(at: CGPoint(x: 15, y: 215), inside: card) == inside)
    }

    @Test func aClickAtASpotIsToldWhatItHit() {
        var hits: [Int] = []
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            hits.append($0.add(node("AXStaticText", value: "Ready"), to: top))
            hits.append($0.add(node("AXScrollArea"), to: top))
            hits.append($0.add(node("AXRow", "Amy"), to: top))
            let page = $0.add(node("AXWebArea", "Talks", frame: window), to: top)
            hits.append(page)
            let link = $0.add(node("AXLink"), to: page)
            hits.append($0.add(node("AXStaticText", value: "How to rest"), to: link))
            hits.append($0.add(node("AXImage"), to: page))
            hits.append($0.add(node("AXStaticText", value: "One night in three people sleep badly"), to: page))
            hits.append($0.add(node("AXGroup"), to: page))
            hits.append($0.add(node("AXTextField", "Search", value: "my words"), to: page))
            hits.append($0.add(.init("AXTextField", subrole: "AXSecureTextField", description: "Password", value: "hunter2", frame: seen), to: page))
        }
        #expect(hits.map(screen.landing) == [
            #"on text "Ready""#, "on a spot with no name", #"on row "Amy""#, "on \(Snapshot.page) \"Talks\"", #"on link "How to rest""#,
            "on an image, which is no link or button", #"on text "One night in three people sleep badly", which is no link or button"#,
            "on a group", #"on text field "Search""#, #"on text field "Password""#,
        ])
    }

    @Test func aLayerOnAWebPageIsNeverTakenForTheLinkUnderIt() {
        var layer = 0
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let page = $0.add(node("AXWebArea", "Shop", frame: window), to: top)
            $0.add(node("AXLink", "Read more", frame: CGRect(x: 100, y: 200, width: 80, height: 20)), to: page)
            layer = $0.add(node("AXGroup", frame: window), to: page)
        }
        #expect(screen.control(at: CGPoint(x: 120, y: 210), inside: layer) == nil)
    }

    @Test func onlyTheSheetCountsWhileItIsOpen() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXButton", "Behind"), to: top)
            let sheet = $0.add(node("AXSheet", frame: window), to: top)
            $0.add(node("AXButton", "Save"), to: sheet)
        }
        #expect(screen.snapshot(app: "", window: "", area: window).snapshot.controls.map(\.label) == ["Save"])
    }

    @Test func findSearchesEveryControlAlsoThoseNotListed() {
        let screen = tree {
            let top = $0.add(node("AXWindow", "Chat", frame: window))
            for number in 1...(Snapshot.maxControls * 2) { $0.add(node("AXButton", "Reply \(number)"), to: top) }
            $0.add(node("AXTextArea", "Message input"), to: top)
            $0.add(node("AXStaticText", "message history"), to: top)
            $0.add(node("AXButton", "Send"), to: top)
            $0.add(node("AXWebArea", "Shop"), to: top)
        }
        let listed = screen.snapshot(app: "Chat", window: "Chat", area: window).snapshot.controls.map(\.label)
        #expect(!listed.contains("Message input"))
        #expect(screen.controls(matching: "message").map(screen.label) == ["Message input"])
        #expect(screen.controls(matching: "MESSAGE input").map(screen.label) == ["Message input"])
        #expect(screen.controls(matching: "send").map(screen.label) == ["Send"])
        #expect(screen.controls(matching: "shop").map(screen.label) == ["Shop"], "A web page is found by its title, so it can be read")
        #expect(screen.controls(matching: "Reply 1999").count == 1)
        #expect(screen.controls(matching: "nothing like it").isEmpty && screen.controls(matching: " ").isEmpty)
        #expect(screen.controls(matching: "to").isEmpty, "Words match from their start, never inside another word or the role")
        #expect(screen.controls(matching: "mess inp").map(screen.label) == ["Message input"])
        let music = tree {
            let bar = $0.add(node("AXGroup", subrole: "AXLandmarkSearch"), to: $0.add(node("AXWebArea", frame: window)))
            $0.add(node("AXButton", "Search"), to: bar)
            $0.add(node("AXComboBox", "What do you want to play?"), to: bar)
            $0.add(node("AXTextField", "Name"))
        }
        #expect(music.controls(matching: "search").map(music.label) == ["Search", "What do you want to play?"], "A search box is found whatever its label")
    }

    @Test func buttonsWithTheSameNameAreToldApartByTheTextBesideThem() {
        let rows = tree {
            let list = $0.add(node("AXList"), to: $0.add(node("AXWindow", "Files", frame: window)))
            for name in ["Invoice March", "Al"] {
                let row = $0.add(node("AXGroup"), to: list)
                $0.add(node("AXStaticText", value: name), to: row)
                $0.add(node("AXButton", "Delete"), to: $0.add(node("AXGroup"), to: row))
            }
            $0.add(node("AXButton", "Delete all"), to: list)
        }
        func near(_ screen: ScreenTree, _ words: String) -> [String?] {
            let found = screen.controls(matching: words), texts = screen.textsApart(found)
            return found.map { texts[$0] }
        }
        #expect(near(rows, "delete") == ["Invoice March", "Al", nil], "A name of its own needs no more")
        #expect(near(rows, "delete all") == [nil])
        let plans = tree {
            let page = $0.add(node("AXWebArea", "Plans", frame: window))
            for (name, price) in [("Basic", "5 a month"), ("Pro", "9 a month")] {
                $0.add(node("AXHeading", name), to: page)
                $0.add(node("AXStaticText", value: price), to: $0.add(node("AXGroup"), to: page))
                $0.add(node("AXButton", "Choose"), to: page)
            }
            $0.add(node("AXButton", "Choose"), to: page)
        }
        #expect(near(plans, "choose") == ["Basic 5 a month", "Pro 9 a month", ""], "Nothing stands between the last two")
        #expect(Snapshot.line(.init(4, "button", "Delete", at: .init(x: 7, y: 9), near: "Invoice March")) == #"#4 button "Delete" near "Invoice March" @7,9"#)
    }

    private func browser(_ tabs: [String], front: Int?, page: String, windows: [String] = []) -> Snapshot {
        let screen = tree {
            let top = $0.add(node("AXWindow", page, frame: window)), bar = $0.add(node("AXTabGroup"), to: top)
            for (place, name) in tabs.enumerated() { $0.add(node("AXRadioButton", name, value: front.map { $0 == place ? "1" : "0" }, subrole: "AXTabButton"), to: bar) }
            let web = $0.add(.init("AXWebArea", title: page, frame: window, url: URL(string: "https://voices.example/\(page)")), to: top)
            $0.add(node("AXRadioButton", "A tab in the page", value: "1", subrole: "AXTabButton"), to: web)
        }
        var seen = screen.snapshot(app: "Firefox", window: page, area: window).snapshot
        seen.otherWindows = windows
        return seen
    }

    private func form(list: [String]?, named: String = "From", isLinked: Bool = false, focus: String = "field", others: [ScreenTree.Node] = []) -> ScreenTree {
        tree {
            let page = $0.add(node("AXWebArea", "Trains", frame: window), to: $0.add(node("AXWindow", "Trains", frame: window)))
            let field = $0.add(node("AXComboBox", "From", value: "Oslo"), to: page)
            if focus == "field" { $0.focused = field }
            if let list {
                let holder = $0.add(node("AXGroup"), to: page), box = $0.add(node("AXList", named), to: holder)
                if isLinked { $0.linked = [holder] }
                for name in list {
                    let entry = $0.add(node("AXStaticText", value: name), to: box)
                    if focus == name { $0.focused = entry }
                }
            }
            var above = page
            for other in others { above = $0.add(other, to: above) }
            $0.add(node("AXButton", "Search"), to: page)
        }
    }

    @Test func theListUnderAFieldIsShownWithNumbersThatMoveNoOther() {
        let before = form(list: nil).snapshot(app: "Safari", window: "Trains", area: window).snapshot
        #expect(before.controls.map(\.role) == ["combo box", "button", "page"] && !before.text.contains(Snapshot.listIsOpen) && before.given == [1])
        for focus in ["field", "Oslo S"] {
            let (seen, order) = form(list: ["Oslo S", "Oslo lufthavn"], focus: focus).snapshot(app: "Safari", window: "Trains", area: window)
            #expect(seen.controls.prefix(3).map { "\($0.number) \($0.role)" } == ["1 combo box", "2 button", "3 page"] && order.count == 5)
            #expect(seen.controls.suffix(2).map(\.label) == ["Oslo S", "Oslo lufthavn"] && Set(seen.given) == (focus == "field" ? [1, 4, 5] : [4, 5]))
            #expect(seen.text.contains(Snapshot.listIsOpen) && seen.text.contains(##"#4 option "Oslo S""##) && seen.text.contains(##"#5 option "Oslo lufthavn""##))
            #expect(seen.text.components(separatedBy: ##"#4 option "Oslo S""##).count == 2, "Each is shown once")
        }
        let journeys = [ScreenTree.Node("AXList", title: "Journey", frame: seen), node("AXStaticText", value: "Return")]
        for focus in ["field", "Oslo S"] {
            let two = form(list: ["Oslo S", "Oslo lufthavn"], focus: focus, others: journeys).snapshot(app: "Safari", window: "Trains", area: window).snapshot
            #expect(two.controls.suffix(3).map(\.label) == ["Oslo S", "Oslo lufthavn", "Return"] && two.listed == [4, 5], "Another list on the page isn't the field's")
        }
        func listed(_ list: [String]?, named: String = "From", isLinked: Bool = false, others: [ScreenTree.Node]) -> [String] {
            let seen = form(list: list, named: named, isLinked: isLinked, others: others).snapshot(app: "Safari", window: "Trains", area: window).snapshot
            return seen.controls.filter { seen.listed.contains($0.number) }.map(\.label)
        }
        #expect(listed(["Oslo S"], named: "Suggestions", isLinked: true, others: journeys) == ["Oslo S"], "The page says which list is the field's")
        #expect(listed(["Oslo S"], named: "Suggestions", others: []) == ["Oslo S"])
        #expect(listed([], others: journeys) == [] && listed([], named: "Suggestions", isLinked: true, others: journeys) == [], "Its own list is still empty")
        let classes = [ScreenTree.Node("AXList", title: "Class", frame: seen), node("AXStaticText", value: "First", frame: CGRect(x: 400, y: 40, width: 80, height: 20))]
        let below = [ScreenTree.Node("AXList", title: "Offers", frame: seen), node("AXStaticText", value: "Offer", frame: CGRect(x: 10, y: 300, width: 80, height: 20))]
        #expect(listed(nil, others: classes) == [] && listed(nil, others: below) == [], "A list beside the field or far below it isn't the field's")
        for (known, entries) in [(["Oslo S"], []), (["Bergen"], ["Oslo S"])] as [(Set<String>, [String])] {
            var screen = form(list: ["Oslo S"], named: "Suggestions")
            screen.known = known
            let seen = screen.snapshot(app: "Safari", window: "Trains", area: window).snapshot
            #expect(seen.controls.filter { seen.listed.contains($0.number) }.map(\.label) == entries, "A list that was there before the cursor came isn't the field's")
        }
        let elsewhere = form(list: ["Oslo S"], focus: "").snapshot(app: "Safari", window: "Trains", area: window).snapshot
        #expect(!elsewhere.text.contains(Snapshot.listIsOpen) && elsewhere.given.isEmpty, "Without the cursor in a field it's a list like any other")
        let many = form(list: (1...30).map { "Place \($0)" }).snapshot(app: "Safari", window: "Trains", area: window).snapshot
        #expect(many.given.count == 9 && many.text.contains("22 more"))
    }

    private func plain(_ pieces: [ScreenTree.Node], known: Set<String>?, field: String = "AXTextField", isWeb: Bool = true) -> (snapshot: Snapshot, order: [Int]) {
        var screen = tree {
            let top = $0.add(node("AXWindow", "Trains", frame: window)), page = isWeb ? $0.add(node("AXWebArea", "Trains", frame: window), to: top) : top
            $0.focused = $0.add(node(field, "From", value: "Oslo"), to: page)
            for piece in pieces { $0.add(piece, to: $0.add(node("AXGroup"), to: page)) }
            $0.add(node("AXButton", "Search", frame: CGRect(x: 300, y: 10, width: 80, height: 20)), to: page)
        }
        screen.known = known
        return screen.snapshot(app: "Safari", window: "Trains", area: window)
    }

    private func below(_ role: String, _ name: String, _ y: CGFloat, x: CGFloat = 10) -> ScreenTree.Node {
        role == "AXStaticText" ? node(role, value: name, frame: CGRect(x: x, y: y, width: 80, height: 20)) : node(role, name, frame: CGRect(x: x, y: y, width: 80, height: 20))
    }

    @Test func whatIsNewUnderAFieldIsItsListHoweverThePageBuiltIt() {
        let pieces = [below("AXStaticText", "Oslo S", 40), below("AXLink", "Oslo lufthavn", 70), below("AXButton", "Oslo Bislett", 100)]
        let (seen, order) = plain(pieces, known: ["Trains", "From", "Search"])
        let entries = seen.controls.filter { seen.listed.contains($0.number) }
        #expect(entries.map(\.label) == ["Oslo lufthavn", "Oslo Bislett", "Oslo S"] && entries.map(\.role) == ["link", "button", "text"])
        #expect(order.count == seen.controls.count && seen.controls.last?.label == "Oslo S", "A text gets the last number, so no other moves")
        #expect(seen.text.contains(Snapshot.isNewThere) && seen.openList?.contains("If it's a list to choose from") == true && Set(seen.given) == Set(seen.listed + [1]))
        for known in [nil, Set(["From", "Search", "Oslo S", "Oslo lufthavn", "Oslo Bislett"])] {
            #expect(plain(pieces, known: known).snapshot.listed.isEmpty, "It was there before, or nobody knows")
        }
        #expect(plain(pieces, known: [], isWeb: false).snapshot.listed.isEmpty && plain(pieces, known: [], field: "AXButton").snapshot.listed.isEmpty)
        #expect(plain([below("AXStaticText", "Beside", 40, x: 200), below("AXStaticText", "Far below", 200)], known: []).snapshot.listed.isEmpty)
        #expect(plain((0..<12).map { below("AXStaticText", "Place \($0)", 40 + 25 * CGFloat($0)) }, known: []).snapshot.listed.count == 12, "A long list goes on as far as its entries follow each other")
    }

    @Test(arguments: ["AXTextField", "AXComboBox"]) func aFieldInsideABoxThatOpensItsListIsOneField(_ role: String) {
        func screen(_ box: String, _ field: String) -> ScreenTree {
            tree {
                let page = $0.add(node("AXWebArea", "Trains", frame: window), to: $0.add(node("AXWindow", "Trains", frame: window)))
                let around = $0.add(node("AXComboBox", box), to: page)
                $0.focused = $0.add(node(role, field, value: "Oslo"), to: $0.add(node("AXGroup"), to: around))
                let list = $0.add(node("AXList"), to: $0.add(node("AXGroup"), to: around))
                for (place, name) in ["Oslo S", "Oslo lufthavn"].enumerated() { $0.add(below("AXStaticText", name, 40 + 25 * CGFloat(place)), to: list) }
                $0.add(node("AXButton", "Search"), to: page)
            }
        }
        for (box, field) in [("From", "From"), ("From", ""), ("", "From")] {
            let seen = screen(box, field).snapshot(app: "Safari", window: "Trains", area: window).snapshot
            #expect(seen.controls.map { "\($0.role) \($0.label)" } == ["combo box From", "button Search", "page Trains", "option Oslo S", "option Oslo lufthavn"])
            #expect(seen.controls[0].value == "Oslo" && seen.focused == 1 && seen.listed == [4, 5])
        }
        let alone = form(list: nil), number = alone.nodes.firstIndex { $0.role == "AXComboBox" }!
        #expect(alone.role(number) == "combo box" && alone.isControl(number))
    }

    @Test func onlyAFieldOnAPageMayStillOpenAList() {
        #expect(plain([], known: []).snapshot.mayStillList("oslo", since: nil) && !plain([], known: [], isWeb: false).snapshot.mayStillList("oslo", since: nil))
        #expect(!plain([], known: [], field: "AXTextArea").snapshot.mayStillList("oslo", since: nil), "A message or a note opens none")
    }

    @Test func aListThatDoesNotFitWhatWasTypedYetMayStillChange() {
        func seen(_ list: [String]?) -> Snapshot { form(list: list).snapshot(app: "Safari", window: "Trains", area: window).snapshot }
        for (list, mayChange) in [(nil, true), (["Bangkok", "Nearby airports"], true), (["Bangkok", "Lyon, France"], false)] as [([String]?, Bool)] {
            #expect(seen(list).mayStillList("lyon", since: seen(list)) == mayChange)
        }
        #expect(seen(["Lyon"]).mayStillList("lyon", since: nil) && seen(["Lyon"]).mayStillList("lyon", since: seen(["Lyon", "Paris"])), "It has only just come up, or changed")
    }

    @Test func onlyAnEntryOfAListToChooseFromIsAnOption() {
        let screen = tree {
            let top = $0.add(node("AXWindow", "Trains", frame: window)), page = $0.add(node("AXWebArea", "Trains", frame: window), to: top)
            let list = $0.add(node("AXList", "From"), to: page)
            $0.add(node("AXStaticText", value: "Choose"), to: list)
            let entry = $0.add(node("AXStaticText", value: "Oslo S Station"), to: $0.add(node("AXGroup", subrole: "AXApplicationGroup"), to: list))
            $0.add(node("AXStaticText", value: "Station"), to: $0.add(node("AXGroup"), to: entry))
            $0.add(node("AXStaticText", value: "Loading"), to: $0.add(node("AXGroup", subrole: "AXApplicationStatus"), to: list))
            $0.add(node("AXStaticText", value: "A line in an article"), to: $0.add(node("AXList", subrole: "AXContentList"), to: page))
            $0.add(node("AXStaticText", value: "On the page"), to: page)
            $0.add(node("AXStaticText", value: "In an app"), to: $0.add(node("AXList"), to: top))
        }
        let texts = screen.nodes.indices.filter { screen.nodes[$0].role == "AXStaticText" }
        #expect(texts.map(screen.role) == ["option", "option", "text", "text", "text", "text", "text"], "An entry may stand in a group of the list, and holds texts of its own. What the list says about itself is none")
        #expect(texts.map(screen.isControl) == [true, true, false, false, false, false, false] && screen.pressed(texts[2]) == texts[1] && screen.landing(texts[0]) == #"on option "Choose""#)
        #expect(screen.controls(matching: "choose") == [texts[0]] && gate.decide(.press(control: 1), context(choosing: texts[0], screen)) == .weigh)
    }

    private func context(choosing index: Int, _ tree: ScreenTree) -> ActionContext {
        var c = context(tree)
        c.target = tree.target(tree.pressed(index))
        return c
    }

    @Test func sheSeesTheOpenTabsAndWindows() {
        let two = browser(["Lark", "Finch"], front: 1, page: "Finch", windows: ["Mail", ""])
        #expect(two.text.contains(#"Tabs: "Lark", "Finch" (in front)"#) && !two.text.contains("A tab in the page"))
        #expect(two.text.contains(#"Other windows of this app: "Mail""#))
        #expect(!browser([], front: nil, page: "Finch").text.contains("Tabs:") && !browser(["Lark"], front: 0, page: "Lark").text.contains("Other windows"))
        let many = browser((1...30).map { "Tab \($0)" }, front: 29, page: "Tab 30").text
        #expect(many.contains(#""Tab 30" (in front)"#) && many.contains("and 18 more") && !many.contains(#""Tab 15""#))
    }

    @Test func sheIsToldWhenAPageTookThePlaceOfAnother() {
        let lark = browser(["Lark"], front: 0, page: "Lark"), told = #""Finch" took the place of "Lark" in the same tab, so "Lark" isn't open there any more. If the user wants both, call open with https://voices.example/Lark."#
        #expect(browser(["Finch"], front: 0, page: "Finch").news(since: lark) == told)
        #expect(browser(["Lark", "Finch"], front: 1, page: "Finch").news(since: lark) == nil, "It got a tab of its own")
        #expect(browser(["Lark", "Finch"], front: 0, page: "Lark").news(since: browser(["Lark", "Finch"], front: 1, page: "Finch")) == nil, "She went to the other tab")
        #expect(browser(["Lark"], front: 0, page: "Lark").news(since: lark) == nil && browser(["Finch"], front: 0, page: "Finch").news(since: nil) == nil)
        #expect(browser(["Finch"], front: nil, page: "Finch").news(since: browser(["Lark"], front: nil, page: "Lark")) == told, "With one tab it needs no mark")
        #expect(browser(["A", "Finch"], front: nil, page: "Finch").news(since: browser(["A", "Lark"], front: nil, page: "Lark")) == nil, "Nothing says which tab was in front")
        let newTab = Action.key(KeyCombo([.cmd], "t")), notes = tree { $0.add(node("AXWindow", "Notes", frame: window)) }.snapshot(app: "Notes", window: "Notes", area: window).snapshot
        #expect(lark.news(since: lark, after: [newTab])?.hasPrefix("No new tab opened.") == true && browser(["Lark", "New"], front: 1, page: "New").news(since: lark, after: [newTab]) == nil)
        #expect(notes.news(since: notes, after: [newTab]) == nil, "In an app with no pages these keys do something else")
        var other = browser(["Finch"], front: 0, page: "Finch", windows: ["Lark"])
        #expect(other.news(since: lark) == nil, "The first page is in another window now")
        other.app = "Safari"
        #expect(other.news(since: lark) == nil)
        let start = tree { $0.add(.init("AXWebArea", title: "New Tab", frame: window, url: URL(string: "chrome://newtab")), to: $0.add(node("AXWindow", "New Tab", frame: window))) }
        #expect(lark.news(since: start.snapshot(app: "Firefox", window: "New Tab", area: window).snapshot) == nil, "A blank page is no loss")
    }

    @Test func sheIsToldWhenAPageIsOpenInAnotherTabToo() {
        let opened = [Action.open("voices.example/Finch")], both = browser(["Finch", "Lark"], front: 1, page: "Lark"), twice = browser(["Finch", "Lark", "Finch"], front: 2, page: "Finch")
        let told = #"Another open tab is called "Finch" too. If it's the same page and the user doesn't want it twice, close this one with cmd+w."#
        #expect(twice.news(since: both, after: opened) == told)
        #expect(twice.news(since: both) == nil, "The user opened it")
        for memory in [" - Memory usage - 16.0 MB", " – Arbeitsspeichernutzung – 1,2\u{a0}GB"] {
            let old = browser(["Finch" + memory, "Lark"], front: 1, page: "Lark"), new = browser(["Finch" + memory, "Lark", "Finch"], front: 2, page: "Finch")
            #expect(new.news(since: old, after: opened) == told && new.text.contains(#"Tabs: "Finch", "Lark", "Finch" (in front)"#), "Chrome names a tab's memory too")
        }
        #expect(browser(["Finch", "Lark", "Wren"], front: 2, page: "Wren").news(since: both, after: opened) == nil)
        #expect(browser(["Finch", "Lark"], front: 0, page: "Finch").news(since: both, after: opened) == nil, "She went to the tab that was there")
        #expect(browser(["Finch", "Finch"], front: 1, page: "Finch").news(since: both, after: opened)?.contains("cmd+w") == false, "Closing it would lose the way back to the page it replaced")
        let blank = tree {
            let top = $0.add(node("AXWindow", "New Tab", frame: window)), bar = $0.add(node("AXTabGroup"), to: top)
            for (name, value) in [("Finch", "0"), ("New Tab", "1")] { $0.add(node("AXRadioButton", name, value: value, subrole: "AXTabButton"), to: bar) }
        }.snapshot(app: "Firefox", window: "New Tab", area: window).snapshot
        #expect(browser(["Finch", "Finch"], front: 1, page: "Finch").news(since: blank, after: [.key(KeyCombo([], "return"))]) == told, "She typed the address in a new tab")
    }

    @Test func aWindowReadOnlyInPartSaysSo() {
        var screen = tree { $0.add(node("AXWindow", "Notes", frame: window)) }
        #expect(!screen.snapshot(app: "Notes", window: "Notes", area: window).snapshot.text.contains(Snapshot.partial))
        screen.isWhole = false
        #expect(screen.snapshot(app: "Notes", window: "Notes", area: window).snapshot.text.contains(Snapshot.partial))
    }

    @Test func keepsTheFocusedFieldWhenThereIsTooMuch() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            for number in 1...(Snapshot.maxControls * 5 / 2) { $0.add(node("AXButton", "Button \(number)"), to: top) }
            $0.focused = $0.add(node("AXTextArea", "Message"), to: top)
        }
        let (snapshot, order) = screen.snapshot(app: "", window: "", area: window)
        #expect(snapshot.controls.count == Snapshot.maxControls && order.count == Snapshot.maxControls)
        #expect(snapshot.controls.last?.label == "Message" && snapshot.focused == Snapshot.maxControls)
    }

    @Test func theScreenNamesOnlyTheFocusedControl() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            for number in 1...20 { $0.add(node("AXButton", "Button \(number)"), to: top) }
            $0.focused = $0.add(node("AXTextArea", "Message"), to: top)
        }
        let snapshot = screen.snapshot(app: "Mail", window: "New", area: window).snapshot
        #expect(snapshot.controls.count == 21)
        #expect(snapshot.text.hasSuffix("\nControls: get their numbers with find\n#21 text area \"Message\" focused"))
    }

    @Test func passwordsNeverLeaveTheScreen() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXTextField", "Password", value: "••••", subrole: "AXSecureTextField"), to: top)
            $0.add(.init("AXTextField", placeholder: "Your password", value: "hunter2", frame: seen), to: top)
            $0.add(node("AXTextField", "Email", value: "me"), to: top)
        }
        #expect(screen.snapshot(app: "", window: "", area: window).snapshot.controls.map(\.value) == [nil, nil, "me"])
        #expect(screen.target(2).value == nil)
    }

    @Test func aClickOnTheTextOfAButtonIsAClickOnTheButton() {
        var text = 0, icon = 0, plain = 0
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            let button = $0.add(node("AXButton", about: "Delete account"), to: web)
            let group = $0.add(node("AXGroup"), to: button)
            (text, icon) = ($0.add(node("AXStaticText", value: "Go"), to: group), $0.add(node("AXImage"), to: group))
            plain = $0.add(node("AXStaticText", value: "Hello"), to: web)
        }
        #expect(page.target(page.pressed(text)).label == "Delete account")
        #expect(press(text, page) == .ask(.erase) && press(icon, page) == .ask(.erase))
        #expect(page.pressed(plain) == plain)
    }

    @Test func anIconDrawnByAFontHasNoName() {
        var icon = 0
        let page = tree {
            let top = $0.add(node("AXWebArea", frame: window))
            $0.add(node("AXTextField", "Search videos"), to: top)
            icon = $0.add(node("AXButton", "\u{E938}"), to: top)
        }
        #expect(page.label(icon) == "")
        #expect(page.snapshot(app: "Safari", window: "", area: window).snapshot.controls.contains { $0.role == "button" && $0.label.isEmpty })
        var c = context(page, "Search for videos")
        c.target = page.pressedTarget(page.pressed(icon))
        #expect(gate.settle(.press(control: 1), c) == .allow)
    }

    @Test func anAppInTheDockIsNamedLikeOpeningIt() {
        var safari = 0, folder = 0, window = 0, script = 0, trash = 0
        let dock = tree {
            let list = $0.add(node("AXList", frame: seen))
            safari = $0.add(node("AXDockItem", "Safari", subrole: "AXApplicationDockItem"), to: list)
            folder = $0.add(node("AXDockItem", "Downloads", subrole: "AXFolderDockItem"), to: list)
            window = $0.add(node("AXDockItem", "Notes", subrole: "AXMinimizedWindowDockItem"), to: list)
            script = $0.add(node("AXDockItem", "install.command", subrole: "AXDocumentDockItem"), to: list)
            trash = $0.add(node("AXDockItem", "Trash", subrole: "AXTrashDockItem"), to: list)
        }
        func click(_ index: Int) -> Decision {
            var c = context(dock, "Open Safari", app: "Dock", isBrowser: false)
            c.target = dock.pressedTarget(dock.pressed(index))
            return gate.settle(.click(x: 5, y: 5, .left), c)
        }
        #expect(dock.pressedTarget(dock.pressed(safari))?.label == "Safari")
        #expect([safari, folder, window].map(click) == [.allow, .allow, .allow])
        #expect([script, trash].map(click) == [.ask(.command), .allow])
    }

    @Test func aHarmlessTitleCantHideWhatAButtonDoes() {
        var x = 0, help = 0, ok = 0
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            x = $0.add(node("AXButton", "X", about: "Delete conversation"), to: web)
            help = $0.add(.init("AXButton", title: "Continue", help: "Pay now", frame: seen), to: web)
            ok = $0.add(node("AXButton", "OK", about: "Confirm"), to: web)
        }
        #expect(press(x, page) == .ask(.erase))
        #expect(press(help, page) == .ask(.pay))
        #expect(page.label(x) == "Delete conversation", "A button shown as one sign is named by what it does")
        #expect(page.label(ok) == "OK")
    }

    @Test func theDialogAroundAButtonExplainsIt() {
        var ok = 0, cancel = 0
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let sheet = $0.add(node("AXSheet", frame: window), to: top)
            $0.add(node("AXStaticText", value: "Are you sure you want to delete “Taxes”?"), to: sheet)
            ok = $0.add(node("AXButton", "OK"), to: sheet)
            cancel = $0.add(node("AXButton", "Cancel"), to: sheet)
        }
        for button in [ok, cancel] { #expect(screen.surroundings(of: button).contains("Are you sure you want to delete “Taxes”?")) }
        #expect(screen.surroundings(of: ok).contains(#">>> button "OK""#))
    }

    private func click(_ index: Int, at spot: CGPoint, _ tree: ScreenTree, _ said: String = "Play some famous Thai songs") -> Decision {
        var c = context(tree, said)
        c.target = tree.pressedTarget(tree.pressed(index))
        return gate.settle(.click(x: 1, y: 1, .left), c, in: tree, at: tree.shown(at: spot, on: tree.pressed(index)))
    }

    private static let page = CGRect(x: 0, y: 0, width: 1200, height: 800)

    @Test func aSpotOnACoverOverThePageIsNotTheControlItHides() {
        var backdrop = 0
        let screen = tree {
            let web = $0.add(node("AXWebArea", frame: Self.page))
            let app = $0.add(node("AXGroup", frame: Self.page), to: web)
            let side = $0.add(node("AXGroup", frame: CGRect(x: 0, y: 40, width: 240, height: 760)), to: app)
            $0.add(node("AXStaticText", value: "Clear filters", frame: CGRect(x: 16, y: 60, width: 90, height: 20)), to: side)
            $0.add(node("AXStaticText", value: "Your playlists and saved songs", frame: CGRect(x: 16, y: 90, width: 200, height: 20)), to: side)
            let list = $0.add(node("AXGroup", frame: CGRect(x: 400, y: 60, width: 460, height: 300)), to: app)
            let row = $0.add(node("AXRow", frame: CGRect(x: 408, y: 70, width: 444, height: 60)), to: list)
            $0.add(node("AXStaticText", value: "Famous Thai songs", frame: CGRect(x: 470, y: 80, width: 200, height: 20)), to: row)
            backdrop = $0.add(node("AXGroup", frame: CGRect(x: 8, y: 48, width: 1184, height: 744)), to: $0.add(node("AXGroup", frame: Self.page), to: app))
        }
        for spot in [CGPoint(x: 600, y: 112), CGPoint(x: 1000, y: 600)] { #expect(screen.shown(at: spot, on: backdrop) == backdrop) }
    }

    @Test func aSpotOnACardWithNoNameIsWhatTheCardShows() {
        for isScrolled in [false, true] {
            var overlay = 0, veil = 0
            let screen = tree {
                let web = $0.add(node("AXWebArea", frame: CGRect(x: 0, y: 0, width: 1200, height: isScrolled ? 9_000 : 800)), to: isScrolled ? $0.add(node("AXScrollArea", frame: Self.page)) : nil)
                let card = $0.add(node("AXGroup", frame: CGRect(x: 400, y: 60, width: 460, height: 300)), to: web)
                $0.add(node("AXStaticText", value: "Buy this album", frame: CGRect(x: 420, y: 80, width: 200, height: 20)), to: card)
                overlay = $0.add(node("AXGroup", frame: CGRect(x: 400, y: 60, width: 460, height: 300)), to: card)
                veil = $0.add(node("AXGroup", frame: Self.page), to: web)
            }
            let spot = CGPoint(x: 500, y: 90)
            #expect(screen.label(screen.shown(at: spot, on: overlay)) == "Buy this album")
            #expect(screen.shown(at: spot, on: veil) == veil)
        }
    }

    @Test func anIconWithNoNameIsToldWithWhatIsRightBesideIt() {
        var pay = 0, bin = 0, alone = 0
        let screen = tree {
            let scroll = $0.add(node("AXScrollArea", "A lamp for your desk Pay €20", frame: Self.page))
            let web = $0.add(node("AXWebArea", frame: Self.page), to: scroll)
            $0.add(node("AXStaticText", value: "Pay €20", frame: CGRect(x: 304, y: 105, width: 60, height: 20)), to: web)
            pay = $0.add(node("AXButton", frame: CGRect(x: 370, y: 103, width: 24, height: 24)), to: web)
            let row = $0.add(node("AXRow", "Amy, Friday", frame: CGRect(x: 300, y: 200, width: 600, height: 30)), to: web)
            $0.add(node("AXStaticText", value: "Delete", frame: CGRect(x: 304, y: 205, width: 60, height: 20)), to: row)
            bin = $0.add(node("AXButton", frame: CGRect(x: 370, y: 203, width: 24, height: 24)), to: row)
            alone = $0.add(node("AXButton", frame: CGRect(x: 500, y: 103, width: 24, height: 24)), to: web)
        }
        for icon in [pay, bin, alone] {
            let frame = screen.nodes[icon].frame
            #expect(screen.shown(at: CGPoint(x: frame.midX, y: frame.midY), on: icon) == icon, "Not the area that holds it")
        }
        #expect(screen.surroundings(of: pay).contains(">>> button with no name, right beside \"Pay €20\""))
        #expect(screen.surroundings(of: bin).contains(">>> button with no name, right beside \"Delete\""), "Not the row that holds it")
        #expect(screen.surroundings(of: alone).contains(">>> button with no name\n") || screen.surroundings(of: alone).hasSuffix(">>> button with no name"), "Too far from anything")
    }

    @Test func anIconWithNoNameIsNotToldAsTheButtonsBesideIt() {
        var search = 0, send = 0
        let screen = tree {
            let web = $0.add(node("AXWebArea", frame: Self.page))
            $0.add(node("AXButton", "Buy now", frame: CGRect(x: 100, y: 100, width: 70, height: 24)), to: web)
            search = $0.add(node("AXButton", frame: CGRect(x: 174, y: 100, width: 30, height: 24)), to: web)
            $0.add(node("AXButton", "Delete account", frame: CGRect(x: 208, y: 100, width: 20, height: 24)), to: web)
            $0.add(node("AXTextArea", "Message", value: "See you at six", frame: CGRect(x: 100, y: 200, width: 300, height: 24)), to: web)
            $0.add(node("AXButton", "Attach", frame: CGRect(x: 404, y: 200, width: 24, height: 24)), to: web)
            send = $0.add(node("AXButton", frame: CGRect(x: 432, y: 200, width: 24, height: 24)), to: web)
        }
        #expect(screen.surroundings(of: search).contains(">>> button with no name\nbutton \"Delete account\""))
        #expect(screen.surroundings(of: send).contains(">>> button with no name, right beside text area \"Message\""), "A field says what goes with it")
    }

    @Test func wordsAtOrRightNextToAClickStillAsk() {
        var delete = 0, trash = 0, icon = 0, cart = 0
        let screen = tree {
            let web = $0.add(node("AXWebArea", frame: Self.page))
            let app = $0.add(node("AXGroup", frame: Self.page), to: web)
            $0.add(node("AXStaticText", value: "Your songs and saved albums", frame: CGRect(x: 16, y: 16, width: 200, height: 20)), to: app)
            delete = $0.add(node("AXButton", "Delete", frame: CGRect(x: 20, y: 100, width: 80, height: 24)), to: app)
            trash = $0.add(node("AXButton", frame: CGRect(x: 120, y: 100, width: 80, height: 24)), to: app)
            $0.add(node("AXStaticText", value: "Delete", frame: CGRect(x: 130, y: 104, width: 50, height: 16)), to: trash)
            let pay = $0.add(node("AXGroup", frame: CGRect(x: 300, y: 100, width: 140, height: 30)), to: app)
            $0.add(node("AXStaticText", value: "Pay €20", frame: CGRect(x: 304, y: 105, width: 60, height: 20)), to: pay)
            icon = $0.add(node("AXButton", frame: CGRect(x: 400, y: 103, width: 24, height: 24)), to: pay)
            let order = $0.add(node("AXGroup", frame: CGRect(x: 300, y: 200, width: 300, height: 80)), to: app)
            $0.add(node("AXStaticText", value: "Remove everything in your cart", frame: CGRect(x: 304, y: 205, width: 260, height: 20)), to: order)
            cart = $0.add(node("AXButton", frame: CGRect(x: 304, y: 240, width: 24, height: 24)), to: order)
        }
        #expect(click(delete, at: CGPoint(x: 60, y: 112), screen) == .ask(.erase), "Its own label")
        #expect(click(trash, at: CGPoint(x: 160, y: 112), screen) == .ask(.erase), "Its own text")
        #expect(screen.surroundings(of: icon).contains("\"Pay €20\"\n>>> button with no name"), "A price right beside it")
        #expect(screen.surroundings(of: cart).contains("\"Remove everything in your cart\"\n>>> button with no name"))
    }

    private func card(clicking index: Int, _ tree: ScreenTree, _ action: Action = .click(x: 1, y: 1, .left), app: String = "Safari", risk: Risk = .pay, _ change: (inout ActionContext) -> Void = { _ in }) -> Question {
        var c = context(tree, "Play the video of Amy", app: app, isBrowser: tree.hasPage)
        c.target = tree.pressedTarget(tree.pressed(index))
        change(&c)
        return Question(about: action, risk, c)
    }

    @Test func aCardForAClickThatOnlyFoundABoxIsNameless() {
        var picture = 0, main = 0, title = 0, chip = 0, held = 0, pane = 0
        let screen = tree {
            let web = $0.add(node("AXWebArea", frame: Self.page))
            main = $0.add(node("AXGroup", subrole: "AXLandmarkMain", frame: Self.page), to: web)
            picture = $0.add(node("AXGroup", frame: CGRect(x: 40, y: 100, width: 500, height: 280)), to: main)
            title = $0.add(node("AXLink", about: "Amy sings in the garden", frame: CGRect(x: 556, y: 100, width: 540, height: 26)), to: main)
            $0.add(node("AXStaticText", value: "Subscribe for more songs", frame: CGRect(x: 556, y: 200, width: 420, height: 14)), to: main)
            chip = $0.add(node("AXGroup", frame: CGRect(x: 900, y: 20, width: 100, height: 30)), to: main)
            $0.add(node("AXStaticText", value: "Buy now", frame: CGRect(x: 910, y: 26, width: 80, height: 16)), to: chip)
            held = $0.add(node("AXGroup", about: "Order summary", frame: CGRect(x: 600, y: 400, width: 300, height: 200)), to: main)
            $0.add(node("AXButton", "Pay", frame: CGRect(x: 610, y: 560, width: 60, height: 24)), to: held)
        }
        let native = tree {
            let top = $0.add(node("AXWindow", "Library", frame: Self.page))
            pane = $0.add(node("AXGroup", frame: CGRect(x: 0, y: 40, width: 900, height: 700)), to: top)
            $0.add(node("AXStaticText", value: "Remove from your library"), to: pane)
            $0.add(node("AXButton", "Shuffle"), to: pane)
        }
        #expect(card(clicking: picture, screen).isNameless, "Chromium keeps the empty box around a picture")
        #expect(card(clicking: main, screen).isNameless, "WebKit drops it, and the click finds the page's whole main part")
        #expect(card(clicking: pane, native, app: "Records").isNameless, "A pane of a window")
        #expect(card(clicking: picture, screen) { $0.target = nil }.isNameless, "A drawing with nothing to read")
        #expect(!card(clicking: title, screen).isNameless)
        #expect(!card(clicking: chip, screen).isNameless, "A box drawn as a button is named by its only text")
        #expect(!card(clicking: held, screen).isNameless, "A box with a name of its own")
        #expect(!card(clicking: picture, screen, .press(control: 3)).isNameless, "A numbered control was chosen, not found under a spot")
        #expect(!card(clicking: picture, screen, .drag(fromX: 1, fromY: 1, toX: 9, toY: 9)).isNameless, "A drag has no number to use instead")
        #expect(!card(clicking: picture, screen, risk: .erase) { $0.selection = .init("Taxes", count: 2) }.isNameless, "It names what is selected")
    }

    @Test func aCardToSendSaysWhatOrToWhom() {
        let mail = ActionContext(.ai, said: "Send it", app: "Mail")
        func isNameless(_ change: (inout ActionContext) -> Void) -> Bool {
            var c = mail
            c.target = .init("group", "")
            change(&c)
            return Question(about: .click(x: 1, y: 1, .left), .send, c).isNameless
        }
        #expect(isNameless { _ in })
        #expect(!isNameless { $0.recipients = ["Amy"] })
        #expect(!isNameless { $0.sentBefore = true })
        #expect(!isNameless {
            $0.focus = .init("text area", "Message")
            $0.focus?.value = "See you at seven"
        })
    }

    @Test func returnWithTheWholePageInFocusIsTurnedBackWithoutAQuestion() {
        func press(_ focus: String, _ label: String = "", inDialog: Bool = false, by origin: ActionContext.Origin = .ai) -> Decision {
            var page = tree {
                let web = $0.add(node("AXWebArea", frame: window))
                let box = $0.add(node("AXGroup", label, subrole: inDialog ? "AXApplicationDialog" : ""), to: web)
                $0.add(node("AXLink", "Skip to main content"), to: box)
                $0.add(node("AXLink", "Donate"), to: box)
                $0.add(node("AXTextField", "Search books"), to: box)
                $0.add(node("AXButton", inDialog ? "Delete project" : "Go!"), to: box)
            }
            page.focused = page.nodes.firstIndex { $0.role == focus }
            var c = context(page, "Find books about whales")
            if origin == .user { c = ActionContext(.user, said: "Press return", app: "Google Chrome", isBrowser: true, window: "", page: nil, tree: page) }
            return gate.decide(.key(KeyCombo("return")!), c)
        }
        for focus in ["AXWebArea", "AXGroup"] {
            guard case .refuse(let why) = press(focus) else { Issue.record("\(focus): \(press(focus))"); continue }
            #expect(why.contains("click"), "She learns what to do instead")
            #expect(press(focus, by: .user) == .weigh, "\(focus), asked for by the user")
        }
        var music = tree { $0.add(node("AXButton", "Go!"), to: $0.add(node("AXGroup"), to: $0.add(node("AXWindow")))) }
        music.focused = 1
        #expect(gate.decide(.key(KeyCombo("return")!), context(music, app: "Music", isBrowser: false)) == .weigh, "An app's own box may take Return")
        #expect(press("AXGroup", inDialog: true) == .weigh, "A dialog's own button takes Return")
        #expect(press("AXGroup", "Donate now") == .weigh, "A box with a name may be a button")
    }

    @Test func returnInASearchAreaIgnoresTheRestOfThePage() {
        func search(_ box: String, _ area: String = "AXLandmarkSearch", beside buttons: [String] = ["Search", "Clear search field", "Browse"], inDialog: Bool = false) -> (page: ScreenTree, box: Int) {
            var found = 0
            var page = tree {
                let web = $0.add(node("AXWebArea", frame: window))
                let main = $0.add(node("AXGroup"), to: web)
                $0.add(node("AXButton", "Remove Sounds of the Ocean from Your Library"), to: $0.add(node("AXGroup"), to: main))
                var bar = $0.add(node("AXGroup", subrole: area), to: $0.add(node("AXGroup"), to: main))
                if inDialog { bar = $0.add(node("AXGroup", subrole: "AXApplicationDialog"), to: bar) }
                found = $0.add(node(box, "What do you want to play?", value: "Moon Song"), to: bar)
                for button in buttons { $0.add(node("AXButton", button), to: $0.add(node("AXGroup"), to: bar)) }
            }
            page.focused = found
            return (page, found)
        }
        func press(_ found: (page: ScreenTree, box: Int)) -> Decision {
            gate.decide(.key(KeyCombo("return")!), context(found.page, "Play a recent song", app: "Spotify", isBrowser: false))
        }
        for box in ["AXComboBox", "AXTextField"] {
            #expect(search(box).page.role(search(box).box) == "search field")
            #expect(press(search(box)) == .allow, "\(box)")
            #expect(press(search(box, "")) == .weigh, "\(box) outside a search area")
        }
        #expect(search("AXTextArea").page.role(search("AXTextArea").box) == "text area")
        #expect(search("AXComboBox", inDialog: true).page.role(search("AXComboBox", inDialog: true).box) == "combo box", "A dialog inside it is not a search")
        let secret = tree { $0.add(node("AXTextField", "Password", subrole: "AXSecureTextField"), to: $0.add(node("AXGroup", subrole: "AXLandmarkSearch"))) }
        #expect(secret.role(1) == "text field" && secret.target(1).isSecure)
    }

    @Test func theSiteIsTheOuterPage() {
        let page = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://Mail.Google.com/mail/u/0")), to: top)
            $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://ads.example.com")), to: web)
        }
        #expect(context(page).site == "mail.google.com")
        #expect(context(page, app: "Slack", isBrowser: false).site == nil)
        #expect(context(tree { $0.add(node("AXWindow")) }).site == "", "An unknown page is not the same as no page")
    }

    @Test func findsWhoAMessageIsFor() {
        let mail = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXTextField", "To:", value: "Amy Silva, Bruno Costa"), to: top)
            $0.add(node("AXTextField", "Cc:", value: ""), to: top)
            $0.add(node("AXTextField", "Subject:", value: "To do"), to: top)
        }
        #expect(context(mail, app: "Mail", isBrowser: false).recipients == ["Amy Silva", "Bruno Costa"])
        let empty = tree { $0.add(node("AXWindow")) }
        func people(_ app: String, _ title: String) -> [String] { context(empty, app: app, isBrowser: false, window: title).recipients }
        #expect(people("Messages", "Amy Silva") == ["Amy Silva"])
        #expect(people("Messages", "Amy & Bruno") == ["Amy", "Bruno"])
        #expect(people("Slack", "Amy Silva (DM) - Company - Slack") == ["Amy Silva"])
        #expect(people("Slack", "general (Channel) - Company - 2 new items - Slack") == ["#general"])
        #expect(people("Discord", "#general | Server - Discord") == ["#general"])
        #expect(people("Discord", "(3) @Amy - Discord") == ["Amy"])
        #expect(people("Microsoft Teams", "Chat | Amy Silva | Microsoft Teams") == ["Amy Silva"])
        #expect(people("Notes", "Amy Silva") == [])
    }

    @Test(arguments: [
        ("Type a message to Amy Silva", ["Amy Silva"]), ("Type a message to mum", ["mum"]), ("Type to Amy", ["Amy"]), ("Reply to Bruno", ["Bruno"]), ("Message to Amy Silva", ["Amy Silva"]),
        ("Message Amy", ["Amy"]), ("Message @bruno", ["@bruno"]), ("Message #general", ["#general"]), ("Message Amy & Bruno", ["Amy", "Bruno"]), ("Type a message to 🌸", []),
        ("Type a message", []), ("Message", []), ("Message Body", []), ("Message (optional)", []), ("Message text", []), ("Write a message here", []), ("Search", []), ("Comment", []),
    ] as [(String, [String])]) func aMessageFieldCanSayWhoItIsFor(_ label: String, _ people: [String]) {
        let page = tree {
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://chat.example")), to: $0.add(node("AXWindow", "Chat", frame: window)))
            $0.add(node("AXStaticText", value: "Type a message to Dana"), to: web)
            $0.add(node("AXTextArea", label, frame: CGRect(x: 300, y: 500, width: 400, height: 40)), to: web)
        }
        #expect(context(page).recipients == people)
    }

    @Test(arguments: [("Type a message to Amy", "Type a message"), ("Type a message", "Message Amy"), ("Message Amy", "Message Amy")])
    func aMessageFieldWithTwoNamesIsStillForOnePerson(_ label: String, _ placeholder: String) {
        let page = tree {
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://chat.example")), to: $0.add(node("AXWindow", "Chat", frame: window)))
            var field = node("AXTextArea", label, frame: CGRect(x: 300, y: 500, width: 400, height: 40))
            field.placeholder = placeholder
            $0.add(field, to: web)
        }
        #expect(context(page).recipients == ["Amy"])
    }

    @Test func sheIsToldWhenMacOSIsAsking() {
        var seen = Snapshot(app: "Notes", window: "Notes")
        #expect(!seen.text.contains("only you can answer"))
        seen.isMacAsking = true
        #expect(seen.text.contains("only you can answer"))
    }

    @Test func twoOpenChatsNameBoth() {
        let page = tree {
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://social.example")), to: $0.add(node("AXWindow", "Home", frame: window)))
            for (label, x) in [("Message Amy", 100.0), ("Message Bruno", 400), ("Message Amy", 700)] { $0.add(node("AXTextArea", label, frame: CGRect(x: x, y: 500, width: 200, height: 40)), to: web) }
        }
        #expect(context(page).recipients == ["Amy", "Bruno"])
        var asked = context(page)
        (asked.origin, asked.said, asked.target) = (.ai, "Tell Amy I'm late and send it", .init("button", "Send"))
        #expect(gate.settle(.press(control: 1), asked) == .ask(.send))
    }

    @Test func knowsTheFileBehindAnIcon() {
        var row = 0, name = 0
        let finder = tree {
            let top = $0.add(node("AXWindow", frame: window))
            row = $0.add(node("AXRow"), to: top)
            name = $0.add(.init("AXTextField", value: "run.command", url: URL(filePath: "/tmp/run.command")), to: $0.add(node("AXCell"), to: row))
        }
        #expect(finder.file(row)?.path == "/tmp/run.command" && finder.file(name) == finder.file(row))
        #expect(finder.label(row) == "run.command")
    }

    @Test func returnFindsThePaymentFurtherOut() {
        var field = 0, pay = 0, search = 0, message = 0
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            let outer = $0.add(node("AXGroup"), to: web), inner = $0.add(node("AXGroup"), to: outer)
            field = $0.add(node("AXTextField", "Card number"), to: inner)
            $0.add(node("AXButton", "Help"), to: inner)
            pay = $0.add(node("AXButton", "Pay €50"), to: outer)
            let bar = $0.add(node("AXGroup"), to: outer)
            search = $0.add(node("AXTextField", "Search"), to: bar)
            $0.add(node("AXButton", "Go"), to: bar)
            let chat = $0.add(node("AXGroup"), to: outer)
            message = $0.add(node("AXTextArea", "Message"), to: chat)
            $0.add(node("AXButton", "Attach"), to: chat)
            $0.add(node("AXButton", "Send"), to: chat)
        }
        #expect(page.defaultButton(from: field) != pay, "The closest button isn't the payment, so the look is told all of them")
        for button in ["Help", "Pay €50", "Send"] { #expect(page.surroundings(of: field).contains("button \"\(button)\"")) }
        #expect(page.defaultButton(from: search).map(page.label) == "Go")
        #expect(page.defaultButton(from: message) == nil, "Two buttons, and nothing says which one")
    }

    @Test func theSmallPrintCounts() {
        var first = 0, second = 0, long = 0
        let filler = String(repeating: "All about our lovely service. ", count: 60)
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            let dialog = $0.add(node("AXGroup", subrole: "AXApplicationDialog"), to: web)
            $0.add(node("AXStaticText", value: filler + "You will be charged €99."), to: dialog)
            first = $0.add(node("AXButton", "Continue"), to: dialog)
            let order = $0.add(node("AXGroup"), to: web)
            $0.add(node("AXStaticText", value: "Total €99"), to: order)
            let buttons = $0.add(node("AXGroup"), to: order)
            $0.add(node("AXStaticText", value: "Thanks for shopping with us"), to: buttons)
            second = $0.add(node("AXButton", "Confirm"), to: buttons)
            long = $0.add(node("AXButton"), to: web)
            $0.add(node("AXStaticText", value: filler), to: long)
            $0.add(node("AXStaticText", value: "Subscribe for €20"), to: long)
        }
        for (index, words) in [(first, "You will be charged €99."), (second, "Total €99"), (long, "Subscribe for €20")] { #expect(page.surroundings(of: index).contains(words), "\(page.surroundings(of: index))") }
    }

    @Test func aTerminalIsNoChat() {
        let editor = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXTextArea", "Terminal 1, chat-server"), to: top)
        }
        #expect(editor.messageField() == nil)
    }

    @Test func namesThatCantBeReadStillCount() {
        let mail = tree { $0.add(node("AXTextField", "To:", value: "\u{FFFC}"), to: $0.add(node("AXWindow", frame: window))) }
        #expect(context(mail, app: "Mail", isBrowser: false).recipients == [ActionContext.unreadable])
    }

    @Test func aBrowserMayHaveUnsavedWork() {
        let page = tree { $0.add(node("AXWebArea", frame: window)) }
        #expect(gate.settle(.key(KeyCombo("cmd+w")!), context(page)) == .ask(.unclear))
    }

    @Test func aWholePageCanBeRead() {
        let page = tree {
            let web = $0.add(node("AXWebArea", "News", frame: window))
            let line = $0.add(node("AXGroup"), to: web)
            $0.add(node("AXStaticText", value: "Rain"), to: line)
            $0.add(node("AXStaticText", value: "tomorrow."), to: line)
            $0.add(node("AXStaticText", value: "More inside."), to: $0.add(node("AXLink"), to: web))
            $0.add(node("AXTextField", "Password", value: "hunter2"), to: web)
        }
        let snapshot = page.snapshot(app: "Safari", window: "", area: window).snapshot
        #expect(snapshot.controls.last.map { "\($0.role) \($0.label)" } == "page News")
        #expect(snapshot.controls(named: "news").isEmpty, "It isn't something to click")
        #expect(page.text(of: 0) == "Rain tomorrow.\nMore inside.")
    }

    @Test func aNumberIsOnlyAControlNamedExactlyThat() {
        let keys = tree {
            let top = $0.add(node("AXWindow", "Calculator", frame: window))
            for name in ["Row 1", "1", "Row 12"] { $0.add(node("AXButton", name), to: top) }
        }
        let snapshot = keys.snapshot(app: "Calculator", window: "", area: window).snapshot
        #expect(snapshot.controls(named: "1").map(\.label) == ["1"])
        #expect(snapshot.controls(named: "12").isEmpty)
        #expect(snapshot.controls(named: "row").map(\.label) == ["Row 1", "Row 12"])
    }
}
