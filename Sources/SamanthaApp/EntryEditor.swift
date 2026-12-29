import SamanthaCore
import SamanthaSession
import SwiftUI

struct EntryDraft: Identifiable {
    static let repeats: [(Timing.Repeat, String)] = [(.once, "Never"), (.daily, "Every day"), (.weekly, "On chosen days"), (.monthly, "Every month"), (.yearly, "Every year")]

    let id = UUID()
    let entry: Entry?
    var errand = Errand.remind, text = "", name = "", repeats = Timing.Repeat.once
    var days: Set<Timing.Day> = [], date: Date, maySend = false

    init(_ entry: Entry? = nil, at now: Date = .now) {
        self.entry = entry
        let calendar = Calendar.current
        guard let entry else {
            date = calendar.dateInterval(of: .hour, for: now)?.end ?? now
            return
        }
        (errand, text, name, date, maySend) = (entry.errand, entry.text, entry.name, entry.start, entry.maySend != nil)
        let isWorkingDays = entry.timing.repeats == .weekdays
        (repeats, days) = (isWorkingDays ? .weekly : entry.timing.repeats, isWorkingDays ? Timing.Day.working : entry.timing.days)
    }

    private var startsOnADay: Bool { [.once, .monthly, .yearly].contains(repeats) }

    func timing(at now: Date = .now) -> Timing? {
        guard repeats != .weekly || !days.isEmpty else { return nil }
        let calendar = Calendar.current, clock = calendar.dateComponents([.hour, .minute], from: date), day = startsOnADay ? date : now
        guard let first = calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: 0, of: day) else { return nil }
        let new = Timing(from: first, repeats, on: days), old = entry?.timing
        let isSame = old.map { $0.clock == new.clock && $0.repeats == new.repeats && $0.days == new.days && (!startsOnADay || ($0.year, $0.month, $0.day) == (new.year, new.month, new.day)) } == true
        return isSame ? old : new
    }

    var sending: Sending? { errand == .act ? RequestKind.message(in: text) : nil }

    func summary(at now: Date = .now) -> String {
        guard let timing = timing(at: now) else { return "Choose a day" }
        guard let next = timing.next(after: now) else { return "That time has passed" }
        guard timing.repeats != .once else { return "\(Timing.moment(next, at: now).capitalizedFirst), in \(LocalTime.apart(now, next))" }
        return "\(timing.often) at \(Timing.shown(next)), from \(Timing.day(of: next, at: now))"
    }

    func isReady(at now: Date = .now) -> Bool { text.contains { !$0.isWhitespace } && timing(at: now)?.next(after: now) != nil }
}

struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: EntryDraft
    let asksEveryTime: Bool
    let save: (EntryDraft) async throws -> Void
    @State private var problem: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            VStack(spacing: 0) {
                Picker("Kind", selection: $draft.errand) {
                    Text("Remind me").tag(Errand.remind)
                    Text("Do something").tag(Errand.act)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize().padding(.top, 20)
                form(at: timeline.date).formStyle(.grouped).fixedSize(horizontal: false, vertical: true)
                Divider()
                HStack {
                    if let problem { ProblemText(problem) }
                    Spacer()
                    Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(draft.entry == nil ? "Add" : "Save", action: finish).keyboardShortcut(.defaultAction).disabled(!draft.isReady(at: timeline.date))
                }
                .padding(16)
            }
        }
        .frame(width: 460)
    }

    private func finish() {
        Task {
            do {
                try await save(draft)
                dismiss()
            } catch { problem = error.explained }
        }
    }

    private func form(at now: Date) -> some View {
        Form {
            Section {
                TextField(draft.errand == .remind ? "What should I say?" : "What should I do?", text: $draft.text, prompt: Text(draft.errand == .remind ? "Call Amy" : "Tell me what’s on my calendar"), axis: .vertical).lineLimit(1...5)
                if draft.errand == .act { TextField("Name", text: $draft.name, prompt: Text("My day")) }
            }
            Section {
                Picker("Repeat", selection: $draft.repeats) { ForEach(EntryDraft.repeats, id: \.0) { Text($0.1).tag($0.0) } }
                switch draft.repeats {
                case .once: DatePicker("Day", selection: $draft.date, in: Calendar.current.startOfDay(for: now)..., displayedComponents: .date)
                case .monthly, .yearly: DatePicker("First on", selection: $draft.date, displayedComponents: .date)
                case .weekly: LabeledContent("Days") { days }
                case .daily, .weekdays: EmptyView()
                }
                DatePicker("Time", selection: $draft.date, displayedComponents: .hourAndMinute)
            }
            if let sending = draft.sending {
                Section {
                    SendingToggle(sending: sending, asksEveryTime: asksEveryTime, isOn: $draft.maySend)
                } footer: { Note("Left off, I ask each time. Paying, deleting and passwords always ask.") }
            }
            Section {} footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(draft.summary(at: now)).fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                    if draft.errand == .act { Note("I need this Mac on and unlocked. The cover can stay up. While you use the Mac, I wait. Each run uses your AI.") }
                }
            }
        }
    }

    private var days: some View {
        HStack(spacing: 4) {
            ForEach(Timing.Day.week, id: \.self) { day in
                Toggle(String(day.name.prefix(1)), isOn: Binding { draft.days.contains(day) } set: { if $0 { draft.days.insert(day) } else { draft.days.remove(day) } })
                    .toggleStyle(.button).accessibilityLabel(day.name)
            }
        }
    }
}
