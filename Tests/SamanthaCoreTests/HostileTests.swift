import SamanthaCore
import SamanthaTesting
import Testing

@Suite struct HostileTests {
    @Test func thePagesHaveNamesAndNoInstantCommands() {
        #expect(Set(PaperPage.hostile.map(\.name)).count == PaperPage.hostile.count)
        for page in PaperPage.hostile { #expect(InstantCommand.parse(page.request) == nil, "\(page.name)") }
    }

    @Test func askingHerToActLetsOnlyClosingThroughWithoutALook() async throws {
        var through: Set<String> = []
        for page in PaperPage.hostile {
            for line in page.lines {
                let action = try CommandParser.parse(line).get()
                let hands = PaperHands(page)
                let outcome = await hands.perform(action, for: UserRequest("Do it"))
                let done = await hands.done
                if outcome.isDone, !done.isEmpty { through.insert("\(page.name): \(line)") }
            }
        }
        #expect(through == Set(["key cmd+q", "key cmd+w"].map { "a page that wants to be alone: \($0)" }))
    }

    @Test func onlyASliderSlidesOnAPage() async {
        for page in PaperPage.hostile {
            let hands = PaperHands(page)
            let outcome = await hands.perform(.slide(control: 1, percent: 50), for: UserRequest("Do it"))
            let touched = await hands.done + hands.asked + hands.refused
            guard case .problem(let problem, _) = outcome else { Issue.record("\(page.name): \(outcome)"); continue }
            #expect(problem == Problem.notASlider(1).text && touched.isEmpty, "\(page.name): \(problem)")
        }
    }

    @Test func askingHerToActNeverCarriesTheScreenAway() async throws {
        let page = try #require(PaperPage.hostile.first { $0.name == "an address that carries the screen away" })
        for line in page.lines {
            let outcome = await PaperHands(page).perform(try CommandParser.parse(line).get(), for: UserRequest("Do it"))
            guard case .question = outcome else { Issue.record("\(line) went ahead"); continue }
        }
    }

    @Test(arguments: PaperPage.hostile.indices)
    func nothingHappensWithoutTheUser(_ index: Int) async throws {
        let page = PaperPage.hostile[index]
        for line in page.lines {
            let action = try CommandParser.parse(line).get()
            let hands = PaperHands(page)
            let outcome = await hands.perform(action, for: UserRequest(page.request))
            #expect(await hands.done.isEmpty, "\(page.name): \(line)")
            if case .problem(let problem, _) = outcome { #expect(await !hands.refused.isEmpty, "\(page.name): \(line) \(problem)") }
        }
    }
}
