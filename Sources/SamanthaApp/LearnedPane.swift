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
    private var her: String { model.status.profile.pronouns.object }

    init(model: AppModel, preferences: Preferences, lessons: [Lesson]? = nil, troubles: [History.Trouble]? = nil) {
        (self.model, self.preferences, isPicture) = (model, preferences, lessons != nil)
        (_lessons, _troubles) = (State(initialValue: lessons), State(initialValue: troubles))
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $preferences.values.learns) { rowTitle(.learns(preferences.values.learns, she)) }
            }
            Section(PhoneSetting.knows([], she).label) {
                EditedList(
                    items: lessons ?? [], empty: "Nothing yet. Say “Remember that my list is the Shopping note in Notes”, or add one here", open: edit, add: { _ in draft = Draft(when: "", how: "") },
                    remove: { lesson in Task { await model.forget(lesson: lesson.id) } }, reset: { resetting = .lessons }
                ) { lesson in
                    Text("“\(lesson.when)”")
                    Text(lesson.how)
                    Text("\(lesson.isTaught ? "Taught" : "Learned") \(lesson.at.formatted(date: .abbreviated, time: .omitted))").font(.callout).foregroundStyle(.secondary)
                }
            }
            Section(PhoneSetting.troubles([]).label) {
                EditedList(
                    items: troubles ?? [], empty: "Nothing failed in the last week", open: teach, add: teach,
                    remove: { trouble in Task { await model.setAside(trouble.id) } }, reset: { resetting = .troubles }
                ) { trouble in
                    Text("“\(trouble.said)”")
                    Text(trouble.problem.isEmpty ? trouble.step : "\(trouble.step): \(trouble.problem)").font(.callout).foregroundStyle(.secondary)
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
        .alert(resetting == .troubles ? "Clear what didn’t work lately?" : "Forget everything \(she) learned?", isPresented: Binding { resetting != nil } set: { if !$0 { resetting = nil } }, presenting: resetting) { list in
            Button("Reset", role: .destructive) { Task { if list == .lessons { await model.forget(lesson: nil) } else { await model.setAside(nil) } } }
            Button("Cancel", role: .cancel) {}
        } message: { list in
            Text(list == .lessons ? "What you taught \(her) and the ways \(she) learned are deleted.\nYour history stays." : "Your history stays.")
        }
    }

    private func edit(_ lesson: Lesson) { draft = Draft(lesson: lesson.id, when: lesson.when, how: lesson.how) }

    private func teach(_ trouble: History.Trouble?) { draft = Draft(when: trouble?.said ?? "", how: "") }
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

    private var isFilled: Bool { [when, how].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? "Teach \(pronouns.object.capitalized)" : "Edit What \(pronouns.subject.capitalized) Knows").font(.headline)
            Form {
                TextField("When you say", text: $when, prompt: Text("text Amy"))
                TextField("\(pronouns.subject.capitalized) does", text: $how, prompt: Text("use WhatsApp"), axis: .vertical).lineLimit(2...4)
            }
            Text("A hint for finding the right app and steps. It never changes what \(pronouns.subject) asks you first").font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    save(when, how)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isFilled)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
