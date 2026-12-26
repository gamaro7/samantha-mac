import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
protocol Player {
    func prepare(_ setup: String?) async throws
    func heard() async -> [String]
    func end()
}

extension EndToEnd.Fixture: Player {
    func prepare(_ setup: String?) async throws {
        try await front()
        await tell("clear")
        if let setup, !(await tell(setup, within: .seconds(90))) { throw BenchError("The page wasn't ready: \(setup)") }
    }

    func heard() async -> [String] { news() }
}

@MainActor
struct Spotify: Player {
    private let app: NSRunningApplication
    private var root: AXElement { .app(app.processIdentifier) }
    private var title: String { root.element(kAXMainWindowAttribute)?.label ?? "" }
    private var isPlaying: Bool { !title.isEmpty && !title.hasPrefix("Spotify") }

    init() async throws {
        guard let place = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") else { throw BenchError("Spotify isn't installed") }
        app = try await NSWorkspace.shared.openApplication(at: place, configuration: .init())
        await Computer.wake(app.processIdentifier)
        guard await wait(20, { !title.isEmpty }) else { throw BenchError("Spotify has no window") }
    }

    func prepare(_ setup: String?) async throws {
        app.activate()
        guard await play(setup == "play"), await wait(5, { NSWorkspace.shared.frontmostApplication == app }) else { throw BenchError("Spotify wasn't ready") }
    }

    func heard() async -> [String] {
        _ = await wait(4) { isPlaying }
        return [isPlaying ? "playing \(title)" : "paused"]
    }

    func end() { Task { await play(false) } }

    @discardableResult
    private func play(_ wanted: Bool) async -> Bool {
        if isPlaying == wanted { return true }
        root.firstDescendant { $0.role == kAXButtonRole && $0.label == (wanted ? "Play" : "Pause") }?.perform(kAXPressAction)
        return await wait(6) { isPlaying == wanted }
    }

    private func wait(_ seconds: Int, _ isTrue: () -> Bool) async -> Bool {
        for _ in 0..<seconds * 10 where !isTrue() { try? await Task.sleep(for: .milliseconds(100)) }
        return isTrue()
    }
}

@MainActor
final class Browsers: Player {
    private var browser: TestBrowser?, tabs = 0
    private let site: TestSite

    init() async throws { site = try await TestSite() }

    func prepare(_ setup: String?) async throws {
        try await browser?.close()
        browser = nil
        let parts = (setup ?? "Safari").split(separator: /\ (?=\/|https:)/).map(String.init), opened = try await TestBrowser(parts[0])
        func leave(_ why: String) async throws -> Never {
            try await opened.close()
            throw BenchError(why)
        }
        guard opened.isAlone else { try await leave("your own \(opened.name) is open") }
        if let page = parts.dropFirst().first, let link = URL(string: page.hasPrefix("/") ? site.address + page : page) {
            try opened.show(link)
            await Computer.wake(opened.app.processIdentifier)
            for _ in 0..<100 where opened.page != link.absoluteString { try await Task.sleep(for: .milliseconds(100)) }
            guard opened.page == link.absoluteString else { try await leave("\(page) didn't open") }
        }
        (browser, tabs) = (opened, opened.tabs)
    }

    func heard() async -> [String] {
        guard let browser else { return [] }
        let place = browser.title?.split(separator: " ").last.flatMap { Int($0) } ?? 0
        let found = ["new tabs \(browser.tabs - tabs)", "page \(browser.page ?? "none")", "at \(place)"]
        try? await browser.close()
        self.browser = nil
        return found
    }

    func end() { site.close() }
}
