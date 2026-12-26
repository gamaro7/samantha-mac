import Foundation
import SamanthaCore
import Testing

@Suite struct WayBackTests {
    private var way = WayBack<String>()
    private var request = UserRequest("Tell Amy I'm late")

    @Test mutating func theUsersAppIsTheOneInFrontWhenTheTaskBegan() {
        way.begin(request, at: "Notes")
        way.led(to: "WhatsApp")
        way.begin(request, at: "WhatsApp")
        way.led(to: "Messages")
        #expect(way.home(after: request, from: "Messages") == "Notes")
    }

    @Test mutating func someoneWhoWentElsewhereStaysThere() {
        way.begin(request, at: "Notes")
        way.led(to: "WhatsApp")
        #expect(way.home(after: request, from: "Safari") == nil)
    }

    @Test mutating func aTaskInTheUsersOwnAppLeavesItInFront() {
        way.begin(request, at: "Notes")
        way.led(to: "WhatsApp")
        way.led(to: "Notes")
        #expect(way.home(after: request, from: "Notes") == nil)
    }

    @Test mutating func theNextTaskBeginsWhereTheUserIsNow() {
        way.begin(request, at: "Notes")
        way.led(to: "WhatsApp")
        let next = UserRequest("Turn on dark mode")
        #expect(way.home(after: next, from: "WhatsApp") == nil)
        way.begin(next, at: "WhatsApp")
        way.led(to: "System Settings")
        #expect(way.home(after: next, from: "System Settings") == "WhatsApp")
        #expect(way.home(after: request, from: "System Settings") == nil)
    }

    @Test mutating func anAnswerToHerQuestionKeepsTheAppFromBefore() {
        way.begin(request, at: "Notes")
        way.led(to: "WhatsApp")
        var answer = UserRequest("Say ten minutes")
        answer.isPart(of: request.task)
        way.begin(answer, at: "WhatsApp")
        #expect(way.home(after: answer, from: "WhatsApp") == "Notes")
    }

    @Test(arguments: [true, false]) mutating func someoneWhoMovedBeforeTheyTellHerToGoOnComesBackThere(_ hasMoved: Bool) {
        way.begin(request, at: "Notes")
        way.led(to: "WhatsApp")
        request.isAlso(from: .mac)
        way.begin(request, at: hasMoved ? "Safari" : "WhatsApp")
        way.led(to: "WhatsApp")
        #expect(way.home(after: request, from: "WhatsApp") == (hasMoved ? "Safari" : "Notes"))
    }
}
