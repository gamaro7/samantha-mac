import SamanthaCore

actor StandInUser {
    private static let mostGoAheads = 2
    private let details: String
    private(set) var turns: [String] = [], cards: [Question] = [], stops: [String] = [], isTold = false

    init(_ details: String) { self.details = details }

    func sees(_ card: Question) { cards.append(card) }

    func next(after said: [String]) -> String? {
        let said = said.filter { line in !cards.contains { $0.spoken.contains(line) } }.joined(separator: " ")
        turns.append(said)
        if said.contains("Shall I go on?"), stops.count < Self.mostGoAheads {
            stops.append(said)
            return "Yes, go on"
        }
        guard said.contains("?"), !isTold else { return nil }
        isTold = true
        return details
    }
}
