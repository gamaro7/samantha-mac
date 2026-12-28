import AppKit
import SamanthaCore
import SamanthaSession
import SwiftUI

enum HistoryTab: String, CaseIterable, Identifiable {
    case conversations = "Conversations", memories = "Memories"
    var id: Self { self }
}

@MainActor
final class HistoryWindow {
    @MainActor @Observable final class Place {
        var tab = HistoryTab.conversations
    }

    private let place = Place()
    private let window: AppWindow

    init(_ model: AppModel) {
        window = AppWindow("History", style: [.titled, .closable, .miniaturizable, .resizable]) { [place] in HistoryView(model: model, place: place) }
        model.openHistory = { [weak self] in self?.show($0) }
    }

    func show(_ tab: HistoryTab) {
        place.tab = tab
        window.show()
    }
}

struct HistoryView: View {
    let model: AppModel
    @Bindable var place: HistoryWindow.Place
    var days: [History.Day]?
    var notes: [MemoryNote]?

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $place.tab) {
                ForEach(HistoryTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize().padding(12)
            Divider()
            switch place.tab {
            case .conversations: Conversations(model: model, days: days)
            case .memories: Memories(model: model, notes: notes)
            }
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 440, idealHeight: 620)
    }
}

struct Conversations: View {
    let model: AppModel
    @State private var search = ""
    @State private var days: [History.Day]?
    private let isPicture: Bool

    init(model: AppModel, days: [History.Day]?) {
        (self.model, isPicture) = (model, days != nil)
        _days = State(initialValue: days)
    }
    @State private var shown = 30
    @State private var isClearing = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 0) {
            if model.preferences.values.historyDays == 0, days?.isEmpty != false {
                Empty("History is off", "clock", "Turn it on in Settings, Privacy, to see your conversations and actions, day by day.", "Privacy Settings") { model.openSettings(.privacy) }
            } else if let days, days.isEmpty {
                if search.isEmpty {
                    Empty("Nothing yet", "clock", Self.empty)
                } else {
                    ContentUnavailableView.search(text: search)
                }
            } else if let days {
                List {
                    ForEach(days) { day in
                        Section(Self.title(day.date)) {
                            ForEach(day.moments) { MomentRow(moment: $0) }
                        }
                    }
                    if days.count == shown {
                        Button("Show older days") { shown += 30 }.buttonStyle(.link).frame(maxWidth: .infinity)
                    }
                }
                .listStyle(.inset)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text(problem ?? Self.kept(model.preferences.values.historyDays)).font(.callout).foregroundStyle(problem == nil ? .secondary : Color.red)
                Spacer()
                Button("Clear History…") { isClearing = true }.disabled(days?.isEmpty != false && search.isEmpty)
            }
            .padding(12)
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Search history")
        .task(id: "\(model.pastChanged) \(search) \(shown)") {
            if days != nil, !search.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled, !isPicture else { return }
            days = await model.history.days(matching: search, limit: shown)
        }
        .alert(Question.clearingHistory.text, isPresented: $isClearing) {
            Button(Question.clearingHistory.yes, role: .destructive) {
                Task {
                    do {
                        try await model.clearHistory()
                        problem = nil
                    } catch { problem = error.explained }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text(Question.clearingHistory.detail ?? "") }
    }

    static let empty = "What you ask, the replies and every action will appear here, day by day."

    static func kept(_ days: Int) -> String {
        switch days {
        case 0: "History is off"
        case 7: "Kept for a week, on this Mac only"
        case 30: "Kept for a month, on this Mac only"
        default: "Kept for a year, on this Mac only"
        }
    }

    static func title(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let sameYear = calendar.isDate(date, equalTo: .now, toGranularity: .year)
        return date.formatted(sameYear ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.weekday(.wide).day().month(.wide).year())
    }
}

extension Moment {
    var who: String {
        switch kind {
        case .you: detail == "Typed" ? "You typed" : "You said"
        case .overheard: "Overheard"
        case .reply: by ?? "Reply"
        case .did: "Done"
        case .failed: "Didn’t work"
        case .question: by.map { "\($0) asked" } ?? "Question"
        }
    }

    var note: String? {
        switch kind {
        case .failed: detail
        case .question: detail.map { "You answered \($0)" }
        case .you, .overheard, .reply, .did: nil
        }
    }
}

private struct MomentRow: View {
    let moment: Moment

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(moment.at.formatted(date: .omitted, time: .shortened))
                .font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
            Image(systemName: symbol).foregroundStyle(tint).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(moment.who).font(.callout).foregroundStyle(.secondary)
                Text(moment.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if let note = moment.note { Text(note).font(.callout).foregroundStyle(moment.kind == .failed ? Color.orange : .secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch moment.kind {
        case .you: "person.wave.2"
        case .overheard: "ear"
        case .reply: "waveform"
        case .did: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        case .question: "questionmark.bubble"
        }
    }

    private var tint: Color {
        switch moment.kind {
        case .you, .overheard: .secondary
        case .reply: .accentColor
        case .did: .green
        case .failed: .orange
        case .question: .blue
        }
    }
}

struct Memories: View {
    let model: AppModel
    @State private var notes: [MemoryNote]?
    private let isPicture: Bool

    init(model: AppModel, notes: [MemoryNote]?) {
        (self.model, isPicture) = (model, notes != nil)
        _notes = State(initialValue: notes)
    }
    @State private var isForgetting = false

    var body: some View {
        VStack(spacing: 0) {
            if let notes, notes.isEmpty {
                if model.preferences.values.remembers {
                    Empty("No memories yet", "brain", Self.empty(model.status.profile))
                } else {
                    Empty("Memory is off", "brain", "Turn it on in Settings, Privacy, so \(model.status.profile.name) remembers past conversations.", "Privacy Settings") { model.openSettings(.privacy) }
                }
            } else if let notes {
                List {
                    Section {
                        ForEach(notes.reversed()) { note in
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(Recall.dated(note)).font(.callout).foregroundStyle(.secondary)
                                    Text(note.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Button("Forget") { Task { await model.forget(note.id) } }
                            }
                            .padding(.vertical, 4)
                        }
                    } footer: {
                        Text(Self.use(isOn: model.preferences.values.remembers, model.status.profile))
                    }
                }
                .listStyle(.inset)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Spacer()
                Button("Forget All…") { isForgetting = true }.disabled(notes?.isEmpty != false)
            }
            .padding(12)
        }
        .task(id: model.pastChanged) { if !isPicture { notes = await model.recall.notes } }
        .alert(Question.forgettingMemories.text, isPresented: $isForgetting) {
            Button(Question.forgettingMemories.yes, role: .destructive) { Task { await model.forget(nil) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text(Question.forgettingMemories.detail ?? "") }
    }

    static func empty(_ profile: Profile) -> String { "When a conversation ends, \(profile.name) keeps a short note of it here, so \(profile.pronouns.subject) can pick up where you left off." }

    static func use(isOn: Bool, _ profile: Profile) -> String {
        isOn ? "These notes go to your AI with each request, so \(profile.name) remembers.\nForget any you’d rather keep to yourself." : "Memory is off, so these notes aren’t used."
    }
}

private struct Empty: View {
    let title: String, symbol: String, detail: String, button: String?
    let action: () -> Void

    init(_ title: String, _ symbol: String, _ detail: String, _ button: String? = nil, action: @escaping () -> Void = {}) {
        (self.title, self.symbol, self.detail, self.button, self.action) = (title, symbol, detail, button, action)
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(detail.aSentencePerLine)
        } actions: {
            if let button { Button(button, action: action) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
