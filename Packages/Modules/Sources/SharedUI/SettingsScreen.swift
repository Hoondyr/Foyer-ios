import Core
import SwiftUI

/// Lists configured servers by service, and adds, edits or removes them.
public struct SettingsScreen: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var editing: InstanceEditor.Mode?
    @State private var pendingRemoval: ServiceInstance?
    @State private var errorMessage: String?

    public init() {}

    public var body: some View {
        List {
            ForEach(environment.registry.kinds) { kind in
                let instances = environment.instances.instances(ofKind: kind.id)
                if !instances.isEmpty {
                    Section(kind.displayName) {
                        ForEach(instances) { instance in
                            Button {
                                editing = .edit(instance, kind)
                            } label: {
                                InstanceRow(instance: instance, kind: kind)
                            }
                            .tint(.primary)
                            .swipeActions {
                                Button("Remove", systemImage: "trash", role: .destructive) {
                                    pendingRemoval = instance
                                }
                            }
                            .contextMenu {
                                Button("Edit", systemImage: "pencil") { editing = .edit(instance, kind) }
                                Button("Remove", systemImage: "trash", role: .destructive) { pendingRemoval = instance }
                            }
                        }
                    }
                }
            }

            if environment.instances.instances.isEmpty {
                Section {
                    ContentUnavailableView(
                        "No Servers",
                        systemImage: "server.rack",
                        description: Text("Add Sonarr, Radarr or another service to get started.")
                    )
                }
            }

            Section("About") {
                LabeledContent("Version", value: Self.versionString)
            }
        }
        .navigationTitle("Settings")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("Add Server", systemImage: "plus") {
                    ForEach(environment.registry.kinds) { kind in
                        Button(kind.displayName, systemImage: kind.systemImage) { editing = .add(kind) }
                    }
                }
                .disabled(environment.registry.kinds.isEmpty)
            }
        }
        .sheet(item: $editing) { mode in
            InstanceEditor(mode: mode)
        }
        .confirmationDialog(
            "Remove \(pendingRemoval?.name ?? "server")?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { instance in
            Button("Remove", role: .destructive) {
                do { try environment.instances.remove(id: instance.id) } catch { errorMessage = "Couldn't remove the server." }
            }
        } message: { _ in
            Text("Its API key is deleted from this device.")
        }
        .alert("Something Went Wrong", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    static var versionString: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

private struct InstanceRow: View {
    let instance: ServiceInstance
    let kind: ServiceKind

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kind.systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(instance.name)
                Text(instance.baseURL.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if !instance.isEnabled {
                Text("Off").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
