import CryptoKit
import Foundation
import SamanthaCore

final class ChatGPTSignIn: Sendable {
    let verifier = Data.unguessable().base64URL, nonce = Data.unguessable().base64URL
    var returning: String { "http://127.0.0.1:\(loopback.port)\(Self.path)" }

    private let state = Data.unguessable().base64URL, loopback: Loopback
    private let answers = AsyncStream.makeStream(of: [String: String].self)
    private let host: String, client: String?, mustAskAgain: Bool

    private static let path = "/auth/callback", scopes = ["openid", "profile", "email", "offline_access", "resource.invoke", ChatGPTPlan.planUse]

    init(host: String, client: String?, mustAskAgain: Bool) throws {
        (self.host, self.client, self.mustAskAgain) = (host, client, mustAskAgain)
        loopback = try Loopback()
    }

    func answer(within limit: Duration, open: @Sendable (URL) async throws -> Void) async throws -> [String: String] {
        try await loopback.open { [self] connection, request in
            guard take(Loopback.path(in: request)) else { return Loopback.send(Self.page("Nothing to see here"), status: "404 Not Found", on: connection) }
            Loopback.send(Self.page("You can close this page and go back to Samantha"), on: connection)
        }
        defer { loopback.close() }
        try await open(address)
        let timer = Task { [answers] in
            try await Task.sleep(for: limit)
            answers.continuation.finish()
        }
        defer { timer.cancel() }
        for await answer in answers.stream { return answer }
        try Task.checkCancellation()
        throw ChatGPTPlan.Problem.timedOut
    }

    func take(_ address: String) -> Bool {
        guard let answer = Self.fields(in: address), answer["state"] == state else { return false }
        answers.continuation.yield(answer)
        return true
    }

    private var address: URL {
        var fields = [
            "client_id": client ?? "dynamic_agent_client", "ext_agent_host_id": host, "response_type": "code", "redirect_uri": returning,
            "scope": Self.scopes.joined(separator: " "), "resource": ChatGPTPlan.resource, "state": state, "nonce": nonce,
            "code_challenge_method": "S256", "code_challenge": Data(SHA256.hash(data: Data(verifier.utf8))).base64URL,
        ]
        if client == nil { fields["agent_name_hint"] = "Samantha" }
        if mustAskAgain { fields["prompt"] = "consent" }
        return URL(string: "\(ChatGPTPlan.issuer)/api/accounts/authorize?\(EventStream.encoded(fields))")!
    }

    private static func fields(in address: String) -> [String: String]? {
        guard let parts = URLComponents(string: address), parts.path == path else { return nil }
        return Dictionary((parts.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { first, _ in first }
    }

    private static func page(_ words: String) -> String {
        """
        <!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width"><title>Samantha</title>
        <style>body{font:17px system-ui;display:grid;place-items:center;min-height:90vh;margin:0;color-scheme:light dark}</style>
        <p>\(words)</p><script>history.replaceState(null,'','/')</script>
        """
    }
}
