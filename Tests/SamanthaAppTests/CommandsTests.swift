import Foundation
import SamanthaApp
import SamanthaCore
import SamanthaTesting
import Testing

@MainActor struct CommandsTests {
    private let profiles = try! ProfileStore(builtIn: BuiltInProfiles.folder).profiles
    private var samantha: Profile { profiles[0] }
    private var groups: [Commands] { Commands.all(for: samantha, others: profiles) }

    @Test func theReadMeListsEveryCommandAsHelpDoes() throws {
        let page = try String(contentsOf: URL(filePath: #filePath).appending(path: "../../../README.md").standardizedFileURL, encoding: .utf8)
        for group in groups {
            let start = try #require(page.range(of: "\n### \(group.title)\n"), "\(group.title)"), rest = page[start.upperBound...]
            let told = rest[..<(rest.range(of: "\n#")?.lowerBound ?? rest.endIndex)].split(separator: "\n").filter { $0.hasPrefix("| “") }.map(String.init)
            #expect(told == group.rows.map { "| \($0.said) | \($0.does) |".replacing("’", with: "'") })
        }
    }

    @Test func sheKnowsWithoutHerAIWhatShouldWorkAtOnce() {
        for row in groups.suffix(3).flatMap(\.rows) {
            for words in row.say { #expect(InstantCommand.parse(words) != nil || SpokenControl.parse(words, active: samantha, all: profiles) != nil || Glide.isPaused(by: words), "\(words)") }
        }
    }

    @Test func everyCharacterHasTheSameList() {
        for profile in profiles {
            let own = Commands.all(for: profile, others: profiles)
            #expect(own.map(\.rows.count) == groups.map(\.rows.count))
            #expect(profile.pronouns.subject == "she" || !own.flatMap(\.rows).contains { $0.does.contains(/\b([Ss]he|her|herself)\b/) })
        }
        #expect(Set(groups.flatMap(\.rows).map(\.id)).count == groups.flatMap(\.rows).count)
    }
}
