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
        case local, claude, claudePlan, deepSeek, openAI, chatGPT = "chatGPTPlan", venice

        public static let cloud: [[Provider]] = [[.claude, .claudePlan], [.deepSeek], [.openAI, .chatGPT], [.venice]]
        public static let rows = [[.local]] + cloud

        public var plan: Plan? {
            switch self {
            case .claudePlan: .claude
            case .chatGPT: .chatGPT
            case .local, .claude, .deepSeek, .openAI, .venice: nil
            }
        }

        public var usual: String? {
            switch self {
            case .claude, .claudePlan: "\(ClaudeBrain.name(of: ClaudeBrain.haiku)), and \(ClaudeBrain.name(of: ClaudeBrain.sonnet)) when thinking"
            case .openAI, .chatGPT: "\(OpenAIBrain.models[0].name), and \(OpenAIBrain.models[1].name) when thinking"
            case .venice: Venice.usual
            case .local, .deepSeek: nil
            }
        }

        package func automatic(in models: [CloudModel]) -> CloudModel? { self == .venice ? Venice.automatic(in: models) : nil }
    }

    public let provider: Provider
    private let asked: String?
    public var local: LocalModel?, model: CloudModel?

    private enum CodingKeys: String, CodingKey { case provider, asked = "level", local, model }
    private enum OldKeys: String, CodingKey { case isSmart }

    public init(_ provider: Provider, level: String? = nil, local: LocalModel? = nil, model: CloudModel? = nil) {
        (self.provider, asked, self.local, self.model) = (provider, level, provider == .local ? local : nil, provider.usual == nil ? nil : model)
    }

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self), old = try decoder.container(keyedBy: OldKeys.self)
        let wasSmart = try old.decodeIfPresent(Bool.self, forKey: .isSmart) == true
        self.init(
            try saved.decode(Provider.self, forKey: .provider), level: try saved.decodeIfPresent(String.self, forKey: .asked) ?? (wasSmart ? "low" : nil),
            local: try saved.decodeIfPresent(LocalModel.self, forKey: .local), model: try saved.decodeIfPresent(CloudModel.self, forKey: .model))
    }

    public var levels: [String] {
        if let model { return model.levels }
        return switch provider {
        case .claude, .claudePlan: ClaudeBrain.levels
        case .deepSeek: CompatibleBrain.Server.deepSeek.levels
        case .openAI, .chatGPT: OpenAIBrain.levels
        case .venice: Venice.usualLevels
        case .local: local?.levels ?? []
        }
    }

    public var alwaysThinks: Bool { model?.alwaysThinks == true }
    public var chosen: String? { asked.flatMap { levels.contains($0) ? $0 : nil } }
    public var level: String? { chosen ?? (alwaysThinks ? levels.first : nil) }

    public var keyAccount: String {
        switch provider {
        case .claude: "claude-api-key"
        case .claudePlan: "claude-plan"
        case .deepSeek: "deepseek-api-key"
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
        case .openAI, .chatGPT: OpenAIBrain.base
        case .venice: Venice.base
        case .local: (local ?? LocalModel(name: "")).server
        }
    }

    package func models(key: String?, chatGPT: ChatGPTPlan? = nil, claudeCode: URL? = nil) async throws -> [CloudModel] {
        switch provider {
        case .claude: try await ClaudeBrain(key: key).models()
        case .claudePlan: try await ClaudeCode.models(of: claudeCode)
        case .openAI: try await OpenAIBrain(access: .key(key)).models()
        case .chatGPT: try await chatGPT?.cloudModels() ?? []
        case .venice: try await Venice.models(key: key)
        case .deepSeek, .local: []
        }
    }

    package func brain(key: String?, chatGPT: ChatGPTPlan? = nil, claudeCode: URL? = nil, temperature: Double? = nil) -> any Brain {
        switch provider {
        case .claude: ClaudeBrain(level: level, model: model, key: key)
        case .claudePlan: ClaudeCodeBrain(level: level, model: model, program: claudeCode)
        case .deepSeek: CompatibleBrain(.deepSeek, level: level, key: key, temperature: temperature)
        case .openAI: OpenAIBrain(level: level, model: model, access: .key(key))
        case .chatGPT: chatGPT?.brain(level: level, model: model) ?? NoAI()
        case .venice: CompatibleBrain(.venice(model), level: level, key: key, temperature: temperature)
        case .local: local.map { CompatibleBrain(.local($0), level: level, key: nil) } ?? NoAI()
        }
    }
}
