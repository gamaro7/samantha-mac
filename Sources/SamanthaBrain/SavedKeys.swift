import Foundation
import SamanthaCore

public struct SavedKeys {
    private let settings: UserDefaults, sealer: Sealer
    package let chatGPT: ChatGPTPlan

    public init(settings: UserDefaults, folder: URL) { self.init(settings: settings, folder: folder, sealer: Sealer(folder: folder)) }

    package init(settings: UserDefaults, folder: URL, sealer: Sealer) {
        (self.settings, self.sealer) = (settings, sealer)
        chatGPT = ChatGPTPlan(store: .sealed(in: folder.appending(path: "ChatGPT plan"), by: sealer))
    }

    public func key(for connection: Connection) -> String? {
        settings.data(forKey: connection.keyAccount).flatMap { sealer.open($0, for: connection.keyAccount) }.flatMap { String(data: $0, encoding: .utf8) }
    }

    public func brain(for connection: Connection) -> any Brain {
        connection.brain(key: key(for: connection), chatGPT: chatGPT, claudeCode: connection.provider == .claudePlan ? ClaudeCode.find() : nil)
    }

    nonisolated(nonsending) package func models(for connection: Connection) async throws -> [CloudModel] {
        try await connection.models(key: key(for: connection), chatGPT: chatGPT, claudeCode: connection.provider == .claudePlan ? ClaudeCode.find() : nil)
    }

    public func save(_ key: String, for connection: Connection) throws {
        settings.set(try sealer.seal(Data(key.utf8), for: connection.keyAccount), forKey: connection.keyAccount)
    }

    public func forget(_ connection: Connection) { settings.removeObject(forKey: connection.keyAccount) }
}
