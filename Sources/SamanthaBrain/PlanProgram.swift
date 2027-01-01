import Foundation
import Synchronization

package struct PlanProgram: Equatable, Sendable {
    package enum State: Equatable, Sendable { case missing, otherBuild, signedOut, usesKey, usesPlan }

    package let file: URL
    let folder: URL

    package init(file: URL, folder: URL) { (self.file, self.folder) = (file, folder) }

    static func find(_ name: String, in places: [String], of home: URL) -> URL? {
        let versions = home.appending(path: ".nvm/versions/node", directoryHint: .isDirectory)
        let nodes = ((try? FileManager.default.contentsOfDirectory(at: versions, includingPropertiesForKeys: nil)) ?? []).sorted { $0.path > $1.path }
        let folders = (places + [".npm-global/bin", ".bun/bin", ".volta/bin"]).map { home.appending(path: $0) }
            + ["/opt/homebrew/bin", "/usr/local/bin"].map { URL(filePath: $0) } + nodes.map { $0.appending(path: "bin") }
        return folders.map { $0.appending(path: name) }.first(where: \.isProgram)
    }

    static func isVersion(_ version: String, atLeast oldest: String) -> Bool { version.first?.isNumber == true && version.compare(oldest, options: .numeric) != .orderedAscending }
}

extension URL {
    var isProgram: Bool { FileManager.default.isExecutableFile(atPath: path) }
}

protocol PlanRun: AnyObject, Sendable {
    associatedtype Setup: Equatable, Sendable
    var setup: Setup { get }
    var events: AsyncStream<Data> { get }
    func stop()
}

extension PlanRun {
    func first<Found>(within limit: Duration, _ find: ([String: Any]) throws -> Found?) async rethrows -> Found? {
        let timer = Task {
            try await Task.sleep(for: limit)
            stop()
        }
        defer {
            timer.cancel()
            stop()
        }
        for await line in events {
            if let found = try Child.fields(line).flatMap(find) { return found }
        }
        return nil
    }
}

final class PlanRuns<Run: PlanRun>: Sendable {
    private enum Slot: CaseIterable { case turn, aside }
    private struct Waiting { let run: Run, leaving: Task<Void, any Error> }

    private let patience: Duration, start: @Sendable (Run.Setup) throws -> Run, waiting = Mutex<[Slot: Waiting]>([:])

    init(patience: Duration, start: @escaping @Sendable (Run.Setup) throws -> Run) { (self.patience, self.start) = (patience, start) }

    deinit { Slot.allCases.forEach(rest) }

    func prepare(_ setup: Run.Setup) throws { try wait(in: .turn, for: setup) }

    func answer(_ input: TurnInput, with setup: Run.Setup, handle: (Run, [String: Any]) throws -> Bool) async throws {
        let slot: Slot = input.isAside ? .aside : .turn, run = try taken(setup, from: slot)
        defer {
            run.stop()
            if !input.thinksHard { try? wait(in: slot, for: setup) }
        }
        try await withTaskCancellationHandler {
            for await line in run.events {
                if let event = Child.fields(line), try handle(run, event) { return }
            }
            try Task.checkCancellation()
            throw BrainError.interrupted
        } onCancel: { run.stop() }
    }

    private func wait(in slot: Slot, for setup: Run.Setup) throws {
        let run = try taken(setup, from: slot), patience = patience
        let old = waiting.withLock { waiting in
            let leaving = Task { [weak self] in
                try await Task.sleep(for: patience)
                self?.rest(slot)
            }
            return waiting.updateValue(Waiting(run: run, leaving: leaving), forKey: slot)
        }
        old?.leaving.cancel()
        old?.run.stop()
    }

    private func rest(_ slot: Slot) {
        let old = waiting.withLock { $0.removeValue(forKey: slot) }
        old?.leaving.cancel()
        old?.run.stop()
    }

    private func taken(_ setup: Run.Setup, from slot: Slot) throws -> Run {
        let ready = waiting.withLock { waiting in waiting[slot]?.run.setup == setup ? waiting.removeValue(forKey: slot) : nil }
        ready?.leaving.cancel()
        return try ready?.run ?? start(setup)
    }
}
