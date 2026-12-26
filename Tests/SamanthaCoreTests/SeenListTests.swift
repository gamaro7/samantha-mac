import SamanthaCore
import Testing

struct SeenListTests {
    private static let times = ["1 minute", "5 minutes", "30 minutes", "5 hours"]

    private func isRefused(_ option: String, _ seen: inout SeenList, among options: [String] = times, isOpen: Bool = false, for said: String) -> Bool {
        do throws(Problem) { try seen.check(option, among: options, isOpen: isOpen, for: said) } catch {
            #expect(options.allSatisfy(error.hint.contains))
            return true
        }
        return false
    }

    @Test(arguments: [
        ("30 minutes", "Stay awake for the longest time you can", true), ("30 minutes", "Stay awake for 30 minutes", false), ("5 hours", "stay awake 5 HOURS please", false),
        ("5 minutes", "Stay awake for 5 hours", true),
    ])
    func anOptionTheUserNeverSaidNeedsItsListFirst(option: String, said: String, isRefused: Bool) {
        var seen = SeenList()
        #expect(self.isRefused(option, &seen, for: said) == isRefused)
    }

    @Test func afterSeeingTheListAnyOptionIsChosen() {
        var told = SeenList(), open = SeenList()
        #expect(isRefused("30 minutes", &told, for: "the longest time"))
        #expect(!isRefused("5 hours", &told, for: "the longest time"))
        #expect(!isRefused("5 hours", &open, isOpen: true, for: "the longest time"))
        #expect(!isRefused("5 hours", &open, for: "the longest time"))
        #expect(isRefused("High", &open, among: ["Off", "High"], for: "think as hard as you can"))
    }
}
