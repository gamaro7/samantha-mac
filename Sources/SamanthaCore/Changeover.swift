import Foundation

package struct Changeover {
    package struct Note: Codable, Equatable, Sendable {
        package let id: UUID, backup: UUID, made: Date, at: Date
        package var isUndo = false
        package var connectAgain: String?, opensAtLogin: Bool?

        package init(backup: UUID, made: Date, at: Date = .now, connectAgain: String? = nil, opensAtLogin: Bool? = nil) {
            (id, self.backup, self.made, self.at, self.connectAgain, self.opensAtLogin) = (UUID(), backup, made, at, connectAgain, opensAtLogin)
        }

        var turned: Note {
            var new = self
            (new.isUndo, new.opensAtLogin) = (!isUndo, opensAtLogin.map(!))
            return new
        }
    }

    package static let daysKept = 7
    static let settingsName = "Settings.plist", noteName = "Note.json", incomingName = "Incoming", replacedName = "Replaced"
    private static let none = ".none"

    let folder: URL, stores: [String], keys: [String]
    private let files: FileManager

    package init(folder: URL, stores: [String], keys: [String], files: FileManager = .default) {
        (self.folder, self.stores, self.keys, self.files) = (folder, stores, keys, files)
    }

    private var incoming: URL { folder.appending(path: Self.incomingName, directoryHint: .isDirectory) }
    private var unfinished: URL { folder.appending(path: "\(Self.incomingName).part", directoryHint: .isDirectory) }
    private var replaced: URL { folder.appending(path: Self.replacedName, directoryHint: .isDirectory) }

    package func prepare(_ note: Note, settings values: [String: any Sendable], write: (URL) throws -> Void) throws {
        try drop()
        do {
            try OwnFile.makeFolder(unfinished)
            try write(unfinished)
            for store in stores where !exists(unfinished.appending(path: store)) { try mark(store, in: unfinished) }
            try save(values.filter { keys.contains($0.key) }, in: unfinished)
            try save(note, in: unfinished)
            guard sync_volume_np(unfinished.path, Int32(SYNC_VOLUME_FULLSYNC | SYNC_VOLUME_WAIT)) == 0 else { throw POSIXError(POSIXError.Code(rawValue: errno) ?? .EIO) }
            try files.moveItem(at: unfinished, to: incoming)
        } catch {
            try? remove(unfinished)
            throw error
        }
    }

    package func drop() throws {
        try remove(unfinished)
        try remove(incoming)
    }

    package var isWaiting: Bool { note(in: incoming) != nil }

    package func finish(_ settings: UserDefaults) throws -> Note? {
        try? remove(unfinished)
        for (place, note) in notes() where note.isUndo { try remove(place) }
        guard let note = note(in: incoming) else {
            try remove(incoming)
            return nil
        }
        let aside = replaced.appending(path: note.id.uuidString, directoryHint: .isDirectory)
        try OwnFile.makeFolder(aside)
        for store in stores { try change(store, aside) }
        try change(settings, aside)
        try files.moveItem(at: incoming.appending(path: Self.noteName), to: aside.appending(path: Self.noteName))
        try remove(incoming)
        if note.isUndo { try remove(aside) }
        return note
    }

    package func kept(now: Date = .now) -> [Note] { notes().map(\.note).filter { !$0.isUndo && Self.end(of: $0) > now }.sorted { $0.at > $1.at } }

    package static func end(of note: Note) -> Date { note.at.addingTimeInterval(86_400 * Double(daysKept)) }

    package func forgetOld(now: Date = .now) throws { for (place, note) in notes() where Self.end(of: note) <= now { try remove(place) } }

    package func forget(_ store: String) throws { for (place, _) in notes() { try remove(place.appending(path: store)) } }

    package func undo(_ note: Note) throws {
        try drop()
        try files.moveItem(at: replaced.appending(path: note.id.uuidString), to: incoming)
        try save(note.turned, in: incoming)
    }

    package func takeBack() throws {
        guard let note = note(in: incoming), note.isUndo else { return try drop() }
        try save(note.turned, in: incoming)
        try files.moveItem(at: incoming, to: replaced.appending(path: note.id.uuidString))
    }

    private func change(_ store: String, _ aside: URL) throws {
        let new = incoming.appending(path: store), current = folder.appending(path: store), old = aside.appending(path: store)
        let isEmpty = exists(incoming.appending(path: store + Self.none))
        guard isEmpty || exists(new) else { return }
        if !exists(old), !exists(aside.appending(path: store + Self.none)) {
            if exists(current) { try files.moveItem(at: current, to: old) } else { try mark(store, in: aside) }
        }
        if isEmpty { try remove(incoming.appending(path: store + Self.none)) } else { try files.moveItem(at: new, to: current) }
    }

    private func change(_ settings: UserDefaults, _ aside: URL) throws {
        let new = incoming.appending(path: Self.settingsName)
        guard exists(new) else { return }
        guard let values = try PropertyListSerialization.propertyList(from: Data(contentsOf: new), format: nil) as? [String: Any] else { throw CocoaError(.propertyListReadCorrupt) }
        if !exists(aside.appending(path: Self.settingsName)) {
            try save(keys.reduce(into: [:]) { $0[$1] = settings.object(forKey: $1) }, in: aside)
        }
        for key in keys { if let value = values[key] { settings.set(value, forKey: key) } else { settings.removeObject(forKey: key) } }
        settings.synchronize()
        try remove(new)
    }

    private func notes() -> [(place: URL, note: Note)] {
        ((try? files.contentsOfDirectory(at: replaced, includingPropertiesForKeys: nil)) ?? []).compactMap { place in note(in: place).map { (place, $0) } }
    }

    private func note(in place: URL) -> Note? { OwnFile.read(Note.self, from: place.appending(path: Self.noteName)) }

    private func save(_ note: Note, in place: URL) throws { try OwnFile.save(OwnFile.encoder.encode(note), to: place.appending(path: Self.noteName)) }

    private func save(_ values: [String: Any], in place: URL) throws {
        try OwnFile.save(PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0), to: place.appending(path: Self.settingsName))
    }

    private func mark(_ store: String, in place: URL) throws { try OwnFile.save(Data(), to: place.appending(path: store + Self.none)) }
    private func exists(_ place: URL) -> Bool { files.fileExists(atPath: place.path(percentEncoded: false)) }
    private func remove(_ place: URL) throws { if exists(place) { try files.removeItem(at: place) } }
}
