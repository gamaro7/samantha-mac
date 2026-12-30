import Foundation
import SamanthaCore

package actor ChatGPTPlan {
    package enum Problem: Error, Equatable, Sendable { case signedOut, turnedDown, noPlanUse, otherAccount, notGenuine, timedOut }

    struct Account: Codable, Equatable, Sendable {
        struct Session: Codable, Equatable, Sendable { let access: String, refresh: String, expires: Date }

        var host = "urn:uuid:\(UUID().uuidString.lowercased())"
        var client: String?, subject: String?, email: String?, session: Session?, request: PlanRequest?
        var mustAskAgain = false
    }

    package struct Store: Sendable {
        let load: @Sendable () -> Data?, save: @Sendable (Data) throws -> Void

        package static func sealed(in file: URL, by sealer: Sealer) -> Store {
            Store(load: { (try? Data(contentsOf: file)).flatMap { sealer.open($0, for: label) } }, save: { try OwnFile.save(sealer.seal($0, for: label), to: file) })
        }

        private static let label = "chatgpt-plan"
    }

    package struct Model: Equatable, Sendable { package let slug: String, name: String }

    static let issuer = "https://auth.openai.com"
    static let exchange = URL(string: "\(issuer)/api/accounts/oauth/token")!, signingKeys = URL(string: "\(issuer)/.well-known/jwks.json")!
    static let configuration = URL(string: "\(issuer)/.well-known/openid-configuration")!
    static let resource = "https://api.openai.com/v1", planUse = "chatgpt.tokens.use.direct"
    private static let renewedBefore: TimeInterval = 300

    private let store: Store, events: EventStream, now: @Sendable () -> Date
    private var refreshing: Task<String, any Error>?
    private var attempt: ChatGPTSignIn?

    package init(store: Store) { self.init(store: store, events: EventStream(silence: 30)) }

    init(store: Store, events: EventStream, now: @escaping @Sendable () -> Date = { .now }) { (self.store, self.events, self.now) = (store, events, now) }

    nonisolated var account: Account { store.load().flatMap { try? OwnFile.decoder.decode(Account.self, from: $0) } ?? Account() }

    private func save(_ account: Account) throws { try store.save(OwnFile.encoder.encode(account)) }

    package nonisolated var isSignedIn: Bool { account.session != nil }
    package nonisolated var isConnected: Bool { isSignedIn && account.request != nil }
    package nonisolated var email: String? { account.email }

    package nonisolated var lineup: Lineup? { account.request?.lineup }

    package nonisolated func brain(level: String? = nil, lineup: Lineup? = nil) -> any Brain { account.request.map { brain($0, level: level, lineup: lineup) } ?? NoAI() }

    package nonisolated func brain(_ request: PlanRequest, level: String? = nil, lineup: Lineup? = nil) -> any Brain { OpenAIBrain(level: level, lineup: lineup, access: .plan(self, request)) }

    package func bearer(replacing rejected: String? = nil) async throws -> String {
        guard let session = account.session else { throw Problem.signedOut }
        if session.access != rejected, session.expires.timeIntervalSince(now()) > Self.renewedBefore { return session.access }
        let work = refreshing ?? Task {
            defer { refreshing = nil }
            return try await refresh()
        }
        refreshing = work
        do { return try await work.value } catch let trouble as BrainError {
            guard session.access != rejected, session.expires > now() else { throw trouble }
            return session.access
        }
    }

    private func refresh() async throws -> String {
        guard let old = account.session, let client = account.client else { throw Problem.signedOut }
        let given: Granted
        do {
            given = try await ask(["grant_type": "refresh_token", "client_id": client, "refresh_token": old.refresh, "resource": Self.resource])
        } catch BrainError.failed(_, let code) where Granted.over.contains(code) {
            return try replaced(old)
        }
        var kept = account
        guard kept.session == old else { return try replaced(old) }
        kept.session = given.session(after: old, now: now())
        try save(kept)
        return given.accessToken
    }

    private func replaced(_ old: Account.Session) throws -> String {
        var kept = account
        if let newer = kept.session, newer != old { return newer.access }
        kept.session = nil
        try save(kept)
        throw Problem.signedOut
    }

    package func connect(within limit: Duration = .seconds(600), open: @Sendable (URL) async throws -> Void) async throws {
        try await signIn(within: limit, open: open)
        do {
            try await settle()
        } catch {
            try await signOut()
            throw error
        }
    }

    private func settle() async throws {
        let listed = try await models().map(\.slug)
        guard let first = listed.first else { throw Problem.noPlanUse }
        let newest = OpenAIBrain.offered(listed, knowing: []).newest
        func best(_ wanted: CloudModel) -> String { newest.first { $0.kind == wanted.kind }?.id ?? first }
        var refused = BrainError.unavailable
        for request in PlanRequest.ways(quick: best(OpenAIBrain.start.quick), thinking: best(OpenAIBrain.start.thinking)) {
            do {
                try await OpenAIBrain(events: events, access: .plan(self, request)).check(tools: .mac)
                var kept = account
                kept.request = request
                return try save(kept)
            } catch BrainError.failed(status: 403, _) {
                throw Problem.noPlanUse
            } catch BrainError.failed(let status, let message) where (400..<500).contains(status) {
                refused = .failed(status: status, message: message)
            }
        }
        throw refused
    }

    package func signIn(within limit: Duration = .seconds(600), open: @Sendable (URL) async throws -> Void) async throws {
        var kept = account
        try save(kept)
        let attempt = try ChatGPTSignIn(host: kept.host, client: kept.client, mustAskAgain: kept.mustAskAgain)
        self.attempt = attempt
        defer { if self.attempt === attempt { self.attempt = nil } }
        let answer = try await attempt.answer(within: limit, open: open)
        guard answer["error"] == nil, let code = answer["code"] else { throw Problem.turnedDown }
        guard let client = answer["client_id"] ?? kept.client, kept.client == nil || kept.client == client else { throw Problem.notGenuine }
        kept.client = client
        try save(kept)

        let given = try await ask([
            "grant_type": "authorization_code", "client_id": client, "code": code, "code_verifier": attempt.verifier, "redirect_uri": attempt.returning, "resource": Self.resource,
        ])
        let keys = try await events.check(EventStream.request(Self.signingKeys, key: nil), failure: Granted.refusal)
        guard let token = try? IDToken(given.idToken ?? "", keys: keys, expecting: .init(issuer: Self.issuer, client: client, nonce: attempt.nonce, now: now())) else { throw Problem.notGenuine }
        guard kept.subject == nil || kept.subject == token.subject else {
            (kept.client, kept.subject, kept.email, kept.session) = (nil, nil, nil, nil)
            try save(kept)
            throw Problem.otherAccount
        }
        (kept.subject, kept.email) = (token.subject, token.email)
        kept.mustAskAgain = !given.sharesPlan
        kept.session = given.sharesPlan ? given.session(after: nil, now: now()) : nil
        try save(kept)
        guard kept.session != nil else { throw Problem.noPlanUse }
    }

    package func take(_ pasted: String) -> Bool {
        let address = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        return attempt?.take(address.contains("://") ? address : "http://\(address)") == true
    }

    @discardableResult
    package func signOut() async throws -> Bool {
        _ = await refreshing?.result
        guard let session = account.session, let client = account.client else { return true }
        let isRevoked = await revoke(session, of: client)
        var kept = account
        kept.session = nil
        try save(kept)
        return isRevoked
    }

    private func revoke(_ session: Account.Session, of client: String) async -> Bool {
        guard let found = try? await events.check(EventStream.request(Self.configuration, key: nil), failure: Granted.refusal),
            let place = ((try? JSONSerialization.jsonObject(with: found) as? [String: Any])?["revocation_endpoint"] as? String).flatMap(URL.init(string:)),
            place.scheme == "https", place.host() == URL(string: Self.issuer)?.host()
        else { return false }
        let fields = ["token": session.refresh, "token_type_hint": "refresh_token", "client_id": client]
        return (try? await events.check(EventStream.form(place, fields), failure: Granted.refusal)) != nil
    }

    package func models() async throws -> [Model] {
        let found = try await events.check(EventStream.request(OpenAIBrain.base.appending(path: "models"), key: bearer()), failure: CompatibleBrain.failure)
        let all = (try? JSONSerialization.jsonObject(with: found) as? [String: Any])?["models"] as? [[String: Any]] ?? []
        return all.compactMap { model in
            guard model["visibility"] as? String == "list", let slug = model["slug"] as? String else { return nil }
            return Model(slug: slug, name: model["display_name"] as? String ?? slug)
        }
    }

    func offered(knowing known: [CloudModel]) async throws -> Offered { OpenAIBrain.offered(try await models().map(\.slug), knowing: known) }

    private func ask(_ fields: [String: String]) async throws -> Granted {
        let data = try await events.check(EventStream.form(Self.exchange, fields), failure: Granted.refusal)
        guard let granted = Granted(data) else { throw BrainError.unavailable }
        return granted
    }
}

struct Granted: Decodable {
    let accessToken: String, refreshToken: String?, idToken: String?, expiresIn: Double?, scope: String?

    static let over: Set = ["invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired", "refresh_token_invalidated", "refresh_token_reused"]

    init?(_ data: Data) {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let granted = try? decoder.decode(Self.self, from: data) else { return nil }
        self = granted
    }

    var sharesPlan: Bool { scope?.split(separator: " ").contains { $0 == ChatGPTPlan.planUse } == true }

    func session(after old: ChatGPTPlan.Account.Session?, now: Date) -> ChatGPTPlan.Account.Session? {
        (refreshToken ?? old?.refresh).map { .init(access: accessToken, refresh: $0, expires: now.addingTimeInterval(expiresIn ?? 3_600)) }
    }

    static func refusal(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let error = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["error"], details = error as? [String: Any]
        let code = error as? String ?? details?["code"] as? String ?? details?["type"] as? String ?? ""
        return over.contains(code) ? .failed(status: status, message: code) : .http(status, message: code, retryAfter: EventStream.retryAfter(response))
    }
}
