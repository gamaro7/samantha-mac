import Foundation
import Testing
@testable import SamanthaBrain

final class SoftProgram: Sendable {
    let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-program-\(UUID().uuidString)", directoryHint: .isDirectory), file: URL

    init(_ name: String, _ script: String, answering files: [String: String]) throws {
        file = folder.appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in files.merging([name: script], uniquingKeysWith: { $1 }) { try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8) }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        try startOnceAsMacOSChecksNewPrograms()
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func startOnceAsMacOSChecksNewPrograms() throws {
        let first = Process()
        (first.executableURL, first.arguments, first.standardOutput) = (file, ["--version"], FileHandle.nullDevice)
        try first.run()
        first.waitUntilExit()
    }

    func text(_ name: String) -> String { (try? String(contentsOf: folder.appending(path: name), encoding: .utf8)) ?? "" }
    var starts: Int { text("arguments").split(separator: "\n").count }
    var heard: [[String: Any]] { text("heard").split(separator: "\n").compactMap { Child.fields(Data($0.utf8)) } }

    func started(_ count: Int) async throws {
        for _ in 0..<500 where starts < count { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(starts == count)
    }
}
