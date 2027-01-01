import Foundation
import Synchronization

final class Child: Sendable {
    let lines: AsyncStream<Data>
    private let input: Mutex<FileHandle>, output: Mutex<FileHandle>, running = Mutex<pid_t?>(nil), ended = DispatchSemaphore(value: 0)

    init(_ program: URL, _ arguments: [String], adding variables: [String: String] = [:], without hidden: Set<String> = []) throws {
        signal(SIGPIPE, SIG_IGN)
        let process = Process(), toChild = Pipe(), fromChild = Pipe(), folder = URL.temporaryDirectory.appending(path: "samantha-empty", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        (process.executableURL, process.arguments, process.currentDirectoryURL) = (program, arguments, folder)
        var environment = ProcessInfo.processInfo.environment.filter { !hidden.contains($0.key) }.merging(variables) { $1 }
        environment["PATH"] = [program.deletingLastPathComponent().path, environment["PATH"], "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"].compactMap(\.self).joined(separator: ":")
        process.environment = environment
        (process.standardInput, process.standardOutput, process.standardError) = (toChild, fromChild, FileHandle.nullDevice)
        let (lines, feed) = AsyncStream.makeStream(of: Data.self), rest = Mutex(Data())
        fromChild.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            let whole = rest.withLock { rest in
                rest += chunk
                var lines = rest.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
                rest = chunk.isEmpty ? Data() : Data(lines.removeLast())
                return lines.map { Data($0) }
            }
            for line in whole where !line.isEmpty { feed.yield(line) }
            guard chunk.isEmpty else { return }
            handle.readabilityHandler = nil
            feed.finish()
        }
        self.lines = lines
        input = Mutex(toChild.fileHandleForWriting)
        output = Mutex(fromChild.fileHandleForReading)
        process.terminationHandler = { [weak self, ended] _ in
            self?.running.withLock { $0 = nil }
            ended.signal()
        }
        try process.run()
        running.withLock { $0 = process.isRunning ? process.processIdentifier : nil }
    }

    deinit { stop() }

    static func fields(_ line: Data) -> [String: Any]? { try? JSONSerialization.jsonObject(with: line) as? [String: Any] }

    func say(_ fields: [String: Any]) throws { try input.withLock { try $0.write(contentsOf: Data((Tools.json(fields) + "\n").utf8)) } }

    func stop() {
        running.withLock { pid in
            if let pid { kill(pid, SIGTERM) }
            pid = nil
        }
    }

    func waitForEnd(until limit: DispatchTime) { if ended.wait(timeout: limit) == .success { ended.signal() } }
}
