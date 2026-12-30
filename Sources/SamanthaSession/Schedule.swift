import Foundation
import SamanthaCore

public struct Entry: Codable, Equatable, Identifiable, Sendable {
    public struct Run: Codable, Equatable, Sendable {
        public let at: Date
        public let went: Bool
        public let words: String
        public var note = ""

        public init(at: Date, went: Bool, _ words: String, note: String = "") { (self.at, self.went, self.words, self.note) = (at, went, words, note) }
    }

    public internal(set) var id: Int
    public var errand: Errand
    public var text: String
    public var name = ""
    public var timing: Timing
    public var said: String
    public var maySend: Sending?
    public var isOn = true
    public package(set) var runs: [Run] = []
    var handled: Date
    var later: Date?

    public init(id: Int = 0, _ errand: Errand, _ text: String, name: String = "", _ timing: Timing, said: String? = nil, maySend: Sending? = nil, from handled: Date = .now) {
        (self.id, self.errand, self.text, self.name, self.timing, self.said, self.maySend, self.handled) = (id, errand, text, name, timing, said ?? text, maySend, handled)
    }

    var kind: String { errand == .remind ? "reminder" : "routine" }
    public var title: String { name.isEmpty ? text : name }
    public var hasFailed: Bool { runs.first?.went == false }

    public func next(after now: Date, calendar: Calendar = .current) -> Date? {
        guard isOn else { return nil }
        return [later, timing.next(after: max(handled, now), calendar: calendar)].compactMap { $0 }.min()
    }

    func spoken(at now: Date, calendar: Calendar = .current) -> String? {
        guard let first = next(after: now, calendar: calendar) else { return nil }
        let title = title.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)), when = timing.spoken(first: first, at: now, calendar: calendar)
        return "\(errand == .act || title.count > Self.longestSpoken || title.contains(". ") ? "That’s set" : title), \(when)."
    }

    private static let longestSpoken = 60

    public func coming(_ most: Int = .max, after now: Date, before end: Date = .distantFuture, calendar: Calendar = .current) -> [Date] {
        guard isOn else { return [] }
        var all = [later].compactMap { $0 }.filter { $0 > now && $0 < end }, last = max(handled, now)
        while all.count < most, let next = timing.next(after: last, calendar: calendar), next < end {
            all.append(next)
            last = next
        }
        return all.sorted()
    }

    mutating func settle(at now: Date, until later: Date? = nil) { (handled, self.later) = (max(now, handled), later) }

    public func isOver(at now: Date, calendar: Calendar = .current) -> Bool {
        timing.repeats == .once && next(after: now, calendar: calendar) == nil && timing.next(after: now, calendar: calendar) == nil
    }

    package func brought(at now: Date, calendar: Calendar = .current) -> Entry? {
        var new = self
        (new.handled, new.later) = (now, later.flatMap { $0 > now ? $0 : nil })
        return isOn && new.isOver(at: now, calendar: calendar) ? nil : new
    }

    func due(at now: Date, _ calendar: Calendar) -> Date? {
        guard isOn else { return nil }
        if let later, later <= now { return later }
        guard let first = timing.next(after: handled, calendar: calendar), first <= now else { return nil }
        for days in [8, 32, 367] {
            guard var last = timing.next(after: max(handled, now.addingTimeInterval(-86_400 * Double(days))), calendar: calendar), last <= now else { continue }
            while let next = timing.next(after: last, calendar: calendar), next <= now { last = next }
            return last
        }
        return first
    }
}

public struct Due: Equatable, Sendable, Identifiable {
    public let entry: Entry, at: Date
    public var why = ""
    public var id: Int { entry.id }

    package init(entry: Entry, at: Date, why: String = "") { (self.entry, self.at, self.why) = (entry, at, why) }
}

public actor Schedule {
    public static let most = 50
    static let runsKept = 10, longest = 1_000
    private static let overKept = 7 * 86_400.0, near = 120.0

    public struct Change: Equatable, Sendable {
        public enum Kind: Sendable { case added, changed, deleted }
        public let kind: Kind, entry: Entry
        public var old: Entry?

        package init(kind: Kind, entry: Entry, old: Entry? = nil) { (self.kind, self.entry, self.old) = (kind, entry, old) }
    }

    public nonisolated let updates: AsyncStream<[Entry]>
    private let send: AsyncStream<[Entry]>.Continuation
    private let file: URL
    private let date: @Sendable () -> Date
    private let calendar: @Sendable () -> Calendar
    public private(set) var entries: [Entry] = []
    public private(set) var isDamaged = false
    private var seen: (from: Date, until: Date, zone: TimeZone, due: [Due])?

    public init(file: URL, date: @escaping @Sendable () -> Date = { .now }, calendar: @escaping @Sendable () -> Calendar = { .current }) {
        (self.file, self.date, self.calendar) = (file, date, calendar)
        (updates, send) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return }
        do { entries = try OwnFile.load([Entry].self, from: file) } catch { isDamaged = true }
        send.yield(entries)
    }

    static let full = Problem("The schedule holds \(most) entries, and it is full. One has to be deleted first.")
    static let damaged = Problem("The schedule’s file can’t be read, so nothing on it can change. The Schedule window can start a new one.")
    static let notSaved = Problem("The schedule couldn’t be saved, so nothing changed.")
    static func missing(_ id: Int) -> Problem { Problem("Nothing on the schedule has the number \(id). Get the schedule to see the numbers.") }
    static func twice(_ id: Int) -> Problem { Problem("The same thing is on the schedule already, as number \(id).") }

    public func entry(_ id: Int) throws(Problem) -> Entry {
        guard let entry = entries.first(where: { $0.id == id }) else { throw Self.missing(id) }
        return entry
    }

    @discardableResult
    public func add(_ errand: Errand, _ text: String, name: String = "", _ timing: Timing, said: String? = nil, maySend: Sending? = nil) throws(Problem) -> Entry {
        let text = Self.trimmed(text), id = Self.free(entries)
        guard entries.count < Self.most else { throw Self.full }
        if let same = same(errand, text, timing) { throw Self.twice(same.id) }
        let entry = Entry(id: id, errand, text, name: Self.trimmed(name), timing, said: said, maySend: maySend, from: date())
        try store(entries + [entry])
        return entry
    }

    func same(_ errand: Errand, _ text: String, _ timing: Timing) -> Entry? {
        let words = Self.trimmed(text).lowercased(), now = date(), calendar = calendar(), next = timing.next(after: now, calendar: calendar)
        return entries.first { entry in
            guard entry.errand == errand, entry.text.lowercased() == words, entry.timing.repeats == timing.repeats, entry.timing.days == timing.days else { return false }
            return entry.timing == timing || next.flatMap { next in entry.timing.next(after: now, calendar: calendar).map { abs($0.timeIntervalSince(next)) < Self.near } } == true
        }
    }

    func like(_ errand: Errand, _ text: String) -> [Entry] { entries.filter { $0.errand == errand && RequestKind.areAlike($0.text, text) } }

    @discardableResult
    public func change(_ id: Int, _ change: @Sendable (inout Entry) -> Void) throws(Problem) -> Entry {
        let old = try entry(id)
        var new = old
        change(&new)
        (new.text, new.name) = (Self.trimmed(new.text), Self.trimmed(new.name))
        if new.timing != old.timing || new.isOn && !old.isOn { (new.handled, new.later) = (date(), nil) }
        try replace(new)
        return new
    }

    @discardableResult
    public func delete(_ id: Int) throws(Problem) -> Entry {
        let old = try entry(id)
        try store(entries.filter { $0.id != id })
        return old
    }

    public func undo(_ changes: [Change]) throws(Problem) {
        var all = entries
        for change in changes.reversed() {
            if change.kind != .deleted { all.removeAll { $0.id == change.entry.id } }
            guard var old = change.old else { continue }
            if all.contains(where: { $0.id == old.id }) { old.id = Self.free(all) }
            all.append(old)
        }
        guard all.count <= Self.most else { throw Self.full }
        try store(all.sorted { $0.id < $1.id })
    }

    private static func free(_ entries: [Entry]) -> Int { (entries.map(\.id).max() ?? 0) + 1 }

    public func startOver() throws(Problem) {
        let kept = file.deletingPathExtension().appendingPathExtension("damaged.json")
        do {
            if FileManager.default.fileExists(atPath: kept.path(percentEncoded: false)) { try FileManager.default.removeItem(at: kept) }
            try FileManager.default.moveItem(at: file, to: kept)
        } catch { throw Problem("The old file couldn’t be moved away. \(error.localizedDescription)") }
        isDamaged = false
        send.yield(entries)
    }

    func due(at now: Date) -> [Due] {
        let calendar = calendar()
        if let seen, seen.from <= now, now < seen.until, seen.zone == calendar.timeZone { return seen.due }
        let isRight = takeBackTheFuture(now)
        let due = entries.compactMap { entry in entry.due(at: now, calendar).map { Due(entry: entry, at: $0) } }.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
        if isRight { seen = (now, entries.compactMap { $0.next(after: now, calendar: calendar) }.filter { $0 > now }.min() ?? .distantFuture, calendar.timeZone, due) }
        return due
    }

    private func takeBackTheFuture(_ now: Date) -> Bool {
        let limit = now.addingTimeInterval(86_400)
        guard entries.contains(where: { $0.handled > limit }) else { return true }
        let right = entries.map { entry in
            var entry = entry
            if entry.handled > limit { entry.handled = now }
            return entry
        }
        return (try? store(right)) != nil
    }

    func begin(_ id: Int) throws(Problem) {
        var entry = try entry(id)
        entry.settle(at: date())
        try replace(entry)
    }

    func finish(_ id: Int, _ run: Entry.Run) {
        guard var entry = try? entry(id) else { return }
        if let index = entry.runs.firstIndex(where: { $0.at == run.at }) { entry.runs[index] = run } else { entry.runs.insert(run, at: 0) }
        entry.runs = Array(entry.runs.prefix(Self.runsKept))
        entry.settle(at: date())
        let isOver = entry.timing.repeats == .once && entry.timing.next(after: entry.handled, calendar: calendar()) == nil
        entry.isOn = entry.isOn && !isOver
        try? store(isOver && run.went ? entries.filter { $0.id != id } : entries.map { $0.id == id ? entry : $0 })
    }

    func putOff(_ id: Int, until later: Date) throws(Problem) {
        var entry = try entry(id)
        entry.settle(at: date(), until: later)
        try replace(entry)
    }

    func tidy() {
        let now = date(), calendar = calendar()
        for entry in entries where entry.isOn && entry.next(after: now, calendar: calendar) == nil && entry.due(at: now, calendar) == nil { finish(entry.id, .init(at: entry.handled, went: false, Self.cutOff)) }
        let oldest = date().addingTimeInterval(-Self.overKept), kept = entries.filter { $0.isOn || $0.timing.repeats != .once || $0.runs.first.map { $0.at > oldest } != false }
        if kept.count < entries.count { try? store(kept) }
    }

    private func replace(_ entry: Entry) throws(Problem) { try store(entries.map { $0.id == entry.id ? entry : $0 }) }

    private func store(_ new: [Entry]) throws(Problem) {
        guard !isDamaged else { throw Self.damaged }
        do { try OwnFile.save(OwnFile.encoder.encode(new), to: file) } catch { throw Self.notSaved }
        (entries, seen) = (new, nil)
        send.yield(new)
    }

    private static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines).cut(to: longest) }
}

extension Schedule {
    static let cutOff = "I was closed before it was finished."
    static let empty = "Nothing is on your schedule. Only if they may mean their list in Apple’s Reminders app, offer to look there."

    func written(ringing: Set<Int> = []) -> String {
        guard !entries.isEmpty else { return isDamaged ? "failed. \(Self.damaged.text)" : Self.empty }
        let now = date(), calendar = calendar()
        let entries = entries.map { ($0, $0.next(after: now, calendar: calendar) ?? .distantFuture) }.sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }.map(\.0)
        let days = (0...7).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        let coming = entries.map { (id: $0.id, dates: $0.coming(after: now, before: days.last ?? now, calendar: calendar)) }
        let week = days.dropLast().map { day in
            let numbers = coming.filter { $0.dates.contains { calendar.isDate($0, inSameDayAs: day) } }.map { "\($0.id)" }
            return "\(LocalTime.day(day, calendar: calendar)): \(numbers.isEmpty ? "nothing" : numbers.joined(separator: ", "))."
        }
        let lines = entries.map { line($0, isRinging: ringing.contains($0.id), at: now, calendar) }
        return "Reminders are what you tell the user, routines are what you do for them. All their reminders means every reminder and no routine, so don’t ask which. Speak of names and times, not of numbers. Name every one they asked about, or say how many more there are. The next to come is first.\n" + (lines + ["The numbers that come in the next seven days: \(week.joined(separator: " "))"]).joined(separator: "\n")
    }

    private func line(_ entry: Entry, isRinging: Bool = false, at now: Date, _ calendar: Calendar) -> String {
        let next = entry.next(after: now, calendar: calendar).map { "next \(LocalTime.now($0, calendar: calendar))" }
        let state = isRinging ? "due now, waiting for the user’s answer" : next ?? (entry.isOver(at: now, calendar: calendar) ? "over" : "paused")
        let last = entry.runs.first.map { ", last time \(LocalTime.short($0.at, calendar: calendar)): \($0.words)" } ?? ""
        return "\(entry.id). \(entry.kind): \(entry.name.isEmpty ? "" : "\(Snapshot.quote(entry.name, 60)), ")\(Snapshot.quote(entry.text, 200)), \(entry.timing.oftenInASentence) at \(entry.timing.clock), \(state)\(last)"
    }

    func alike(_ errand: Errand, _ text: String, besides planned: Set<Int>) -> String {
        let now = date(), calendar = calendar(), alike = like(errand, text).filter { !planned.contains($0.id) }.map { line($0, at: now, calendar) }
        return alike.isEmpty ? "" : "\n" + Self.isLike + "\n" + alike.joined(separator: "\n")
    }

    private static let isLike = "This is there already. If they mean it, change it with schedule_change instead. If theirs is something else, call schedule_add again."

    static func written(_ change: Change, at now: Date, calendar: Calendar = .current) -> String {
        let entry = change.entry, when = entry.timing.repeats == .once ? "" : "\(entry.timing.oftenInASentence) at \(entry.timing.clock), "
        let next = entry.next(after: now, calendar: calendar).map { "\(when)next \(LocalTime.now($0, calendar: calendar)), \(LocalTime.apart(now, $0, calendar: calendar)) from now" } ?? "paused"
        return switch change.kind {
        case .added: "kept as number \(entry.id), \(next)"
        case .changed: "changed, \(next)"
        case .deleted: "deleted"
        }
    }
}
