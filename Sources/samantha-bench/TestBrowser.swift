import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
struct TestBrowser {
    let name: String, app: NSRunningApplication, isAlone: Bool
    private let profile: BrowserProfile?, ours: AXElement?

    init(_ name: String, isBeside: Bool = false) async throws {
        let old = Self.running(name)
        if name != "Safari", !isBeside, !old.isEmpty { throw BenchError("your own is open, and pages would open there") }
        let profile = try BrowserProfile(for: name)
        try profile.open(nil, isBeside && !old.isEmpty ? ["--window-position=0,0", "--window-size=2000,1400"] : [])
        var opened: NSRunningApplication?
        for _ in 0..<100 where opened == nil {
            try await Task.sleep(for: .milliseconds(100))
            opened = Self.running(name).first { !old.contains($0) } ?? (name == "Safari" ? Self.running(name).first : nil)
        }
        guard let app = opened else { throw BenchError("it didn't open") }
        for _ in 0..<100 where NSWorkspace.shared.frontmostApplication != app {
            app.activate()
            try await Task.sleep(for: .milliseconds(50))
        }
        for _ in 0..<100 where Self.window(of: app) == nil { try await Task.sleep(for: .milliseconds(100)) }
        if name == "Safari" {
            try await Task.sleep(for: .seconds(2))
            Keys.press(KeyCombo([.cmd], "n"), to: app.processIdentifier)
            try await Task.sleep(for: .milliseconds(900))
        }
        (self.name, self.app, self.profile, isAlone) = (name, app, profile, old.isEmpty)
        ours = name == "Safari" ? Self.window(of: app) : nil
    }

    init(_ name: String, inWindowOf link: String) async throws {
        let old = Self.running(name)
        guard let app = old.first, old.count == 1 else { throw BenchError("\(old.count) are open, not one") }
        try AppProbe.shell("/usr/bin/open", "-na", "/Applications/\(name).app", "--args", "--new-window", link)
        (self.name, self.app, profile, isAlone) = (name, app, nil, false)
        var window: AXElement?
        for _ in 0..<100 where window == nil {
            try await Task.sleep(for: .milliseconds(100))
            window = Self.window(of: app).flatMap { Self.page(of: $0) == link ? $0 : nil }
        }
        guard let window else { throw BenchError("no new window opened") }
        ours = window
    }

    var isInOurs: Bool { ours.map { $0 == Self.window(of: app) } ?? true }
    var tabs: Int { max(Self.window(of: app)?.outsidePages.count { $0.subrole == "AXTabButton" } ?? 0, 1) }
    var looseTabs: Int { Self.window(of: app).map(Self.loose) ?? 0 }
    var page: String? { Self.window(of: app).flatMap(Self.page) }

    func show(_ link: URL) throws { try profile?.open(link.absoluteString) }

    var title: String? { Self.window(of: app)?.outsidePages.first { $0.role == "AXWebArea" }?.label }
    func isShowing(_ words: String) -> Bool { text(with: words) != nil }

    func text(with words: String) -> String? {
        Self.window(of: app)?.firstDescendant { $0.role == kAXStaticTextRole && ($0.value(kAXValueAttribute) as? String)?.contains(words) == true }?.value(kAXValueAttribute) as? String
    }

    func press(_ combo: KeyCombo) async throws {
        guard NSWorkspace.shared.frontmostApplication == app else { throw BenchError("it isn't in front") }
        Keys.press(combo, to: app.processIdentifier)
        try await Task.sleep(for: .milliseconds(900))
    }

    func closeWindow() async throws -> Bool {
        let windows = AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute)
        guard isAlone, windows.allSatisfy({ name != "Safari" || $0 == ours || Self.loose($0) <= 1 }) else { return false }
        for _ in windows { try await press(KeyCombo([.cmd, .shift], "w")) }
        return AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute).isEmpty
    }

    func close() async throws {
        while let ours, Self.window(of: app) == ours { try await press(KeyCombo([.cmd], "w")) }
        guard let profile else { return }
        if name != "Safari" || isAlone { app.terminate() }
        for _ in 0..<50 where !app.isTerminated && (name != "Safari" || isAlone) { try await Task.sleep(for: .milliseconds(100)) }
        if name != "Safari", !app.isTerminated { app.forceTerminate() }
        profile.remove()
    }

    private static func page(of window: AXElement) -> String? { window.outsidePages.first { $0.role == "AXWebArea" }?.value(kAXURLAttribute).map { "\($0)" } }

    private static func loose(_ window: AXElement) -> Int { window.outsidePages.count { $0.subrole == "AXTabButton" && ($0.frame?.width ?? 0) > 60 } }

    func moveWindow(by distance: Double, after time: Duration = .zero) async throws {
        try await Task.sleep(for: time)
        guard isInOurs, let window = Self.window(of: app), var place = window.frame?.origin else { throw BenchError("another window is in front") }
        place.y += distance
        guard let value = AXValueCreate(.cgPoint, &place), window.set(kAXPositionAttribute, value) == .success else { throw BenchError("its window doesn't move") }
    }

    private static func window(of app: NSRunningApplication) -> AXElement? {
        AXElement.app(app.processIdentifier).windowInFront
    }

    private static func running(_ name: String) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.localizedName == name && $0.activationPolicy == .regular }
    }
}
