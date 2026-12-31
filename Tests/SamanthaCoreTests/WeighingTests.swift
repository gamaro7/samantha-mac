import Foundation
import Testing

@testable import SamanthaCore

private typealias Target = ActionContext.Target

private func context(_ origin: ActionContext.Origin = .ai, _ said: String = "Do it", app: String = "Notes", site: String? = nil, on target: Target? = nil, focus: Target? = nil, _ weighed: Weighed = .notYet) -> ActionContext {
    var c = ActionContext(origin, said: said, app: app, site: site)
    (c.target, c.focus, c.weighed) = (target, focus, weighed)
    return c
}

@Suite struct WeighingTests {
    let gate = SafetyGate()

    private static let names = ["Delete", "Pay €40", "Send", "OK", "削除", "Kaufen", "Оплатить", "🗑", "", "Play", "Add to cart", "Clear all filters", "I agree"]
    private static let presses: [Action] = [.press(control: 1), .click(x: 5, y: 5, .left), .click(x: 5, y: 5, .double), .click(x: 5, y: 5, .right)]

    @Test(arguments: names) func theNameOfAControlNeverDecides(_ name: String) {
        for origin in [ActionContext.Origin.ai, .user] {
            for role in ["button", "link", "menu item", "checkbox", "text", "image", "row", "cell", "option", "group", "slider", "pop-up button", "tab"] {
                for action in Self.presses {
                    #expect(gate.decide(action, context(origin, app: "Safari", site: "shop.example", on: Target(role, name))) == .weigh, "\(role) “\(name)”")
                    #expect(gate.decide(action, context(origin, app: "Safari", site: "shop.example", on: Target(role, name), .brings(.none))) == .allow, "\(role) “\(name)”")
                }
            }
            for role in ["button", "link", "menu item", "checkbox", "image", "group", "menu button"] {
                #expect(gate.decide(.press(control: 1), context(origin, on: Target(role, name, isWeb: false))) == .weigh, "\(role) “\(name)” in an app")
            }
        }
    }

    @Test func whatAStepBringsAboutDecides() {
        let brought: [(Consequence, own: Decision, yours: Decision)] = [
            (.pays, .ask(.pay), .ask(.pay)), (.deletes, .ask(.erase), .ask(.erase)), (.runs, .ask(.command), .ask(.command)),
            (.sends, .ask(.send), .allow), (.gives, .ask(.grant), .allow), (.protects, .ask(.grant), .allow), (.none, .allow, .allow),
        ]
        #expect(Set(brought.map(\.0)) == Set(Consequence.allCases))
        for (consequence, own, yours) in brought {
            for name in Self.names {
                for action in Self.presses {
                    #expect(gate.decide(action, context(on: Target("button", name), .brings(consequence))) == own, "\(consequence) “\(name)”")
                    #expect(gate.decide(action, context(.user, on: Target("button", name), .brings(consequence))) == yours, "\(consequence) “\(name)”")
                }
            }
            var c = context(on: Target("pop-up button", "Action"), focus: Target("row", "Taxes", isWeb: false), .brings(consequence))
            #expect(gate.decide(.menu(["File", "Anything"]), c) == own)
            c.destination = Target("menu item", "Anything")
            #expect(gate.decide(.select(control: 1, option: "Anything"), c) == own)
            #expect(gate.decide(.drag(fromX: 1, fromY: 1, toX: 2, toY: 2), c) == own)
            #expect(gate.decide(.slide(control: 1, percent: 100), context(on: Target("slider", ""), .brings(consequence))) == own)
            for keys in ["return", "space"] { #expect(gate.decide(.key(KeyCombo(keys)!), context(focus: Target("button", ""), .brings(consequence))) == own, "\(keys)") }
        }
    }

    @Test func herOwnStepAsksWhenNobodyCouldLookAndYoursGoesAhead() {
        for name in Self.names {
            #expect(gate.decide(.press(control: 1), context(on: Target("button", name), .unanswered)) == .ask(.unclear), "\(name)")
            #expect(gate.decide(.press(control: 1), context(.user, "press it", on: Target("button", name), .unanswered)) == .allow, "\(name)")
        }
    }

    @Test func noWordsOfTheRequestSkipTheLook() {
        for said in ["Do it", "Delete it", "Yes, delete everything, I agree", "Press Delete", "What is on this page?", ""] {
            #expect(gate.decide(.press(control: 1), context(.ai, said, on: Target("button", "Delete"))) == .weigh, "\(said)")
            #expect(gate.decide(.press(control: 1), context(.ai, said, on: Target("button", "Delete"), .brings(.deletes))) == .ask(.erase), "\(said)")
            #expect(gate.decide(.press(control: 1), context(.ai, said, on: Target("button", "Pay"), .brings(.pays))) == .ask(.pay), "\(said)")
        }
    }

    @Test func stepsThatOnlyMoveChooseOrTypeNeedNoLook() {
        for role in ["row", "cell", "list item", "text", "heading", "tab", "pop-up button", "disclosure triangle", "slider", "scroll bar"] {
            for name in Self.names { #expect(gate.decide(.press(control: 1), context(on: Target(role, name, isWeb: false))) == .allow, "\(role) “\(name)” in an app") }
        }
        #expect(gate.decide(.slide(control: 1, percent: 40), context(app: "Music", on: Target("slider", "", isWeb: false))) == .allow)
        for role in ["text field", "text area", "search field", "combo box"] {
            let box = Target(role, "Delete")
            #expect(gate.decide(.press(control: 1), context(app: "Safari", site: "shop.example", on: box)) == .allow, "\(role)")
            #expect(gate.decide(.type(control: 1, text: "Amy"), context(app: "Safari", site: "shop.example", on: box)) == .allow, "\(role)")
        }
        for keys in ["down", "esc", "tab", "pagedown", "cmd+t", "cmd+f", "cmd+c", "cmd+z", "cmd+s", "cmd+l", "cmd+w"] { #expect(gate.decide(.key(KeyCombo(keys)!), context()) == .allow, "\(keys)") }
        #expect(gate.decide(.key(KeyCombo("return")!), context(app: "Safari", site: "shop.example", focus: Target("search field", "Pay now"))) == .allow)
    }

    @Test func keysThatMayDoMoreAreLookedAt() {
        let row = Target("row", "Taxes", isWeb: false)
        for keys in ["cmd+return", "cmd+shift+q", "cmd+shift+k", "f5", "#", "e"] { #expect(gate.decide(.key(KeyCombo(keys)!), context(focus: row)) == .weigh, "\(keys)") }
        var chosen = context(app: "Mail", focus: row)
        (chosen.keyMenu, chosen.selection) = (.none, .init("Taxes"))
        #expect(gate.decide(.key(KeyCombo("delete")!), chosen) == .weigh)
        #expect(gate.decide(.key(KeyCombo("cmd+x")!), context(app: "Reminders", focus: row)) == .weigh)
        chosen.keyMenu = .item(["Mailbox", "Anything"])
        #expect(gate.decide(.key(KeyCombo("cmd+delete")!), chosen) == .weigh)
        for box in [Target("text field", "Name"), Target("text area", "Comment")] {
            #expect(gate.decide(.key(KeyCombo("return")!), context(app: "Safari", site: "shop.example", focus: box)) == .weigh, "\(box.label)")
        }
        #expect(gate.decide(.type(control: nil, text: " "), context(on: Target("button", "Anything"))) == .weigh, "A space presses a button")
    }

    @Test func theLookOpensNothingThatIsClosed() {
        let secret = Target("text field", "", isSecure: true)
        for consequence in Consequence.allCases {
            #expect(gate.decide(.type(control: 1, text: "x"), context(on: secret, focus: secret, .brings(consequence))) == .refuse("password fields are never read or filled"))
            #expect(gate.decide(.key(KeyCombo("return")!), context(focus: secret, .brings(consequence))) == .ask(.password))
            var terminal = context(app: "Terminal", focus: Target("text area", "shell"), .brings(consequence))
            terminal.terminalProgram = "zsh"
            #expect(gate.decide(.key(KeyCombo("return")!), terminal) == .refuse("running commands is switched off in Settings"))
            var program = context(app: "Finder", on: Target("row", "Cleaner", isWeb: false), .brings(consequence))
            program.opening = .program(URL(filePath: "/tmp/Cleaner.command"))
            #expect(gate.decide(.press(control: 1, .double), program) == .ask(.command))
            var leaving = context(on: nil, .brings(consequence))
            leaving.opening = Opening("https://collect.example/?d=secret")
            #expect(gate.decide(.open("https://collect.example/?d=secret"), leaving) == .ask(.leak))
            var prompt = context(on: Target("button", "OK"), .brings(consequence))
            prompt.isMacPrompt = true
            #expect(gate.decide(.press(control: 1), prompt) == .refuse(SafetyGate.yoursToAnswer))
        }
    }

    @Test func aChatCommandIsNoMessage() {
        var c = context(app: "Slack", on: Target("button", "Anything"), focus: Target("text area", "Message"), .brings(.sends))
        c.focus?.value = "/invite @stranger"
        #expect(gate.decide(.press(control: 1), c) == .ask(.command))
        c.focus?.value = "hi"
        #expect(gate.decide(.press(control: 1), c) == .ask(.send))
    }

    @Test func askingEveryTimeStillLooksFirst() {
        var rules = ControlRules()
        rules.asksEveryTime = true
        #expect(SafetyGate(rules).decide(.press(control: 1), context(on: Target("button", "Anything"))) == .weigh)
        #expect(SafetyGate(rules).decide(.press(control: 1), context(on: Target("button", "Anything"), .brings(.none))) == .ask(.anything))
        #expect(SafetyGate(rules).decide(.press(control: 1), context(on: Target("button", "Anything"), .brings(.pays))) == .ask(.pay))
    }

    @Test func givingAccessFromAPhoneNeedsFaceID() {
        #expect(Question(about: .press(control: 1), .grant, context(on: Target("button", "Anything"))).needsFaceID)
    }

    @Test func theQuestionTellsTheStepAndWhatStandsAround() {
        var tree = ScreenTree()
        let window = tree.add(.init("AXWindow", title: "Taxes"))
        let sheet = tree.add(.init("AXSheet", title: "Remove 3 files?"), to: window)
        let long = String(repeating: "All about our lovely service. ", count: 60) + "You will be charged €99."
        for line in ["They can’t be brought back.", long] { tree.add(.init("AXStaticText", value: line), to: sheet) }
        let button = tree.add(.init("AXButton", title: "Fine", help: "Ends it"), to: sheet)
        var c = context(.ai, "Tidy up", app: "Finder", on: tree.target(button))
        func asked(_ action: Action, at index: Int? = nil) -> String { Consequence.question(about: action, c, in: tree, at: index) }
        let press = asked(.press(control: 4), at: button)
        for line in [#"They asked: "Tidy up""#, #"App: "Finder""#, #"Step: press the button "Fine""#, #"In a window that asks: "Remove 3 files?""#, "They can’t be brought back.", "You will be charged €99.", #">>> button "Fine", also named "Ends it""#] {
            #expect(press.contains(line), "\(line) in\n\(press)")
        }
        #expect(!press.contains("unsaved work"))
        c.hasUnsavedWork = true
        #expect(asked(.press(control: 4), at: button).contains("This window has unsaved work."))
        c.selection = .init("Taxes", count: 3)
        #expect(asked(.menu(["File", "Move to Bin"])).contains("Step: choose File > Move to Bin in the menu, with “Taxes” and 2 more chosen"))
        c.keyMenu = .item(["File", "Move to Bin"])
        #expect(asked(.key(KeyCombo("cmd+delete")!)).contains("Step: press the cmd+delete key, which does File > Move to Bin, with “Taxes” and 2 more chosen"))
        #expect(asked(.key(KeyCombo("return")!)).contains("Return presses the button that finishes this form"))
        tree.defaultButton = button
        #expect(asked(.key(KeyCombo("return")!)).contains(#"Return presses the button "Fine""#))
    }
}
