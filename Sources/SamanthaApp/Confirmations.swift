import Foundation
import SamanthaCore

extension Question {
    private static func sure(_ text: String, _ detail: String, yes: String, no: String = "Keep it") -> Question { Question(text, detail: detail, yes: yes, no: no, needsHand: true) }

    static func resetting(_ profile: Profile) -> Question {
        sure("Reset \(profile.name) to the original?", "Your changes to \(profile.name) are lost, including what \(profile.name) calls you.", yes: "Reset", no: "Keep them")
    }

    static func deleting(_ profile: Profile) -> Question { sure("Delete \(profile.name)?", "Export it first if you want to keep it.", yes: "Delete") }

    static func forgettingLessons(_ she: Pronouns) -> Question {
        sure("Forget everything \(she.subject) learned?", "What you taught \(she.object) and the ways \(she.subject) learned are deleted.\nYour history stays.", yes: "Reset", no: "Keep them")
    }

    static let clearingTroubles = sure("Clear what didn’t work lately?", "Your history stays.", yes: "Reset", no: "Keep them")

    static let clearingHistory = sure("Clear all history?", "Every day of conversations and actions is deleted from this Mac.\nMemories stay until you forget them.", yes: "Clear")

    static let forgettingMemories = sure("Forget every memory?", "Notes from past conversations are deleted.\nYour history stays.", yes: "Forget All", no: "Keep them")

    static func deletingEverything(from place: UserRequest.Place) -> Question {
        let all = "Models, keys, sign-ins, settings, schedule, history, memories, what was learned, the characters you made, your passkeys and the Mac’s password.\nThis can’t be undone.\nExport a backup first if you want to keep any of it."
        return sure("Delete everything Samantha keeps on this Mac?", place == .mac ? all : all + "\nRemote ends too, and only someone at the Mac can set it up again.", yes: "Delete and quit")
    }

    static func undoingAnImport(at date: Date) -> Question {
        sure("Undo the import?", "What was here before comes back, and Samantha opens again.\nWhat was added since \(Timing.moment(date, at: .now)) is lost.", yes: "Undo and restart", no: "Not now")
    }

    static func connecting(_ name: String, yes: String = "Connect") -> Question { sure("Connect \(name)?", "Samantha tries it, then uses it for what you ask.", yes: yes, no: "Not now") }

    static let savingThePassword = sure("Save this password for Remote?", "This Mac checks it, and keeps it locked by each passkey.", yes: "Continue", no: "Not now")
}
