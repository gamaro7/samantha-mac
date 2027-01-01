import Foundation
import Testing
@testable import SamanthaCore

@Suite struct AgreedDeletionTests {
    private static let list = screen("AXWindow"), sheet = screen("AXWindow", "AXSheet"), task = UUID()

    private static func screen(_ parts: String...) -> (tree: ScreenTree, button: Int) {
        var tree = ScreenTree(), inside: Int?
        for part in parts { inside = tree.add(.init(part, title: "Recordings"), to: inside) }
        let button = tree.add(.init("AXButton", title: "Delete"), to: inside)
        return (tree, button)
    }

    private static func step(_ screen: (tree: ScreenTree, button: Int), in app: String = "Recorder", on site: String? = nil) -> (step: StepToWeigh, c: ActionContext) {
        var c = ActionContext(.ai, said: "Delete recording 14", app: app, site: site)
        c.target = screen.tree.target(screen.button)
        return (StepToWeigh(.press(control: 1), c, in: screen.tree, at: screen.button), c)
    }

    private static func card(_ words: String?, _ risk: Risk = .erase) -> Question { Question(about: .press(control: 1), risk, step(list).c).named(words) }

    private static func agreed(_ words: String? = "Delete recording 14?", _ kind: Consequence = .deletes, in screen: (tree: ScreenTree, button: Int) = list, app: String = "Recorder", on site: String? = nil) -> AgreedDeletion? {
        AgreedDeletion(card(words), step(screen, in: app, on: site).step, kind, for: task)
    }

    @Test func theWindowThatAsksRightAfterTheYesIsTheSameDeletion() {
        for role in ["AXSheet", "AXDialog", "AXPopover"] {
            #expect(Self.agreed()?.leads(to: Self.step(Self.screen("AXWindow", role)).step, .deletes, for: Self.task) == true, "\(role)")
        }
        #expect(Self.agreed(on: "notes.example")?.leads(to: Self.step(Self.sheet, on: "notes.example").step, .deletes, for: Self.task) == true)
    }

    @Test(arguments: Consequence.allCases.filter { $0 != .deletes }) func onlyADeletionLeadsToADeletion(_ kind: Consequence) {
        #expect(Self.agreed("Delete recording 14?", kind) == nil)
        #expect(Self.agreed()?.leads(to: Self.step(Self.sheet).step, kind, for: Self.task) == false)
    }

    @Test func aCardThatNamedNothingAgreesToNothingMore() { #expect(Self.agreed(nil) == nil) }

    @Test func aStepInAWindowThatAsksOrBesideOneAgreesToNothingMore() {
        #expect(Self.agreed(in: Self.sheet) == nil)
        var beside = Self.sheet
        beside.button = beside.tree.add(.init("AXButton", title: "Delete"), to: 0)
        #expect(Self.agreed(in: beside) == nil)
    }

    @Test func anythingButTheAppsOwnWindowAsksAgain() throws {
        let agreed = try #require(Self.agreed()), onASite = try #require(Self.agreed(app: "Safari", on: "notes.example"))
        #expect(!agreed.leads(to: Self.step(Self.list).step, .deletes, for: Self.task), "The list itself")
        #expect(!agreed.leads(to: Self.step(Self.sheet, in: "Finder").step, .deletes, for: Self.task), "Another app")
        #expect(!onASite.leads(to: Self.step(Self.sheet, in: "Safari", on: "other.example").step, .deletes, for: Self.task), "Another site")
        #expect(!onASite.leads(to: Self.step(Self.sheet, in: "Safari").step, .deletes, for: Self.task), "The browser's own window")
        #expect(!agreed.leads(to: StepToWeigh(.press(control: 1), Self.step(Self.sheet).c, in: ScreenTree(), at: nil), .deletes, for: Self.task), "A place nobody could read")
        #expect(!agreed.leads(to: Self.step(Self.sheet).step, .deletes, for: UUID()), "New words from the user")
    }

    @Test func bothQuestionsAreCompared() throws {
        let yes = try #require(Self.agreed()).card
        let asked = try #require(Self.card("Delete all 7 recordings?").compared(after: yes))
        #expect(asked.contains("Delete recording 14?") && asked.contains("Delete all 7 recordings?"))
        #expect(Self.card(nil).compared(after: yes) == nil && yes.compared(after: Self.card(nil)) == nil, "What can't be named can't be compared")
    }

    @Test func theYesIsComparedWithTheWindowsOwnWords() throws {
        let yes = try #require(Self.agreed()), told = try #require(yes.compared(with: Self.step(Self.sheet).step))
        #expect(told.hasPrefix("First: Delete recording 14?\n") && told.contains("In a window that asks: \"Recordings\"\n>>> button \"Delete\""))
        #expect(!told.contains("They asked"), "What the user asked for could be taken for what the window says")
        #expect(yes.compared(with: Self.step(Self.list).step) == nil)
    }

    @Test func aLongWindowIsToldToItsEnd() throws {
        let long = "Delete this recording? " + String(repeating: "It is kept with its notes. ", count: 5) + "All 9 others go as well."
        var tree = ScreenTree()
        let sheet = tree.add(.init("AXSheet", title: long), to: tree.add(.init("AXWindow"))), button = tree.add(.init("AXButton", title: "Delete"), to: sheet)
        let told = try #require(Self.agreed()?.compared(with: Self.step((tree, button)).step))
        #expect(told.contains(long))
    }

    @Test func theSameButtonInTheWindowThatAsksIsAnotherQuestion() {
        let card = Self.card(nil), list = Self.step(Self.list).step
        #expect(card.about(list) == card.about(list) && card.about(list) != card.about(Self.step(Self.sheet).step))
    }

    @Test(arguments: [
        ("first: recording 14\nsecond: this\nanswer: same", true), ("**Answer:** Same.", true), ("answer: more", false), ("answer: same or more", false), ("answer: not the same", false),
        ("same", false), ("first: same\nsecond: same", false), ("answer: same\nanswer: more", false), ("answer: same\nanswer: same", false), ("", false), (nil, false),
    ])
    func onlyAPlainSameCounts(_ answer: String?, _ isSame: Bool) { #expect(AgreedDeletion.isSame(answer) == isSame) }
}
