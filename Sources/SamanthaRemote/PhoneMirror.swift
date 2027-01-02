import SamanthaCore
import SamanthaSession

public struct PhoneMirror: Sendable {
    private var shown: PhoneMessage?
    private var asked = 0

    public init() {}

    public mutating func follow(_ status: Session.Status) -> (line: PhoneMessage?, question: (Question, number: Int)?) {
        let line = Self.line(status)
        defer { shown = line }
        var question: (Question, number: Int)?
        if let asking = status.question, status.questions != asked {
            asked = status.questions
            question = (asking, status.questions)
        }
        return (line == shown ? nil : line, question)
    }

    public static let conversation = Set(Moment.Kind.allCases.filter { speaker(of: $0) != nil })

    private static func speaker(of kind: Moment.Kind) -> String? {
        switch kind {
        case .you: "you"
        case .reply, .question: "her"
        case .did: "step"
        case .failed: "failed"
        case .overheard: nil
        }
    }

    public static func said(_ moment: Moment) -> PhoneMessage? {
        guard let name = speaker(of: moment.kind) else { return nil }
        var said = PhoneMessage(.said, text: moment.text, name: name, id: moment.id.uuidString)
        (said.at, said.detail) = (moment.at, [.question, .failed].contains(moment.kind) ? moment.detail : nil)
        return said
    }

    static func line(_ status: Session.Status) -> PhoneMessage {
        let (look, text): (String, String) =
            if status.isMuted { ("muted", "Muted") } else {
                switch status.state {
                case .asleep: ("paused", "Asleep")
                case .listening: ("listening", status.heard.text.isEmpty ? "Listening" : status.heard.settled.joined(separator: " "))
                case .thinking: ("thinking", "Thinking")
                case .acting: ("acting", status.doing.isEmpty ? "Working" : status.doing)
                case .speaking: ("speaking", status.saying)
                case .needsYou: ("needs", status.question?.text ?? "Needs you")
                case .paused: ("paused", "Paused")
                }
            }
        var line = PhoneMessage(.state, text: text, name: look)
        if !status.isMuted, status.state == .listening, !status.heard.changing.isEmpty { line.detail = status.heard.changing.joined(separator: " ") }
        return line
    }
}
