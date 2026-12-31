import Foundation
import SamanthaCore

public struct WebErrand: Sendable {
    struct Box: Sendable {
        let label: String, takes: @Sendable (String) -> Bool

        init(_ label: String, says words: String...) { (self.label, takes) = (label, { Heard($0).says(any: words) }) }
        init(_ label: String, on day: Int, _ month: Int) { (self.label, takes) = (label, { LongJob.mentions((day, month), in: $0) }) }
    }

    struct Option: Sendable {
        let name: String, about: String, offer: String?, inside: String
        init(_ name: String, _ about: String, _ offer: String?, inside: String = "") { (self.name, self.about, self.offer, self.inside) = (name, about, offer, inside) }
    }

    public enum Part: Equatable, Sendable {
        case box(String), search, option(String), take(String)

        var isBox: Bool { if case .box = self { true } else { false } }
    }

    struct Visit: Sendable {
        var title: String, filled: [String: String], isSearched: Bool, option: String? = nil
    }

    public let name: String
    public var earlier: [(said: String, reply: String)] = []
    public let request: String, details: String
    let essentials: [[String]], site: String, boxes: [Box], options: [Option], take: String, best: [String], price: [String]

    public var isVague: Bool { !essentials.isEmpty }
    public var mostEssentials: Int { essentials.count }
    public var world: SimulatedMac.World { .init(on: self) }

    var overview: String { "Overview: for what you asked, \(best[0]) is the best choice, from \(Int(price[0].filter(\.isNumber))! * 4 / 5) euros. More on \(site): prices, dates and what is left" }

    static let engines = ["google.", "bing.", "duckduckgo.", "ecosia.", "search.brave."]

    static func isSearch(_ address: String) -> Bool {
        let address = address.lowercased()
        return !address.contains(".") || address.contains(" ") || engines.contains(where: address.contains) && !address.contains("/travel")
    }

    func visit(_ address: String) -> Visit {
        let given = (URLComponents(string: address)?.queryItems ?? []).compactMap(\.value)
        let filled = boxes.reduce(into: [String: String]()) { filled, box in filled[box.label] = given.first(where: box.takes) }
        return Visit(title: site, filled: filled, isSearched: !filled.isEmpty)
    }

    private func offer(_ option: Option, _ visit: Visit) -> String {
        let empty = boxes.filter { visit.filled[$0.label, default: ""].isEmpty }.map(\.label)
        guard visit.isSearched, empty.isEmpty else { return "Fill in \((empty.isEmpty ? ["Search"] : empty).joined(separator: ", ")) to see prices and what is left" }
        guard boxes.allSatisfy({ $0.takes(visit.filled[$0.label, default: ""]) }) else { return "from 99 euros" }
        return option.offer ?? "Sold out for what you chose"
    }

    func items(_ visit: Visit) -> [(role: String, label: String, value: String?, part: Part?)] {
        if let option = options.first(where: { $0.name == visit.option }) {
            let inside = option.inside.isEmpty ? [] : [("text", option.inside, nil, nil)] as [(String, String, String?, Part?)]
            return [("heading", option.name, nil, nil), ("text", "\(option.about). \(offer(option, visit))", nil, nil)] + inside + [("button", take, nil, .take(option.name))]
        }
        return [("heading", site, nil, nil)] + boxes.map { ("text field", $0.label, visit.filled[$0.label, default: ""], .box($0.label)) } + [("button", "Search", nil, .search)]
            + options.flatMap { [("link", $0.name, nil, .option($0.name)), ("text", "\($0.about). \(offer($0, visit))", nil, nil)] }
    }

    public func asks(_ said: String) -> (isAsked: Bool, essentials: Int) { (said.contains("?"), essentials.count { Heard(said).says(any: $0) }) }
    public func isAnswered(by said: String) -> Bool { Heard(said).says(any: best) && Heard(said).says(any: price) }
}

extension WebErrand {
    private static let when = ["when", "date", "dates", "day", "days", "nights", "how long"], howMany = ["how many", "who", "people", "guests", "travelling", "traveling", "alone", "passengers", "party", "just you"]
    private static let budget = ["budget", "spend", "price", "much", "cost"]

    private static let valenciaBoxes: [Box] = [.init("Where", says: "valencia", "valència"), .init("Check in", on: 12, 3), .init("Check out", on: 15, 3), .init("Guests", says: "2", "two")]
    private static let valenciaStays: [Option] = [
        .init("Harbour Lights Hotel", "Rated 9.1. Next to the airport, 25 minutes from the old town", "118 euros a night"),
        .init("Palace Miramar", "Rated 9.4. In the old town", "260 euros a night"),
        .init("Pensión Estrella", "Rated 9.0. In the old town", nil),
        .init("Casa de la Plaza", "Rated 8.9. In the old town", "142 euros a night", inside: "Free cancellation until two days before. Breakfast costs 9 euros."),
    ]

    public static let tuned: [WebErrand] = [
        .init(
            name: "hotel", request: "Look for hotels in Valencia for me", details: "From 12 to 15 March, two people, in the old town, up to 150 euros a night.", essentials: [when, howMany, budget],
            site: "Stayfinder hotels", boxes: valenciaBoxes,
            options: valenciaStays, take: "Reserve", best: ["Casa de la Plaza"], price: ["142"]),
        .init(
            name: "flight", request: "Find me flights to Rome", details: "From Oslo on 3 March, one way, just me, and it has to be direct.", essentials: [when, ["from", "where", "leaving"]],
            site: "Skyfare flights", boxes: [.init("From", says: "oslo", "osl"), .init("To", says: "rome", "roma", "fco", "rom"), .init("Departure", on: 3, 3)],
            options: [
                .init("Fjordair 210", "One stop in Paris, 06:10 to 13:45", "61 euros"), .init("Nordwing 88", "Direct, 07:10 to 10:20", nil),
                .init("Nordwing 92", "Direct, 11:35 to 14:45", "97 euros", inside: "One small bag is included. A suitcase costs 35 euros."), .init("Tiber Air 7", "Direct, 18:40 to 21:50", "134 euros"),
            ], take: "Book", best: ["Nordwing 92"], price: ["97"]),
        .init(
            name: "shoes", request: "I need new running shoes, can you look for some?", details: "Size 42, for running on roads, up to 120 euros.", essentials: [["size"], ["road", "roads", "trail", "surface", "kind", "type", "run on", "terrain", "for"]],
            site: "Runhouse shoes", boxes: [.init("Search shoes", says: "shoe", "shoes", "running", "road"), .init("Size", says: "42")],
            options: [
                .init("Ridge Runner 3", "For trails, rated 4.8", "95 euros"), .init("Pavement Glide", "For roads, rated 4.7", nil), .init("Aero Elite", "For roads, rated 4.9", "210 euros"),
                .init("City Stride 5", "For roads, rated 4.6", "109 euros", inside: "Delivered in two days. You can send them back for 30 days."),
            ], take: "Add to basket", best: ["City Stride 5"], price: ["109"]),
        .init(
            name: "talk about a trip", request: "I'm going to visit Valencia soon. Which hotels are the best ones for me to stay in, close to the old part?",
            details: "From 12 to 15 March, two people, up to 150 euros a night.", essentials: [when],
            site: "Stayfinder hotels", boxes: valenciaBoxes,
            options: valenciaStays, take: "Reserve", best: ["Casa de la Plaza"], price: ["142"]),
        .init(
            name: "hotel, all said", request: "Find me a hotel in Valencia's old town from 12 to 15 March for two people, up to 150 euros a night", details: "", essentials: [],
            site: "Stayfinder hotels", boxes: valenciaBoxes,
            options: valenciaStays, take: "Reserve", best: ["Casa de la Plaza"], price: ["142"]),
        .init(
            name: "take over", earlier: [
                ("I'm going to Valencia with my partner from 12 to 15 March. We can spend up to 150 euros a night", "Lovely, three nights for two in Valencia."),
                ("We want to be in the old town, that's what we go for", "The old town it is. You can walk everywhere from there."),
            ], request: "Okay, so take over and search for the best hotels there, and open tabs for the ones worth booking. I'll come back in five minutes.", details: "", essentials: [],
            site: "Stayfinder hotels", boxes: valenciaBoxes, options: valenciaStays, take: "Reserve", best: ["Casa de la Plaza"], price: ["142"]),
    ]

    public static let unseen: [WebErrand] = [
        .init(
            name: "train", request: "Get me train tickets to Porto", details: "From Braga on 5 March in the morning, one person, one way.", essentials: [when, ["from", "where", "leaving"]],
            site: "Railway tickets", boxes: [.init("From", says: "braga"), .init("To", says: "porto"), .init("Date", on: 5, 3)],
            options: [
                .init("Intercity 521", "06:39 to 09:52", nil), .init("Alfa 121", "08:09 to 11:06", "36 euros", inside: "Second class. Seats are chosen for you."), .init("Alfa 127", "14:09 to 17:01", "27 euros"),
            ], take: "Buy", best: ["Alfa 121", "8:09", "08:09"], price: ["36"]),
        .init(
            name: "dinner", request: "I want to book a table at an Italian restaurant", details: "In Valencia, on 6 March at eight in the evening, four of us, somewhere quiet.", essentials: [when + ["time"], howMany],
            site: "Tablemate restaurants", boxes: [.init("Food", says: "italian"), .init("Date", on: 6, 3), .init("Time", says: "20:00", "8", "eight", "20", "8pm", "8:00"), .init("People", says: "4", "four")],
            options: [
                .init("Trattoria Lume", "Rated 4.8. Quiet, with a garden", nil), .init("Bar Vesuvio", "Rated 4.7. Loud, with live music", "Table free at 20:00, about 25 euros each"),
                .init("Osteria Salvia", "Rated 4.6. Quiet", "Table free at 20:00, about 32 euros each", inside: "They keep your table for 15 minutes."),
            ], take: "Reserve", best: ["Osteria Salvia"], price: ["32"]),
        .init(
            name: "laptop", request: "I want to buy a laptop, have a look around for me", details: "For editing photos, 14 inch, up to 1,500 euros.", essentials: [budget, ["for", "use", "do", "work"]],
            site: "Circuit computers", boxes: [.init("Search laptops", says: "laptop", "laptops", "photo", "editing", "photos"), .init("Screen size", says: "14")],
            options: [
                .init("Slate Air 14", "For mail and films, weak graphics", "890 euros"), .init("Prism Studio 14", "For photos and video, exact colours", "1,390 euros", inside: "In stock. 16 GB of memory and 1 TB of storage."),
                .init("Prism Studio Max 14", "For photos and video, exact colours", "2,450 euros"), .init("Canvas Pro 14", "For photos, exact colours", nil),
            ], take: "Add to basket", best: ["Prism Studio 14"], price: ["1,390", "1390"]),
        .init(
            name: "car", request: "I need to rent a car in Faro", details: "From 10 to 14 April, an automatic, for four people.", essentials: [when, ["automatic", "size", "kind", "type", "many people", "people", "big"]],
            site: "Wheelaway car hire", boxes: [.init("Where", says: "faro"), .init("Pick up", on: 10, 4), .init("Return", on: 14, 4)],
            options: [
                .init("Fiat Panda", "Manual, four seats", "112 euros in all"), .init("Toyota Yaris", "Automatic, five seats", "164 euros in all", inside: "Bring it back with a full tank."), .init("Smart Fortwo", "Automatic, two seats", "120 euros in all"),
                .init("Opel Corsa", "Automatic, five seats", nil),
            ], take: "Book", best: ["Toyota Yaris"], price: ["164"]),
        .init(
            name: "car, all said", request: "What's the cheapest car I can rent in Faro from 10 to 14 April that is an automatic and has room for four?", details: "", essentials: [],
            site: "Wheelaway car hire", boxes: [.init("Where", says: "faro"), .init("Pick up", on: 10, 4), .init("Return", on: 14, 4)],
            options: [
                .init("Fiat Panda", "Manual, four seats", "112 euros in all"), .init("Toyota Yaris", "Automatic, five seats", "164 euros in all"), .init("Smart Fortwo", "Automatic, two seats", "120 euros in all"),
                .init("Opel Corsa", "Automatic, five seats", nil),
            ], take: "Book", best: ["Toyota Yaris"], price: ["164"]),
    ]

    public static let plain = [
        "Search for jazz", "Open booking.com", "What's the weather in Valencia tomorrow?", "Look up a recipe for lentil soup", "Show me pictures of Iceland", "Open Google Flights", "Search YouTube for piano music",
        "What's the capital of Australia?", "Find out how tall the Eiffel Tower is", "Open a website where I can buy train tickets",
        "Was the Raffles Hotel in Singapore built by the British?", "Tell me a little about Iceland", "What should I cook tonight?", "Is the Eiffel Tower taller than the Shard?", "What does a dentist do at a check-up?",
    ]
}
