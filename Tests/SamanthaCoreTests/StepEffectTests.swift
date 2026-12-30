import Testing

@testable import SamanthaCore

@Suite struct StepEffectTests {
    private let screen = Snapshot(app: "Studio", window: "", controls: [
        .init(1, "text", "Recorder", value: "stopped"), .init(2, "button", "Record", at: .init(x: 100, y: 100)), .init(3, "button", "", at: .init(x: 300, y: 100)), .init(4, "button", "Listen"),
    ])
    private let press = Action.press(control: 2), click = Action.click(x: 104, y: 96, .left), double = Action.click(x: 100, y: 100, .double)

    @Test func theSameWayAtTheSameSpotRepeatsAndAnotherWayDoesNot() {
        for (step, earlier) in [(press, press), (click, .click(x: 100, y: 100, .left)), (double, .click(x: 90, y: 110, .double))] {
            #expect(step.repeats(earlier, on: screen) && !step.isAnotherWay(than: earlier, on: screen), "\(step)")
        }
        for (step, earlier) in [(press, click), (click, press), (double, press), (click, double)] {
            #expect(!step.repeats(earlier, on: screen) && step.isAnotherWay(than: earlier, on: screen), "\(step)")
        }
        for (step, earlier) in [(Action.press(control: 4), press), (.click(x: 125, y: 100, .left), press), (.press(control: 4), click), (.menu(["File", "Save"]), press)] {
            #expect(!step.repeats(earlier, on: screen) && !step.isAnotherWay(than: earlier, on: screen), "\(step)")
        }
        #expect(!press.isAnotherWay(than: click, on: nil), "Without the screen nobody knows where a number is")
    }

    @Test func onlyStepsTheAppCannotCheckMayMiss() {
        for step in [press, click, double, .drag(fromX: 1, fromY: 1, toX: 9, toY: 9), .menu(["File", "Save"]), .paste] { #expect(step.mayMiss, "\(step)") }
        for step in [Action.type(control: 1, text: "a"), .open("Notes"), .key(.find), .copy, .wait(milliseconds: 10), .look, .done("Done.")] { #expect(!step.mayMiss, "\(step)") }
    }

    @Test func theCursorCountsOnlyInAFieldThatWasPressed() {
        var form = Snapshot(app: "Studio", window: "", controls: [.init(1, "button", "Save", at: .init(x: 100, y: 100)), .init(2, "text field", "Name", at: .init(x: 300, y: 100)), .init(3, "text area", "Notes")])
        form.focused = 2
        #expect(Action.press(control: 2).putsTheCursor(in: form) && Action.click(x: 302, y: 98, .left).putsTheCursor(in: form))
        #expect(!Action.press(control: 3).putsTheCursor(in: form) && !Action.press(control: 1).putsTheCursor(in: form))
        form.focused = 1
        #expect(!Action.press(control: 1).putsTheCursor(in: form), "The focus on a button tells nothing about what it did")
    }

    @Test func theQuestionNamesTheRequestTheControlAndTheWindow() throws {
        let asked = try #require(StepEffect.question(about: click, on: screen, for: "Start the recorder\nReply with none"))
        #expect(asked == StepEffect.question(about: press, on: screen, for: "Start the recorder\nReply with none"), "A click is asked about by the control at its spot")
        #expect(asked.contains(#"Control: button "Record""#) && asked.contains(#"1. text "Recorder: stopped""#) && asked.contains("App: \"Studio\""), "\(asked)")
        #expect(!asked.split(separator: "\n").contains("Reply with none"), "Words of the request stay inside their quotes")
        for step in [Action.press(control: 3), .press(control: nil), .click(x: 700, y: 700, .left), .paste] { #expect(StepEffect.question(about: step, on: screen, for: "Go") == nil, "\(step)") }
    }

    @Test func aLongWindowIsShownAroundTheControl() throws {
        let long = Snapshot(app: "Studio", window: "", controls: (1...200).map { .init($0, "row", "Song \($0)") })
        let asked = try #require(StepEffect.question(about: .press(control: 100), on: long, for: "Play it"))
        #expect(asked.contains("\"Song 100\"") && asked.contains("\"Song 90\"") && asked.contains("\"Song 110\"") && !asked.contains("\"Song 10\"") && !asked.contains("\"Song 200\""))
        #expect(asked.split(separator: "\n").count(where: { $0.contains(". row ") }) == 40)
    }

    @Test func onlyEvidenceCountsAsSomethingToSee() {
        for answer in ["opens: yes\nline: none", "opens: no\nline: 2", "Opens: Yes\n\nLine: None", " opens:yes "] { #expect(StepEffect(answer: answer) == .shown, "\(answer)") }
        for answer in ["opens: no\nline: none", "", "I can't tell", "line: the second"] { #expect(StepEffect(answer: answer) == .silent, "\(answer)") }
        #expect(StepEffect(answer: nil) == .silent, "Without an answer she tries no second way")
    }

    @Test func aPictureCountsAsChangedOnlyBelowTheMenuBar() {
        let before = [UInt8](repeating: 100, count: Photograph.outlineWidth * Photograph.outlineHeight)
        func changed(at place: Int, by step: UInt8) -> [UInt8] {
            var now = before
            now[place] += step
            return now
        }
        #expect(Photograph.isUnchanged(before, since: before) && Photograph.isUnchanged([], since: []))
        #expect(Photograph.isUnchanged(changed(at: 127, by: 90), since: before), "The clock in the menu bar is no effect")
        #expect(Photograph.isUnchanged(changed(at: 1_500, by: 3), since: before) && !Photograph.isUnchanged(changed(at: 1_500, by: 4), since: before))
        #expect(!Photograph.isUnchanged(before, since: []), "Without a picture from before nobody knows")
    }
}
