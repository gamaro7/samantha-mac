import CoreImage.CIFilterBuiltins
import SamanthaRemote
import SwiftUI

struct RemotePane: View {
    @Bindable var preferences: Preferences
    let remote: RemoteService
    let name: String
    @State private var forgetting: PairedDevice?

    private var isOn: Bool { preferences.values.isRemoteOn }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { isOn }, set: { turn($0) })) {
                    Text("Remote")
                    Text(remote.summary(isOn: isOn, name))
                }
                .disabled(RemoteService.unavailable != nil && !isOn)
            }
            PairingCard(remote: remote)
            if isOn {
                Section("Passkeys") {
                    ForEach(remote.devices) { device in
                        LabeledContent {
                            Button("Forget…") { forgetting = device }
                        } label: {
                            ForEach(device.browsers, id: \.name) { browser in
                                Label {
                                    HStack {
                                        Text(browser.name)
                                        Text(remote.visitor == device.id && browser.name == device.name ? "Connected now" : Self.day(browser.lastUsed)).font(.callout).foregroundStyle(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: symbol(for: browser.name))
                                }
                            }
                            if let reach = device.reach { Text(reach).font(.callout).foregroundStyle(.secondary) }
                        }
                    }
                    HStack {
                        Spacer()
                        Button("Add a passkey…") { Task { await remote.pairPhone() } }.disabled(remote.pairing != .idle)
                    }
                }
                Section("While you’re connected") {
                    Toggle(isOn: $preferences.values.hasCover) { rowTitle(.cover(preferences.values)) }
                    Picker(selection: $preferences.values.coverLook) {
                        ForEach(Cover.Look.allCases, id: \.self) { Text($0.rawValue) }
                    } label: {
                        rowTitle(.coverShows(preferences.values))
                    }
                    .disabled(!preferences.values.hasCover)
                    LabeledContent {
                        Button("Change…") { remote.askForPassword() }.disabled(remote.pairing != .idle || !remote.canSavePassword)
                    } label: {
                        rowTitle(.macPassword(remote.devices))
                    }
                }
                Section { Note("Nothing can reach this Mac while it’s asleep. Keep this Mac awake, in General, stops it from going to sleep by itself, also when it’s locked. Closing its lid or choosing Sleep can still put it to sleep. If a strict network blocks the direct link, the page says so.") }
            }
        }
        .formStyle(.grouped)
        .alert("Forget this passkey?", isPresented: Binding { forgetting != nil } set: { if !$0 { forgetting = nil } }, presenting: forgetting) { device in
            Button("Forget", role: .destructive) { remote.forget(device.id) }
            Button("Cancel", role: .cancel) {}
        } message: { Text($0.ifForgotten) }
    }

    private static func day(_ date: Date) -> String { date.formatted(Date.RelativeFormatStyle(presentation: .named, capitalizationContext: .beginningOfSentence)) }

    private func turn(_ on: Bool) {
        guard on else { return preferences.values.isRemoteOn = false }
        Task { await remote.turnOn() }
    }
}

func symbol(for device: String) -> String {
    switch device.split(separator: " ").last {
    case "iPad": "ipad"
    case "Mac", "Windows", "Linux", "Chromebook": "laptopcomputer"
    default: "iphone"
    }
}

struct PairingCard: View {
    let remote: RemoteService

    var body: some View {
        switch remote.pairing {
        case .password(let problem): Section { PasswordCard(problem: problem, cancel: { remote.cancelPairing() }, save: { await remote.save($0) }) }
        case .showing(let link, let until): Section { Scan(link: link, until: until, cancel: { remote.cancelPairing() }) }
        case .confirming(let phone, let code, let syncs): Section { Confirm(phone: phone, code: code, syncs: syncs, answer: { remote.confirm($0) }) }
        case .idle: EmptyView()
        }
    }
}

private struct PasswordCard: View {
    let problem: String?
    let cancel: () -> Void
    let save: (String) async -> Void
    @State private var typed = ""
    @State private var isChecking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your Mac’s password").font(.headline)
            Text("Unlocks this Mac through Remote.\nIt never leaves this Mac.\nOnly your passkey opens it, after Face ID or your screen lock.").foregroundStyle(.secondary)
            SecureField("Password", text: $typed).labelsHidden().textFieldStyle(.roundedBorder).onSubmit(go)
            if let problem, !isChecking { Text(problem).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", action: cancel)
                Button("Continue", action: go).buttonStyle(.borderedProminent).disabled(typed.isEmpty || isChecking)
            }
        }
        .padding(.vertical, 6)
    }

    private func go() {
        guard !typed.isEmpty, !isChecking else { return }
        isChecking = true
        Task {
            await save(typed)
            (typed, isChecking) = ("", false)
        }
    }
}

private struct Scan: View {
    let link: URL
    let until: Date
    let cancel: () -> Void
    @State private var isCopied = false

    var body: some View {
        HStack(spacing: 20) {
            if let code = Self.code(link.absoluteString) {
                Image(nsImage: code).interpolation(.none).resizable().frame(width: 168, height: 168)
                    .padding(10).background(.white, in: .rect(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Scan this code").font(.headline)
                Text("Or open the link where you want the passkey.\nWorks once, for 2 minutes").foregroundStyle(.secondary)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    ProgressView(value: max(0, until.timeIntervalSince(context.date)), total: SignIn.invitationLife)
                }
                HStack {
                    Button(isCopied ? "Link copied" : "Copy link", action: copy)
                    Button("Cancel", action: cancel)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func copy() {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(link.absoluteString, forType: .string)
        board.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        isCopied = true
    }

    private static func code(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage, let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: image, size: output.extent.size)
    }
}

private struct Confirm: View {
    let phone: String
    let code: String
    let syncs: Bool
    let answer: (Bool) -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol(for: phone)).font(.title)
            Text("“\(phone)” made a passkey").font(.headline)
            Text("Add it only if the page there shows this number." + (syncs ? "\nIt syncs, so it also works in your other browsers." : "")).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text(code).font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit()).tracking(6)
            HStack {
                Button("Don’t add") { answer(false) }
                Button("Add") { answer(true) }.buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}
