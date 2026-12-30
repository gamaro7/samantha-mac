import Foundation
import SamanthaCore

extension SimulatedMac {
    public struct Panel: Sendable {
        public enum Way: Sendable { case press, click, double }

        public struct Button: Sendable {
            let label: String, role: String, ways: Set<Way>, line: String?, goal: String, delay: Duration, copies: Bool

            public init(_ label: String, role: String = "button", takes ways: Set<Way>, turns line: String? = nil, to goal: String = "", after delay: Duration = .zero, copies: Bool = false) {
                (self.label, self.role, self.ways, self.line, self.goal, self.delay, self.copies) = (label, role, ways, line, goal, delay, copies)
            }
        }

        private struct Line: Sendable {
            let label: String, start: String
            var turns: [(value: String, at: ContinuousClock.Instant)] = []
            var value: String { turns.last { $0.at <= .now }?.value ?? start }
        }

        let app: String
        private let buttons: [Button]
        private var lines: [Line], field: (label: String, text: String)?
        public private(set) var worked: [String] = []
        var copies: Int { worked.count { done in buttons.contains { $0.label == done && $0.copies } } }

        public init(_ app: String, showing lines: KeyValuePairs<String, String>, field: String? = nil, _ buttons: [Button]) {
            (self.app, self.buttons, self.lines) = (app, buttons, lines.map { Line(label: $0.key, start: $0.value) })
            self.field = field.map { ($0, "") }
        }

        public var typed: String { field?.text ?? "" }
        public func shows(_ label: String) -> String? { lines.first { $0.label == label }.map { $0.turns.last?.value ?? $0.start } }

        var items: [Item] {
            lines.map { ("text", $0.label, $0.value, .plain, true) } + (field.map { [("text field", $0.label, $0.text, .box, true)] } ?? [])
                + buttons.indices.map { (buttons[$0].role, buttons[$0].label, nil, .knob($0), true) }
        }

        mutating func type(_ text: String, replacing: Bool) { field = field.map { ($0.label, replacing ? text : $0.text + text) } }

        mutating func use(_ place: Int, by way: Way) {
            let button = buttons[place]
            guard button.ways.contains(way) else { return }
            worked.append(button.label)
            guard let line = lines.firstIndex(where: { $0.label == button.line }) else { return }
            let last = lines[line].turns.last?.value ?? lines[line].start
            lines[line].turns.append((last == button.goal ? lines[line].start : button.goal, .now + button.delay))
        }
    }
}
