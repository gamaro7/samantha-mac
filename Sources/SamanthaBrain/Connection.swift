import Foundation

public struct LocalModel: Codable, Equatable, Sendable {
    public var server: URL
    public var name: String
    public var billions: Double?
    public var context: Int?
    public var levels: [String]?

    public init(server: URL = Self.ollama, name: String, billions: Double? = nil, context: Int? = nil, levels: [String]? = nil) {
        (self.server, self.name, self.billions, self.context, self.levels) = (server, name, billions, context, levels)
    }

    public static let ollama = URL(string: "http://localhost:11434/v1")!
    public static let baseline = 20.0
    public static let leastContext = 32_768
    static let on = "on"

    public static func isSmall(_ billions: Double?) -> Bool { billions.map { $0 < baseline } ?? false }

    public var isCloud: Bool { name.hasSuffix("cloud") }
    public var host: String { server.host() ?? "" }
    public var staysOnThisMac: Bool { !isCloud && ["localhost", "127.0.0.1", "::1"].contains(host) }
}

public struct Connection: Codable, Equatable, Sendable {
    public enum Provider: String, Codable, CaseIterable, Sendable {
        case local, claude, claudePlan, deepSeek, grok, grokPlan, openAI, chatGPT = "chatGPTPlan", venice

        public static let cloud: [[Provider]] = [[.claude, .claudePlan], [.deepSeek], [.grok, .grokPlan], [.openAI, .chatGPT], [.venice]]
        public static let rows = [[.local]] + cloud

        public var plan: Plan? {
            switch self {
            case .claudePlan: .claude
            case .chatGPT: .chatGPT
            case .grokPlan: .grok
            case .local, .claude, .deepSeek, .grok, .openAI, .venice: nil
            }
        }

        package var start: Lineup? {
            switch self {
            case .claude, .claudePlan: ClaudeBrain.start
            case .grok, .grokPlan: Grok.start
            case .openAI, .chatGPT: OpenAIBrain.start
            case .venice: Venice.start
            case .local, .deepSeek: nil
            }
        }

        package func program(in folder: URL, home: URL = .homeDirectory) -> PlanProgram? {
            let file: URL? = switch self {
            case .claudePlan: ClaudeCode.find(in: home)
            case .grokPlan: GrokBuild.find(in: home)
            case .local, .claude, .deepSeek, .grok, .openAI, .chatGPT, .venice: nil
            }
            return file.map { PlanProgram(file: $0, folder: folder) }
        }

        package func programState(in folder: URL) async -> PlanProgram.State? {
            let program = program(in: folder)
            return switch self {
            case .claudePlan: await ClaudeCode.state(of: program?.file)
            case .grokPlan: await GrokBuild.state(of: program)
            case .local, .claude, .deepSeek, .grok, .openAI, .chatGPT, .venice: nil
            }
        }

        func newest(_ kind: String, in models: [CloudModel]) -> CloudModel? { self == .venice ? Venice.automatic(in: models) : models.first { $0.kind == kind } }
    }

    public let provider: Provider
    private let asked: String?
    public var local: LocalModel?, model: CloudModel?, lineup: Lineup?

    private enum CodingKeys: String, CodingKey { case provider, asked = "level", local, model, lineup }
    private enum OldKeys: String, CodingKey { case isSmart }

    public init(_ provider: Provider, level: String? = nil, local: LocalModel? = nil, model: CloudModel? = nil, lineup: Lineup? = nil) {
        (self.provider, asked, self.local) = (provider, level, provider == .local ? local : nil)
        (self.model, self.lineup) = provider.start == nil ? (nil, nil) : (model, lineup)
    }

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self), old = try decoder.container(keyedBy: OldKeys.self)
        let wasSmart = try old.decodeIfPresent(Bool.self, forKey: .isSmart) == true
        self.init(
            try saved.decode(Provider.self, forKey: .provider), level: try saved.decodeIfPresent(String.self, forKey: .asked) ?? (wasSmart ? "low" : nil),
            local: try saved.decodeIfPresent(LocalModel.self, forKey: .local), model: try saved.decodeIfPresent(CloudModel.self, forKey: .model),
            lineup: try saved.decodeIfPresent(Lineup.self, forKey: .lineup))
    }

    package func thinking(_ level: String?) -> Connection { Connection(provider, level: level, local: local, model: model, lineup: lineup) }

    package var automatic: Lineup? { lineup ?? provider.start }
    private var used: Lineup? { model.map(Lineup.init) ?? automatic }

    public var levels: [String] {
        used?.thinking.levels ?? (provider == .deepSeek ? CompatibleBrain.Server.deepSeek.levels : local?.levels ?? [])
    }

    public var alwaysThinks: Bool { used?.quick.alwaysThinks == true }
    public var chosen: String? { asked.flatMap { levels.contains($0) ? $0 : nil } }
    public var level: String? { chosen ?? (alwaysThinks ? levels.first : nil) }

    public var keyAccount: String {
        switch provider {
        case .claude: "claude-api-key"
        case .claudePlan: "claude-plan"
        case .deepSeek: "deepseek-api-key"
        case .grok: "grok-api-key"
        case .grokPlan: "grok-plan"
        case .openAI: "openai-api-key"
        case .chatGPT: "chatgpt-plan"
        case .venice: "venice-api-key"
        case .local: "local-api-key"
        }
    }

    public var server: URL {
        switch provider {
        case .claude, .claudePlan: ClaudeBrain.endpoint
        case .deepSeek: CompatibleBrain.Server.deepSeek.base
        case .grok, .grokPlan: Grok.base
        case .openAI, .chatGPT: OpenAIBrain.base
        case .venice: Venice.base
        case .local: (local ?? LocalModel(name: "")).server
        }
    }

    package func offered(key: String?, chatGPT: ChatGPTPlan? = nil, program: PlanProgram? = nil) async throws -> Offered {
        switch provider {
        case .claude: try await ClaudeBrain(key: key).offered()
        case .claudePlan: ClaudeBrain.newest(try await ClaudeCode.models(of: program?.file) + (lineup?.all ?? []) + ClaudeBrain.start.all)
        case .grok: try await OpenAIBrain(access: .grok(key)).offered()
        case .grokPlan: Grok.newest(try await GrokBuild.models(of: program) + (lineup?.all ?? []) + Grok.start.all)
        case .openAI: try await OpenAIBrain(lineup: lineup, access: .key(key)).offered()
        case .chatGPT: try await chatGPT?.offered(knowing: lineup?.all ?? []) ?? Offered()
        case .venice: try await Venice.offered(key: key)
        case .deepSeek, .local: Offered()
        }
    }

    package func brain(key: String?, chatGPT: ChatGPTPlan? = nil, program: PlanProgram? = nil, temperature: Double? = nil) -> any Brain {
        switch provider {
        case .claude: ClaudeBrain(level: level, lineup: used ?? ClaudeBrain.start, key: key)
        case .claudePlan: ClaudeCodeBrain(level: level, lineup: used ?? ClaudeBrain.start, program: program?.file)
        case .grok: OpenAIBrain(level: level, lineup: used, access: .grok(key))
        case .grokPlan: GrokBuildBrain(level: level, lineup: used ?? Grok.start, program: program)
        case .deepSeek: CompatibleBrain(.deepSeek, level: level, key: key, temperature: temperature)
        case .openAI: OpenAIBrain(level: level, lineup: used, access: .key(key))
        case .chatGPT: chatGPT?.brain(level: level, lineup: model.map(Lineup.init) ?? lineup) ?? NoAI()
        case .venice: CompatibleBrain(.venice((used ?? Venice.start).quick), level: level, key: key, temperature: temperature)
        case .local: local.map { CompatibleBrain(.local($0), level: level, key: nil) } ?? NoAI()
        }
    }
}
