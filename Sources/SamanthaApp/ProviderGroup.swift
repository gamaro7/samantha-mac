import Foundation
import SamanthaBrain
import SamanthaCore

@MainActor
struct ProviderGroup {
    enum Choice: Hashable { case use(Connection.Provider), usage(URL), connect(Connection.Provider), billing(URL), leave(Connection.Provider) }

    let providers: [Connection.Provider]
    let ai: AISettings

    var keyed: Connection.Provider { providers[0] }
    var planned: Connection.Provider? { providers.first { $0.plan != nil } }
    var connected: [Connection.Provider] { providers.filter(ai.connected.contains) }
    var shown: Connection.Provider? { connected.first { $0 == ai.connection?.provider } ?? connected.last }
    var isInUse: Bool { shown != nil && shown == ai.connection?.provider }
    var isLocal: Bool { keyed == .local }
    var isSigningIn: Bool { ai.isChecking && ai.draft != nil && ai.draft?.provider == planned }
    var start: String { isLocal ? "Set up" : planned == nil ? "Add key" : "Connect" }
    var hint: String { "Paste your \(keyed.name) key" }
    var getOne: String { isLocal ? "Get Ollama" : "Get a key" }

    static let aboutCloud = "What you say goes there as text, and the screen when a request needs it. Keys and sign-ins stay on this Mac."

    static func aboutOwn(_ local: LocalModel?) -> String {
        guard let local, !local.staysOnThisMac else { return "Nothing you say goes to an AI cloud." }
        return "What you say goes to \(Connection(.local, local: local).receiver) as text, and the screen when a request needs it."
    }

    static let aboutModels = "Found on that server. It must read pictures and use tools"

    var about: String {
        if isSigningIn { return planned == .chatGPT ? "Finish signing in, in your browser" : "Trying your plan" }
        guard let shown else { return isLocal ? "Ollama, LM Studio or llama.cpp" : planned == nil ? "Not connected" : "Your plan or an API key" }
        if shown.plan != nil { return ([shown.name] + [detail(of: shown)].filter { !$0.isEmpty }).joined(separator: ", ") }
        guard isLocal else { return "Key saved on this Mac" }
        guard let local = ai.local else { return "" }
        let place = local.isCloud ? "in Ollama’s cloud" : "at \([local.host, local.server.port.map(String.init)].compactMap(\.self).joined(separator: ":"))"
        return isInUse ? place.prefix(1).uppercased() + place.dropFirst() : "\(local.name), \(place)"
    }

    func detail(of provider: Connection.Provider) -> String { provider.plan?.program.map { "through \($0.name)" } ?? (provider == .chatGPT ? ai.planAccount ?? "" : "Key saved on this Mac") }

    func aboutPlan(_ plan: Plan) -> String {
        guard let program = plan.program else { return "No key needed" }
        return switch ai.programs[plan] {
        case .usesPlan: "Through \(program.name), signed in on this Mac"
        case .signedOut: "Sign in to \(program.name) first: run \(program.command) in Terminal, then come back"
        case .usesKey: "\(program.name) uses an API key on this Mac, so this would be billed. Sign in to it with your plan first"
        case .missing: "To use it, install the latest \(program.name) for Mac"
        case .otherBuild: "This is \(program.name)’s unified build, which can’t use your plan here. Run \(program.command) update --legacy-stable in Terminal, then come back"
        case nil: "Looking for \(program.name) on this Mac"
        }
    }

    var welcome: (title: String, words: String) {
        let name = planned?.name ?? "plan"
        return ("You’re using your \(name)", "What you ask uses your \(name), shared with your other apps.\nSee or limit it in \(planned?.plan?.rawValue ?? "its")’s settings.")
    }

    var choices: [[Choice]] {
        let plan = planned.flatMap { connected.contains($0) ? $0.billingPage.map(Choice.usage) : .connect($0) }
        let billing = connected.contains(keyed) ? keyed.billingPage.map(Choice.billing) : nil
        return [connected.count > 1 ? connected.reversed().map(Choice.use) : [], [plan, .connect(keyed), billing].compactMap(\.self), connected.reversed().map(Choice.leave)].filter { !$0.isEmpty }
    }

    func name(of choice: Choice) -> String {
        switch choice {
        case .use(let provider): provider.plan == nil ? "API key" : provider.name
        case .usage: "Manage usage"
        case .connect(let provider): provider.plan.map { "Connect your \($0.rawValue) plan…" } ?? (!connected.contains(provider) ? "Add an API key…" : isLocal ? "Change server…" : "Change key…")
        case .billing: "Billing"
        case .leave(let provider): isLocal ? "Remove…" : provider.plan == nil ? "Remove key…" : provider == .chatGPT ? "Sign out…" : "Stop using the plan…"
        }
    }

    func leaving(_ provider: Connection.Provider) -> Question {
        let title = isLocal ? "Remove \(ai.local?.name ?? "the model")?" : provider.plan.map { $0 == .chatGPT ? "Sign out of ChatGPT?" : "Stop using your \($0.rawValue) plan?" } ?? "Remove your \(keyed.name) key?"
        return Question(title, detail: afterLeaving(provider), yes: isLocal ? "Remove" : provider.plan == nil ? "Remove Key" : provider == .chatGPT ? "Sign Out" : "Stop Using It", no: "Keep it", isGrave: true)
    }

    private func afterLeaving(_ provider: Connection.Provider) -> String {
        let gone = isLocal ? "Samantha stops using it, and it stays on its server" : provider.plan == nil ? "It is deleted from this Mac" : "Samantha can’t use your plan any more"
        guard ai.connection?.provider == provider else { return gone + "." }
        if let other = ai.next(after: provider) { return "\(gone), and Samantha switches to \(other == .local ? other.company : other.name)." }
        return "\(gone).\nUntil you \(isLocal || provider.plan != nil ? "choose an AI" : "add a key"), only instant commands work."
    }
}

extension Plan {
    var program: (name: String, command: String, installing: URL?)? {
        switch self {
        case .claude: ("Claude Code", "claude", URL(string: "https://code.claude.com/docs/en/setup#install-claude-code"))
        case .grok: ("Grok Build", "grok", Updates.repository.flatMap { URL(string: "https://github.com/\($0)#your-grok-plan") })
        case .chatGPT: nil
        }
    }
}
