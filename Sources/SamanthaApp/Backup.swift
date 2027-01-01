import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaRemote
import SamanthaSession

package struct Backup: Codable, Equatable, Sendable {
    var preferences: Data?, character: String?, characters: [Profile] = [], dailyLimit = 0
    var connection: Connection?, local: LocalModel?, cloud: [String: CloudModel] = [:], lineups: [String: Lineup] = [:], keys: [String: String]?
    var opensAtLogin = false
    package var history = History.Archive()
    var memories = Recall.Kept(), lessons: [Lesson] = [], goal: Goal?, schedule: [Entry] = []

    static let keyed = Connection.Provider.allCases.filter { $0 != .local && $0.plan == nil }

    package static func read(_ contents: Data) throws(BackupFile.Problem) -> Backup {
        guard let backup = try? OwnFile.decoder.decode(Backup.self, from: contents), backup.schedule.count <= Schedule.most, Set(backup.schedule.map(\.id)).count == backup.schedule.count,
            backup.preferences.map({ Preferences.read($0) != nil }) != false
        else { throw .damaged }
        return backup
    }

    package func written() throws -> Data { try OwnFile.encoder.encode(self) }

    var values: Preferences.Values {
        get { preferences.flatMap(Preferences.read) ?? Preferences.Values() }
        set { preferences = try? JSONEncoder().encode(newValue) }
    }

    var keyNames: [String] { Self.keyed.filter { keys?[$0.rawValue] != nil }.map(\.name) }
    var learned: Int { memories.notes.count + lessons.count }
    var reminders: Int { schedule.count { $0.errand == .remind } }
    var routines: Int { schedule.count - reminders }

    func days(_ calendar: Calendar = .current) -> Set<Date> { Set(history.lines.map { calendar.startOfDay(for: $0.at) }) }
}

extension Backup {
    package enum Freedom: Hashable, Sendable { case routines, sending(Sending), commands, remote, otherAI, fewerQuestions, moreApps }

    package struct Mac: Sendable {
        let backup: Backup, connected: Set<Connection.Provider>

        package init(backup: Backup = Backup(), connected: Set<Connection.Provider> = []) { (self.backup, self.connected) = (backup, connected) }
    }

    var activeRoutines: [Entry] { schedule.filter { $0.errand == .act && $0.isOn } }

    private func maySendAlready(_ entry: Entry) -> Bool { schedule.contains { ($0.errand, $0.text, $0.maySend) == (entry.errand, entry.text, entry.maySend) } }

    private var otherAI: LocalModel? { connection?.local.flatMap { $0.staysOnThisMac ? nil : $0 } }

    func freedoms(beyond mac: Backup) -> [Freedom] {
        let new = values, old = mac.values
        var all: [Freedom] = activeRoutines.isEmpty ? [] : [.routines]
        for entry in schedule where !mac.maySendAlready(entry) { if let sending = entry.maySend, !all.contains(.sending(sending)) { all.append(.sending(sending)) } }
        if new.rules.mayRunCommands, !old.rules.mayRunCommands { all.append(.commands) }
        if new.isRemoteOn, !old.isRemoteOn { all.append(.remote) }
        if let new = otherAI, mac.otherAI.map({ ($0.server, $0.isCloud) == (new.server, new.isCloud) }) != true { all.append(.otherAI) }
        if old.rules.asksEveryTime, !new.rules.asksEveryTime { all.append(.fewerQuestions) }
        if let only = old.rules.onlyApp, new.rules.onlyApp != only { all.append(.moreApps) }
        return all
    }

    package func fitted(to mac: Mac, allowing allowed: Set<Freedom> = [], at now: Date = .now, calendar: Calendar = .current) -> Backup {
        let refused = Set(freedoms(beyond: mac.backup)).subtracting(allowed), old = mac.backup.values
        var new = self, values = values
        if refused.contains(.commands) { values.rules.mayRunCommands = false }
        if refused.contains(.remote) { values.isRemoteOn = false }
        if refused.contains(.fewerQuestions) { values.rules.asksEveryTime = true }
        if refused.contains(.moreApps) { values.rules.onlyApp = old.rules.onlyApp }
        values.rules.neverSeen.formUnion(old.rules.neverSeen)
        new.values = values
        new.schedule = schedule.compactMap { entry in
            guard var entry = entry.brought(at: now, calendar: calendar) else { return nil }
            if entry.errand == .act, refused.contains(.routines) { entry.isOn = false }
            if let sending = entry.maySend, refused.contains(.sending(sending)), !mac.backup.maySendAlready(entry) { entry.maySend = nil }
            return entry
        }
        new.characters = characters.filter { (try? $0.validate()) != nil }
        let oldest = History.oldest(keeping: values.historyDays, now, calendar)
        new.history.lines.removeAll { $0.at < oldest }
        if let connection, !works(connection, on: mac) || refused.contains(.otherAI) { new.connection = nil }
        return new
    }

    private func works(_ connection: Connection, on mac: Mac) -> Bool {
        connection.provider == .local || keys?[connection.provider.rawValue] != nil || (keys == nil || connection.provider.plan != nil) && mac.connected.contains(connection.provider)
    }

    func leftOut(by fitted: Backup, calendar: Calendar = .current) -> [String] {
        let kept = Set(fitted.schedule.map(\.id)), missed = schedule.filter { !kept.contains($0.id) }.map(\.title)
        let usable = Set(fitted.characters.map(\.id)), unusable = characters.filter { !usable.contains($0.id) }.map(\.name)
        var all: [String] = []
        if fitted.days(calendar).count < days(calendar).count { all.append(Self.whyShorter(values.historyDays)) }
        if !missed.isEmpty { all.append(missed.count == 1 ? "\(missed[0]) is left out, as its time has passed." : "\(missed.formatted()) are left out, as their times have passed.") }
        if !unusable.isEmpty { all.append("\(unusable.formatted()) \(unusable.count == 1 ? "is" : "are") left out, as this version can’t use \(unusable.count == 1 ? "that character" : "those characters").") }
        return all
    }

    private static func whyShorter(_ days: Int) -> String {
        days == 0 ? "History is off in this backup, so its days are left out." : "History is kept for \(PhoneSetting.name(of: days, in: PhoneSetting.histories).lowercased()), so older days are left out."
    }
}

extension OwnData {
    static let settings = ["preferences", "profile", "dailyLimit", "connection", "local-model", "cloud-models", "lineups"] + Backup.keyed.map { Connection($0).keyAccount }

    package var changeover: Changeover { Changeover(folder: folder, stores: stores, keys: Self.settings) }

    package func gathered(into backup: Backup = Backup(), unreadable: (Problem) throws -> Void = { throw $0 }) throws -> Backup {
        func load<Value: Decodable>(_ type: Value.Type, _ file: URL) throws -> Value? {
            guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return nil }
            do { return try OwnFile.load(type, from: file) } catch {
                try unreadable(Problem("\(file.lastPathComponent) can’t be read, so it can’t go in a backup."))
                return nil
            }
        }
        var backup = backup
        backup.characters = ProfileStore.read(profiles)
        do { backup.history = try History(folder: history).archive() } catch { try unreadable(Problem("The history can’t be read, so it can’t go in a backup. \(error.explained)")) }
        backup.memories = try load(Recall.Kept.self, memories) ?? .init()
        backup.lessons = try load([Lesson].self, lessons) ?? []
        backup.goal = try load(Goal?.self, goal) ?? nil
        backup.schedule = try load([Entry].self, schedule) ?? []
        return backup
    }

    package func write(_ backup: Backup) throws {
        func save(_ value: some Encodable, _ file: URL) throws { try OwnFile.save(OwnFile.encoder.encode(value), to: file) }
        for profile in backup.characters { try ProfileStore.write(profile, in: profiles) }
        try History(folder: history).add(backup.history)
        if backup.memories != .init() { try save(backup.memories, memories) }
        if !backup.lessons.isEmpty { try save(backup.lessons, lessons) }
        if let goal = backup.goal { try save(goal, self.goal) }
        if !backup.schedule.isEmpty { try save(backup.schedule, schedule) }
    }
}

extension SavedKeys {
    func gathered(withKeys: Bool, opensAtLogin: Bool) -> Backup {
        func saved<Value: Decodable>(_ type: Value.Type, _ name: String) -> Value? { settings.data(forKey: name).flatMap { try? JSONDecoder().decode(type, from: $0) } }
        var backup = Backup(preferences: settings.data(forKey: "preferences"), character: settings.object(forKey: "profile") as? String, dailyLimit: settings.object(forKey: "dailyLimit") as? Int ?? 0, opensAtLogin: opensAtLogin)
        (backup.connection, backup.local, backup.cloud) = (saved(Connection.self, "connection"), saved(LocalModel.self, "local-model"), saved([String: CloudModel].self, "cloud-models") ?? [:])
        backup.lineups = saved([String: Lineup].self, "lineups") ?? [:]
        if withKeys { backup.keys = Backup.keyed.reduce(into: [:]) { $0[$1.rawValue] = key(for: Connection($1)) } }
        return backup
    }

    var connected: Set<Connection.Provider> {
        Set(Connection.Provider.allCases.filter { provider in
            switch provider {
            case .local: false
            case .chatGPT: chatGPT.isConnected
            case .claudePlan, .grokPlan: settings.data(forKey: Connection(provider).keyAccount) != nil
            case .claude, .deepSeek, .grok, .openAI, .venice: key(for: Connection(provider)) != nil
            }
        })
    }

    func stored(_ backup: Backup) throws -> [String: any Sendable] {
        var values: [String: any Sendable] = ["dailyLimit": backup.dailyLimit]
        (values["preferences"], values["profile"]) = (backup.preferences, backup.character)
        values["connection"] = try backup.connection.map { try JSONEncoder().encode($0) }
        values["local-model"] = try backup.local.map { try JSONEncoder().encode($0) }
        values["cloud-models"] = backup.cloud.isEmpty ? nil : try JSONEncoder().encode(backup.cloud)
        values["lineups"] = backup.lineups.isEmpty ? nil : try JSONEncoder().encode(backup.lineups)
        for connection in Backup.keyed.map({ Connection($0) }) {
            values[connection.keyAccount] = if let new = backup.keys { try new[connection.provider.rawValue].map { try sealed($0, for: connection) } } else { settings.data(forKey: connection.keyAccount) }
        }
        return values
    }
}
