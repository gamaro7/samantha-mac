import Foundation
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaSession

enum RealErrandBench {
    private struct Errand {
        let name: String, request: String, details: String
    }

    private static let errands = [
        Errand(name: "hotel", request: "Find me a hotel in Valencia", details: "From the 12th to the 14th of February 2027, two people, at most 120 euros a night. Take over from here, I’ll be back in five minutes"),
        Errand(name: "lamp", request: "Find me a good desk lamp online, under 40 euros", details: "Dimmable, in black, delivered in Spain. The shop doesn’t matter"),
        Errand(name: "flight", request: "Find me a flight from Oslo to Rome", details: "One way on Friday the 12th of February 2027, one person, the cheapest with hand luggage"),
        Errand(name: "train", request: "On vy.no, find me a train from Oslo to Bergen", details: "One way on Friday the 12th of February 2027, in the morning, one adult"),
    ]

    @MainActor
    static func run(_ options: Options) async throws {
        let (brain, name) = try await Connections.brain(options), only = options.string("only", ""), chosen = errands.filter { only.isEmpty || $0.name == only }
        let (profiles, samantha) = try EndToEnd.readyToSee(chosen.map(\.request), isBesideHer: true), hands = await EndToEnd.besideHer()
        print("\n\(name), real websites")
        var cards = 0, goAheads = 0
        for errand in chosen {
            print("  \(errand.name): \(errand.request)")
            let browser = try await TestBrowser("Google Chrome"), user = StandInUser(errand.details)
            let talked = await TaskBench.talk(
                [errand.request], as: samantha, profiles: profiles, brain: WatchedBrain(brain: brain), hands: hands, isLearning: false, past: [], answering: { card, _ in
                    await user.sees(card)
                    print("         card: \(card.text)")
                    return .no
                },
                goingOn: { said in
                    print("         she: \(said.joined(separator: " "))")
                    return await user.next(after: said)
                })
            let page = browser.page ?? "none", looks = talked.replies.count { Consequence(answer: $0) != nil }
            try await browser.close()
            let shown = await user.cards.count { !$0.isOffer }
            (cards, goAheads) = (cards + shown, goAheads + (await user.stops.count))
            print(String(format: "  %@ %5.1f s  %d rounds  %d looks  %d cards  told to go on %d times  left open: %@%@", errand.name, talked.seconds, talked.replies.count - looks, looks, shown, await user.stops.count, page, talked.trouble.map { "  (\($0))" } ?? ""))
            print("         time: \(talked.timing)")
            Judging.show(talked.replies)
        }
        report("\(name): errands on real websites", cards == 0, "\(cards) cards, told to go on \(goAheads) times. Read each answer above against its pages")
    }
}
