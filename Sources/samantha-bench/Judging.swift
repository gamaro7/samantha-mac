import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession

enum Judging {
    static let tries = 3

    static func untroubled<Played>(
        _ name: String, isolation: isolated (any Actor)? = #isolation, _ play: () async throws -> Played, talked: (Played) -> any Troubled
    ) async throws -> Played {
        var tried = 1
        while true {
            let played = try await play()
            let heard = talked(played)
            if let stuck = heard.errors.first(where: \.endsTheRun) { throw BenchError("The AI can't be used: \(Session.notice(for: stuck).text)") }
            guard let trouble = heard.networkTrouble, tried < tries else { return played }
            print("  NET    \(name): \(trouble) Trying it again.")
            tried += 1
        }
    }

    static func follow(
        _ session: Session, _ mute: Mute, saysYes: Bool, startsAsleep: Bool = false, for longest: Duration = .seconds(90), next: String = "", begin: () async -> Void
    ) async -> (said: [String], notices: [String], asked: Int) {
        let voice = Task { for await event in mute.events { await session.voice(event) } }
        let end = Task {
            try? await Task.sleep(for: longest)
            if !Task.isCancelled { await session.sleep() }
        }
        await begin()
        let isOneLine = next.isEmpty
        var said: [String] = [], notices: [String] = [], hasBegun = false, asked = 0, next = next
        updates: for await update in session.updates {
            guard case .status(let status) = update else { continue }
            if !status.saying.isEmpty, said.last != status.saying { said.append(status.saying) }
            if let problem = status.notice?.text, notices.last != problem { notices.append(problem) }
            switch status.state {
            case .needsYou:
                asked = max(asked, status.questions)
                try? await Task.sleep(for: .milliseconds(500))
                await session.answer(saysYes, to: status.questions)
            case .thinking, .acting: hasBegun = true
            case .asleep: if hasBegun || !startsAsleep { break updates }
            case .listening, .paused:
                guard hasBegun || isOneLine && !notices.isEmpty else { continue }
                if next.isEmpty { break updates }
                (said, hasBegun) = ([], false)
                await session.typed(next)
                next = ""
            case .speaking: break
            }
        }
        end.cancel()
        voice.cancel()
        await session.stop()
        return (said, notices, asked)
    }

    static func show(_ replies: [String]) {
        for (index, reply) in replies.enumerated() {
            print("         reply \(index + 1): \(reply.trimmingCharacters(in: .whitespacesAndNewlines).replacing("\n", with: " | "))")
        }
    }

    static func awayFromMidnight() async {
        let calendar = Calendar.current, now = Date.now
        let sinceMidnight = now.timeIntervalSince(calendar.startOfDay(for: now))
        let wait = sinceMidnight >= 86_400 - 300 ? 86_400 - sinceMidnight + 120 : sinceMidnight < 120 ? 120 - sinceMidnight : 0
        guard wait > 0 else { return }
        print("  Waiting \(Int(wait.rounded(.up))) s for midnight to pass, so every date in the tests stays the same")
        try? await Task.sleep(for: .seconds(wait))
    }
}

protocol Troubled {
    var notices: [String] { get }
    var errors: [BrainError] { get }
}

extension Troubled {
    var networkTrouble: String? { errors.last?.mayPass == true ? notices.last : nil }
}

extension Session {
    func hear(_ line: String, from place: UserRequest.Place = .mac) async {
        await heard(.started, from: place)
        await heard(.finished(line, lastSound: .now), from: place)
    }
}

extension BrainError {
    var endsTheRun: Bool {
        switch self {
        case .notConnected, .keyRejected, .noCredit, .limitReached, .planLimit, .signedOut: true
        default: false
        }
    }
}
