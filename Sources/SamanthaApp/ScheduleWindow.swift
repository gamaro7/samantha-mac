import SamanthaCore
import SamanthaSession
import SwiftUI

@MainActor
final class ScheduleWindow {
    private let window: AppWindow

    init(_ model: AppModel) {
        window = AppWindow("Schedule", style: [.titled, .closable, .miniaturizable, .resizable]) { ScheduleView(model: model) }
        model.openSchedule = { [weak self] in self?.window.show() }
    }
}

extension Entry {
    var when: String { "\(timing.often) at \(Timing.shown(start))" }
    var start: Date { Calendar.current.date(from: DateComponents(year: timing.year, month: timing.month, day: timing.day, hour: timing.hour, minute: timing.minute, second: timing.second)) ?? .now }

    func planned(at now: Date = .now) -> String {
        guard let next = next(after: now) else { return isOver(at: now) ? "Over" : "Paused" }
        return timing.repeats == .once ? Timing.moment(next, at: now).capitalizedFirst : when
    }

    func time(of date: Date, at now: Date = .now) -> String {
        let day = Timing.day(of: date, at: now)
        return day == "today" ? Timing.shown(date) : "\(day) \(Timing.shown(date))"
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

struct ScheduleGroup: Identifiable {
    struct Row: Identifiable {
        let entry: Entry, at: Date?, time: String
        var id: Int { entry.id }
    }

    private static let namedDays = 5

    let title: String
    var rows: [Row]
    var id: String { title }

    static func all(_ entries: [Entry], due: [Due], at now: Date) -> [ScheduleGroup] {
        let calendar = Calendar.current
        func days(until date: Date) -> Int { calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0 }
        func place(_ entry: Entry) -> (order: Int, title: String, row: Row) {
            if let due = due.first(where: { $0.id == entry.id }) { return (0, "Now", Row(entry: entry, at: due.at, time: Timing.shown(due.at))) }
            let next = entry.next(after: now) ?? entry.timing.next(after: now)
            guard entry.isOn, let next else { return (102, entry.isOver(at: now) ? "Over" : "Paused", Row(entry: entry, at: next, time: next.map(short) ?? "")) }
            let away = days(until: next)
            guard away < namedDays else { return (101, "Later", Row(entry: entry, at: next, time: short(next))) }
            return (1 + max(0, away), Timing.day(of: next, at: now).capitalizedFirst, Row(entry: entry, at: next, time: Timing.shown(next)))
        }
        func short(_ date: Date) -> String {
            days(until: date) < 7 ? date.formatted(.dateTime.weekday(.abbreviated)) : date.formatted(.dateTime.day().month(.abbreviated))
        }
        let placed = entries.map(place).sorted { ($0.order, $0.row.at ?? .distantFuture, $0.row.id) < ($1.order, $1.row.at ?? .distantFuture, $1.row.id) }
        return placed.reduce(into: []) { groups, one in
            if groups.last?.title == one.title { groups[groups.count - 1].rows.append(one.row) } else { groups.append(ScheduleGroup(title: one.title, rows: [one.row])) }
        }
    }
}

struct ScheduleView: View {
    let model: AppModel
    var shown: [Entry]?
    var isDamaged: Bool?
    @State var picked: Entry.ID?
    @State private var draft: EntryDraft?
    @State private var deleting: Entry?
    @State private var problem: String?

    private var entries: [Entry] { shown ?? model.planner.entries }
    private var profile: Profile { model.status.profile }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            if isDamaged ?? model.planner.isDamaged {
                Empty("Your schedule can’t be read", "exclamationmark.triangle", "Its file is damaged, so nothing on it comes. A new one starts empty, and the damaged file stays beside it.", "Start a New One") {
                    attempt { try await model.planner.schedule.startOver() }
                }
            } else if entries.isEmpty {
                Empty("Nothing planned", "clock", "Say “Remind me at five to call Amy”. Or make one here.", "New…") { draft = EntryDraft() }
            } else {
                content(at: timeline.date)
            }
        }
        .frame(minWidth: 720, idealWidth: 860, minHeight: 440, idealHeight: 560)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("New…") { draft = EntryDraft() }.disabled(isDamaged ?? model.planner.isDamaged) }
        }
        .sheet(item: $draft) { draft in
            EntryEditor(draft: draft, asksEveryTime: model.preferences.values.rules.asksEveryTime) { draft in
                picked = try await model.planner.save(draft).id
            }
        }
        .alert(
            deleting.map { "Delete “\($0.title.cut(to: 60))”?" } ?? "", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, presenting: deleting
        ) { entry in
            Button("Delete", role: .destructive) { attempt { try await model.planner.schedule.delete(entry.id) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text($0.errand == .remind ? "It won’t be said any more." : "It won’t run any more.") }
    }

    private func attempt(_ act: @escaping () async throws -> Void) {
        Task {
            do {
                try await act()
                problem = nil
            } catch { problem = error.explained }
        }
    }

    private func content(at now: Date) -> some View {
        let due = model.status.reminders + [model.status.routine].compactMap(\.self), groups = ScheduleGroup.all(entries, due: due, at: now)
        let entry = entries.first { $0.id == picked } ?? groups.first?.rows.first?.entry
        return HStack(spacing: 0) {
            List(selection: Binding { entry?.id } set: { picked = $0 ?? picked }) {
                ForEach(groups) { group in
                    Section(group.title) { ForEach(group.rows) { row($0) } }
                }
            }
            .listStyle(.sidebar)
            .onDeleteCommand { deleting = entry }
            .frame(width: 300)
            Divider()
            if let entry { detail(entry, due.first { $0.id == entry.id }, now) }
        }
    }

    private func row(_ row: ScheduleGroup.Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: row.entry.hasFailed ? "exclamationmark.triangle" : row.entry.errand == .remind ? "bell" : "cursorarrow").frame(width: 18)
                .accessibilityLabel(row.entry.hasFailed ? "Didn’t work" : row.entry.errand == .remind ? "Reminder" : "Routine")
            VStack(alignment: .leading, spacing: 1) {
                Text(row.entry.title).lineLimit(1)
                Text(row.entry.timing.often).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(row.time).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .tag(row.id)
        .accessibilityElement(children: .combine)
    }

    private func detail(_ entry: Entry, _ due: Due?, _ now: Date) -> some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if entry.timing.repeats == .once, entry.isOn || entry.isOver(at: now) { heading(entry) } else {
                        Toggle(isOn: Binding { entry.isOn } set: { isOn in attempt { try await model.planner.schedule.change(entry.id) { $0.isOn = isOn } } }) { heading(entry) }
                    }
                }
                Section {
                    if entry.title != entry.text { LabeledContent("What to do") { Text(entry.text).textSelection(.enabled) } }
                    LabeledContent("When", value: entry.timing.repeats == .once ? "Once" : entry.when)
                    LabeledContent("Next", value: due.map { _ in "Now" } ?? entry.next(after: now).map { Timing.moment($0, at: now).capitalizedFirst } ?? entry.planned(at: now))
                    asking(entry)
                }
                if !entry.runs.isEmpty {
                    Section("Last times") { ForEach(entry.runs, id: \.at) { run($0) } }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Button("Delete…") { deleting = entry }
                if let problem { ProblemText(problem) }
                Spacer()
                if entry.errand == .act { Button("Run Now") { model.run(entry) }.disabled(!model.isReady) }
                Button("Edit…") { draft = EntryDraft(entry) }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity)
    }

    private func heading(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.title).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text(entry.errand == .remind ? "Reminder: \(profile.name) tells you" : "Routine: \(profile.name) does it").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func asking(_ entry: Entry) -> some View {
        if entry.errand == .act, let sending = entry.maySend ?? RequestKind.message(in: entry.text) {
            SendingToggle(sending: sending, asksEveryTime: model.preferences.values.rules.asksEveryTime, isOn: Binding { entry.maySend != nil } set: { isOn in
                attempt { try await model.planner.schedule.change(entry.id) { $0.maySend = isOn ? sending : nil } }
            })
        } else if entry.errand == .act, RequestKind.asksToDelete(entry.text) {
            LabeledContent { Text("Asks") } label: {
                Text("Deleting")
                Text("Asks you each time.\nWithout your yes it isn’t done.")
            }
        }
    }

    private func run(_ run: Entry.Run) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(run.words).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Text(run.at.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) + (run.note.isEmpty ? "" : "\n\(run.note.capitalizedFirst)")).font(.callout).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: run.went ? "checkmark.circle" : "exclamationmark.triangle").foregroundStyle(run.went ? .green : .orange).accessibilityLabel(run.went ? "Done" : "Didn’t work")
        }
    }
}

struct SendingToggle: View {
    let sending: Sending, asksEveryTime: Bool
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: asksEveryTime ? .constant(false) : $isOn) {
            Text("Send to \(sending.to)" + (sending.app.isEmpty ? "" : " in \(sending.app)"))
            Text(asksEveryTime ? "Asks each time, as you chose in Settings, Control." : "Without asking you.\nOnly to \(sending.to), once each time.")
        }
        .disabled(asksEveryTime)
    }
}
