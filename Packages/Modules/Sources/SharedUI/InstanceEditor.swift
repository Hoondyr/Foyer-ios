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

    @State private var name: String
    @State private var address: String
    @State private var apiKey = ""
    @State private var isEnabled: Bool
    @State private var revealKey = false
    @State private var test: TestState = .idle
    @State private var saveError: String?

    public init(mode: Mode) {
        self.mode = mode
        _name = State(initialValue: mode.existing?.name ?? mode.kind.displayName)
        _address = State(initialValue: mode.existing?.baseURL.absoluteString ?? "")
        _isEnabled = State(initialValue: mode.existing?.isEnabled ?? true)
    }

    private var normalizedURL: URL? { try? ServerURL.normalize(address) }
    private var isEditing: Bool { mode.existing != nil }
    private var trimmedKey: String { apiKey.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSave: Bool {
        normalizedURL != nil && !name.trimmingCharacters(in: .whitespaces).isEmpty && (isEditing || !trimmedKey.isEmpty)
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

                Section {
                    Button {
                        Task { await runTest() }
                    } label: {
                        HStack {
                            Text("Test Connection")
                            Spacer()
                            testStatus
                        }
                    }
                    .disabled(normalizedURL == nil || test == .testing || (trimmedKey.isEmpty && !isEditing))
                    if isEditing {
                        Toggle("Enabled", isOn: $isEnabled)
                    }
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
            .onChange(of: apiKey) { test = .idle }
        }
    }

    @ViewBuilder private var testStatus: some View {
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
        do {
            let version = try await module.testConnection(baseURL: url, apiKey: key, context: environment.context)
            test = .success(version)
        } catch {
            test = .failure(error.userMessage)
        }
    }

    private func save() {
        guard let url = normalizedURL else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        do {
            if var instance = mode.existing {
                instance.name = trimmedName
                instance.baseURL = url
                instance.isEnabled = isEnabled
                try environment.instances.update(instance, apiKey: trimmedKey.isEmpty ? nil : trimmedKey)
            } else {
                let instance = ServiceInstance(kindID: mode.kind.id, name: trimmedName, baseURL: url)
                try environment.instances.add(instance, apiKey: trimmedKey)
            }
            dismiss()
        } catch {
            saveError = "The API key couldn't be saved to the Keychain."
        }
    }
}
