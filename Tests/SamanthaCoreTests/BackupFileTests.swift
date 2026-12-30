import CryptoKit
import Foundation
import Testing

@testable import SamanthaCore

@Suite struct BackupFileTests {
    private static let password = BackupPassword.suggested(), secret = "Call Amy about the garden"
    private static let contents = Data(String(repeating: "\(secret)\n", count: 200).utf8), made = Date(timeIntervalSince1970: 1_798_640_400)

    private static func file(_ password: String? = nil, version: String = "1.15.0") throws -> Data { try BackupFile.made(of: contents, at: made, version: version, password: password) }

    private static func resealed(_ file: Data, _ change: (inout Data) -> Void) -> Data {
        var bare = Data(file.dropLast(SHA256.byteCount))
        change(&bare)
        return bare + Data(SHA256.hash(data: bare))
    }

    private static func problem(_ file: Data, _ password: String? = nil) -> BackupFile.Problem? {
        do throws(BackupFile.Problem) { _ = try BackupFile(file, for: "1.15.0").open(with: password) } catch { return error }
        return nil
    }

    @Test func aFileWithoutAPasswordOpensForAnyone() throws {
        let id = UUID(), file = try BackupFile.made(of: Self.contents, id: id, at: Self.made, version: "1.15.0", password: nil), read = try BackupFile(file, for: "1.15.0")
        #expect(read.cover.id == id && read.cover.made == Self.made && read.cover.version == "1.15.0" && !read.cover.isLocked)
        #expect(try read.open() == Self.contents)
        #expect(try BackupFile(BackupFile.made(of: Data(), version: "1.15.0", password: nil), for: "1.15.0").open().isEmpty)
    }

    @Test func aLockedFileOpensOnlyWithItsPassword() throws {
        let file = try Self.file(Self.password), read = try BackupFile(file, for: "1.15.0")
        #expect(read.cover.isLocked && file.range(of: Data(Self.secret.utf8)) == nil)
        #expect(try read.open(with: Self.password) == Self.contents)
        #expect(Self.problem(file) == .needsPassword)
        #expect(Self.problem(file, Self.password.uppercased()) == .wrongPassword)
        #expect(Self.problem(file, "") == .wrongPassword)
        #expect(try Self.file(Self.password) != file, "Each file has its own salt")
    }

    @Test func aPasswordTypedOnAnotherKeyboardIsTheSame() throws {
        let file = try BackupFile(Self.file("canção do mar 27"), for: "1.15.0")
        #expect(try file.open(with: "canção do mar 27".decomposedStringWithCanonicalMapping) == Self.contents)
    }

    @Test func aDamagedOrCutFileIsNeverOpened() throws {
        for file in [try Self.file(), try Self.file(Self.password)] {
            for spot in stride(from: BackupFile.mark.count, to: file.count, by: 7) {
                var bad = file
                bad[spot] ^= 1
                #expect(Self.problem(bad, Self.password) == .damaged, "byte \(spot)")
            }
            for length in [BackupFile.mark.count, BackupFile.mark.count + 5, file.count / 2, file.count - 1] { #expect(Self.problem(file.prefix(length), Self.password) == .damaged, "\(length) bytes") }
            #expect(Self.problem(file + Data([0]), Self.password) == .damaged)
        }
    }

    @Test func aFileSomeoneChangedDoesNotOpenEvenWithANewSum() throws {
        let file = try Self.file(Self.password)
        #expect(Self.problem(Self.resealed(file) { $0[$0.count - 1] ^= 1 }, Self.password) == .wrongPassword)
        func headed(_ old: String, _ new: String) -> Data { Self.resealed(file) { $0.replaceSubrange($0.range(of: Data(old.utf8))!, with: Data(new.utf8)) } }
        #expect(Self.problem(headed("2026-12-30", "2026-12-31"), Self.password) == .wrongPassword)
        for rounds in ["1", "4000000000"] { #expect(Self.problem(headed("\(BackupFile.rounds)", rounds), Self.password) == .damaged, "\(rounds) rounds") }
    }

    @Test func otherFilesAndNewerBackupsSayWhatTheyAre() throws {
        for other in [Data(), Data("{}".utf8), Data("PK\u{3}\u{4}".utf8), Data("Samantha".utf8)] { #expect(Self.problem(other) == .notABackup) }
        #expect(Self.problem(Data("Samantha backup 2\nwhatever comes".utf8)) == .newer)
        #expect(Self.problem(try Self.file(version: "1.16.0")) == .newer)
        #expect(Self.problem(try Self.file(version: "1.14.3")) == nil)
        #expect(Self.problem(try Self.file(version: "one")) == .damaged)
    }
}

@Suite struct BackupPasswordTests {
    private let rules = BackupPassword.ofThisMac(own: ["Samantha", "Amy Winter"])

    @Test func easyPasswordsAreRefusedAtAnyLength() {
        #expect(rules.verdict(on: "x7#kQ2!pLm9") == .tooShort)
        for easy in [
            "samantha123456", "Amy-Winter-1987", "amywinteramywinter", "P@ssw0rd2026!!", "passwordpassword", "abcabcabcabc", "aaaaaaaaaaaaaaaa", "123456789012", "qwertyuiopas", "1qaz2wsx3edc", "a1s2d3f4g5h6",
            "thunderstorms", "summer-garden-2026", "987654321000",
        ] { #expect(rules.verdict(on: easy) == .easy, "\(easy): \(rules.strength(of: easy))") }
    }

    @Test func hardOnesAndEverySuggestionAreTaken() {
        for good in ["correct horse battery staple", "x7#kQ2!pLm9w", "vihrbwzemtaq", "olive tractor quiet lagoon"] { #expect(rules.verdict(on: good) == .good, "\(good): \(rules.strength(of: good))") }
        let suggested = (0..<200).map { _ in BackupPassword.suggested() }
        #expect(Set(suggested).count == 200 && suggested.allSatisfy { rules.verdict(on: $0) == .good })
        #expect(suggested.allSatisfy { $0.wholeMatch(of: /([a-z2-9]{4}-){4}[a-z2-9]{4}/) != nil && !$0.contains { "ilo01".contains($0) } })
    }

    @Test func thisMacHasTheWordsTheyAreCheckedAgainst() { #expect(rules.strength(of: "thunderstorm") < 13) }
}
