import SamanthaCore
import SamanthaRemote
import SamanthaSession
import SwiftUI

struct LearnedPane: View {
    struct Draft: Identifiable {
        let id = UUID()
        var lesson: Lesson.ID?
        var when: String
        var how: String
    }

    enum List { case lessons, troubles }

    let model: AppModel
    @Bindable var preferences: Preferences
    @State private var lessons: [Lesson]?
    @State private var troubles: [History.Trouble]?
    @State private var draft: Draft?
    @State private var resetting: List?
    private let isPicture: Bool
    private var she: String { model.status.profile.pronouns.subject }

    init(model: AppModel, preferences: Preferences, lessons: [Lesson]? = nil, troubles: [History.Trouble]? = nil) {
        (self.model, self.preferences, isPicture) = (model, preferences, lessons != nil)
        (_lessons, _troubles) = (State(initialValue: lessons), State(initialValue: troubles))
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $preferences.values.learns) { rowTitle(.learns(preferences.values.learns, she)) }
            }
            Section(PhoneSetting.known(she)) {
                EditedList(
                    items: lessons ?? [], empty: PhoneSetting.nothingLearned, open: edit, add: { _ in draft = Draft(when: "", how: "") },
                    remove: { lesson in Task { await model.forget(lesson: lesson.id) } }, reset: { resetting = .lessons }
                ) { lesson in
                    Text("“\(lesson.when)”")
                    Text(lesson.how)
                    Text(lesson.origin).font(.callout).foregroundStyle(.secondary)
                }
            }
            Section(PhoneSetting.failed) {
                EditedList(
                    items: troubles ?? [], empty: PhoneSetting.nothingFailed, open: teach, add: teach,
                    remove: { trouble in Task { await model.setAside(trouble.id) } }, reset: { resetting = .troubles }
                ) { trouble in
                    Text("“\(trouble.said)”")
                    Text(trouble.what).font(.callout).foregroundStyle(.secondary)
                    Text(trouble.at.formatted(date: .abbreviated, time: .shortened)).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .task(id: model.pastChanged) {
            guard !isPicture else { return }
            (lessons, troubles) = (await model.lessons.all, await model.troubles())
        }
        .sheet(item: $draft) { draft in
            LessonEditor(draft: draft, pronouns: model.status.profile.pronouns) { when, how in Task { await model.teach(draft.lesson, when: when, how: how) } }
        }
        .alert(question.text, isPresented: Binding { resetting != nil } set: { if !$0 { resetting = nil } }, presenting: resetting) { list in
            Button(question.yes, role: .destructive) { Task { if list == .lessons { await model.forget(lesson: nil) } else { await model.setAside(nil) } } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text(question.detail ?? "") }
    }

    private var question: Question { resetting == .troubles ? .clearingTroubles : .forgettingLessons(model.status.profile.pronouns) }

    private func edit(_ lesson: Lesson) { draft = Draft(lesson: lesson.id, when: lesson.when, how: lesson.how) }

    private func teach(_ trouble: History.Trouble?) { draft = Draft(when: trouble?.said ?? "", how: "") }
}

extension Lesson {
    static let whenLabel = "When you say", whenHint = "text Amy", howHint = "use WhatsApp"
    static func howLabel(_ she: Pronouns) -> String { "\(she.subject.capitalized) does" }
    static func title(isNew: Bool, _ she: Pronouns) -> String { isNew ? "Teach \(she.object.capitalized)" : "Edit What \(she.subject.capitalized) Knows" }
    static func limits(_ she: Pronouns) -> String { "A hint for finding the right app and steps. It never changes what \(she.subject) asks you first" }
    static func isFilled(_ when: String, _ how: String) -> Bool { [when, how].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    var origin: String { "\(isTaught ? "Taught" : "Learned") \(at.formatted(date: .abbreviated, time: .omitted))" }
}

extension History.Trouble {
    var what: String { problem.isEmpty ? step : "\(step): \(problem)" }
}

private struct LessonEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var when: String
    @State private var how: String
    private let isNew: Bool
    private let pronouns: Pronouns
    private let save: (String, String) -> Void

    init(draft: LearnedPane.Draft, pronouns: Pronouns, save: @escaping (String, String) -> Void) {
        (_when, _how, isNew, self.pronouns, self.save) = (State(initialValue: draft.when), State(initialValue: draft.how), draft.lesson == nil, pronouns, save)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(Lesson.title(isNew: isNew, pronouns)).font(.headline)
            Form {
                TextField(Lesson.whenLabel, text: $when, prompt: Text(Lesson.whenHint))
                TextField(Lesson.howLabel(pronouns), text: $how, prompt: Text(Lesson.howHint), axis: .vertical).lineLimit(2...4)
            }
            Text(Lesson.limits(pronouns)).font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    save(when, how)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!Lesson.isFilled(when, how))
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
