import SwiftUI
import ServiceManagement
import Carbon

struct SettingsView: View {
    @Bindable var settings = AppSettings.shared
    var onChange: () -> Void
    @StateObject private var tester = SourceTester()

    var body: some View {
        Form {
            Section {
                ForEach(AppSettings.Source.allCases) { source in
                    KeyRow(source: source, onChange: onChange)
                }
                HStack(alignment: .top) {
                    Button(tester.running ? "Testing…" : "Test sources") { tester.run() }
                        .disabled(tester.running || settings.providers.isEmpty)
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(tester.lines, id: \.self) { line in
                            Text(line).font(.callout).textSelection(.enabled)
                        }
                    }
                }
            } header: {
                Text("Sources")
            } footer: {
                Text("With both keys, results from each source are searched in parallel and interleaved. Keys are kept in your Keychain and checked before saving.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Content") {
                Picker("Rating", selection: $settings.rating) {
                    Text("G").tag("g")
                    Text("PG").tag("pg")
                    Text("PG-13").tag("pg-13")
                    Text("R").tag("r")
                }
            }

            Section {
                Toggle("Open gifmode at login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }))
                if settings.loginStatus == .requiresApproval {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text("Allow gifmode in Login Items to finish")
                        Spacer()
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    .font(.callout)
                }
                if let err = settings.loginError {
                    Text("❌ \(err)").font(.caption).foregroundStyle(.red)
                }
                HStack {
                    Text("Open gifmode with")
                    Spacer()
                    ShortcutRecorder()
                }
            } header: {
                Text("General")
            }

            Section {
                Toggle("Paste straight into the frontmost app", isOn: $settings.autoPaste)
                HStack {
                    Image(systemName: settings.trusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(settings.trusted ? .green : .orange)
                    Text(settings.trusted ? "Accessibility access granted" : "Needs Accessibility access to paste")
                    Spacer()
                    if !settings.trusted {
                        Button("Grant…") { settings.requestAccessibility() }
                    }
                }
                .font(.callout)
            } header: {
                Text("Sending")
            } footer: {
                Text("Press \(settings.shortcut.display) anywhere, including in Messages, to open gifmode. Without paste access, picked GIFs are copied and you press ⌘V.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 660)
        .onChange(of: settings.rating) { onChange() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            settings.refreshTrust()
            settings.refreshLoginStatus()
        }
    }
}

/// Runs each configured source on its own so you can see whether it works.
@MainActor
final class SourceTester: ObservableObject {
    @Published var lines: [String] = []
    @Published var running = false

    func run() {
        let providers = AppSettings.shared.providers
        let rating = AppSettings.shared.rating
        running = true
        lines = []
        Task {
            for p in providers {
                for kind in MediaKind.allCases {
                    let label = "\(p.name) \(kind.label.lowercased())"
                    do {
                        let gifs = try await p.fetch(kind: kind, query: "happy", offset: 0, limit: 10, rating: rating)
                        lines.append(gifs.isEmpty ? "⚠️ \(label): connected, but 0 results came back"
                                                  : "✅ \(label): \(gifs.count) results")
                    } catch {
                        lines.append("❌ \(label): \(error.localizedDescription)")
                    }
                }
            }
            running = false
        }
    }
}

/// A saved key is shown masked and can only be replaced or removed on purpose:
/// Change → type → Save (which tests the key first), or Remove → confirm.
private struct KeyRow: View {
    let source: AppSettings.Source
    var onChange: () -> Void
    @StateObject private var state = KeyRowState()
    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        let current = settings.key(source)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(source.name) key")
                Spacer()
                if state.editing {
                    EmptyView()
                } else if current.isEmpty {
                    Link("Get a key", destination: source.signupURL).font(.callout)
                    Button("Add Key…") { state.begin() }
                } else {
                    Text("•••• \(String(current.suffix(4)))")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Button("Change…") { state.begin() }
                    Button("Remove…") { state.confirmRemove = true }
                }
            }

            if state.editing {
                HStack {
                    SecureField("Paste your \(source.name) API key", text: $state.draft)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { save(force: false) }
                    Button("Cancel") { state.cancel() }
                        .keyboardShortcut(.cancelAction)
                    Button(state.testing ? "Checking…" : "Save") { save(force: false) }
                        .disabled(state.testing || state.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let err = state.error {
                    HStack(alignment: .firstTextBaseline) {
                        Text("❌ \(err)").font(.caption).foregroundStyle(.red)
                        Spacer()
                        if state.canForce {
                            Button("Save Anyway") { save(force: true) }.font(.caption)
                        }
                    }
                }
            }

            let previous = settings.previousKey(source)
            if !state.editing, !previous.isEmpty, previous != current {
                Button("Restore previous key (•••• \(String(previous.suffix(4))))") {
                    settings.restorePreviousKey(source)
                    onChange()
                    state.refresh()
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
        .confirmationDialog("Remove your \(source.name) key?", isPresented: $state.confirmRemove) {
            Button("Remove Key", role: .destructive) {
                settings.removeKey(source)
                onChange()
                state.refresh()
            }
        } message: {
            Text("gifmode will stop searching \(source.name). You can restore it afterwards with “Restore previous key”.")
        }
    }

    private func save(force: Bool) {
        let key = state.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        // A key in the wrong format can never work, so it can't be saved anyway.
        if let problem = APIKey.problem(with: key, provider: source.name) {
            state.error = problem
            state.canForce = false
            return
        }
        if force {
            commit(key)
            return
        }
        state.testing = true
        state.error = nil
        let provider = settings.provider(source, key: key)
        Task { @MainActor in
            defer { state.testing = false }
            do {
                _ = try await provider.fetch(query: "hello", offset: 0, limit: 1, rating: settings.rating)
                commit(key)
            } catch {
                state.error = "That key didn't work: \(error.localizedDescription)"
                state.canForce = true
            }
        }
    }

    private func commit(_ key: String) {
        settings.saveKey(key, for: source)
        onChange()
        state.cancel()
    }
}

@MainActor
private final class KeyRowState: ObservableObject {
    @Published var editing = false
    @Published var draft = ""
    @Published var testing = false
    @Published var error: String?
    /// Offer "Save Anyway" only when the key looked right but the test search failed (e.g. offline).
    @Published var canForce = false
    @Published var confirmRemove = false

    func begin() { draft = ""; error = nil; editing = true }
    func cancel() { draft = ""; error = nil; editing = false }
    func refresh() { objectWillChange.send() }
}

/// Click, then press the new shortcut. Escape cancels.
private struct ShortcutRecorder: View {
    @StateObject private var rec = RecorderState()
    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    rec.recording ? rec.stop() : rec.start()
                } label: {
                    Text(rec.recording ? "Press shortcut…" : settings.shortcut.display)
                        .font(.system(.body, design: .rounded).weight(.medium))
                        .frame(minWidth: 110)
                }
                .help(rec.recording ? "Press the new shortcut, or Escape to cancel" : "Click to change the shortcut")
                if settings.shortcut != .default && !rec.recording {
                    Button("Reset") {
                        rec.message = settings.applyShortcut(.default)
                    }
                    .help("Go back to \(Shortcut.default.display)")
                }
            }
            if let m = rec.message {
                Text(m).font(.caption).foregroundStyle(.orange)
            }
        }
        .onDisappear { rec.stop() }
    }
}

@MainActor
private final class RecorderState: ObservableObject {
    @Published var recording = false
    @Published var message: String?
    private var monitor: Any?

    func start() {
        message = nil
        recording = true
        // Let the current shortcut be pressed and recorded instead of opening the panel.
        HotKey.shared.unregister()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            if Int(e.keyCode) == kVK_Escape {
                self.stop()
            } else if let s = Shortcut(event: e) {
                self.finish(with: s)
            } else {
                self.message = "Include ⌘, ⌥ or ⌃ in the shortcut."
            }
            return nil
        }
    }

    private func finish(with s: Shortcut) {
        removeMonitor()
        recording = false
        message = AppSettings.shared.applyShortcut(s)
    }

    func stop() {
        guard recording else { return }
        removeMonitor()
        recording = false
        HotKey.shared.register(AppSettings.shared.shortcut)
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
