import Foundation
import Network

package final class Loopback: Sendable {
    package enum Problem: Error { case notStarted }

    private let listener: NWListener
    package var port: UInt16 { listener.port?.rawValue ?? 0 }

    package init() throws {
        let options = NWParameters.tcp
        options.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: options)
    }

    package func open(_ answer: @escaping @Sendable (NWConnection, Data) -> Void) async throws {
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global(qos: .userInitiated))
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                if let data { answer(connection, data) } else { connection.cancel() }
            }
        }
        listener.start(queue: .global(qos: .userInitiated))
        for _ in 0..<100 where port == 0 { try await Task.sleep(for: .milliseconds(20)) }
        guard port > 0 else { throw Problem.notStarted }
    }

    package func close() { listener.cancel() }

    package static func path(in request: Data) -> String {
        let line = String(decoding: request, as: UTF8.self).split(separator: "\r\n").first ?? ""
        return String(line.split(separator: " ").dropFirst().first ?? "/")
    }

    package static func send(_ body: String, as kind: String = "text/html", status: String = "200 OK", on connection: NWConnection) {
        let head = "HTTP/1.1 \(status)\r\nContent-Type: \(kind)\r\nContent-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
    }
}
