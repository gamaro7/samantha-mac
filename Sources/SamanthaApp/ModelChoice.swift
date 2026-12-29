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

    func inFull(_ connection: Connection) -> String { self == .automatic ? "\(name): \(about(connection) ?? "")" : name }

    @MainActor func refused(_ error: any Error) -> String {
        switch (self, error) {
        case (.cloud, LocalTrial.Problem.toolsIgnored): "\(name) didn’t use Samantha’s tools, so it can’t act on the Mac."
        case (.cloud, LocalTrial.Problem.misread): "\(name) misread the test screenshot, so it can’t be trusted to see the screen."
        case (.cloud, BrainError.keyRejected): "Your key can’t use \(name)."
        case (_, BrainError.planLimit(let plan)): "Your \(plan.rawValue) plan’s limit is reached for now, so \(name) couldn’t be tried."
        case (_, BrainError.limitReached): "Your key’s limit is reached for now, so \(name) couldn’t be tried."
        case (_, BrainError.noCredit): "Your account has no credit, so \(name) couldn’t be tried."
        default: AISettings.describe(error)
        }
    }
}

extension CloudModel.Mark {
    var meaning: String {
        switch self {
        case .isPrivate: "Your words and screen are used only for the answer, and never kept."
        case .isSealed: "Private, and the model runs in hardware sealed off from its server. Your words still pass through Venice on the way."
        case .isAnonymized: "The model’s provider gets your words and screen, without your Venice account, and may keep them."
        case .isUncensored: "Refuses less, but risky steps still ask you first."
        }
    }
}

struct MarkedModel: Identifiable {
    let choice: ModelChoice, marks: [CloudModel.Mark], about: String?, isChosen: Bool

    var id: String { choice.cloud?.id ?? choice.name }

    func matches(_ search: String) -> Bool {
        let words = ([choice.name, about ?? ""] + marks.map(\.rawValue)).joined(separator: " ")
        return search.split(separator: " ").allSatisfy { words.localizedStandardContains($0) }
    }

    @MainActor static func all(_ ai: AISettings, matching search: String = "") -> [MarkedModel] {
        guard ai.connection?.provider == .venice else { return [] }
        return ai.models.map { choice in
            let model = choice.cloud ?? ai.automatic
            return MarkedModel(choice: choice, marks: model?.marks ?? [], about: choice == .automatic ? model?.name ?? ai.connection?.provider.usual : nil, isChosen: choice == ai.model)
        }.filter { $0.matches(search) }
    }
}

extension PhoneSetting {
    static let searchModels = "Search names and labels", noModel = "No model has that name or label."

    @MainActor static func model(_ ai: AISettings) -> Self? {
        guard let connection = ai.connection else { return nil }
        guard let chosen = ai.model else { return Self(.ai, "Model", note: "Its only one that reads pictures", .info, value: "DeepSeek Flash") }
        let marked = MarkedModel.all(ai).first(where: \.isChosen), meanings = marked?.marks.map(\.meaning) ?? []
        let note = ai.modelProblem ?? ai.trying.map { "Trying \($0.name)" } ?? (meanings.isEmpty ? chosen.about(connection) : ((marked?.about.map { ["\($0)."] } ?? []) + meanings).joined(separator: " "))
        return Self(.ai, "Model", note: note, marked == nil ? .choice : .info, value: chosen.name, options: marked == nil ? ai.models.map(\.name) : nil)
            .with(\.isProblem, ai.modelProblem == nil ? nil : true).with(\.tags, marked.map { $0.marks.map(\.rawValue) })
    }
}
