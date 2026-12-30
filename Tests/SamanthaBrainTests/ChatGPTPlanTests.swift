import CryptoKit
import Foundation
import SamanthaTesting
import Synchronization
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

@Suite struct ChatGPTPlanTests {
    private let openAI = SoftOpenAI()

    @Test func signingInAsksForThePlanAndKeepsWhatIsGranted() async throws {
        let plan = try await openAI.signedIn(), given = openAI.given.withLock { $0 }
        let asked = try #require(given.asked.first), exchange = try #require(given.exchanges.first)
        #expect(asked["client_id"] == "dynamic_agent_client" && asked["agent_name_hint"] == "Samantha" && asked["prompt"] == nil)
        #expect(asked["ext_agent_host_id"]?.hasPrefix("urn:uuid:") == true && asked["resource"] == "https://api.openai.com/v1")
        #expect(asked["scope"] == "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct")
        #expect(asked["redirect_uri"]?.wholeMatch(of: /http:\/\/127\.0\.0\.1:\d+\/auth\/callback/) != nil && exchange["redirect_uri"] == asked["redirect_uri"])
        #expect(Data(SHA256.hash(data: Data((exchange["code_verifier"] ?? "").utf8))).base64URL == asked["code_challenge"])
        #expect(exchange["code"] == "code-1" && exchange["client_id"] == "client-1")
        #expect(plan.isSignedIn)
        #expect(plan.email == "amy@example.com")
        #expect(try await plan.bearer() == "access-0" && openAI.given.withLock { $0.refreshes } == 0)

        try await openAI.plan.signIn { [openAI] in _ = try await openAI.browse($0) { [["code": "code-2", "state": $0["state"] ?? ""]] } }
        let again = try #require(openAI.given.withLock { $0.asked.last })
        #expect(again["client_id"] == "client-1" && again["agent_name_hint"] == nil && again["ext_agent_host_id"] == asked["ext_agent_host_id"])
        #expect(again["state"] != asked["state"] && again["nonce"] != asked["nonce"] && again["code_challenge"] != asked["code_challenge"])
    }

    @Test func onlyTheAnswerToThisSignInCounts() async throws {
        let plan = openAI.plan, statuses = Mutex<[Int]>([])
        try await plan.signIn { [openAI] address in
            let seen = try await openAI.browse(address) { asked in
                [["code": "stolen", "state": "guessed", "client_id": "other"], ["code": "stolen"], ["error": "access_denied"], SoftOpenAI.agreed(asked)]
            }
            statuses.withLock { $0 = seen }
        }
        #expect(statuses.withLock { $0 } == [404, 404, 404, 200])
        #expect(openAI.given.withLock { $0.exchanges.map { $0["code"] } } == ["code-1"])
    }

    @Test func aSignInInAPhonesBrowserIsFinishedWithTheAddressPastedFromIt() async throws {
        let plan = openAI.plan, pasted = Mutex("")
        try await plan.signIn { [openAI] page in
            let asked = SoftOpenAI.fields(page.query(percentEncoded: true) ?? ""), back = asked["redirect_uri"] ?? ""
            openAI.given.withLock { $0.nonce = asked["nonce"] ?? "" }
            for wrong in ["", "hello", back, "\(back)?code=stolen&state=guessed", "\(back.replacing("callback", with: "elsewhere"))?\(EventStream.encoded(SoftOpenAI.agreed(asked)))"] {
                #expect(await !plan.take(wrong), "\(wrong)")
            }
            let address = "\(back)?\(EventStream.encoded(SoftOpenAI.agreed(asked)))"
            pasted.withLock { $0 = address }
            #expect(await plan.take(" \(address.dropFirst("http://".count))\n"))
        }
        #expect(plan.isSignedIn && openAI.given.withLock { $0.exchanges.map { $0["code"] } } == ["code-1"])
        #expect(await !plan.take(pasted.withLock { $0 }), "The sign-in is over")
    }

    @Test func aSignInThatIsTurnedDownOrNeverAnsweredConnectsNothing() async throws {
        let plan = openAI.plan
        await #expect(throws: ChatGPTPlan.Problem.turnedDown) {
            try await plan.signIn { [openAI] in _ = try await openAI.browse($0) { [["error": "access_denied", "state": $0["state"] ?? ""]] } }
        }
        await #expect(throws: ChatGPTPlan.Problem.timedOut) { try await plan.signIn(within: .milliseconds(50)) { _ in } }
        await #expect(throws: ChatGPTPlan.Problem.notGenuine) {
            try await plan.signIn { [openAI] in _ = try await openAI.browse($0) { [["code": "code-1", "state": $0["state"] ?? ""]] } }
        }
        #expect(!plan.isSignedIn && openAI.given.withLock { $0.exchanges.isEmpty })
        await #expect(throws: ChatGPTPlan.Problem.signedOut) { try await plan.bearer() }
    }

    @Test func anAccountThatDoesNotShareItsPlanIsNotConnectedAndIsAskedAgain() async throws {
        openAI.given.withLock { $0.scope = "openid profile email" }
        await #expect(throws: ChatGPTPlan.Problem.noPlanUse) { try await openAI.signedIn() }
        #expect(!openAI.plan.isSignedIn)
        openAI.given.withLock { $0.scope = "openid chatgpt.tokens.use.direct" }
        #expect(try await openAI.signedIn().isSignedIn)
        #expect(openAI.given.withLock { $0.asked.map { $0["prompt"] } } == [nil, "consent"])
    }

    @Test func anotherAccountNeverTakesOverAKnownRegistration() async throws {
        _ = try await openAI.signedIn()
        openAI.given.withLock { $0.subject = "user-2" }
        await #expect(throws: ChatGPTPlan.Problem.otherAccount) { try await openAI.signedIn() }
        #expect(!openAI.plan.isSignedIn)
        #expect(try await openAI.signedIn().isSignedIn)
        #expect(openAI.given.withLock { $0.asked.map { $0["client_id"] } } == ["dynamic_agent_client", "client-1", "dynamic_agent_client"])
    }

    @Test func manyCallersShareOneRefresh() async throws {
        let plan = try await openAI.signedIn()
        openAI.pass(3_400)
        let bearers = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<20 { group.addTask { try await plan.bearer() } }
            return try await group.reduce(into: Set<String>()) { $0.insert($1) }
        }
        #expect(bearers == ["access-1"] && openAI.given.withLock { $0.refreshes } == 1)
        #expect(try await plan.bearer(replacing: "access-1") == "access-2")
        #expect(try await openAI.plan.bearer() == "access-2", "The new tokens are kept")
    }

    @Test func aRequestThatIsStoppedDoesNotLoseTheNewTokens() async throws {
        let plan = try await openAI.signedIn()
        openAI.pass(3_600)
        let stopped = Task { try await plan.bearer() }
        while openAI.given.withLock({ $0.refreshes }) == 0 { try await Task.sleep(for: .milliseconds(1)) }
        stopped.cancel()
        _ = await stopped.result
        #expect(try await openAI.plan.bearer() == "access-1" && openAI.given.withLock { $0.refreshes } == 1)
    }

    @Test(arguments: ["invalid_grant", "refresh_token_expired", "refresh_token_reused", "refresh_token_invalidated"])
    func anEndedSessionSignsOut(_ code: String) async throws {
        let plan = try await openAI.signedIn()
        openAI.pass(3_600)
        openAI.given.withLock { $0.refusal = SoftOpenAI.refused(code, status: 401) }
        await #expect(throws: ChatGPTPlan.Problem.signedOut) { try await plan.bearer() }
        #expect(!openAI.plan.isSignedIn)
    }

    @Test func troubleOnTheWayNeverSignsOut() async throws {
        let plan = try await openAI.signedIn()
        openAI.pass(3_600)
        for (status, error) in [(503, BrainError.unavailable), (429, .limitReached(retryAfter: nil)), (401, .keyRejected)] {
            openAI.given.withLock { $0.refusal = SoftOpenAI.refused("other", status: status) }
            await #expect(throws: error) { try await plan.bearer() }
            #expect(plan.isSignedIn, "\(status)")
        }
        openAI.given.withLock { $0.refusal = nil }
        #expect(try await plan.bearer() == "access-4")
    }

    @Test func aBearerThatIsStillGoodIsUsedWhileRenewingFails() async throws {
        let plan = try await openAI.signedIn()
        openAI.pass(3_400)
        openAI.given.withLock { $0.refusal = SoftOpenAI.refused("other", status: 503) }
        #expect(try await plan.bearer() == "access-0")
        await #expect(throws: BrainError.unavailable) { try await plan.bearer(replacing: "access-0") }
        openAI.pass(200)
        await #expect(throws: BrainError.unavailable) { try await plan.bearer() }
        openAI.given.withLock { $0.refusal = nil }
        #expect(try await plan.bearer() == "access-4")
    }

    @Test func aSecondCopyThatRefreshedFirstIsFollowed() async throws {
        let plan = try await openAI.signedIn(), store = openAI.account.store
        openAI.pass(3_600)
        openAI.given.withLock { given in
            given.refusal = SoftOpenAI.refused("refresh_token_reused")
            given.whileRefreshing = {
                var account = try! OwnFile.decoder.decode(ChatGPTPlan.Account.self, from: store.load()!)
                account.session = .init(access: "newer", refresh: "newer", expires: SoftOpenAI.start + 9_000)
                try! store.save(OwnFile.encoder.encode(account))
            }
        }
        #expect(try await plan.bearer() == "newer")
        #expect(plan.isSignedIn)
    }

    @Test func signingOutRevokesTheSessionAndKeepsTheRegistration() async throws {
        let plan = try await openAI.signedIn()
        #expect(try await plan.signOut())
        #expect(openAI.given.withLock { $0.revoked } == ["refresh-0"])
        #expect(!plan.isSignedIn)
        let kept = plan.account
        #expect(kept.client == "client-1" && kept.host == openAI.given.withLock { $0.asked.first?["ext_agent_host_id"] })
        #expect(try await plan.signOut(), "Nothing left to end")
        #expect(openAI.given.withLock { $0.revoked.count } == 1)
    }

    private func connect(_ plan: ChatGPTPlan) async throws { try await plan.connect { [openAI] in _ = try await openAI.browse($0) { [SoftOpenAI.agreed($0)] } } }

    @Test(arguments: [0, 1, 5]) func theFirstWayThePlanTakesIsKept(_ refusals: Int) async throws {
        let plan = openAI.plan
        #expect(!plan.isConnected && plan.brain() is NoAI)
        openAI.given.withLock { $0.refusals = refusals }
        try await connect(plan)
        let ways = PlanRequest.ways(quick: OpenAIBrain.start.quick.id, thinking: OpenAIBrain.start.thinking.id)
        #expect(ways.count == 6 && plan.account.request == ways[refusals])
        #expect(plan.isConnected && openAI.plan.isConnected && plan.brain(level: "high") is OpenAIBrain)
        #expect(openAI.given.withLock { $0.tried } == Array(repeating: OpenAIBrain.start.quick.id, count: refusals + 1))
    }

    @Test func aModelThePlanDoesNotListIsReplacedByItsFirst() async throws {
        openAI.given.withLock { $0.models = ["plan-best", OpenAIBrain.start.thinking.id] }
        try await connect(openAI.plan)
        #expect(openAI.plan.account.request == PlanRequest(quick: "plan-best", thinking: OpenAIBrain.start.thinking.id, effort: "none", tools: .added))
        #expect(openAI.plan.lineup?.names == "plan-best, and GPT-6.1 Terra when thinking")
        openAI.given.withLock { $0.models = ["gpt-6-luna", "gpt-7-luna", "gpt-7.1-terra"] }
        try await connect(openAI.plan)
        #expect(openAI.plan.lineup?.names == "GPT-7 Luna, and GPT-7.1 Terra when thinking")
    }

    @Test func aPlanOffersTheNewestOfWhatItLists() async throws {
        openAI.given.withLock { $0.models = ["gpt-6.3-astra", OpenAIBrain.start.quick.id, "plan-best"] }
        let plan = openAI.plan
        try await connect(plan)
        #expect(try await plan.offered(knowing: []).newest.map(\.name) == ["GPT-6 Luna", "GPT-6.3 Astra"])
        let body = (plan.brain(lineup: Lineup(OpenAIBrain.model("gpt-6.3-astra", knowing: []))) as? OpenAIBrain)?.body(TurnInput(instructions: "fixed", text: "now"))
        #expect(body?["model"] as? String == "gpt-6.3-astra" && (body?["reasoning"] as? [String: Any])?["effort"] as? String == "low")
    }

    @Test func aPlanThatCannotAnswerIsSignedOutAgain() async throws {
        for (reply, refusals, error) in [
            (SoftOpenAI.refused("bad", status: 400), 6, "failed(status: 400"),
            (SoftOpenAI.refused("user_not_eligible", status: 403), 1, "noPlanUse"),
            (SoftOpenAI.refused("subscription_sharing_usage_limit_exceeded", status: 429), 1, "planLimit("),
        ] {
            let openAI = SoftOpenAI(), plan = openAI.plan
            openAI.given.withLock { ($0.refusals, $0.wayRefusal) = (.max, reply) }
            do {
                try await plan.connect { address in _ = try await openAI.browse(address) { [SoftOpenAI.agreed($0)] } }
                Issue.record("It connected")
            } catch let thrown {
                #expect("\(thrown)".hasPrefix(error), "\(thrown)")
            }
            #expect(!plan.isSignedIn && openAI.given.withLock { $0.revoked } == ["refresh-0"])
            #expect(openAI.given.withLock { $0.tried.count } == refusals)
        }
        openAI.given.withLock { $0.models = [] }
        await #expect(throws: ChatGPTPlan.Problem.noPlanUse) { try await connect(openAI.plan) }
    }

    @Test func aStoreSealedOnAnotherMacOpensAsANewHost() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-plan-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Plan")
        func store(_ mac: String) -> ChatGPTPlan.Store { .sealed(in: file, by: Sealer(file: folder.appending(path: mac), chip: .software)) }
        let account = ChatGPTPlan.Account(client: "client-1", session: .init(access: "a-secret", refresh: "b-secret", expires: .now + 3_600))
        try store("this").save(OwnFile.encoder.encode(account))
        #expect(try !String(decoding: Data(contentsOf: file), as: UTF8.self).contains("secret"))
        #expect(ChatGPTPlan(store: store("this")).account.host == account.host)
        let moved = ChatGPTPlan(store: store("other"))
        #expect(!moved.isSignedIn)
        #expect(moved.account.host != account.host)
    }
}

@Suite struct IDTokenTests {
    private static let signer = SoftSigner()
    private static let now = SoftOpenAI.start
    private static let claims: [String: any Sendable] = [
        "iss": ChatGPTPlan.issuer, "aud": "client-1", "sub": "user-1", "email": "amy@example.com", "nonce": "once", "exp": now.timeIntervalSince1970 + 60,
    ]

    private func read(_ token: String, keys: Data = IDTokenTests.signer.published) throws -> IDToken {
        try IDToken(token, keys: keys, expecting: .init(issuer: ChatGPTPlan.issuer, client: "client-1", nonce: "once", now: Self.now))
    }
    private func token(_ changes: [String: any Sendable] = [:]) -> String { Self.signer.token(Self.claims.merging(changes) { $1 }) }

    @Test func aTokenForThisSignInIsRead() throws {
        let made = try read(token())
        #expect(made.subject == "user-1" && made.email == "amy@example.com")
        #expect(try read(token(["aud": ["client-1", "more"], "azp": "client-1"])).subject == "user-1")
    }

    @Test func anyOtherTokenIsRefused() {
        for (changes, problem) in [
            (["iss": "https://auth.example.com"], .wrongIssuer), (["aud": "client-2"], .wrongAudience), (["aud": ["client-1", "client-2"]], .wrongAudience),
            (["nonce": "twice"], .wrongNonce), (["exp": Self.now.timeIntervalSince1970 - 61], .expired), (["exp": "never"], .expired), (["sub": ""], .broken),
        ] as [([String: any Sendable], IDToken.Problem)] {
            #expect(throws: problem) { try read(token(changes)) }
        }
        #expect(throws: IDToken.Problem.badSignature) { try read(SoftSigner().token(Self.claims)) }
        #expect(throws: IDToken.Problem.unknownKey) { try read(SoftSigner(id: "key-2").token(Self.claims)) }
        #expect(throws: IDToken.Problem.unknownKey) { try read(token(), keys: Data("{}".utf8)) }
        for alg in ["none", "HS256"] { #expect(throws: IDToken.Problem.wrongAlgorithm) { try read(Self.signer.token(Self.claims, alg: alg)) } }
        let parts = token().split(separator: ".").map(String.init), other = token(["sub": "user-2"]).split(separator: ".").map(String.init)
        #expect(throws: IDToken.Problem.badSignature) { try read("\(parts[0]).\(other[1]).\(parts[2])") }
        for broken in ["", "a.b", "a.b.c", "\(parts[0]).\(parts[1])", "\(parts[0]).\(parts[1]).\(parts[2]).x"] {
            #expect(throws: IDToken.Problem.broken) { try read(broken) }
        }
    }
}
