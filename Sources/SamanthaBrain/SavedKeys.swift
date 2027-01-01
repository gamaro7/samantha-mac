import Foundation
import SamanthaCore

public struct SavedKeys {
    private let sealer: Sealer
    package let settings: UserDefaults, chatGPT: ChatGPTPlan, folder: URL

    public init(settings: UserDefaults, folder: URL) { self.init(settings: settings, folder: folder, sealer: Sealer(folder: folder)) }

    package init(settings: UserDefaults, folder: URL, sealer: Sealer) {
        (self.settings, self.sealer, self.folder) = (settings, sealer, folder)
        chatGPT = ChatGPTPlan(store: .sealed(in: folder.appending(path: "ChatGPT plan"), by: sealer))
    }

    public func key(for connection: Connection) -> String? {
        settings.data(forKey: connection.keyAccount).flatMap { sealer.open($0, for: connection.keyAccount) }.flatMap { String(data: $0, encoding: .utf8) }
    }

    public func brain(for connection: Connection) -> any Brain {
        connection.brain(key: key(for: connection), chatGPT: chatGPT, program: connection.provider.program(in: folder))
    }

    package func automatic(for connection: Connection) -> Lineup? { connection.lineup ?? (connection.provider == .chatGPT ? chatGPT.lineup : nil) ?? connection.provider.start }

    nonisolated(nonsending) package func offered(for connection: Connection) async throws -> Offered {
        try await connection.offered(key: key(for: connection), chatGPT: chatGPT, program: connection.provider.program(in: folder))
    }

    public func save(_ key: String, for connection: Connection) throws { settings.set(try sealed(key, for: connection), forKey: connection.keyAccount) }

    package func sealed(_ key: String, for connection: Connection) throws -> Data { try sealer.seal(Data(key.utf8), for: connection.keyAccount) }

    public func forget(_ connection: Connection) {
        settings.removeObject(forKey: connection.keyAccount)
        if connection.provider == .grokPlan { GrokBuild.forget(in: folder) }
    }
}
