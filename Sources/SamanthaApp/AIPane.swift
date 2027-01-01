import AppKit
import SamanthaBrain
import SamanthaRemote
import SwiftUI

struct AIPane: View {
    let ai: AISettings
    let spent: Spent

    var body: some View {
        Form {
            AISections(ai: ai, hasSettings: true)
            Section("Usage") {
                if let provider = ai.connection?.provider, let plan = provider.plan, let usage = provider.billingPage {
                    LabeledContent {
                        Button("Manage usage") { NSWorkspace.shared.open(usage) }
                    } label: { rowTitle(.using(plan)) }
                }
                let used = PhoneSetting.usedToday(spent.tokens)
                LabeledContent(used.label) { Text(used.value) }
                Picker(selection: Binding { spent.limit ?? 0 } set: { spent.limit = $0 == 0 ? nil : $0 }) {
                    Text(PhoneSetting.noLimit).tag(0)
                    ForEach(PhoneSetting.dailyLimits(around: spent.limit), id: \.self) { Text(PhoneSetting.tokens($0)).tag($0) }
                } label: { rowTitle(.dailyLimit(spent.limit)) }
            }
        }
        .formStyle(.grouped)
        .onChange(of: ai.knowsModels, initial: true) { Task { await ai.findOffered() } }
    }
}

struct AISections: View {
    let ai: AISettings
    var hasSettings = false

    var body: some View {
        Section {
            rows([.local])
        } header: { Text("On this Mac") } footer: { Note(ProviderGroup.aboutOwn(ai.local)) }
        Section {
            ForEach(Connection.Provider.cloud, id: \.self, content: rows)
        } header: { Text("Cloud") } footer: { Note(ProviderGroup.aboutCloud) }
    }

    @ViewBuilder private func rows(_ providers: [Connection.Provider]) -> some View {
        ProviderRow(providers: providers, ai: ai)
        if hasSettings, ProviderGroup(providers: providers, ai: ai).isInUse, let connection = ai.connection {
            ModelRows(ai: ai, connection: connection).padding(.leading, 24)
        }
    }
}

private struct ModelRows: View {
    let ai: AISettings, connection: Connection

    var body: some View {
        if let row = PhoneSetting.model(ai) {
            if let model = ai.model {
                if ai.trying == nil, row.tags != nil {
                    LabeledContent { ModelButton(ai: ai, row: row) } label: { rowTitle(row, isProblem: row.isProblem == true) }
                } else if ai.trying == nil {
                    Picker(selection: Binding { model } set: { ai.choose($0) }) {
                        ForEach(ai.models, id: \.self) { choice in
                            Text(choice.inFull(connection)).tag(choice)
                            if choice == .automatic { Divider() }
                        }
                    } label: { rowTitle(row, isProblem: row.isProblem == true) } currentValueLabel: { Text(model.name) }
                } else {
                    LabeledContent {
                        HStack {
                            ProgressView().controlSize(.small)
                            Button("Cancel") { ai.stopTrying() }
                        }
                    } label: { rowTitle(row) }
                }
            } else { LabeledContent { Text(row.value) } label: { rowTitle(row) } }
        }
        let thinking = PhoneSetting.thinking(connection)
        Picker(selection: Binding { connection.level } set: { ai.setThinking($0) }) {
            ForEach(PhoneSetting.levels(of: connection), id: \.0) { Text($0.1).tag($0.0) }
        } label: { rowTitle(thinking) }
        .disabled(thinking.isDisabled)
    }
}

struct ProviderRow: View {
    let providers: [Connection.Provider]
    let ai: AISettings
    @State private var key = ""
    @State private var server = LocalModel.ollama.absoluteString
    @State private var model = ""
    @State private var billions: Double?
    @State private var leaving: Connection.Provider?

    private var group: ProviderGroup { ProviderGroup(providers: providers, ai: ai) }
    private var keyed: Connection.Provider { group.keyed }
    private var planned: Connection.Provider? { group.planned }
    private var isOpen: Bool { ai.draft.map { providers.contains($0.provider) } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent {
                HStack {
                    if group.isSigningIn { ProgressView().controlSize(.small) }
                    if group.isInUse, !group.isSigningIn { Text("In use").foregroundStyle(.secondary) }
                    if isOpen { Button("Cancel") { key = ""; ai.cancel() } } else { buttons }
                }
            } label: {
                Text(keyed.name)
                Text(group.about)
            }
            if isOpen, !group.isSigningIn { fields }
        }
        .onChange(of: isOpen) {
            key = ""
            server = (ai.local?.server ?? LocalModel.ollama).absoluteString
        }
        .confirmationDialog(leaving.map { group.leaving($0).text } ?? "", isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, presenting: leaving) { provider in
            Button(group.leaving(provider).yes, role: .destructive) { ai.disconnect(provider) }
        } message: { provider in
            Text(group.leaving(provider).detail ?? "")
        }
        .alert(group.welcome.title, isPresented: Binding { ai.isNewToPlan && planned == ai.connection?.provider } set: { ai.isNewToPlan = $0 }) {
            Button("Got it") {}
            Button("Manage usage") { if let usage = planned?.billingPage { NSWorkspace.shared.open(usage) } }
        } message: {
            Text(group.welcome.words)
        }
    }

    @ViewBuilder private var buttons: some View {
        if let shown = group.shown {
            if !group.isInUse { Button("Use") { ai.use(shown) } }
            Menu {
                ForEach(group.choices, id: \.self) { part in
                    if part != group.choices.first { Divider() }
                    ForEach(part, id: \.self) { item($0) }
                }
            } label: { Image(systemName: "ellipsis").accessibilityLabel("More for \(keyed.name)") }
                .menuIndicator(.hidden)
                .fixedSize()
        } else {
            Button(group.start) { ai.edit(keyed) }
        }
    }

    @ViewBuilder private func item(_ choice: ProviderGroup.Choice) -> some View {
        let name = group.name(of: choice)
        switch choice {
        case .use(let provider): Toggle(name, isOn: Binding { provider == ai.connection?.provider } set: { _ in ai.use(provider) })
        case .usage(let page), .billing(let page): Button(name) { NSWorkspace.shared.open(page) }
        case .connect(let provider): Button(name) { ai.edit(provider) }
        case .leave(let provider): Button(name) { leaving = provider }
        }
    }

    @ViewBuilder private var fields: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let planned, let plan = planned.plan, group.connected.isEmpty || ai.draft?.provider == planned {
                planField(planned, plan)
                if group.connected.isEmpty { Divider() }
            }
            if group.connected.isEmpty || ai.draft?.provider == keyed {
                if group.isLocal { localFields } else { keyField }
                HStack {
                    Link(group.getOne, destination: keyed.keyPage)
                    Spacer()
                    if ai.isChecking { ProgressView().controlSize(.small) }
                    Button("Connect", action: connect).buttonStyle(.borderedProminent).disabled(ai.isChecking || (group.isLocal ? model.isEmpty : key.isEmpty))
                }
            }
            if let problem = ai.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func planField(_ provider: Connection.Provider, _ plan: Plan) -> some View {
        LabeledContent {
            if let program = plan.program {
                switch ai.programs[plan] {
                case .usesPlan: Button("Use this plan") { ai.usePlan(provider) }.buttonStyle(.borderedProminent).disabled(ai.isChecking)
                case .signedOut, .otherBuild: Button("Open Terminal") { NSWorkspace.shared.open(URL(filePath: "/System/Applications/Utilities/Terminal.app")) }
                case .missing: if let page = program.installing { Link("How to install", destination: page) }
                case .usesKey, nil: EmptyView()
                }
            } else { Button("Continue with ChatGPT") { ai.signIn() }.buttonStyle(.borderedProminent).tint(.black).disabled(ai.isChecking) }
        } label: {
            Text("Your \(plan.rawValue) plan")
            Text(group.aboutPlan(plan)).fixedSize(horizontal: false, vertical: true)
        }
        .task { await ai.findProgram(of: provider) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await ai.findProgram(of: provider) } }
    }

    private var keyField: some View {
        LabeledContent(planned == nil ? "API key" : "Or an API key") {
            SecureField("API key", text: $key, prompt: Text(group.hint))
                .labelsHidden().textFieldStyle(.roundedBorder).onSubmit(connect)
        }
    }

    @ViewBuilder private var localFields: some View {
        LabeledContent("Server") {
            TextField("Server", text: $server, prompt: Text(LocalModel.ollama.absoluteString))
                .labelsHidden().textFieldStyle(.roundedBorder).onSubmit(connect)
        }
        .task(id: server) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await ai.findModels(at: server)
        }
        LabeledContent {
            Picker("Model", selection: $model) {
                ForEach(ai.localModels, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().fixedSize().disabled(ai.localModels.isEmpty)
        } label: {
            Text("Model")
            Text(ProviderGroup.aboutModels.aSentencePerLine)
        }
        .onChange(of: ai.localModels, initial: true) {
            if !ai.localModels.contains(model) { model = ai.localModels.first { $0 == ai.local?.name } ?? ai.localModels.first ?? "" }
        }
        .task(id: model) { billions = await ai.billions(of: model, at: server) }
        if let note = LocalModel.note(billions) {
            Text(note.aSentencePerLine).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func connect() { group.isLocal ? ai.connect(server: server, model: model) : ai.connect(key: key) }
}
