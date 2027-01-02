import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaSession

enum PastBench {
    private static let kinds = PhoneMirror.conversation
    private static let pages = 100

    static func run(_ options: Options) async throws {
        let days = options.int("days", 365), each = options.int("moments", 200), runs = options.int("runs", 20)
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-past-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        try write(days, each, to: folder)
        let history = History(folder: folder), clock = ContinuousClock()
        for most in [25, 50, 100, 300, .max] {
            var times: [Duration] = [], size = 0, count = 0
            for _ in 0..<(most == .max ? 1 : runs) {
                times.append(try await clock.measure {
                    let found = await history.latest(most, of: kinds).moments
                    (count, size) = (found.count, try JSONEncoder().encode(found).count)
                })
            }
            report("the latest \(most == .max ? "of \(days) days" : "\(most)")", count == min(most, days * each), "\(count) moments, \(size / 1000) kB, \(spread(times))")
        }
        for most in [50, 100] { await readBack(history, most, days * each) }
        try await whileAdding(history)
        try await damaged(folder)
    }

    private static func write(_ days: Int, _ each: Int, to folder: URL) throws {
        try OwnFile.makeFolder(folder)
        let today = Calendar.current.startOfDay(for: .now)
        for day in 1...days {
            guard let date = Calendar.current.date(byAdding: .day, value: -day, to: today) else { continue }
            let file = folder.appending(path: date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) + ".jsonl")
            let lines = (0..<each).map { number in
                let at = (date + Double(number / 3)).formatted(.iso8601), kind = ["you", "did", "did", "her"][number % 4]
                return #"{"at":"\#(at)","by":"Samantha","id":"\#(UUID().uuidString)","kind":"\#(kind)","text":"Asked for the trains to Florence, number \#(number) of the day, and a table for two"}"#
            }
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file)
        }
    }

    private static func readBack(_ history: History, _ most: Int, _ all: Int) async {
        var place: History.Place?, ids: Set<UUID> = [], count = 0, times: [Duration] = [], oldest = Date.distantFuture, isInOrder = true
        repeat {
            let start = ContinuousClock.now, (found, earlier) = await history.latest(most, of: kinds, before: place)
            times.append(start.duration(to: .now))
            for moment in found.reversed() { (isInOrder, oldest) = (isInOrder && moment.at <= oldest, moment.at) }
            (place, count) = (earlier, count + found.count)
            ids.formUnion(found.map(\.id))
        } while place != nil && times.count < pages
        let isWhole = count == min(all, pages * most)
        report("read back \(most) at a time", isWhole && ids.count == count && isInOrder, "\(count) moments, \(count - ids.count) twice, \(spread(times))")
    }

    private static func whileAdding(_ history: History) async throws {
        let (known, _) = await history.latest(50, of: kinds), added = 2_000
        let adding = Task { for number in 0..<added { try await history.add(Moment(.did, "Pressed \(number)")) } }
        var times: [Duration] = [], isWhole = true
        for _ in 0..<100 {
            let start = ContinuousClock.now, (found, _) = await history.latest(50, of: kinds)
            times.append(start.duration(to: .now))
            isWhole = isWhole && found.count == known.count && Set(found.map(\.id)).count == found.count
        }
        try await adding.value
        let all = await history.latest(added, of: [.did]).moments.map(\.text)
        report("while \(added) are added", isWhole && all == (0..<added).map { "Pressed \($0)" }, spread(times))
    }

    private static func damaged(_ folder: URL) async throws {
        let history = History(folder: folder), (known, place) = await history.latest(50, of: kinds)
        let newest = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).max { $0.lastPathComponent < $1.lastPathComponent }
        let handle = try FileHandle(forWritingTo: newest ?? folder)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"id\":\n\u{0}\nnot a moment\n".utf8))
        try handle.close()
        let isRead = await history.latest(50, of: kinds).moments == known
        try await history.clear()
        let isEmpty = await history.latest(50, of: kinds).moments.isEmpty, isGone = await history.latest(50, of: kinds, before: place).moments.isEmpty
        report("broken lines, and cleared meanwhile", isRead && isEmpty && isGone, "the rest still read, nothing left after clearing")
    }
}
