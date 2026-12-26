import Foundation
import Testing

@testable import SamanthaRemote

@Suite struct MacPasswordTests {
    @Test func onlyTheMacsOwnPasswordIsRightAndACheckThatFailsSaysWhy() async throws {
        let password = MacPassword { ["right one": .right, "down": .failed("The directory didn’t answer")][$0] ?? .wrong }
        try await password.check("right one")
        await #expect(throws: MacPassword.Problem.wrong) { try await password.check("wrong one") }
        await #expect(throws: MacPassword.Problem.unchecked("The directory didn’t answer")) { try await password.check("down") }
    }
}
