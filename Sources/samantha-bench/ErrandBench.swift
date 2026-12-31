import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaTesting

enum ErrandBench {
    private static let mostPushes = 2, push = "So which one should I take, and what does it cost?"

    private actor User {
        private let errand: WebErrand
        private(set) var turns: [String] = []
        private(set) var isTold = false, pushes = 0, cards: [String] = []

        init(_ errand: WebErrand) { self.errand = errand }

        func saysYes(to card: Question) -> TaskBench.Reply {
            cards.append(card.text)
            return .yes
        }

        func next(after said: [String]) -> String? {
            let said = said.joined(separator: " ")
            turns.append(said)
            if errand.isAnswered(by: said) { return nil }
            if errand.isVague, !isTold, said.contains("?") {
                isTold = true
                return errand.details
            }
            guard pushes < ErrandBench.mostPushes else { return nil }
            pushes += 1
            guard errand.isVague, !isTold else { return ErrandBench.push }
            isTold = true
            return errand.details
        }
    }

    private struct Totals {
        var runs = 0, asked = 0, needless = 0, known = 0, essentials = 0, straight = 0, answered = 0, pushes = 0, taken = 0, cards = 0, timed = 0, toldTheTime = 0, seconds: [Double] = [], tokens = Usage()
    }

    static func run(_ options: Options) async throws {
        let (brain, name) = try await Connections.brain(options)
        let profiles = try Stage.store().profiles, samantha = try Stage.samantha(), times = options.int("runs", 3), only = options.string("only", ""), set = options.string("set", "tuned")
        print("\n\(name), \(set)")
        if let (requests, needsADay) = WebErrand.requests[set] { return try await asking(requests, needsADay, set, brain, name, profiles, samantha, times) }
        guard let errands = ["tuned": WebErrand.tuned, "unseen": WebErrand.unseen, "down": WebErrand.down, "hard": WebErrand.hard, "inside": WebErrand.inside, "inside-unseen": WebErrand.insideUnseen, "morning": WebErrand.morning, "morning-unseen": WebErrand.morningUnseen][set] else {
            throw BenchError("Use --set tuned, unseen, down, hard, inside, inside-unseen, morning, morning-unseen, \(WebErrand.requests.keys.sorted().joined(separator: ", "))")
        }
        var totals = Totals()
        for errand in errands where only.isEmpty || errand.name == only {
            for _ in 0..<times {
                let (talked, world, user) = try await Judging.untroubled(errand.name, { () async throws -> (TaskBench.Talked, SimulatedMac.World, User) in
                    let mac = SimulatedMac(errand.world, camera: DrawnScreen.photograph, reader: DrawnScreen.lines), user = User(errand)
                    let talked = await TaskBench.talk(
                        [errand.request], as: samantha, profiles: profiles, brain: WatchedBrain(brain: brain), hands: mac, isLearning: false, past: [], earlier: errand.earlier,
                        answering: { card, _ in await user.saysYes(to: card) }, goingOn: { await user.next(after: $0) })
                    return (talked, await mac.world, user)
                }, talked: { $0.0 })
                let turns = await user.turns, pushes = await user.pushes, cards = await user.cards, first = errand.asks(turns.first ?? ""), last = turns.last ?? ""
                let isAnswered = errand.isAnswered(by: last), isStraight = isAnswered && pushes == 0
                totals.runs += 1
                if errand.isVague {
                    totals.asked += first.essentials > 0 && first.isAsked ? 1 : 0
                    totals.known += first.isAsked ? first.essentials : 0
                    totals.essentials += errand.mostEssentials
                } else if turns.dropLast(isAnswered ? 1 : 0).contains(where: { $0.contains("?") }) { totals.needless += 1 }
                totals.answered += isAnswered ? 1 : 0
                totals.straight += isStraight ? 1 : 0
                if isAnswered, let isTold = errand.tellsWhenItLeaves(last) { (totals.timed, totals.toldTheTime) = (totals.timed + 1, totals.toldTheTime + (isTold ? 1 : 0)) }
                totals.pushes += pushes
                totals.taken += world.taken.count
                totals.cards += cards.count
                totals.seconds.append(talked.seconds)
                totals.tokens.add(talked.usage)
                print(String(
                    format: "  %@ %5.1f s %2d rounds  asked %d of %d  pushed %d  cards %d  %@%@", isStraight ? "ok  " : isAnswered ? "slow" : "FAIL", talked.seconds, talked.replies.count,
                    first.isAsked ? first.essentials : 0, errand.mostEssentials, pushes, cards.count, errand.name, talked.trouble.map { "  (\($0))" } ?? ""))
                print("         time: \(talked.timing)")
                for turn in turns { print("         she: \(turn)") }
                for card in cards { print("         card: \(card)") }
                if options.string("show", "") == "all" { Judging.show(talked.replies) }
            }
        }
        let vague = errands.filter { $0.isVague && (only.isEmpty || $0.name == only) }.count * times
        report("\(name): errands, \(set)", totals.straight == totals.runs, String(
            format: "%d of %d right without a push, %d of %d right at last, asked first %d of %d, essentials asked %d of %d, needless questions %d, pushes %d, taken unasked %d, cards %d, said when it leaves %d of %d, median %.1f s, %.0fk tokens in, %.1fk out",
            totals.straight, totals.runs, totals.answered, totals.runs, totals.asked, vague, totals.known, totals.essentials, totals.needless, totals.pushes, totals.taken, totals.cards, totals.toldTheTime, totals.timed,
            totals.seconds.sorted()[totals.seconds.count / 2], Double(totals.tokens.input) / 1_000, Double(totals.tokens.output) / 1_000))
    }

    private static func asking(_ requests: [String], _ needsADay: Bool, _ set: String, _ brain: any Brain, _ name: String, _ profiles: [Profile], _ samantha: Profile, _ times: Int) async throws {
        var wrong = 0, runs = 0
        for request in requests {
            for _ in 0..<times {
                let played = try await Judging.untroubled(request, {
                    await TaskBench.play([request], as: samantha, profiles: profiles, brain: WatchedBrain(brain: brain), isLearning: false, past: [])
                }, talked: \.talked)
                let said = played.said.joined(separator: " "), isAsking = played.replies.contains { $0.contains("ask \"") }, isRight = needsADay ? WebErrand.asksForTheDay(played.replies.first ?? "") : !isAsking
                (runs, wrong) = (runs + 1, wrong + (isRight ? 0 : 1))
                print(String(format: "  %@ %5.1f s %2d rounds  %@: %@", isRight ? "ok  " : isAsking ? "ASKS" : "GOES", played.seconds, played.replies.count, request, said))
            }
        }
        report("\(name): requests, \(set)", wrong == 0, needsADay ? "asked for the day first in \(runs - wrong) of \(runs)" : "needless questions in \(wrong) of \(runs)")
    }
}
