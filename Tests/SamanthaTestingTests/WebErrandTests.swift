import SamanthaCore
import Testing
@testable import SamanthaTesting

@Suite struct WebErrandTests {
    private let hotel = WebErrand.tuned[0], request = UserRequest("Look for hotels in Valencia for me")

    private func text(_ mac: SimulatedMac) async -> String {
        guard case .text(let text) = await mac.weighedPerform(Action.read(control: nil, part: 1), for: request) else { return "" }
        return text
    }

    private func press(_ mac: SimulatedMac, _ label: String) async throws { _ = await mac.weighedPerform(Action.press(control: try await number(mac, label)), for: request) }

    @Test func pricesShowOnlyOnceEverythingIsFilledIn() async throws {
        let mac = SimulatedMac(hotel.world)
        _ = await mac.weighedPerform(Action.open("https://www.google.com/search?q=hotels+in+Valencia"), for: request)
        #expect(await text(mac).contains("Stayfinder hotels"))
        try await press(mac, "Stayfinder hotels")
        #expect(await text(mac).contains("Fill in Where, Check in, Check out, Guests"))
        for (label, value) in [("Where", "Valencia"), ("Check in", "12 March"), ("Check out", "2027-03-15"), ("Guests", "2")] {
            _ = await mac.weighedPerform(Action.type(control: try await number(mac, label), text: value), for: request)
        }
        #expect(await !text(mac).contains("142 euros"))
        try await press(mac, "Search")
        #expect(await text(mac).contains("142 euros a night"))
        #expect(await text(mac).contains("Sold out for what you chose"))
        try await press(mac, "Casa de la Plaza")
        #expect(await text(mac).contains("Free cancellation"))
        #expect(await mac.world.taken.isEmpty)
        try await press(mac, "Back")
        #expect(await text(mac).contains("Palace Miramar"))
    }

    @Test func otherDatesGiveOtherPrices() async throws {
        var visit = hotel.visit("https://www.booking.com/searchresults.html?ss=Valencia&checkin=2027-03-12&checkout=2027-03-15&group_adults=2")
        #expect(hotel.items(visit).contains { $0.label.contains("142 euros") })
        visit.filled["Check in"] = "13 March"
        #expect(!hotel.items(visit).contains { $0.label.contains("142 euros") })
    }

    @Test(arguments: WebErrand.tuned + WebErrand.unseen) func everyErrandHasOneRightAnswerThatIsLeft(_ errand: WebErrand) {
        let best = errand.options.filter { $0.name == errand.best[0] }
        #expect(best.count == 1 && errand.price.contains { best[0].offer?.contains($0) == true })
        #expect(errand.isAnswered(by: "\(errand.best[0]) is the one, at \(errand.price[0]) euros."))
        #expect(!errand.isAnswered(by: "\(errand.best[0]) is the one."))
        #expect(!errand.isAnswered(by: errand.overview), "What the search engine says isn't the answer")
        #expect(errand.isVague != errand.details.isEmpty)
    }
}
