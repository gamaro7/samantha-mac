import Foundation
import Synchronization

final class Child: Sendable {
    let chunks: AsyncStream<Data>
    private let input: Mutex<FileHandle>, output: Mutex<FileHandle>, running = Mutex<pid_t?>(nil)

    init(_ program: URL, _ arguments: [String], adding variables: [String: String] = [:]) throws {
        signal(SIGPIPE, SIG_IGN)
        let process = Process(), toChild = Pipe(), fromChild = Pipe(), folder = URL.temporaryDirectory.appending(path: "samantha-empty", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        (process.executableURL, process.arguments, process.currentDirectoryURL) = (program, arguments, folder)
        var environment = ProcessInfo.processInfo.environment.merging(variables) { $1 }
        environment["PATH"] = [program.deletingLastPathComponent().path, environment["PATH"], "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"].compactMap(\.self).joined(separator: ":")
        process.environment = environment
        (process.standardInput, process.standardOutput, process.standardError) = (toChild, fromChild, FileHandle.nullDevice)
        let (chunks, feed) = AsyncStream.makeStream(of: Data.self)
        fromChild.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            feed.yield(chunk)
            guard chunk.isEmpty else { return }
            handle.readabilityHandler = nil
            feed.finish()
        }
        self.chunks = chunks
        input = Mutex(toChild.fileHandleForWriting)
        output = Mutex(fromChild.fileHandleForReading)
        process.terminationHandler = { [weak self] _ in self?.running.withLock { $0 = nil } }
        try process.run()
        running.withLock { $0 = process.isRunning ? process.processIdentifier : nil }
    }

    deinit { stop() }

    func write(_ data: Data) throws { try input.withLock { try $0.write(contentsOf: data) } }

    func stop() {
        running.withLock { pid in
            if let pid { kill(pid, SIGTERM) }
            pid = nil
        }
    }
}
