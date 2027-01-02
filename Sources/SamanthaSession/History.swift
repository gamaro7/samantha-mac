import Foundation
import SamanthaCore

public struct Moment: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable { case you, overheard, reply = "her", did, failed, question }

    public var id = UUID()
    public let at: Date
    public let kind: Kind
    public let text: String
    public var detail: String?
    public var by: String?

    public init(_ kind: Kind, _ text: String, detail: String? = nil, by: String? = nil, at: Date = .now) {
        let isSaid = [.you, .overheard, .reply, .question].contains(kind)
        (self.kind, self.text, self.by, self.at) = (kind, Secret.kept(text, isSaid: isSaid), by, at)
        self.detail = detail.map { Secret.kept($0, isSaid: false) }
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            try values.decode(Kind.self, forKey: .kind), try values.decode(String.self, forKey: .text), detail: try values.decodeIfPresent(String.self, forKey: .detail),
            by: try values.decodeIfPresent(String.self, forKey: .by), at: try values.decode(Date.self, forKey: .at))
        id = try values.decode(UUID.self, forKey: .id)
    }
}

public actor History {
    public struct Day: Equatable, Identifiable, Sendable {
        public let date: Date
        public let moments: [Moment]
        public var id: Date { date }
        public init(date: Date, moments: [Moment]) { (self.date, self.moments) = (date, moments) }
    }

    private let folder: URL
    private let calendar: Calendar

    public init(folder: URL, calendar: Calendar = .current) { (self.folder, self.calendar) = (folder, calendar) }

    public func add(_ moment: Moment) throws { try add([OwnFile.encoder.encode(moment)], to: file(for: moment.at)) }

    private nonisolated func add(_ lines: [Data], to file: URL) throws {
        let manager = FileManager.default, path = file.path(percentEncoded: false)
        try OwnFile.makeFolder(folder)
        if !manager.fileExists(atPath: path) { manager.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: OwnFile.fileMode]) }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: lines.reduce(into: Data()) { $0 += $1 + Data("\n".utf8) })
    }

    package struct Line: Codable, Equatable, Sendable {
        private struct Stamp: Decodable { let at: Date }

        package let at: Date, text: String

        package init(_ text: String) throws { (at, self.text) = (try OwnFile.decoder.decode(Stamp.self, from: Data(text.utf8)).at, text) }
        package init(_ moment: Moment) throws { try self.init(String(decoding: OwnFile.encoder.encode(moment), as: UTF8.self)) }
        package init(from decoder: any Decoder) throws { try self.init(decoder.singleValueContainer().decode(String.self)) }

        package func encode(to encoder: any Encoder) throws {
            var value = encoder.singleValueContainer()
            try value.encode(text)
        }
    }

    package struct Archive: Codable, Equatable, Sendable {
        package var lines: [Line] = [], setAside: Set<Trouble.ID> = []

        package init(lines: [Line] = [], setAside: Set<Trouble.ID> = []) { (self.lines, self.setAside) = (lines, setAside) }
    }

    package nonisolated func archive() throws -> Archive {
        Archive(lines: try files().reversed().flatMap { file, _ in try Self.lines(of: file).compactMap { try? Line(String(decoding: $0, as: UTF8.self)) } }, setAside: aside)
    }

    package nonisolated func add(_ archive: Archive) throws {
        for lines in Dictionary(grouping: archive.lines, by: { calendar.startOfDay(for: $0.at) }).values { try add(lines.map { Data($0.text.utf8) }, to: file(for: lines[0].at)) }
        if !archive.setAside.isEmpty { try OwnFile.save(OwnFile.encoder.encode(archive.setAside), to: asideFile) }
    }

    public func days(matching search: String = "", limit: Int = .max) -> [Day] {
        let isFound = Self.matcher(search)
        var found: [Day] = []
        for (file, date) in files() where found.count < limit {
            let moments = read(file).reversed().filter(isFound)
            if !moments.isEmpty { found.append(Day(date: date, moments: moments)) }
        }
        return found
    }

    public func moments(in span: Range<Date>, matching search: String = "") -> [Moment] {
        let isFound = Self.matcher(search)
        return files().reversed()
            .filter { _, date in date < span.upperBound && calendar.date(byAdding: .day, value: 1, to: date).map { $0 > span.lowerBound } != false }
            .flatMap { file, _ in read(file).filter { span.contains($0.at) && isFound($0) } }
            .sorted { $0.at < $1.at }
    }

    public struct Place: Equatable, Sendable { fileprivate let day: String, unread: Int }

    public func latest(_ most: Int, of kinds: Set<Moment.Kind>, before place: Place? = nil) -> (moments: [Moment], earlier: Place?) {
        var found: [Moment] = []
        for (file, _) in files() {
            let day = file.lastPathComponent
            guard place.map({ day <= $0.day }) != false, var lines = (try? Self.lines(of: file))?[...] else { continue }
            if let place, day == place.day { lines = lines.prefix(place.unread) }
            while let line = lines.popLast() {
                guard let moment = try? OwnFile.decoder.decode(Moment.self, from: line), kinds.contains(moment.kind) else { continue }
                found.append(moment)
                if found.count == most { return (found.reversed(), Place(day: day, unread: lines.count)) }
            }
        }
        return (found.reversed(), nil)
    }

    public func last(_ kind: Moment.Kind, before time: Date) -> Date? {
        for (file, date) in files() where date < time {
            if let moment = read(file).last(where: { $0.kind == kind && $0.at < time }) { return moment.at }
        }
        return nil
    }

    private static func matcher(_ search: String) -> (Moment) -> Bool {
        let words = fold(search).split(whereSeparator: \.isWhitespace)
        return { moment in
            let text = fold("\(moment.text) \(moment.detail ?? "") \(moment.by ?? "")")
            return words.allSatisfy { text.contains($0) }
        }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacing("\u{2019}", with: "'")
    }

    public struct Trouble: Equatable, Identifiable, Sendable {
        public let id: Moment.ID
        public let at: Date
        public let said: String
        public let step: String
        public let problem: String

        public init(id: Moment.ID = UUID(), at: Date, said: String, step: String, problem: String) {
            (self.id, self.at, self.said, self.step, self.problem) = (id, at, said, step, problem)
        }
    }

    public func troubles(in span: Range<Date>, limit: Int = 20) -> [Trouble] {
        let aside = aside
        return failures(in: span).filter { !aside.contains($0.id) }.suffix(limit).reversed()
    }

    public func setAside(_ trouble: Trouble.ID?, in span: Range<Date>) {
        let aside = aside
        OwnFile.write(failures(in: span).map(\.id).filter { trouble == nil || $0 == trouble || aside.contains($0) }, to: asideFile)
    }

    private nonisolated var asideFile: URL { folder.appending(path: "SetAside.json") }
    private nonisolated var aside: Set<Trouble.ID> { OwnFile.read(Set<Trouble.ID>.self, from: asideFile) ?? [] }

    private func failures(in span: Range<Date>) -> [Trouble] {
        var said = "", found: [Trouble] = []
        for moment in moments(in: span) {
            switch moment.kind {
            case .you: said = moment.text
            case .failed where !said.isEmpty: found.append(Trouble(id: moment.id, at: moment.at, said: said, step: moment.text, problem: moment.detail ?? ""))
            default: break
            }
        }
        return found
    }

    public func keep(days: Int, now: Date = .now) {
        let oldest = Self.oldest(keeping: days, now, calendar)
        for (file, date) in files() where date < oldest { try? FileManager.default.removeItem(at: file) }
    }

    package static func oldest(keeping days: Int, _ now: Date = .now, _ calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: now)) ?? .distantPast
    }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) { try FileManager.default.removeItem(at: folder) }
    }

    private nonisolated func file(for date: Date) -> URL {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return folder.appending(path: String(format: "%04d-%02d-%02d.jsonl", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0))
    }

    private nonisolated func files() -> [(URL, Date)] {
        let names = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return names.compactMap { file -> (URL, Date)? in
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "-").compactMap { Int($0) }
            guard file.pathExtension == "jsonl", parts.count == 3,
                let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
            else { return nil }
            return (file, date)
        }
        .sorted { $0.1 > $1.1 }
    }

    private func read(_ file: URL) -> [Moment] { ((try? Self.lines(of: file)) ?? []).compactMap { try? OwnFile.decoder.decode(Moment.self, from: Data($0)) } }

    private static func lines(of file: URL) throws -> [Data] { try Data(contentsOf: file).split(separator: UInt8(ascii: "\n")) }
}
