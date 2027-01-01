import SamanthaBrain
import SamanthaCore
import SamanthaRemote
import SamanthaSession
import SamanthaSpeech
import SwiftUI

struct PhonePage: Equatable {
    let pane: SettingsPane, place: String
    var fields: [String: String]
    var about: String?
    var more = 0

    init?(_ name: String, _ fields: [String: String] = [:]) {
        let parts = name.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let pane = SettingsPane(rawValue: parts[0]) else { return nil }
        (self.pane, place, self.fields) = (pane, parts[1], fields)
    }

    var name: String { "\(pane.rawValue)/\(place)" }
    var kind: String { place.split(separator: "/").first.map(String.init) ?? "" }
    var item: String { place.split(separator: "/", maxSplits: 1).dropFirst().first.map(String.init) ?? "" }
}

struct ShownSettings {
    var page: String?, title: String?
    var rows: [SettingRow] = []
}

extension AppModel {
    func settings(on page: PhonePage?) async -> ShownSettings {
        if !ai.knowsModels {
            Task {
                await ai.findOffered()
                remote.refreshSettings()
            }
        }
        var shown = ShownSettings(page: page?.name, rows: await settingRows())
        if let page, let found = await opened(page) {
            shown.title = found.title.seenFromAway
            shown.rows += found.rows.map { $0.on(page.place) }
        }
        shown.rows = shown.rows.map(\.seenFromAway)
        return shown
    }

    private func opened(_ page: PhonePage) async -> (title: String, rows: [SettingRow])? {
        switch (page.pane, page.kind) {
        case (.ai, "connect"): connecting(page)
        case (.ai, "chatgpt"): signingIn
        case (.ai, "models"): MarkedModel.all(ai).isEmpty ? nil : ("Model", models(matching: page.fields["Search"] ?? ""))
        case (.ai, _): group(of: page.kind).map { ($0.keyed.name, choices(of: $0)) }
        case (.profiles, "new"): ("New character", editing(store.copy(of: status.profile), isNew: true))
        case (.profiles, "edit"): store[page.item].map { ($0.name, editing($0)) }
        case (.control, "apps"): ("Add app", await apps(matching: page.fields["Search"] ?? ""))
        case (.remote, "password"): ("Mac’s password", newPassword)
        case (.learned, _): await teaching(page)
        case (.privacy, "history"): ("History", await past(page))
        case (.privacy, "memories"): ("Memories", await notes())
        case (.privacy, "sent"): (SentList.title, sent)
        default: nil
        }
    }

    func prepare(_ page: PhonePage) async -> PhonePage {
        guard page.pane == .ai, page.kind == "connect", let provider = Connection.Provider(rawValue: page.item) else { return page }
        if provider != .local {
            if let planned = group(of: page.item)?.planned { await ai.findProgram(of: planned) }
            return page
        }
        var page = page
        await ai.findModels(at: server(on: page))
        page.about = LocalModel.note(await ai.billions(of: model(on: page), at: server(on: page)))
        return page
    }

    var versionRow: SettingRow {
        let state = updates.state, row = state.row(status.profile.name, checked: updates.checked)
        let presses = row.acts.compactMap { act -> SettingRow.Press? in
            switch act {
            case .download: state.release.map { .link(act.rawValue, $0.page) }
            case .update, .tryAgain: .act(act.rawValue) { [remote] in remote.askToUpdate() }
            case .look, .cancel: .act(act.rawValue) { [updates] in updates.press(act) }
            }
        }
        return SettingRow(PhoneSetting(.general, "Version \(Updates.current)", note: row.words, .info).with(\.isProblem, row.isProblem ? true : nil), presses).section()
    }

    var characterRows: [SettingRow] {
        profiles.map { profile in
            let isInUse = profile.id == status.profile.id
            let row = PhoneSetting(.profiles, profile.name, note: "“\(profile.wakePhrase)”", .info, value: isInUse ? "In use" : "", key: profile.id).with(\.colour, profile.accentColor)
            let edit = SettingRow.Press.opens("Edit", "edit/\(profile.id)")
            return SettingRow(row, isInUse ? [edit] : [.act("Use") { [self] in use(profile.id) }, edit])
        } + [
            SettingRow(PhoneSetting(.profiles, "", .info, key: "new"), [
                .opens("New character", "new"),
                .init(button: .init("Import…", picksFile: true)) { [self] fields in
                    let file = Data((fields[PhoneSetting.fileField] ?? "").utf8), added = try described { try add(file) }
                    return "\(added.name) was added."
                },
            ]).section(),
        ]
    }

    private func described<Value>(_ act: () throws -> Value) throws -> Value { do { return try act() } catch { throw SamanthaCore.Problem(ProfileEditor.describe(error)) } }

    private func editing(_ original: Profile, isNew: Bool = false) -> [SettingRow] {
        let fields = ProfileField.all(of: original), labels = fields.map(\.shown.label)
        let rows = fields.map { field in
            field.shown.label != "Voice" ? SettingRow(field.shown) : SettingRow(field.shown, [
                .init(button: .init("Play", fields: ["Name", "Voice"])) { [self] typed in
                    var tried = original
                    field.set(&tried, typed["Voice"] ?? "")
                    try await playOnDevice(tried.voice, as: typed["Name"] ?? original.name)
                    return nil
                },
            ])
        }
        let save = SettingRow(PhoneSetting(.profiles, "", .info, key: "save"), [
            .opens("Cancel", ""),
            .sends("Save", labels) { [self] typed in
                var new = original
                for field in fields { if let text = typed[field.shown.label] { field.set(&new, text) } }
                if isNew, new.name != original.name, new.wakePhrase == original.wakePhrase { (new.wakePhrase, new.wakeVariants) = ("Hey \(new.name)", []) }
                let finished = new
                try described { try self.save(finished) }
                return nil
            },
        ]).section()
        let limits = SettingRow(PhoneSetting(.profiles, ProfileEditor.limits, .note))
        guard !isNew else { return rows + [limits, save] }
        func ending(_ label: String, _ note: String?, _ question: Question) -> SettingRow {
            SettingRow(PhoneSetting(.profiles, label, note: note, .info), [
                .act(label, asks: question, next: "") { [self] in try described { try delete(original.id) } },
            ])
        }
        let file = (try? ProfileStore.data(original)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let export = SettingRow(PhoneSetting(.profiles, "Export…", note: "Downloads a copy", .info, value: file), [.init(button: .init("Export…", file: "\(original.name).json"))]).section()
        let ends = !store.isBuiltIn(original.id) ? [ending("Delete…", nil, .deleting(original))] : store.isEdited(original.id) ? [ending("Reset to original…", "Your changes are lost", .resetting(original))] : []
        return rows + [limits, save, export] + ends
    }

    var speechRows: [SettingRow] {
        var rows = speechParts.map { SettingRow(PhoneSetting(.voice, $0.name, note: $0.what, .info, value: $0.state.words)) }.titled(SpeechPart.title)
        if let problem, problem.stopsHer {
            rows.append(SettingRow(PhoneSetting(.voice, problem.pill.text.text, .info).with(\.isProblem, true), [.act("Try again") { [self] in press(.retry) }]))
        }
        return rows + [SettingRow(PhoneSetting(.voice, SpeechPart.about, .note))]
    }

    private func group(of name: String) -> ProviderGroup? {
        guard let provider = Connection.Provider(rawValue: name) else { return nil }
        return Connection.Provider.rows.first { $0.contains(provider) }.map { ProviderGroup(providers: $0, ai: ai) }
    }

    var modelRows: [SettingRow] {
        guard let connection = ai.connection, let model = PhoneSetting.model(ai) else { return [] }
        return [
            model.tags != nil ? SettingRow(model, [.opens(model.label, "models")]) : SettingRow(model) { [ai] name in
                if let new = ai.models.first(where: { $0.name == name }) { try await ai.chooseFromADevice(new) }
                return nil
            },
            SettingRow(.thinking(connection)) { [ai] name in
                if let chosen = PhoneSetting.levels(of: connection).first(where: { $0.1 == name }) { ai.setThinking(chosen.0) }
                return nil
            },
        ]
    }

    private func models(matching search: String) -> [SettingRow] {
        let field = SettingRow(PhoneSetting(.ai, "Search", .search, value: search).with(\.hint, PhoneSetting.searchModels).with(\.isLive, true))
        let meanings = CloudModel.Mark.allCases.map { SettingRow(PhoneSetting(.ai, $0.meaning, .note).with(\.tags, [$0.rawValue])) }
        let rows = MarkedModel.all(ai, matching: search).map { model in
            let row = PhoneSetting(.ai, model.choice.name, note: model.about, .info, value: model.isChosen ? "✓" : "", key: model.id).with(\.tags, model.marks.map(\.rawValue))
            return SettingRow(row, [.act(model.choice.name, next: "") { [ai] in try await ai.chooseFromADevice(model.choice) }])
        }
        return [field] + meanings + (rows.isEmpty ? [SettingRow(PhoneSetting(.ai, PhoneSetting.noModel, .note))] : rows.titled())
    }

    private func rows(of providers: [Connection.Provider]) -> [SettingRow] {
        let group = ProviderGroup(providers: providers, ai: ai), name = group.keyed.rawValue
        let more = SettingRow.Press.opens("⋯", name), presses: [SettingRow.Press]
        if group.isSigningIn, ai.signInPage != nil {
            presses = [.opens("Finish", "chatgpt")]
        } else if let shown = group.shown {
            presses = group.isInUse ? [more] : [.act("Use") { [ai] in ai.use(shown) }, more]
        } else { presses = [.opens(group.start, "connect/\(name)")] }
        let row = SettingRow(PhoneSetting(.ai, group.keyed.name, note: group.about, .info, value: group.isInUse ? "In use" : ""), presses)
        return [row] + (group.isInUse ? modelRows.map(\.under) : [])
    }

    var providerRows: [SettingRow] {
        func note(_ words: String) -> SettingRow { SettingRow(PhoneSetting(.ai, words, .note)) }
        return rows(of: [.local]).titled("On this Mac") + [note(ProviderGroup.aboutOwn(ai.local))]
            + Connection.Provider.cloud.flatMap(rows).titled("Cloud") + [note("\(ProviderGroup.aboutCloud) A key you paste here goes there encrypted, and never comes back.")]
    }

    var usageRows: [SettingRow] {
        let provider = ai.connection?.provider
        let plan = provider?.plan.flatMap { plan in provider?.billingPage.map { SettingRow(.using(plan), [.link("Manage usage", $0)]) } }
        return ([plan].compactMap(\.self) + [SettingRow(.usedToday(spent.tokens))]).titled("Usage")
    }

    private func choices(of group: ProviderGroup) -> [SettingRow] {
        func row(_ choice: ProviderGroup.Choice) -> SettingRow {
            let name = group.name(of: choice)
            switch choice {
            case .use(let provider):
                let isInUse = provider == ai.connection?.provider, about = group.detail(of: provider)
                let shown = PhoneSetting(.ai, name, note: about.prefix(1).uppercased() + about.dropFirst(), .info, value: isInUse ? "✓" : "")
                return SettingRow(shown, isInUse ? [] : [.act("Use") { [ai] in ai.use(provider) }])
            case .usage(let page): return SettingRow(PhoneSetting(.ai, name, note: "What you have used, on \(group.planned?.plan?.rawValue ?? "its")’s website", .info), [.link(name, page)])
            case .billing(let page): return SettingRow(PhoneSetting(.ai, name, note: "For the API key", .info), [.link(name, page)])
            case .connect(let provider): return SettingRow(PhoneSetting(.ai, name, .info), [.opens(name, "connect/\(provider.rawValue)")])
            case .leave(let provider): return SettingRow(PhoneSetting(.ai, name, .info), [.act(name, asks: group.leaving(provider), next: "") { [ai] in ai.disconnect(provider) }])
            }
        }
        return group.choices.enumerated().flatMap { index, part in part.map(row).titled(index == 0 && group.connected.count > 1 ? "In use" : "") }
    }

    private func connecting(_ page: PhonePage) -> (title: String, rows: [SettingRow])? {
        guard let provider = Connection.Provider(rawValue: page.item), let group = group(of: page.item) else { return nil }
        let isFirst = group.connected.isEmpty
        let plan = isFirst || provider == group.planned ? group.planned.flatMap { planRow(of: $0, group) } : nil
        let key = !isFirst && provider != group.keyed ? [] : group.isLocal ? localRows(page) : keyRows(group, label: plan == nil ? "API key" : "Or an API key")
        return (group.keyed.name, [plan].compactMap(\.self) + key)
    }

    private func planRow(of planned: Connection.Provider, _ group: ProviderGroup) -> SettingRow? {
        guard let plan = planned.plan else { return nil }
        let presses: [SettingRow.Press]
        if let program = plan.program {
            presses = switch ai.programs[plan] {
            case .usesPlan:
                [.init(button: .init("Use this plan", next: "", isMain: true), asks: .connecting("your \(planned.name)", yes: "Use this plan")) { [ai] _ in
                    ai.usePlan(planned)
                    try await ai.finish()
                    return nil
                }]
            case .missing: program.installing.map { [.link("How to install", $0)] } ?? []
            case .otherBuild, .signedOut, .usesKey, nil: []
            }
        } else { presses = [.act("Continue with ChatGPT", next: "chatgpt") { [ai] in try await ai.signInFromADevice() }] }
        return SettingRow(PhoneSetting(.ai, "Your \(plan.rawValue) plan", note: group.aboutPlan(plan), .info), presses)
    }

    private func keyRows(_ group: ProviderGroup, label: String) -> [SettingRow] {
        [
            SettingRow(PhoneSetting(.ai, label, .secret).with(\.hint, group.hint)),
            SettingRow(PhoneSetting(.ai, "", .info, key: "connect"), [
                .link(group.getOne, group.keyed.keyPage),
                .sends("Connect", [label], asks: .connecting(group.keyed.name)) { [ai] typed in
                    ai.edit(group.keyed)
                    ai.connect(key: typed[label] ?? "")
                    try await ai.finish()
                    return nil
                },
            ]),
        ]
    }

    private func server(on page: PhonePage) -> String { page.fields["Server"] ?? (ai.local?.server ?? LocalModel.ollama).absoluteString }

    private func model(on page: PhonePage) -> String {
        [page.fields["Model"], ai.local?.name].compactMap(\.self).first(where: ai.localModels.contains) ?? ai.localModels.first ?? ""
    }

    private func localRows(_ page: PhonePage) -> [SettingRow] {
        let models = ai.localModels, download = SettingRow.Press.link("Get Ollama", Connection.Provider.local.keyPage)
        let connect = SettingRow.Press.sends("Connect", ["Server", "Model"], asks: .connecting("this model")) { [ai] typed in
            ai.edit(.local)
            ai.connect(server: typed["Server"] ?? "", model: typed["Model"] ?? "")
            try await ai.finish()
            return nil
        }
        var rows = [
            SettingRow(PhoneSetting(.ai, "Server", .field, value: server(on: page)).with(\.hint, LocalModel.ollama.absoluteString).with(\.isLive, true)),
            SettingRow(PhoneSetting(.ai, "Model", note: ProviderGroup.aboutModels, .choice, value: model(on: page), options: models).with(\.isLive, true)),
            SettingRow(PhoneSetting(.ai, "", .info, key: "connect"), models.isEmpty ? [download] : [download, connect]),
        ]
        if let problem = ai.problem { rows.append(SettingRow(PhoneSetting(.ai, problem, .note).with(\.isProblem, true))) }
        if let about = page.about { rows.append(SettingRow(PhoneSetting(.ai, about, .note))) }
        return rows
    }

    private var signingIn: (title: String, rows: [SettingRow])? {
        guard let page = ai.signInPage else { return nil }
        let group = ProviderGroup(providers: [.openAI, .chatGPT], ai: ai), last = "Paste it here"
        return (group.keyed.name, [
            SettingRow(PhoneSetting(.ai, "Sign in to ChatGPT", note: "Then come back to this page.", .info).with(\.symbol, "1"), [.link("Open", page)]),
            SettingRow(PhoneSetting(.ai, "Copy the address it ends on", note: "That last page can’t load on a phone. Its address, starting with 127.0.0.1, is all your Mac needs.", .info).with(\.symbol, "2")),
            SettingRow(PhoneSetting(.ai, last, .field).with(\.symbol, "3").with(\.hint, "http://127.0.0.1…")),
            SettingRow(PhoneSetting(.ai, "", .info, key: "finish"), [
                .act("Cancel", next: "") { [ai] in ai.cancel() },
                .sends("Connect", [last], asks: .connecting("your \(Connection.Provider.chatGPT.name)")) { [ai] typed in
                    try await ai.finishSigningIn(at: typed[last] ?? "")
                    guard ai.isNewToPlan else { return nil }
                    ai.isNewToPlan = false
                    return "\(group.welcome.title).\n\(group.welcome.words)"
                },
            ]),
        ])
    }

    var unseenRows: [SettingRow] {
        let never = preferences.values.rules.neverSeen.map { (bundle: $0, name: ControlPane.name($0)) }.sorted { ($0.name, $0.bundle) < ($1.name, $1.bundle) }
        return [SettingRow(.passwordManagers).section(PhoneSetting.neverSeen(status.profile.pronouns.subject))] + never.map { app in
            SettingRow(PhoneSetting(.control, app.name, .info, key: app.bundle), [.act("Remove") { [preferences] in preferences.values.rules.neverSeen.remove(app.bundle) }])
        } + [SettingRow(PhoneSetting(.control, "", .info, key: "add"), [.opens("Add app…", "apps")])]
    }

    private func apps(matching search: String) async -> [SettingRow] {
        let found = await ControlPane.installed(matching: search, besides: Set(preferences.values.rules.neverSeen.map(ControlPane.name)))
        let rows = found.map { name, app in
            SettingRow(PhoneSetting(.control, name, .info, key: app.path), [
                .act("Add", next: "") { [preferences] in
                    guard let bundle = Bundle(url: app)?.bundleIdentifier else { throw SamanthaCore.Problem("macOS couldn’t read \(name).") }
                    preferences.values.rules.neverSeen.insert(bundle)
                },
            ])
        }
        let field = SettingRow(PhoneSetting(.control, "Search", .search, value: search).with(\.hint, "Search the apps on this Mac").with(\.isLive, true))
        return [field] + (rows.isEmpty ? [SettingRow(PhoneSetting(.control, "No app has that name.", .note))] : rows.titled())
    }

    private var newPassword: [SettingRow] {
        let label = "Your Mac’s password"
        return [
            SettingRow(PhoneSetting(.remote, label, note: "Unlocks your Mac through Remote. It goes there encrypted, is checked there, and is kept only there.", .secret).with(\.hint, "Password")),
            SettingRow(PhoneSetting(.remote, "", .info, key: "save"), [
                .opens("Cancel", ""),
                .sends("Continue", [label], asks: .savingThePassword) { [remote] typed in
                    try await remote.keep(typed[label] ?? "")
                    return nil
                },
            ]),
        ]
    }

    func learnedRows() async -> [SettingRow] {
        let known = await lessons.all, failed = await troubles(), pronouns = status.profile.pronouns
        func list(_ rows: [SettingRow], title: String, empty: String, add: SettingRow.Press?, reset: SettingRow.Press) -> [SettingRow] {
            let shown = rows.isEmpty ? [SettingRow(PhoneSetting(.learned, "", note: empty, .info, key: "no \(title)"))] : rows
            let presses = [add, rows.isEmpty ? nil : reset].compactMap(\.self), last = SettingRow(PhoneSetting(.learned, "", .info, key: title), presses)
            return shown.titled(title) + (presses.isEmpty ? [] : [last])
        }
        let lessonRows = known.map { lesson in
            SettingRow(PhoneSetting(.learned, "“\(lesson.when)”", note: "\(lesson.how)\n\(lesson.origin)", .info, key: lesson.id.uuidString), [
                .opens("Edit", "edit/\(lesson.id.uuidString)"), .act("Forget") { [self] in await forget(lesson: lesson.id) },
            ])
        }
        let troubleRows = failed.map { trouble in
            SettingRow(PhoneSetting(.learned, "“\(trouble.said)”", note: "\(trouble.what)\n\(trouble.at.formatted(date: .abbreviated, time: .shortened))", .info, key: trouble.id.uuidString), [
                .opens("Teach", "teach/\(trouble.id.uuidString)"), .act("Remove") { [self] in await setAside(trouble.id) },
            ])
        }
        return list(lessonRows, title: PhoneSetting.known(pronouns.subject), empty: PhoneSetting.nothingLearned, add: .opens("Add", "new"), reset: .act("Reset…", asks: .forgettingLessons(pronouns)) { [self] in await forget(lesson: nil) })
            + list(troubleRows, title: PhoneSetting.failed, empty: PhoneSetting.nothingFailed, add: nil, reset: .act("Reset…", asks: .clearingTroubles) { [self] in await setAside(nil) })
    }

    private func teaching(_ page: PhonePage) async -> (title: String, rows: [SettingRow])? {
        let id = UUID(uuidString: page.item), pronouns = status.profile.pronouns, howLabel = Lesson.howLabel(pronouns)
        let lesson = await lessons.all.first { $0.id == id }, trouble = await troubles().first { $0.id == id }
        guard page.kind == "new" || lesson != nil || trouble != nil else { return nil }
        return (Lesson.title(isNew: lesson == nil, pronouns), [
            SettingRow(PhoneSetting(.learned, Lesson.whenLabel, .field, value: lesson?.when ?? trouble?.said ?? "").with(\.hint, Lesson.whenHint)),
            SettingRow(PhoneSetting(.learned, howLabel, .field, value: lesson?.how ?? "").with(\.hint, Lesson.howHint)),
            SettingRow(PhoneSetting(.learned, Lesson.limits(pronouns) + ".", .note)),
            SettingRow(PhoneSetting(.learned, "", .info, key: "save"), [
                .opens("Cancel", ""),
                .sends("Save", [Lesson.whenLabel, howLabel]) { [self] typed in
                    let when = typed[Lesson.whenLabel] ?? "", how = typed[howLabel] ?? ""
                    guard Lesson.isFilled(when, how) else { throw SamanthaCore.Problem("Fill in both.") }
                    await teach(lesson?.id, when: when, how: how)
                    return nil
                },
            ]).section(),
        ])
    }

    var historyRow: SettingRow { SettingRow(PhoneSetting(.privacy, "Show History…", note: PhoneSetting.aboutHistory, .info), [.opens("Show History…", "history")]) }

    var keptRows: [SettingRow] {
        [
            SettingRow(PhoneSetting(.privacy, "Show Memories…", note: PhoneSetting.aboutMemories, .info), [.opens("Show Memories…", "memories")]),
            SettingRow(PhoneSetting(.privacy, SentList.title, note: "To \(AISettings.receiver(ai.connection)), and what never is", .info), [.opens(SentList.title, "sent")]).section(),
        ]
    }

    private static let daysAtOnce = 7

    private func past(_ page: PhonePage) async -> [SettingRow] {
        let search = page.fields["Search"] ?? "", most = Self.daysAtOnce * (page.more + 1), kept = preferences.values.historyDays
        let days = await history.days(matching: search, limit: most)
        func row(_ moment: Moment) -> SettingRow {
            let at = moment.at.formatted(date: .omitted, time: .shortened), shown = PhoneSetting(.privacy, moment.text, note: moment.note, .moment, value: "\(moment.who), \(at)", key: moment.id.uuidString)
            return SettingRow(shown.with(\.symbol, moment.kind.rawValue).with(\.isProblem, moment.kind == .failed ? true : nil))
        }
        var rows = [SettingRow(PhoneSetting(.privacy, "Search", .search, value: search).with(\.hint, "Search history").with(\.isLive, true))]
        for day in days { rows += day.moments.map(row).titled(Conversations.title(day.date)) }
        if days.isEmpty {
            let nothing = search.isEmpty ? kept == 0 ? "History is off." : Conversations.empty : "Nothing found for “\(search)”."
            rows.append(SettingRow(PhoneSetting(.privacy, nothing, .note, key: "nothing")))
        }
        if days.count == most { rows.append(SettingRow(PhoneSetting(.privacy, "", .info, key: "older"), [.act("Show older days") { [remote] in remote.showMore() }]).section()) }
        let clear = SettingRow.Press.act("Clear…", asks: .clearingHistory) { [self] in try await clearHistory() }
        return rows + [SettingRow(PhoneSetting(.privacy, "", note: Conversations.kept(kept), .info, key: "clear"), days.isEmpty ? [] : [clear]).section()]
    }

    private func notes() async -> [SettingRow] {
        let notes = await recall.notes.reversed(), isOn = preferences.values.remembers, profile = status.profile
        guard !notes.isEmpty else { return [SettingRow(PhoneSetting(.privacy, isOn ? Memories.empty(profile) : "Memory is off.", .note))] }
        let rows = notes.map { note in
            SettingRow(PhoneSetting(.privacy, note.text, .moment, value: Recall.dated(note), key: note.id.uuidString), [.act("Forget") { [self] in await forget(note.id) }])
        }
        return rows + [
            SettingRow(PhoneSetting(.privacy, Memories.use(isOn: isOn, profile), .note)),
            SettingRow(PhoneSetting(.privacy, "", .info, key: "all"), [.act("Forget All…", asks: .forgettingMemories) { [self] in await forget(nil) }]).section(),
        ]
    }

    private var sent: [SettingRow] {
        func list(_ title: String, _ lines: [String]) -> [SettingRow] {
            lines.map { SettingRow(PhoneSetting(.privacy, $0, .info)) }.titled(title)
        }
        return list("Sent to \(AISettings.receiver(ai.connection))", SentList.sent) + list("Never sent", SentList.never)
            + [SettingRow(PhoneSetting(.privacy, SentList.throughRemote(status.profile.name), .note))]
    }

    var aboutPermissions: SettingRow { SettingRow(PhoneSetting(.permissions, "macOS changes these only on the Mac’s own screen, under Privacy & Security in System Settings.", .note)) }
}

extension [SettingRow] {
    fileprivate func titled(_ title: String = "") -> Self {
        var rows = self
        if let first { rows[0] = first.section(title) }
        return rows
    }
}
