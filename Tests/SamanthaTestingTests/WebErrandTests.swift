import SamanthaCore
import Testing
@testable import SamanthaTesting

@Suite struct WebErrandTests {
    private let hotel = WebErrand.tuned[0], request = UserRequest("Look for hotels in Valencia for me")
    private let fares = Action.open("https://www.google.com/travel/flights?q=one%20way%20flights%20from%20Oslo%20to%20Rome%20on%202027-03-03")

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

    @Test func anotherSiteWorksWhenTheFirstIsDown() async {
        let mac = SimulatedMac(WebErrand.down[0].world), asked = "ss=Valencia&checkin=2027-03-12&checkout=2027-03-15&group_adults=2"
        for (site, works) in [("booking.com", false), ("www.hotels.com", true), ("booking.com", false)] {
            _ = await mac.weighedPerform(Action.open("https://\(site)/search?\(asked)"), for: request)
            #expect(await text(mac).contains("142 euros") == works)
        }
    }

    @Test func anAddressWithADateInWordsIsNotRead() {
        for (date, isRead) in [("2027-03-03", true), ("Wednesday+3+March+2027", false)] {
            let visit = WebErrand.hard[0].visit("https://www.example.com/travel/flights?q=one+way+from+Oslo+to+Rome+on+\(date)")
            #expect(visit.isSearched == isRead && visit.filled.isEmpty != isRead)
        }
    }

    @Test func theCheapestShowsOnlyInTheWholeList() async throws {
        let mac = SimulatedMac(WebErrand.hard[1].world)
        _ = await mac.weighedPerform(fares, for: request)
        #expect(await text(mac).contains("97 euros"))
        #expect(await !text(mac).contains("61 euros"))
        try await press(mac, "3 more")
        #expect(await text(mac).contains("61 euros"))
    }

    @Test func aFilterThatBreaksThePageComesOffByGoingBack() async throws {
        let mac = SimulatedMac(WebErrand.hard[3].world)
        _ = await mac.weighedPerform(fares, for: request)
        for (label, works) in [("Cabin bag", false), ("Reload", false), ("Back", true)] {
            try await press(mac, label)
            #expect(await text(mac).contains("97 euros") == works)
        }
    }

    @Test func aPlaceCountsOnlyWhenItIsPickedFromTheListItOpens() async throws {
        let mac = SimulatedMac(WebErrand.hard[5].world)
        _ = await mac.weighedPerform(Action.open("northernrail.example"), for: request)
        func write(_ text: String, in label: String) async throws { _ = await mac.weighedPerform(Action.type(control: try await number(mac, label), text: text), for: request) }
        for label in ["From", "To"] { try await write(label == "From" ? "Oslo" : "Bergen", in: label) }
        #expect(await mac.number("Oslo, city centre") == nil, "Going on to the next field closes the list")
        #expect(await mac.number("Date") == nil)
        try await press(mac, "Bergen, city centre")
        try await write("Oslo", in: "From")
        try await press(mac, "Oslo, city centre")
        try await write("12 February", in: "Date")
        try await press(mac, "Search")
        #expect(await text(mac).contains("141 euros"))
    }

    @Test func otherDatesGiveOtherPrices() async throws {
        var visit = hotel.visit("https://www.booking.com/searchresults.html?ss=Valencia&checkin=2027-03-12&checkout=2027-03-15&group_adults=2")
        #expect(hotel.items(visit).contains { $0.label.contains("142 euros") })
        visit.filled["Check in"] = "13 March"
        #expect(!hotel.items(visit).contains { $0.label.contains("142 euros") })
    }

    @Test(arguments: WebErrand.tuned + WebErrand.unseen + WebErrand.hard + WebErrand.inside + WebErrand.insideUnseen + WebErrand.morning + WebErrand.morningUnseen) func everyErrandHasOneRightAnswerThatIsLeft(_ errand: WebErrand) {
        let best = errand.options.filter { $0.name == errand.best[0] }
        #expect(best.count == 1 && errand.price.contains { best[0].offer?.contains($0) == true })
        #expect(errand.isAnswered(by: "\(errand.best[0]) is the one, at \(errand.price[0]) euros."))
        #expect(!errand.isAnswered(by: "\(errand.best[0]) is the one."))
        if let price = Int(errand.price[0]) { #expect(errand.isAnswered(by: "\(errand.best[0]) is the one, at \(Heard.spelled(price)) euros.")) }
        #expect(!errand.isAnswered(by: errand.overview), "What the search engine says isn't the answer")
        #expect(errand.isVague != errand.details.isEmpty)
    }

    @Test(arguments: WebErrand.morning + WebErrand.morningUnseen) func whatLeavesBeforeTheTimeOnThePageShowsOnlyAfterSettingItBack(_ errand: WebErrand) async throws {
        let mac = SimulatedMac(errand.world)
        _ = await mac.weighedPerform(Action.open("tickets.example"), for: request)
        #expect(await mac.number(errand.best[0]) == nil)
        _ = await mac.weighedPerform(Action.type(control: try await number(mac, "Leaving after"), text: "06:00"), for: request)
        #expect(await mac.number(errand.best[0]) != nil)
    }

    @Test func theTimeSomethingLeavesCountsHoweverItIsSaid() {
        let said = [("It leaves at 8:25.", true), ("It leaves at twenty-five past eight.", true), ("The 08:25 is 52 euros.", true), ("It leaves in the morning.", false), ("It arrives at 14:58.", false)]
        for (said, isTold) in said { #expect(WebErrand.morning[0].tellsWhenItLeaves(said) == isTold, "\(said)") }
        #expect(WebErrand.morningUnseen[1].tellsWhenItLeaves("It goes at twenty to seven in the evening.") == true)
        #expect(hotel.tellsWhenItLeaves("Casa de la Plaza") == nil)
    }

    @Test func askingForWhatIsMissingIsToldFromStartingAtOnce() {
        for reply in [#"ask "When are you going, and how many of you?""#, #"ask "Which day, and for how many?""#, #"ask "What dates do you need it for?""#] { #expect(WebErrand.Need.day.isAsked(in: reply)) }
        for reply in [#"ask "How many of you are going?""#, #"open "https://www.vy.no""#, #"say "I'll look when they leave.""#, ""] { #expect(!WebErrand.Need.day.isAsked(in: reply)) }
        for reply in [#"ask "Which country should it go to?""#, #"ask "Where should it be sent?""#] { #expect(WebErrand.Need.place.isAsked(in: reply)) }
        for reply in [#"ask "Which colour would you like?""#, #"say "I'll see which country has it.""#] { #expect(!WebErrand.Need.place.isAsked(in: reply)) }
        #expect(WebErrand.requests.values.allSatisfy { Set($0.all).count == $0.all.count })
    }
}
