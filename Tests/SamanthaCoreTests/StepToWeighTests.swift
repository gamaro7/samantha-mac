import CoreGraphics
import Testing
@testable import SamanthaCore

@Suite struct StepToWeighTests {
    private func node(_ role: String, _ title: String = "", value: String? = nil, at y: Double = 0) -> ScreenTree.Node {
        .init(role, title: title, value: value, frame: CGRect(x: 10, y: y, width: 200, height: 24))
    }

    private func told(_ tree: ScreenTree, at index: Int, _ change: (inout ActionContext) -> Void = { _ in }) -> String {
        var c = ActionContext(.ai, said: "Delete the two from Tuesday", app: "Recorder")
        c.target = tree.target(index)
        change(&c)
        return StepToWeigh(.press(control: 1, .left), c, in: tree, at: index).toName(as: .deletes)
    }

    private func list(_ names: [String]) -> (tree: ScreenTree, buttons: [Int]) {
        var tree = ScreenTree(), buttons: [Int] = []
        let window = tree.add(node("AXWindow", "All recordings"))
        for (line, name) in names.enumerated() {
            let row = tree.add(node("AXRow", at: Double(line) * 30), to: window)
            tree.add(node("AXStaticText", value: name, at: Double(line) * 30), to: row)
            buttons.append(tree.add(node("AXButton", "Delete", at: Double(line) * 30), to: row))
        }
        return (tree, buttons)
    }

    @Test func theTitleOfTheWindowIsTold() {
        let (tree, buttons) = list(["Choir"])
        #expect(told(tree, at: buttons[0]) { $0.window = "Choir, Wednesday" }.contains("The window's title: \"Choir, Wednesday\""))
        #expect(!told(tree, at: buttons[0]).contains("The window's title"))
    }

    @Test func whatIsChosenIsTold() {
        let (tree, buttons) = list(["Choir"])
        #expect(told(tree, at: buttons[0]) { $0.selection = .init("old.dmg", count: 3) }.contains("Chosen on this screen: “old.dmg” and 2 more"))
    }

    @Test func aButtonThatIsThereSeveralTimesIsToldWithItsOwnRow() {
        let (tree, buttons) = list(["Interview", "Choir", "Bus stop"])
        let words = told(tree, at: buttons[1])
        #expect(words.contains("In the same row as the control: \"Choir\""))
        #expect(!told(list(["Choir"]).tree, at: list(["Choir"]).buttons[0]).contains("In the same row"), "Only one has that name")
    }

    @Test func aWholePageIsNoRow() {
        var tree = ScreenTree(), again = 0
        let window = tree.add(node("AXWindow", "Shop")), page = tree.add(node("AXGroup"), to: window), bar = tree.add(node("AXGroup"), to: window)
        for line in 0..<30 { tree.add(node("AXStaticText", value: "Line \(line)"), to: page) }
        again = tree.add(node("AXButton", "Help"), to: page)
        tree.add(node("AXButton", "Help"), to: bar)
        #expect(!told(tree, at: again).contains("In the same row"))
    }

    @Test func theJudgementIsToldNothingMore() {
        let (tree, buttons) = list(["Interview", "Choir"])
        var c = ActionContext(.ai, said: "Delete the two from Tuesday", app: "Recorder")
        (c.target, c.window, c.selection) = (tree.target(buttons[0]), "All recordings", .init("Choir"))
        #expect(StepToWeigh(.press(control: 1, .left), c, in: tree, at: buttons[0]).question == Consequence.question(about: .press(control: 1, .left), c, in: tree, at: buttons[0]))
    }

    @Test(arguments: [
        ("line: nothing\nquestion: Delete “Choir”?", "Delete “Choir”?"), ("**question:** Pay €12.00 to Amy?\n", "Pay €12.00 to Amy?"), ("question: **Pay €12.00 to Amy?**", "Pay €12.00 to Amy?"),
        ("question: Delete “Choir”? It can't be undone.", "Delete “Choir”?"), ("question: Delete “Ready?” from your notes?", "Delete “Ready?” from your notes?"), ("question: Post \"Why not?\" to the group?", "Post \"Why not?\" to the group?"),
        ("question: unclear", nil), ("question: Delete it.", nil), ("question:", nil), ("Delete “Choir”?", nil), ("question: Delete “Choir”?\nquestion: Delete “Interview”?", nil),
        ("question: \(String(repeating: "very ", count: 30))long?", nil), (nil, nil),
    ])
    func onlyOneQuestionCountsAsItsName(_ answer: String?, _ words: String?) { #expect(StepToWeigh.named(by: answer) == words) }

    @Test(arguments: [("says: it deletes the choir\nanswer: yes", true), ("Answer: **Yes**.", true), ("answer: no", false), ("answer: yes\nanswer: no", false), ("yes", false), ("answer: yes, mostly", false), ("", false), (nil, false)])
    func onlyAPlainYesMeansThatTheSentenceTellsIt(_ answer: String?, _ tells: Bool) { #expect(StepToWeigh.tells(answer) == tells) }

    @Test(arguments: Consequence.allCases) func everyKindHasAMeaningOfItsOwn(_ kind: Consequence) {
        #expect(kind.meaning.count > 40 && Consequence.instructions.contains("\n\(kind.rawValue): \(kind.meaning)"))
        #expect(Consequence.allCases.filter { $0.meaning == kind.meaning } == [kind])
    }

    @Test func theWriterIsToldWhatTheStepDoesForCertain() {
        let (tree, buttons) = list(["Choir"])
        #expect(told(tree, at: buttons[0]).hasSuffix("\nWhat this step does for certain: \(Consequence.deletes.meaning)"))
    }
}
