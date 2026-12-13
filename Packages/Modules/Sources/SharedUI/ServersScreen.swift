import Core
import SwiftUI

/// Where a machine card leads: its machine screen, from the module that knows it.
struct MachineRoute: Hashable {
    let machine: MachineSummary
}

/// The Servers tab: a card per machine from every machine source (Beszel today), refreshed
/// every 30 seconds while on screen.
public struct ServersScreen: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.serversPopToRoot) private var popToRoot
    @Environment(\.openURL) private var openURL
    @State private var model = MachinesModel(sources: [])
    @State private var loadedFor: [InstanceLoadKey]?
    @State private var path = NavigationPath()
    @AppStorage("servers.cardDisks") private var diskChoices = CardDiskChoices()

    public init() {}

    public var body: some View {
        NavigationStack(path: $path) {
            content
                .serversSwitchInset()
                .navigationTitle("Servers")
                .navigationDestination(for: MachineRoute.self) { route in
                    machineScreen(route.machine)
                }
        }
        .task(id: reloadKey) {
            if loadedFor != reloadKey {
                model = MachinesModel(sources: sources.map { (server: ServerTag(id: $0.instance.id, name: $0.instance.name), source: $0.source) })
                loadedFor = reloadKey
            }
            // Beszel's agents report about once a minute; every 30 seconds keeps cards fresh.
            while !Task.isCancelled {
                await model.load()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .onChange(of: popToRoot) { path = NavigationPath() }
    }

    @ViewBuilder private var content: some View {
        if sources.isEmpty {
            ContentUnavailableView(
                "No Servers", systemImage: "server.rack",
                description: Text("Add Beszel, Portainer or an SSH host in Settings.")
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ServerFailuresBanner(failures: model.failures)
                    switch model.machines {
                    case .idle, .loading(previous: nil):
                        ProgressView().padding(.top, 40)
                    case let .failed(error, previous: nil):
                        ContentUnavailableView(
                            "Can't Load Servers", systemImage: "xmark.octagon",
                            description: Text(error.userMessage)
                        )
                    default:
                        let machines = model.machines.value ?? []
                        if machines.isEmpty {
                            ContentUnavailableView("No Machines", systemImage: "server.rack",
                                                   description: Text("Beszel isn't watching any systems yet."))
                        }
                        ForEach(machines) { machine in
                            NavigationLink(value: MachineRoute(machine: machine)) {
                                MachineCard(machine: machine, disks: machine.cardDisks(chosen: diskChoices.chosen(for: machine.id)))
                            }
                            .buttonStyle(.plain)
                            .contextMenu { menu(for: machine) }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .refreshable { await model.load() }
        }
    }

    @ViewBuilder private func menu(for machine: MachineSummary) -> some View {
        if let instance = instance(for: machine) {
            let base = environment.activeRoutes[instance.id] ?? instance.baseURL
            if let link = environment.registry.module(for: instance.kindID)?.kind.machineLink {
                Button("Open in \(environment.registry.module(for: instance.kindID)?.kind.displayName ?? "Web UI")", systemImage: "safari") {
                    openURL(base.appending(path: link.replacingOccurrences(of: "{id}", with: machine.id.key)))
                }
            }
        }
        if machine.disks.count > 1 {
            let shown = machine.cardDisks(chosen: diskChoices.chosen(for: machine.id)).map(\.name)
            Menu("Disks on Card", systemImage: "internaldrive") {
                ForEach(machine.disks, id: \.name) { disk in
                    Toggle(disk.name, isOn: Binding(
                        get: { shown.contains(disk.name) },
                        set: { _ in diskChoices.toggle(disk.name, for: machine) }
                    ))
                    .disabled(shown == [disk.name])
                }
            }
        }
    }

    @ViewBuilder private func machineScreen(_ machine: MachineSummary) -> some View {
        if let instance = instance(for: machine),
           let screen = environment.registry.module(for: instance.kindID)?.machineScreen(for: machine, instance: instance, context: environment.context) {
            screen
        } else {
            ContentUnavailableView("Server Removed", systemImage: "server.rack")
        }
    }

    private func instance(for machine: MachineSummary) -> ServiceInstance? {
        environment.enabledInstances().first { $0.id == machine.id.server }
    }

    private var sources: [(instance: ServiceInstance, source: any MachineSource)] {
        environment.machineSources()
    }

    /// Rebuild when machine servers are added, removed, toggled, given a new login or switch URL.
    private var reloadKey: [InstanceLoadKey] {
        sources.map {
            InstanceLoadKey(instance: $0.instance, revision: environment.instances.revision, route: environment.routeRevision(for: $0.instance.id))
        }
    }
}

extension EnvironmentValues {
    /// Bumped when the Servers tab is tapped while shown, so it goes back to the cards.
    @Entry public var serversPopToRoot = 0
}
