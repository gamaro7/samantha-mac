import SamanthaBrain
import SamanthaCore

enum NewestBench {
    static func run(_ options: Options) async throws {
        let (connection, key, program) = try await Connections.cloud(options), start = ContinuousClock.now
        let offered = try await connection.offered(key: key, claudeCode: program)
        report("The list has the newest", !offered.newest.isEmpty, "\(Int(start.millisecondsToNow)) ms, \(offered.newest.map(\.name).joined(separator: ", "))")
        let names = options.string("from", "").split(separator: ",").map(String.init), older = names.compactMap { name in offered.all.first { $0.name == name } }
        guard older.count == 3 else { throw BenchError("Use --from with three of \(offered.all.map(\.name).joined(separator: ", "))") }
        let made = options.string("add", ""), added = made.isEmpty ? [] : [CloudModel(id: made, name: options.string("as", made), levels: older[2].levels, alwaysThinks: true)]
        for _ in 1...options.int("times", 1) {
            let start = ContinuousClock.now
            let lineup = await connection.following(Offered(newest: added + offered.newest, all: added + offered.all), from: Lineup(quick: older[0], thinking: older[1], hardest: older[2])) { trial in
                let name = "\(trial.model?.name ?? ""), thinking \(trial.level ?? "off")", start = ContinuousClock.now
                do { try await LocalTrial.check(trial.brain(key: key, claudeCode: program)) } catch {
                    print("  \(name) didn't pass: \(Int(start.millisecondsToNow)) ms, \(error)")
                    return nil
                }
                print("  \(name) passed: \(Int(start.millisecondsToNow)) ms")
                return trial.model
            }
            report("Automatic is \(lineup.names), and \(lineup.hardest.name) for the hardest", true, "\(Int(start.millisecondsToNow)) ms")
        }
    }
}
