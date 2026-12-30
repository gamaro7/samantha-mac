import AppKit

@MainActor
final class Knobs: NSObject, NSApplicationDelegate {
    private enum Way: String { case press, click, double }

    private final class Knob: NSView {
        let label: String, ways: Set<Way>
        var used: (Way) -> Void = { _ in }

        init(_ label: String, takes ways: Set<Way>, in frame: NSRect) {
            (self.label, self.ways) = (label, ways)
            super.init(frame: frame)
        }
        required init?(coder: NSCoder) { nil }

        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .button }
        override func accessibilityLabel() -> String? { label }
        override func accessibilityPerformPress() -> Bool {
            used(.press)
            return true
        }
        override func mouseDown(with event: NSEvent) { used(event.clickCount == 2 ? .double : .click) }
        override func draw(_ dirtyRect: NSRect) {
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
            label.draw(at: NSPoint(x: 14, y: 12), withAttributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.white])
        }
    }

    private let log: FixtureLog
    private var window: NSWindow!

    init(log: FixtureLog) { self.log = log }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 420), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        (window.title, window.isReleasedWhenClosed) = ("Knobs", false)
        add("Start lamp", takes: [.click], turns: "Lamp", from: "off", to: "on")
        add("Harbour album", takes: [.double], turns: "Open album", from: "none", to: "Harbour")
        add("Warm up oven", takes: [.press, .click], turns: "Oven", from: "cold", to: "warm", after: 3)
        add("Raise blind", takes: [.press, .click], turns: "Blind", from: "down", to: "up")
        add("Ring bell", takes: [.press, .click])
        add("Water plants", takes: [], turns: "Plants", from: "dry", to: "watered")
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        log.note("ready")
    }

    private func add(_ label: String, takes ways: Set<Way>, turns line: String? = nil, from start: String = "", to goal: String = "", after seconds: Double = 0) {
        let content = window.contentView!, y = 20 + Double(content.subviews.count { $0 is Knob }) * 64
        let knob = Knob(label, takes: ways, in: NSRect(x: 20, y: y, width: 220, height: 44)), text = line.map { NSTextField(labelWithString: "\($0): \(start)") }
        if let text {
            text.frame = NSRect(x: 280, y: y + 12, width: 320, height: 20)
            content.addSubview(text)
        }
        knob.used = { [log] way in
            log.note("\(way) \(label)")
            guard ways.contains(way), let line else { return }
            Task {
                try await Task.sleep(for: .seconds(seconds))
                text?.stringValue = "\(line): \(goal)"
            }
        }
        content.addSubview(knob)
    }
}
