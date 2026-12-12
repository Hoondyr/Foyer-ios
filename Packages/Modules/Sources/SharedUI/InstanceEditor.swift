import Core
import SwiftUI

/// Adds or edits one server: name, address, API key, with a live connection test.
public struct InstanceEditor: View {
    public enum Mode: Identifiable {
        case add(ServiceKind)
        case edit(ServiceInstance, ServiceKind)

        public var id: String {
            switch self {
            case let .add(kind): "add-\(kind.id)"
            case let .edit(instance, _): instance.id.uuidString
            }
        }

        var kind: ServiceKind {
            switch self {
            case let .add(kind), let .edit(_, kind): kind
            }
        }

        var existing: ServiceInstance? {
            if case let .edit(instance, _) = self { instance } else { nil }
        }
    }

    private enum TestState: Equatable {
        case idle, testing, success(String), failure(String)
    }

    private let mode: Mode
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var name: String
    @State private var address: String
    @State private var apiKey = ""
    @State private var isEnabled: Bool
    @State private var revealKey = false
    @State private var fallbackAddress: String
    @State private var test: TestState = .idle
    @State private var fallbackTest: TestState = .idle
    /// What the automatic address check saw for each URL, so a failing switch can be explained.
    @State private var switchCheck: [String] = []
    @State private var saveError: String?
    /// For an add-on kind (Bazarr): which server of each linked kind it serves.
    @State private var links: [String: UUID] = [:]
    @State private var linksReady = false

    public init(mode: Mode) {
        self.mode = mode
        _name = State(initialValue: mode.existing?.name ?? mode.kind.displayName)
        let defaults = DefaultAddresses.load(from: .standard)
        _address = State(initialValue: mode.existing?.baseURL.absoluteString
            ?? DefaultAddresses.prefill(defaults.main, port: mode.kind.defaultPort))
        _fallbackAddress = State(initialValue: mode.existing.map { $0.fallbackURL?.absoluteString ?? "" }
            ?? DefaultAddresses.prefill(defaults.fallback, port: mode.kind.defaultPort))
        _isEnabled = State(initialValue: mode.existing?.isEnabled ?? true)
    }

    private var normalizedURL: URL? { try? ServerURL.normalize(address) }
    private var isEditing: Bool { mode.existing != nil }
    private var trimmedKey: String { apiKey.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var fallback: ServerURL.OptionalAddress { ServerURL.optional(fallbackAddress) }

    private var canSave: Bool {
        normalizedURL != nil && fallback != .invalid && !name.trimmingCharacters(in: .whitespaces).isEmpty && (isEditing || !trimmedKey.isEmpty)
    }

    private var addressPrompt: String {
        if let port = mode.kind.defaultPort { "http://192.168.1.10:\(port)" } else { "https://example.com" }
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Address", text: $address, prompt: Text(addressPrompt))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    if !address.isEmpty, normalizedURL == nil {
                        Text("That doesn't look like a valid address.").foregroundStyle(.red)
                    } else {
                        Text("A LAN address like \(addressPrompt) or an HTTPS address with a path both work.")
                    }
                }

                Section {
                    TextField("Fallback Address (optional)", text: $fallbackAddress, prompt: Text("https://sonarr.example.com"))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    if fallback == .invalid {
                        Text("That doesn't look like a valid address.").foregroundStyle(.red)
                    } else {
                        Text("Used when the address above doesn't answer, for example a VPN or reverse-proxy address.")
                    }
                }

                Section {
                    HStack {
                        Group {
                            if revealKey {
                                TextField("API Key", text: $apiKey)
                            } else {
                                SecureField("API Key", text: $apiKey)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .fontDesign(.monospaced)
                        Button(revealKey ? "Hide" : "Show", systemImage: revealKey ? "eye.slash" : "eye") {
                            revealKey.toggle()
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                } footer: {
                    Text(isEditing
                         ? "Leave empty to keep the saved key. Keys are stored in the Keychain."
                         : "Find it in \(mode.kind.displayName) under Settings → General. Keys are stored in the Keychain.")
                }

                if !mode.kind.links.isEmpty {
                    linkSection
                }

                if let extra = environment.registry.module(for: mode.kind.id)?.serverSettings() {
                    extra
                }

                Section {
                    Button {
                        Task { await runTest() }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Test Connection")
                                Spacer()
                                if case .valid = fallback { EmptyView() } else { statusView(test) }
                            }
                            if case .valid = fallback {
                                HStack { Text("Address").foregroundStyle(.secondary); Spacer(); statusView(test) }
                                    .font(.callout)
                                HStack { Text("Fallback").foregroundStyle(.secondary); Spacer(); statusView(fallbackTest) }
                                    .font(.callout)
                            }
                        }
                    }
                    .disabled(normalizedURL == nil || test == .testing || (trimmedKey.isEmpty && !isEditing))
                    if isEditing {
                        Toggle("Enabled", isOn: $isEnabled)
                    }
                } footer: {
                    if !switchCheck.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Automatic switching check")
                            ForEach(switchCheck, id: \.self) { Text($0) }
                        }
                        .textSelection(.enabled)
                    }
                }

                if let existing = mode.existing {
                    webSections(existing)
                }
            }
            .navigationTitle(isEditing ? name : "Add \(mode.kind.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
            .alert("Couldn't Save", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveError ?? "")
            }
            .onChange(of: address) { test = .idle }
            .onChange(of: fallbackAddress) { fallbackTest = .idle; switchCheck = [] }
            .onChange(of: apiKey) { test = .idle; fallbackTest = .idle }
            .onAppear {
                guard !linksReady else { return }
                linksReady = true
                links = mode.existing.map { $0.links ?? [:] }
                    ?? InstanceLinks.defaults(for: mode.kind, among: environment.instances.instances)
            }
        }
    }

    /// One picker per linked kind: "Sonarr Server", "Radarr Server", each with None.
    @ViewBuilder private var linkSection: some View {
        Section {
            ForEach(mode.kind.links, id: \.self) { kindID in
                let kindName = environment.registry.module(for: kindID)?.kind.displayName ?? kindID.capitalized
                Picker("\(kindName) Server", selection: Binding(get: { links[kindID] }, set: { links[kindID] = $0 })) {
                    Text("None").tag(UUID?.none)
                    ForEach(environment.instances.instances(ofKind: kindID)) { server in
                        Text(server.name).tag(UUID?.some(server.id))
                    }
                }
            }
        } header: {
            Text("Linked Servers")
        } footer: {
            Text("\(mode.kind.displayName) shows its parts on these servers' screens.")
        }
    }

    /// The web UI sections the app leaves to it, at the address that works right now.
    @ViewBuilder private func webSections(_ instance: ServiceInstance) -> some View {
        let base = environment.activeRoutes[instance.id] ?? instance.baseURL
        if !mode.kind.webLinks.isEmpty {
            Section("More in the Web UI") {
                ForEach(mode.kind.webLinks, id: \.self) { link in
                    Button(link.title, systemImage: link.systemImage) { openURL(link.url(base: base)) }
                }
            }
        }
    }

    @ViewBuilder private func statusView(_ test: TestState) -> some View {
        switch test {
        case .idle:
            EmptyView()
        case .testing:
            ProgressView()
        case let .success(version):
            Label("Connected · v\(version)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.callout)
        case let .failure(message):
            Label(message, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
                .font(.callout)
                .lineLimit(2)
        }
    }

    private func runTest() async {
        guard let url = normalizedURL, let module = environment.registry.module(for: mode.kind.id) else { return }
        let key: String
        if !trimmedKey.isEmpty {
            key = trimmedKey
        } else if let existing = mode.existing, let saved = try? environment.instances.apiKey(for: existing.id) {
            key = saved
        } else {
            test = .failure(APIError.missingAPIKey.userMessage)
            return
        }
        test = .testing
        if case let .valid(fallbackURL) = fallback {
            fallbackTest = .testing
            switchCheck = []
            // First, the same /ping check with the same time limits the app uses to pick an
            // address, before the full test warms up the connection.
            let prober = HTTPProber()
            let prefix = mode.kind.probePrefix
            async let home = prober.check(prefix.isEmpty ? url : url.appending(path: prefix), timeout: .seconds(2))
            async let away = prober.check(prefix.isEmpty ? fallbackURL : fallbackURL.appending(path: prefix), timeout: .seconds(8))
            let (homeResult, awayResult) = await (home, away)
            switchCheck = ["Address: \(homeResult.detail)", "Fallback: \(awayResult.detail)"]
            test = await Self.check(url, key: key, module: module, context: environment.context)
            fallbackTest = await Self.check(fallbackURL, key: key, module: module, context: environment.context)
        } else {
            switchCheck = []
            fallbackTest = .idle
            test = await Self.check(url, key: key, module: module, context: environment.context)
        }
    }

    private static func check(_ url: URL, key: String, module: any ServiceModule, context: ServiceContext) async -> TestState {
        do {
            return .success(try await module.testConnection(baseURL: url, apiKey: key, context: context))
        } catch {
            return .failure(error.detailedMessage)
        }
    }

    private func save() {
        guard let url = normalizedURL else { return }
        let fallbackURL: URL? = if case let .valid(value) = fallback { value } else { nil }
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        do {
            if var instance = mode.existing {
                instance.name = trimmedName
                instance.baseURL = url
                instance.fallbackURL = fallbackURL
                instance.isEnabled = isEnabled
                if !mode.kind.links.isEmpty { instance.links = links }
                try environment.instances.update(instance, apiKey: trimmedKey.isEmpty ? nil : trimmedKey)
            } else {
                let instance = ServiceInstance(
                    kindID: mode.kind.id, name: trimmedName, baseURL: url, fallbackURL: fallbackURL,
                    links: mode.kind.links.isEmpty ? nil : links
                )
                try environment.instances.add(instance, apiKey: trimmedKey)
            }
            dismiss()
        } catch {
            saveError = "The API key couldn't be saved to the Keychain."
        }
    }
}
