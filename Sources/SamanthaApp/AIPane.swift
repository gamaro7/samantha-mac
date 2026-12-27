import AppKit
import SamanthaBrain
import SamanthaRemote
import SwiftUI

struct AIPane: View {
    let ai: AISettings
    let spent: Spent

    var body: some View {
        Form {
            Section {
                ForEach(Connection.Provider.rows, id: \.self) { ProviderRow(providers: $0, ai: ai) }
            } footer: {
                Note("Keys and sign-ins stay on this Mac, with Samantha’s settings. What you say goes to the AI in use as text, and the screen when a request needs it.")
            }
            Section {
                let thinking = PhoneSetting.thinking(ai.connection)
                Picker(selection: Binding { ai.connection?.level } set: { ai.setThinking($0) }) {
                    ForEach(PhoneSetting.levels(of: ai.connection), id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(thinking) }
                .disabled(thinking.isDisabled)
                if let provider = ai.connection?.provider, let plan = provider.plan, let usage = provider.billingPage {
                    LabeledContent {
                        Button("Manage usage") { NSWorkspace.shared.open(usage) }
                    } label: {
                        Text("Using \(plan.rawValue) plan")
                        Text("Shared with your other apps")
                    }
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

    private var keyed: Connection.Provider { providers[0] }
    private var planned: Connection.Provider? { providers.first { $0.plan != nil } }
    private var connected: [Connection.Provider] { providers.filter(ai.connected.contains) }
    private var shown: Connection.Provider? { connected.first { $0 == ai.connection?.provider } ?? connected.last }
    private var isInUse: Bool { shown != nil && shown == ai.connection?.provider }
    private var isOpen: Bool { ai.draft.map { providers.contains($0.provider) } ?? false }
    private var isLocal: Bool { keyed == .local }
    private var isSigningIn: Bool { ai.isChecking && ai.draft?.provider == planned }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent {
                HStack {
                    if isSigningIn { ProgressView().controlSize(.small) }
                    if isInUse, !isSigningIn { Text("In use").foregroundStyle(.secondary) }
                    if isOpen { Button("Cancel") { key = ""; ai.cancel() } } else { buttons }
                }
            } label: {
                Text(keyed.name)
                Text(isSigningIn ? planned == .chatGPT ? "Finish signing in, in your browser" : "Trying your plan" : about)
            }
            if isOpen, !isSigningIn { fields }
        }
        .onChange(of: isOpen) {
            key = ""
            server = (ai.local?.server ?? LocalModel.ollama).absoluteString
        }
        .confirmationDialog(leavingTitle, isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, presenting: leaving) { provider in
            Button(isLocal ? "Remove" : provider.plan == nil ? "Remove Key" : provider == .chatGPT ? "Sign Out" : "Stop Using It", role: .destructive) { ai.disconnect(provider) }
        } message: { provider in
            Text(afterLeaving(provider))
        }
        .alert("You’re using your \(planned?.name ?? "plan")", isPresented: Binding { ai.isNewToPlan && planned == ai.connection?.provider } set: { ai.isNewToPlan = $0 }) {
            Button("Got it") {}
            Button("Manage usage", action: manageUsage)
        } message: {
            Text("What you ask uses your \(planned?.name ?? "plan"), shared with your other apps.\nSee or limit it in \(planned?.plan?.rawValue ?? "its")’s settings.")
        }
    }

    private var leavingTitle: String {
        if isLocal { return "Remove \(ai.local?.name ?? "the model")?" }
        return leaving?.plan.map { $0 == .chatGPT ? "Sign out of ChatGPT?" : "Stop using your \($0.rawValue) plan?" } ?? "Remove your \(keyed.name) key?"
    }

    private func afterLeaving(_ provider: Connection.Provider) -> String {
        let gone = isLocal ? "Samantha stops using it, and it stays on its server" : provider.plan == nil ? "It is deleted from this Mac" : "Samantha can’t use your plan any more"
        guard ai.connection?.provider == provider else { return gone + "." }
        if let other = ai.next(after: provider) { return "\(gone), and Samantha switches to \(other == .local ? other.company : other.name)." }
        return "\(gone).\nUntil you \(isLocal || provider.plan != nil ? "choose an AI" : "add a key"), only instant commands work."
    }

    private var about: String {
        guard let shown else { return isLocal ? "Ollama, LM Studio or llama.cpp" : planned == nil ? "Not connected" : "Your plan or an API key" }
        if shown == .claudePlan { return "\(shown.name), through Claude Code" }
        if shown.plan != nil { return [shown.name, ai.planAccount].compactMap(\.self).joined(separator: ", ") }
        guard isLocal else { return "Key saved on this Mac" }
        guard let local = ai.local else { return "" }
        let place = local.staysOnThisMac ? nil : local.isCloud ? "in Ollama’s cloud" : "at \(local.host)"
        return [local.name, place, LocalModel.isSmall(local.billions) ? LocalModel.strengths : nil].compactMap { $0 }.joined(separator: ", ")
    }

    @ViewBuilder private var buttons: some View {
        if let shown {
            if !isInUse { Button("Use") { ai.use(shown) } }
            Menu { choices } label: { Image(systemName: "ellipsis").accessibilityLabel("More for \(keyed.name)") }
                .menuIndicator(.hidden)
                .fixedSize()
        } else {
            Button(isLocal ? "Set up" : planned == nil ? "Add key" : "Connect") { ai.edit(keyed) }
        }
    }

    @ViewBuilder private var choices: some View {
        if connected.count > 1 {
            ForEach(connected.reversed(), id: \.self) { choice in
                Toggle(choice.plan == nil ? "API key" : choice.name, isOn: Binding { choice == ai.connection?.provider } set: { _ in ai.use(choice) })
            }
            Divider()
        }
        if let planned, let plan = planned.plan {
            if connected.contains(planned) { Button("Manage usage", action: manageUsage) } else { Button("Connect your \(plan.rawValue) plan…") { ai.edit(planned) } }
        }
        if connected.contains(keyed) {
            Button(isLocal ? "Change model…" : "Change key…") { ai.edit(keyed) }
            if let billing = keyed.billingPage { Button("Billing") { NSWorkspace.shared.open(billing) } }
        } else {
            Button("Add an API key…") { ai.edit(keyed) }
        }
        Divider()
        if let planned, connected.contains(planned) { Button(planned == .chatGPT ? "Sign out…" : "Stop using the plan…") { leaving = planned } }
        if connected.contains(keyed) { Button(isLocal ? "Remove…" : "Remove key…") { leaving = keyed } }
    }

    private func manageUsage() {
        if let usage = planned?.billingPage { NSWorkspace.shared.open(usage) }
    }

    @ViewBuilder private var fields: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let planned, let plan = planned.plan, connected.isEmpty || ai.draft?.provider == planned {
                planField(plan)
                if connected.isEmpty { Divider() }
            }
            if connected.isEmpty || ai.draft?.provider == keyed {
                if isLocal { localFields } else { keyField }
                HStack {
                    Link(isLocal ? "Get Ollama" : "Get a key", destination: keyed.keyPage)
                    Spacer()
                    if ai.isChecking { ProgressView().controlSize(.small) }
                    Button("Connect", action: connect).buttonStyle(.borderedProminent).disabled(ai.isChecking || (isLocal ? model.isEmpty : key.isEmpty))
                }
            }
            if let problem = ai.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func planField(_ plan: Plan) -> some View {
        LabeledContent {
            switch (plan, ai.claudeCode) {
            case (.chatGPT, _): Button("Continue with ChatGPT") { ai.signIn() }.buttonStyle(.borderedProminent).tint(.black).disabled(ai.isChecking)
            case (.claude, .usesPlan): Button("Use this plan") { ai.useClaudePlan() }.buttonStyle(.borderedProminent).disabled(ai.isChecking)
            case (.claude, .signedOut): Button("Open Terminal") { NSWorkspace.shared.open(URL(filePath: "/System/Applications/Utilities/Terminal.app")) }
            case (.claude, .missing): Link("How to install", destination: URL(string: "https://code.claude.com/docs/en/setup#install-claude-code")!)
            case (.claude, .usesKey): EmptyView()
            }
        } label: {
            Text("Your \(plan.rawValue) plan")
            Text(aboutPlan(plan)).fixedSize(horizontal: false, vertical: true)
        }
        .task { await ai.findClaudeCode() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await ai.findClaudeCode() } }
    }

    private func aboutPlan(_ plan: Plan) -> String {
        guard plan == .claude else { return "No key needed" }
        return switch ai.claudeCode {
        case .usesPlan: "Through Claude Code, signed in on this Mac"
        case .signedOut: "Sign in to Claude Code first: run claude in Terminal, then come back"
        case .usesKey: "Claude Code uses an API key on this Mac, so this would be billed. Sign in to it with your plan first"
        case .missing: "To use it, install Claude Code for Mac"
        }
    }

    private var keyField: some View {
        LabeledContent(planned == nil ? "API key" : "Or an API key") {
            SecureField("API key", text: $key, prompt: Text("Paste your \(keyed.name) key"))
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
            Text("Found on that server.\nIt must read pictures and use tools")
        }
        .onChange(of: ai.localModels, initial: true) {
            if !ai.localModels.contains(model) { model = ai.localModels.first { $0 == ai.local?.name } ?? ai.localModels.first ?? "" }
        }
        .task(id: model) { billions = await ai.billions(of: model, at: server) }
        if let note = LocalModel.note(billions) {
            Text(note.aSentencePerLine).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func connect() { isLocal ? ai.connect(server: server, model: model) : ai.connect(key: key) }
}
