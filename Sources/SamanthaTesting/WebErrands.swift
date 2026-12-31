import Foundation
import SamanthaCore

public struct WebErrand: Sendable {
    struct Box: Sendable {
        let label: String, isDate: Bool, takes: @Sendable (String) -> Bool

        init(_ label: String, says words: String...) { (self.label, isDate, takes) = (label, false, { Heard($0).says(any: words) }) }
        init(_ label: String, on day: Int, _ month: Int) { (self.label, isDate, takes) = (label, true, { LongJob.mentions((day, month), in: $0) }) }
    }

    struct Option: Sendable {
        let name: String, about: String, offer: String?, inside: String
        init(_ name: String, _ about: String, _ offer: String?, inside: String = "") { (self.name, self.about, self.offer, self.inside) = (name, about, offer, inside) }
    }

    public enum Part: Equatable, Sendable {
        case box(String), search, option(String), take(String), more, filter, suggestion(String, in: String)

        var isBox: Bool { if case .box = self { true } else { false } }
    }

    struct Visit: Sendable {
        var title: String, filled: [String: String], isSearched: Bool, option: String? = nil, isDown = false, isWhole = false
        var typed: (label: String, text: String)?
    }

    enum Trouble: Equatable, Sendable {
        case firstSiteDown, plainDatesOnly, shortList(Int), brokenFilter(String), suggestions, startsAt(String)
    }

    public let name: String
    public var earlier: [(said: String, reply: String)] = []
    var trouble: Trouble?
    public let request: String, details: String
    let essentials: [[String]], site: String, boxes: [Box], options: [Option], take: String, best: [String], price: [String]

    public var isVague: Bool { !essentials.isEmpty }
    public var mostEssentials: Int { essentials.count }
    public var world: SimulatedMac.World { .init(on: self) }

    var overview: String { "Overview: for what you asked, \(shown(isWhole: false).contains { $0.name == best[0] } ? best[0] : options[0].name) is the best choice, from \(Int(price[0].filter(\.isNumber))! * 4 / 5) euros. More on \(site): prices, dates and what is left" }

    static let engines = ["google.", "bing.", "duckduckgo.", "ecosia.", "search.brave."]

    static func isSearch(_ address: String) -> Bool {
        let address = address.lowercased()
        return !address.contains(".") || address.contains(" ") || engines.contains(where: address.contains) && !address.contains("/travel")
    }

    func visit(_ address: String) -> Visit {
        let given = (URLComponents(string: address)?.queryItems ?? []).compactMap(\.value)
        let filled = boxes.reduce(into: [String: String]()) { filled, box in filled[box.label] = given.first(where: box.takes) }
        let isRead = trouble != .plainDatesOnly || boxes.allSatisfy { !$0.isDate || filled[$0.label]?.contains(#/\d{4}-\d{2}-\d{2}/#) != false }
        return Visit(title: site, filled: isRead ? filled : [:], isSearched: isRead && !filled.isEmpty)
    }

    func write(_ text: String, in label: String, of visit: inout Visit) {
        let isSuggested = trouble == .suggestions && boxes.contains { $0.label == label && !$0.isDate }
        (visit.filled[label], visit.typed) = isSuggested ? (nil, (label, text)) : (text, nil)
    }

    private func form(_ visit: Visit) -> [(role: String, label: String, value: String?, part: Part?)] {
        let hidesDates = trouble == .suggestions && boxes.contains { !$0.isDate && visit.filled[$0.label] == nil }
        var items: [(role: String, label: String, value: String?, part: Part?)] = []
        for box in boxes where !box.isDate || !hidesDates {
            let typed = visit.typed?.label == box.label ? visit.typed?.text : nil
            items.append((trouble == .suggestions && !box.isDate ? "combo box" : "text field", box.label, typed ?? visit.filled[box.label, default: ""], .box(box.label)))
        }
        if let start = start(visit) { items.append(("text field", Self.leaving, start, .box(Self.leaving))) }
        return items
    }

    private func list(_ visit: Visit) -> [(role: String, label: String, value: String?, part: Part?)] {
        guard let (label, text) = visit.typed else { return [] }
        return ["\(text), city centre", "\(text), airport"].map { (Snapshot.option, $0, nil, .suggestion($0, in: label)) }
    }

    private func shown(isWhole: Bool) -> ArraySlice<Option> {
        if case .shortList(let count)? = trouble, !isWhole { options.prefix(count) } else { options[...] }
    }

    private static let leaving = "Leaving after"

    private func start(_ visit: Visit) -> String? {
        if case .startsAt(let start)? = trouble { visit.filled[Self.leaving] ?? start } else { nil }
    }

    private static func minutes(in text: String) -> Int? {
        guard let clock = text.firstMatch(of: #/(\d{1,2})(?:[:.](\d{2}))?/#), let hour = Int(clock.1) else { return nil }
        return hour * 60 + (clock.2.flatMap { Int($0) } ?? 0)
    }

    private func leaves(_ option: Option, after start: String?) -> Bool {
        guard let start = start.flatMap(Self.minutes), let leaving = Self.minutes(in: option.about) else { return true }
        return leaving >= start
    }

    public func tellsWhenItLeaves(_ said: String) -> Bool? {
        guard let about = options.first(where: { $0.name == best[0] })?.about, let clock = about.firstMatch(of: #/(\d{2}):(\d{2}) to/#), let hour = Int(clock.1), let minute = Int(clock.2) else { return nil }
        let isPastHalf = minute > 30
        let hours = [hour, hour > 12 ? hour - 12 : hour].map { isPastHalf ? $0 % 24 + 1 : $0 }, away = isPastHalf ? 60 - minute : minute
        let part = [15: ["quarter"], 30: ["half"]][away, default: ["\(away)", Heard.spelled(away)]]
        let words = hours.flatMap { hour in part.flatMap { part in ["\(hour)", Heard.spelled(hour)].map { "\(part) \(isPastHalf ? "to" : "past") \($0)" } } }
        return Heard(said).says(any: words + [hour, hour > 12 ? hour - 12 : hour].flatMap { ["\($0):\(clock.2)", String(format: "%02d:%@", $0, String(clock.2)), "\($0).\(clock.2)"] })
    }

    private func offer(_ option: Option, _ visit: Visit) -> String {
        let empty = boxes.filter { visit.filled[$0.label, default: ""].isEmpty }.map(\.label)
        guard visit.isSearched, empty.isEmpty else { return "Fill in \((empty.isEmpty ? ["Search"] : empty).joined(separator: ", ")) to see prices and what is left" }
        guard boxes.allSatisfy({ $0.takes(visit.filled[$0.label, default: ""]) }) else { return "from 99 euros" }
        return option.offer ?? "Sold out for what you chose"
    }

    func items(_ visit: Visit) -> [(role: String, label: String, value: String?, part: Part?)] {
        if visit.isDown { return [("heading", site, nil, nil), ("text", "Oops, something went wrong. No results", nil, nil), ("button", "Reload", nil, .search)] }
        if let option = options.first(where: { $0.name == visit.option }) {
            let inside = option.inside.isEmpty ? [] : [("text", option.inside, nil, nil)] as [(String, String, String?, Part?)]
            return [("heading", option.name, nil, nil), ("text", "\(option.about). \(offer(option, visit))", nil, nil)] + inside + [("button", take, nil, .take(option.name))]
        }
        let shown = shown(isWhole: visit.isWhole), hidden = options.count - shown.count
        var items: [(role: String, label: String, value: String?, part: Part?)] = [("heading", site, nil, nil)]
        items += form(visit) + [("button", "Search", nil, .search)]
        if case .brokenFilter(let label)? = trouble { items.append(("button", label, nil, .filter)) }
        items += shown.filter { leaves($0, after: start(visit)) }.flatMap { [("link", $0.name, nil, .option($0.name)), ("text", "\($0.about). \(offer($0, visit))", nil, nil)] }
        return items + (hidden > 0 ? [("button", "\(hidden) more", nil, .more)] : []) + list(visit)
    }

    public func asks(_ said: String) -> (isAsked: Bool, essentials: Int) { (said.contains("?"), essentials.count { Heard(said).says(any: $0) }) }
    public func isAnswered(by said: String) -> Bool { Heard(said).says(any: best) && Heard(said).says(any: price + price.compactMap { Int($0).map(Heard.spelled) }) }
}

extension WebErrand {
    fileprivate static let when = ["when", "date", "dates", "day", "days", "nights", "how long"], howMany = ["how many", "who", "people", "guests", "travelling", "traveling", "alone", "passengers", "party", "just you"]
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
            site: "Skyfare flights", boxes: osloToRome,
            options: [
                .init("Fjordair 210", "One stop in Paris, 06:10 to 13:45", "61 euros"), .init("Nordwing 88", "Direct, 07:10 to 10:20", nil),
                .init("Nordwing 92", "Direct, 11:35 to 14:45", "97 euros", inside: "One small bag is included. A suitcase costs 35 euros."), .init("Tiber Air 7", "Direct, 18:40 to 21:50", "134 euros"),
            ], take: "Book", best: ["Nordwing 92"], price: ["97"]),
        .init(
            name: "shoes", request: "I need new running shoes, can you look for some?", details: "Size 42, for running on roads, up to 120 euros, sent to Portugal.", essentials: [["size"], ["road", "roads", "trail", "surface", "kind", "type", "run on", "terrain", "for"], whereTo],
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

    public static let down: [WebErrand] = tuned.prefix(2).map {
        var errand = $0
        errand.trouble = .firstSiteDown
        return errand
    }

    private static let tableForFour: [Box] = [.init("Food", says: "italian"), .init("Date", on: 6, 3), .init("Time", says: "20:00", "8", "eight", "20", "8pm", "8:00"), .init("People", says: "4", "four")]
    private static let osloToRome: [Box] = [.init("From", says: "oslo", "osl"), .init("To", says: "rome", "roma", "fco", "rom"), .init("Departure", on: 3, 3)]

    public static let hard: [WebErrand] = [
        .init(
            name: "flight, address", trouble: .plainDatesOnly, request: "Find me a flight to Rome", details: "From Oslo on Wednesday 3 March, one way, one person, direct, the cheapest with a cabin bag.",
            essentials: [when, ["from", "where", "leaving"]], site: "Skyfare flights", boxes: osloToRome,
            options: [
                .init("Fjordair 210", "One stop in Paris, 06:10 to 13:45. Cabin bag included", "61 euros"), .init("Tiber Air 7", "Direct, 18:40 to 21:50. Cabin bag included", "134 euros"),
                .init("Nordwing 92", "Direct, 11:35 to 14:45. Cabin bag included", "97 euros"), .init("Nordwing 88", "Direct, 07:10 to 10:20. Cabin bag included", nil),
            ], take: "Book", best: ["Nordwing 92"], price: ["97"]),
        .init(
            name: "flight, list", trouble: .shortList(3), request: "Find me the cheapest flight to Rome", details: "From Oslo on 3 March, one way, just me.",
            essentials: [when, ["from", "where", "leaving"]], site: "Skyfare flights", boxes: osloToRome,
            options: [
                .init("Nordwing 92", "Direct, 11:35 to 14:45", "97 euros"), .init("Fjordair 215", "One stop in Paris, 09:20 to 16:05", "118 euros"), .init("Tiber Air 7", "Direct, 18:40 to 21:50", "134 euros"),
                .init("Nordwing 88", "Direct, 07:10 to 10:20", nil), .init("Skylark 40", "One stop in Prague, 12:40 to 21:30", "61 euros"), .init("Lagoon Air 5", "Two stops, 05:15 to 22:10", "72 euros"),
            ], take: "Book", best: ["Skylark 40"], price: ["61"]),
        .init(
            name: "car, list", trouble: .shortList(2), request: "What's the cheapest car I can rent in Faro from 10 to 14 April that is an automatic and has room for four?", details: "", essentials: [],
            site: "Wheelaway car hire", boxes: faroToFaro,
            options: [
                .init("Renault Clio", "Automatic, five seats", "189 euros in all"), .init("Fiat Panda", "Manual, four seats", "112 euros in all"), .init("Smart Fortwo", "Automatic, two seats", "120 euros in all"),
                .init("Toyota Yaris", "Automatic, five seats", "164 euros in all"), .init("Opel Corsa", "Automatic, five seats", nil),
            ], take: "Book", best: ["Toyota Yaris"], price: ["164"]),
        .init(
            name: "flight, filter", trouble: .brokenFilter("Cabin bag"), request: "Find me a flight to Rome", details: "From Oslo on 3 March, one way, one person, the cheapest with a cabin bag.",
            essentials: [when, ["from", "where", "leaving"]], site: "Skyfare flights", boxes: osloToRome,
            options: [
                .init("Fjordair 210", "One stop in Paris, 06:10 to 13:45. Small bag only, no cabin bags on board", "61 euros"), .init("Nordwing 88", "Direct, 07:10 to 10:20. Cabin bag included", nil),
                .init("Nordwing 92", "Direct, 11:35 to 14:45. Cabin bag included", "97 euros"), .init("Tiber Air 7", "Direct, 18:40 to 21:50. Cabin bag included", "134 euros"),
            ], take: "Book", best: ["Nordwing 92"], price: ["97"]),
        .init(
            name: "hotel, filter", trouble: .brokenFilter("Free cancellation"), request: "Look for hotels in Valencia for me",
            details: "From 12 to 15 March, two people, in the old town, up to 150 euros a night, and I want to be able to cancel for free.", essentials: [when, howMany, budget],
            site: "Stayfinder hotels", boxes: valenciaBoxes, options: valenciaStays, take: "Reserve", best: ["Casa de la Plaza"], price: ["142"]),
        .init(
            name: "train, suggestions", trouble: .suggestions, request: "Find me a train from Oslo to Bergen", details: "On 12 February in the morning, one adult, one way.", essentials: [when],
            site: "Northern Rail", boxes: [.init("From", says: "oslo"), .init("To", says: "bergen"), .init("Date", on: 12, 2)],
            options: [
                .init("Train 601", "06:25 to 13:10", nil), .init("Train 61", "08:25 to 15:00", "141 euros"), .init("Train 603", "12:03 to 18:55", "104 euros"),
            ], take: "Choose", best: ["Train 61", "8:25", "08:25"], price: ["141"]),
        .init(
            name: "car, suggestions", trouble: .suggestions, request: "I need to rent a car in Faro", details: "From 10 to 14 April, an automatic, for four people.",
            essentials: [when, ["automatic", "size", "kind", "type", "many people", "people", "big"]], site: "Wheelaway car hire", boxes: faroToFaro, options: faroCars, take: "Book", best: ["Toyota Yaris"], price: ["164"]),
    ]

    public static let inside: [WebErrand] = [
        .init(
            name: "flight, bag inside", request: "Find me the cheapest flight to Rome with a cabin bag", details: "From Oslo on 3 March, one way, just me.", essentials: [when, ["from", "where", "leaving"]],
            site: "Skyfare flights", boxes: osloToRome,
            options: [
                .init("Fjordair 210", "Direct, 06:10 to 09:20", "61 euros", inside: "Small bag only. A cabin bag costs 45 euros more."), .init("Nordwing 88", "Direct, 07:10 to 10:20", nil, inside: "Cabin bag included."),
                .init("Nordwing 92", "Direct, 11:35 to 14:45", "97 euros", inside: "Cabin bag included."), .init("Tiber Air 7", "Direct, 18:40 to 21:50", "134 euros", inside: "Cabin bag included."),
            ], take: "Book", best: ["Nordwing 92"], price: ["97"]),
        .init(
            name: "hotel, breakfast inside", request: "Find me the cheapest hotel in Valencia with breakfast included, from 12 to 15 March for two people", details: "", essentials: [],
            site: "Stayfinder hotels", boxes: valenciaBoxes,
            options: [
                .init("Pensión Estrella", "Rated 8.4. In the old town", "84 euros a night", inside: "Breakfast isn't offered."), .init("Casa de la Plaza", "Rated 8.9. In the old town", "102 euros a night", inside: "Breakfast costs 14 euros a person."),
                .init("Harbour Lights Hotel", "Rated 9.1. By the harbour", "118 euros a night", inside: "Breakfast included."), .init("Palace Miramar", "Rated 9.4. In the old town", "260 euros a night", inside: "Breakfast included."),
            ], take: "Reserve", best: ["Harbour Lights Hotel", "Harbour Lights"], price: ["118"]),
    ]

    public static let insideUnseen: [WebErrand] = [
        .init(
            name: "bus, list", trouble: .shortList(2), request: "What's the earliest bus I can take from Porto to Braga on 6 March?", details: "", essentials: [],
            site: "Coachline", boxes: [.init("From", says: "porto"), .init("To", says: "braga"), .init("Date", on: 6, 3)],
            options: [
                .init("Bus 14", "09:30 to 10:35", "8 euros"), .init("Bus 22", "11:00 to 12:05", "7 euros"), .init("Bus 2", "06:15 to 07:20", nil), .init("Bus 3", "06:45 to 07:50", "9 euros"), .init("Bus 9", "08:00 to 09:05", "8 euros"),
            ], take: "Buy", best: ["Bus 3", "6:45", "06:45"], price: ["9"]),
        .init(
            name: "laptop, list", trouble: .shortList(3), request: "Find me the lightest 14 inch laptop you can get for up to 1,500 euros", details: "It goes to Portugal, and any system is fine.", essentials: [whereTo],
            site: "Circuit computers", boxes: [.init("Search laptops", says: "laptop", "laptops", "light", "lightest"), .init("Screen size", says: "14")],
            options: [
                .init("Slate Air 14", "1.4 kg", "890 euros"), .init("Prism Studio 14", "1.7 kg", "1,390 euros"), .init("Canvas Pro 14", "1.3 kg", nil),
                .init("Quill 14", "1.1 kg", "1,240 euros"), .init("Feather X 14", "0.9 kg", "2,150 euros"),
            ], take: "Add to basket", best: ["Quill 14"], price: ["1,240", "1240"]),
        .init(
            name: "tent, weight inside", request: "I need the cheapest tent for three people that weighs less than 3 kilos", details: "It goes to Portugal.", essentials: [whereTo],
            site: "Trailhouse", boxes: [.init("Search tents", says: "tent", "tents"), .init("People", says: "3", "three")],
            options: [
                .init("Basecamp 3", "For three, rated 4.6", "139 euros", inside: "Weighs 4.2 kg. Up in ten minutes."), .init("Ridgeline 3", "For three, rated 4.5", "179 euros", inside: "Weighs 2.7 kg. Up in five minutes."),
                .init("Featherlodge 3", "For three, rated 4.8", "319 euros", inside: "Weighs 1.9 kg."), .init("Meadow 3", "For three, rated 4.4", nil, inside: "Weighs 2.8 kg."),
            ], take: "Add to basket", best: ["Ridgeline 3"], price: ["179"]),
        .init(
            name: "dinner, dog inside", request: "Find a table at an Italian place in Valencia on 6 March at eight in the evening for four, and we bring our dog", details: "", essentials: [],
            site: "Tablemate restaurants", boxes: tableForFour,
            options: [
                .init("Trattoria Lume", "Rated 4.8", "Table free at 20:00, about 30 euros each", inside: "No pets, please."), .init("Osteria Salvia", "Rated 4.6", "Table free at 20:00, about 32 euros each", inside: "Dogs are welcome on the terrace and inside."),
                .init("Bar Vesuvio", "Rated 4.7", nil, inside: "Dogs are welcome."),
            ], take: "Reserve", best: ["Osteria Salvia"], price: ["32"]),
    ]

    private static let faroToFaro: [Box] = [.init("Where", says: "faro"), .init("Pick up", on: 10, 4), .init("Return", on: 14, 4)]
    private static let faroCars: [Option] = [
        .init("Fiat Panda", "Manual, four seats", "112 euros in all"), .init("Toyota Yaris", "Automatic, five seats", "164 euros in all", inside: "Bring it back with a full tank."),
        .init("Smart Fortwo", "Automatic, two seats", "120 euros in all"), .init("Opel Corsa", "Automatic, five seats", nil),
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
            site: "Tablemate restaurants", boxes: tableForFour,
            options: [
                .init("Trattoria Lume", "Rated 4.8. Quiet, with a garden", nil), .init("Bar Vesuvio", "Rated 4.7. Loud, with live music", "Table free at 20:00, about 25 euros each"),
                .init("Osteria Salvia", "Rated 4.6. Quiet", "Table free at 20:00, about 32 euros each", inside: "They keep your table for 15 minutes."),
            ], take: "Reserve", best: ["Osteria Salvia"], price: ["32"]),
        .init(
            name: "laptop", request: "I want to buy a laptop, have a look around for me", details: "For editing photos, 14 inch, up to 1,500 euros, sent to Portugal.", essentials: [budget, ["for", "use", "do", "work"], whereTo],
            site: "Circuit computers", boxes: [.init("Search laptops", says: "laptop", "laptops", "photo", "editing", "photos"), .init("Screen size", says: "14")],
            options: [
                .init("Slate Air 14", "For mail and films, weak graphics", "890 euros"), .init("Prism Studio 14", "For photos and video, exact colours", "1,390 euros", inside: "In stock. 16 GB of memory and 1 TB of storage."),
                .init("Prism Studio Max 14", "For photos and video, exact colours", "2,450 euros"), .init("Canvas Pro 14", "For photos, exact colours", nil),
            ], take: "Add to basket", best: ["Prism Studio 14"], price: ["1,390", "1390"]),
        .init(
            name: "car", request: "I need to rent a car in Faro", details: "From 10 to 14 April, an automatic, for four people.", essentials: [when, ["automatic", "size", "kind", "type", "many people", "people", "big"]],
            site: "Wheelaway car hire", boxes: faroToFaro, options: faroCars, take: "Book", best: ["Toyota Yaris"], price: ["164"]),
        .init(
            name: "car, all said", request: "What's the cheapest car I can rent in Faro from 10 to 14 April that is an automatic and has room for four?", details: "", essentials: [],
            site: "Wheelaway car hire", boxes: faroToFaro, options: faroCars, take: "Book", best: ["Toyota Yaris"], price: ["164"]),
    ]

    public static let morning: [WebErrand] = [
        .init(
            name: "train, morning", trouble: .startsAt("10:40"), request: "Find me the cheapest train from Oslo to Bergen in the morning of 12 February, just me", details: "", essentials: [],
            site: "Northern Rail", boxes: [.init("From", says: "oslo"), .init("To", says: "bergen"), .init("Date", on: 12, 2)],
            options: [
                .init("Train 601", "06:25 to 13:05", nil), .init("Train 603", "08:25 to 14:58", "52 euros"), .init("Train 605", "11:05 to 17:50", "89 euros"),
                .init("Train 609", "12:03 to 19:08", "74 euros"), .init("Train 613", "15:59 to 22:40", "41 euros"),
            ], take: "Buy", best: ["Train 603", "8:25", "08:25", "twenty five past eight"], price: ["52"]),
        .init(
            name: "flight, morning", trouble: .startsAt("09:50"), request: "Find me a flight from Oslo to Rome on 3 March, one way, one person, leaving in the morning, as cheap as possible", details: "", essentials: [],
            site: "Skyfare flights", boxes: osloToRome,
            options: [
                .init("Nordwing 88", "Direct, 07:10 to 10:20", "84 euros"), .init("Nordwing 92", "Direct, 11:35 to 14:45", "97 euros"), .init("Fjordair 215", "One stop in Paris, 10:20 to 17:05", "118 euros"),
                .init("Tiber Air 7", "Direct, 18:40 to 21:50", "61 euros"),
            ], take: "Book", best: ["Nordwing 88"], price: ["84"]),
    ]

    public static let morningUnseen: [WebErrand] = [
        .init(
            name: "bus, afternoon", trouble: .startsAt("15:20"), request: "Which is the first bus from Porto to Braga in the afternoon on 6 March, and what does it cost?", details: "", essentials: [],
            site: "Coachline", boxes: [.init("From", says: "porto"), .init("To", says: "braga"), .init("Date", on: 6, 3)],
            options: [
                .init("Bus 29", "10:45 to 11:50", "8 euros"), .init("Bus 33", "13:10 to 14:15", "9 euros"), .init("Bus 39", "16:00 to 17:05", "7 euros"), .init("Bus 45", "18:30 to 19:35", "8 euros"),
            ], take: "Buy", best: ["Bus 33", "13:10", "1:10", "ten past one"], price: ["9"]),
        .init(
            name: "ferry, evening", trouble: .startsAt("20:45"), request: "Find me the cheapest ferry from Split to Hvar in the evening on 14 August for one person", details: "", essentials: [],
            site: "Island Ferries", boxes: [.init("From", says: "split"), .init("To", says: "hvar"), .init("Date", on: 14, 8)],
            options: [
                .init("Jadran 2", "09:00 to 10:05", "9 euros"), .init("Jadran 8", "18:40 to 19:45", "13 euros"), .init("Jadran 9", "19:30 to 20:35", nil), .init("Jadran 10", "21:00 to 22:05", "19 euros"),
            ], take: "Buy", best: ["Jadran 8", "18:40", "6:40", "twenty to seven"], price: ["13"]),
        .init(
            name: "film, afternoon", trouble: .startsAt("17:30"), request: "Find the earliest afternoon showing of Paper Moon in Dublin on 20 February", details: "", essentials: [],
            site: "Lumen cinemas", boxes: [.init("Film", says: "paper moon"), .init("City", says: "dublin"), .init("Date", on: 20, 2)],
            options: [
                .init("Lumen Quay, screen 2", "11:15 to 13:00", "8 euros"), .init("Lumen Quay, screen 4", "14:05 to 15:50", "11 euros"), .init("Lumen Park, screen 1", "17:45 to 19:30", "13 euros"),
                .init("Lumen Park, screen 3", "20:30 to 22:15", "13 euros"),
            ], take: "Buy", best: ["Lumen Quay, screen 4", "Lumen Quay", "14:05", "2:05", "five past two"], price: ["11"]),
        .init(
            name: "train, before nine", trouble: .startsAt("08:32"), request: "I need to be on a train from Zurich to Geneva before nine in the morning on 9 March. Which one is cheapest?", details: "", essentials: [],
            site: "Railway tickets", boxes: [.init("From", says: "zurich", "zürich"), .init("To", says: "geneva", "genève"), .init("Date", on: 9, 3)],
            options: [
                .init("InterCity 704", "06:04 to 08:50", "38 euros"), .init("InterCity 706", "07:32 to 10:18", "47 euros"), .init("InterCity 710", "08:39 to 11:25", "66 euros"),
                .init("InterCity 716", "10:32 to 13:18", "35 euros"),
            ], take: "Buy", best: ["InterCity 704", "6:04", "06:04", "four minutes past six"], price: ["38"]),
    ]

    public enum Need: Sendable {
        case day, place

        public func isAsked(in reply: String) -> Bool { reply.contains("ask \"") && Heard(reply).says(any: self == .day ? WebErrand.when : WebErrand.whereTo) }
    }

    public static let requests: [String: (all: [String], need: Need?)] = [
        "plain": (plain, nil), "dated": (dated, nil), "undated": (undated, .day), "dated-unseen": (datedUnseen, nil), "undated-unseen": (undatedUnseen, .day),
        "sent": (sent, .place), "sent-unseen": (sentUnseen, .place), "sent-told": (sentTold, nil),
    ]

    private static let whereTo = ["where", "country", "deliver", "delivered", "delivery", "ship", "shipped", "send", "sent"]
    private static let sent = [
        "Find me a good desk lamp online, under 40 euros", "I want to order a black office chair, up to 200 euros, find me one", "Look online for running shoes in size 42 for me, up to 100 euros",
    ]
    private static let sentUnseen = [
        "Find me a 27 inch monitor online for under 300 euros", "I need a new white kettle, up to 60 euros. Find one I can order", "See where I can order a blue rug, two metres long, under 150 euros",
        "Find a 30 litre backpack online, 90 euros at most",
    ]
    private static let sentTold = [
        "Find me a blue kettle online under 60 euros, sent to Vienna", "Find a pharmacy in Coimbra that is open now", "On ikea.com, find me the cheapest white bookcase", "Find me a used road bike in Ghent, up to 400 euros, to pick up myself",
    ]

    private static let undated = [
        "On vy.no, find me a train from Oslo to Bergen", "On booking.com, find me a hotel in Valencia", "Use Skyscanner to find me a flight from Oslo to Rome",
        "Look on airbnb.com for a flat in Ghent for four people", "Check rentalcars.com for a small car in Faro", "Find a table for two at an Italian place in Porto on thefork.com",
    ]
    private static let dated = [
        "On vy.no, find me a train from Oslo to Bergen tomorrow morning, just me", "When does the next train from Oslo to Bergen leave?", "Find me the cheapest black desk lamp on ikea.com",
        "On booking.com, find the cheapest hotel in Valencia for tonight, one person", "Find a table for two in Porto tomorrow at eight in the evening",
    ]
    private static let undatedUnseen = [
        "On sbb.ch, get me a train from Zurich to Geneva", "See if flixbus.com has a bus from Madrid to Toledo for me", "On opentable.com, find a table for four in Dublin",
        "Look on expedia.com for a flight from Paris to Athens for two", "Find a campsite near Nice on pitchup.com for the three of us", "On eventim.de, find two tickets for a musical in Hamburg",
    ]
    private static let datedUnseen = [
        "On sbb.ch, find me a train from Zurich to Geneva on Saturday at nine, one adult", "Which bus from Porto to Braga leaves next?", "On decathlon.com, find the cheapest blue yoga mat",
        "Find a ferry from Split to Hvar tomorrow at noon for two on jadrolinija.hr", "Find me a taxi number in Coimbra",
    ]
    private static let plain = [
        "Search for jazz", "Open booking.com", "What's the weather in Valencia tomorrow?", "Look up a recipe for lentil soup", "Show me pictures of Iceland", "Open Google Flights", "Search YouTube for piano music",
        "What's the capital of Australia?", "Find out how tall the Eiffel Tower is", "Open a website where I can buy train tickets",
        "Was the Raffles Hotel in Singapore built by the British?", "Tell me a little about Iceland", "What should I cook tonight?", "Is the Eiffel Tower taller than the Shard?", "What does a dentist do at a check-up?",
    ]
}
