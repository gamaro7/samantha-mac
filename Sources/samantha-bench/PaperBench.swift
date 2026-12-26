import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
enum PaperBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        let folder = URL.temporaryDirectory.appending(path: "samantha-papers-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let text = folder.appending(path: "Harbour.txt"), scan = folder.appending(path: "Scan.pdf"), printed = folder.appending(path: "Printed.pdf")
        try TestPaper.drawn.joined(separator: "\n").write(to: text, atomically: true, encoding: .utf8)
        try TestPaper.pdf(to: scan, isScanned: true)
        try TestPaper.pdf(to: printed, isScanned: false)
        for (app, file) in [("TextEdit", text), ("Preview", printed), ("Preview", scan)] {
            do {
                try AppProbe.shell("/usr/bin/open", "-a", app, file.path)
                try await Task.sleep(for: .seconds(2))
                guard let front = NSWorkspace.shared.frontmostApplication, front.localizedName == app else { throw BenchError("it isn't in front") }
                let ours = AXElement.app(front.processIdentifier).element(kAXFocusedWindowAttribute)
                guard ours?.label.contains(file.deletingPathExtension().lastPathComponent) == true else { throw BenchError("another window is in front") }
                try await check("\(app), \(file.lastPathComponent)", isDrawn: true, options)
                if AXElement.app(front.processIdentifier).element(kAXFocusedWindowAttribute) == ours { Keys.press(KeyCombo([.cmd], "w"), to: front.processIdentifier) }
            } catch { report(app, false, "\(error)") }
        }
    }

    static func check(_ name: String, isDrawn: Bool, _ options: Options) async throws {
        let computer = Computer(), start = ContinuousClock.now
        guard case .text(let text) = await computer.perform([.read(control: nil)], for: UserRequest("Read this")) else { throw BenchError("it isn't read") }
        let time = start.duration(to: .now).formatted(.units(allowed: [.seconds, .milliseconds])), lines = text.split(separator: "\n").map(String.init)
        defer { if options.string("show", "") == "all" { print(text) } }
        if isDrawn {
            let kept = lines.filter(TestPaper.drawn.contains), missing = TestPaper.drawn.filter { !lines.contains($0) }
            report("\(name), a page that is only a picture or plain lines", kept == TestPaper.drawn, "\(TestPaper.drawn.count - missing.count) of \(TestPaper.drawn.count) lines exactly, \(kept.count) in all, \(time). \(missing.prefix(2).joined(separator: " / ")) \(lines.first ?? "")")
        } else {
            let missing = TestPaper.expected.filter { !text.contains($0) }, extra = TestPaper.unexpected.filter(text.contains)
            report("\(name), a long page", missing.isEmpty && extra.isEmpty, "\(text.count) characters in \(time)\(missing.isEmpty ? "" : ", missing: " + missing.joined(separator: " / "))\(extra.isEmpty ? "" : ", should not be there: " + extra.joined())")
        }
    }
}
