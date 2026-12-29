import SamanthaBrain
import SamanthaRemote

enum ModelChoice: Hashable {
    case automatic, cloud(CloudModel), own(String)

    var name: String {
        switch self {
        case .automatic: "Automatic"
        case .cloud(let model): model.name
        case .own(let name): name
        }
    }

    var isOwn: Bool { if case .own = self { true } else { false } }
    var cloud: CloudModel? { if case .cloud(let model) = self { model } else { nil } }

    func about(_ connection: Connection) -> String? {
        switch self {
        case .automatic: connection.provider.usual
        case .cloud: "Does everything you ask"
        case .own: LocalModel.isSmall(connection.local?.billions) ? "Found on your server, \(LocalModel.strengths)" : "Found on your server"
        }
    }

    @MainActor func refused(_ error: any Error) -> String {
        switch (self, error) {
        case (.cloud, LocalTrial.Problem.toolsIgnored): "\(name) didn’t use Samantha’s tools, so it can’t act on the Mac."
        case (.cloud, LocalTrial.Problem.misread): "\(name) misread the test screenshot, so it can’t be trusted to see the screen."
        case (_, BrainError.planLimit(let plan)): "Your \(plan.rawValue) plan’s limit is reached for now, so \(name) couldn’t be tried."
        case (_, BrainError.limitReached): "Your key’s limit is reached for now, so \(name) couldn’t be tried."
        case (_, BrainError.noCredit): "Your account has no credit, so \(name) couldn’t be tried."
        default: AISettings.describe(error)
        }
    }
}

extension PhoneSetting {
    @MainActor static func model(_ ai: AISettings) -> Self? {
        guard let connection = ai.connection else { return nil }
        guard let chosen = ai.model else { return Self(.ai, "Model", note: "Its only one that reads pictures", .info, value: "DeepSeek Flash") }
        let note = ai.modelProblem ?? ai.trying.map { "Trying \($0.name)" } ?? chosen.about(connection)
        return Self(.ai, "Model", note: note, .choice, value: chosen.name, options: ai.models.map(\.name)).with(\.isProblem, ai.modelProblem == nil ? nil : true)
    }
}
