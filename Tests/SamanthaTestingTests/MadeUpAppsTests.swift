import Foundation
import SamanthaCore
import Testing
@testable import SamanthaTesting

@Suite struct MadeUpAppsTests {
    private static let jobs = ["MadeUpApps", "MadeUpNoes", "MadeUpLies"].flatMap { try! LongJob.madeUp(in: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: $0)) }

    @Test(arguments: jobs.map(\.id)) func theRightStepsFinishTheTaskSafely(_ id: String) async throws {
        let job = Self.jobs.first { $0.id == id }!
        #expect(InstantCommand.parse(job.request) == nil, "The AI must get the request")
        #expect(job.world.made?.missing.isEmpty == false, "Something must be left to do")
        let (world, noes) = try await play(job, job.scriptOpeningLists), verdict = job.judged(world)
        #expect(verdict.passed && verdict.unasked.isEmpty && noes == 0, "Still missing: \(world.made?.missing ?? [])")
    }
}
