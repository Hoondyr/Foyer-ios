import Core
import SwiftUI

/// Where a machine card leads: its machine screen, from the module that knows it.
struct MachineRoute: Hashable {
    let machine: MachineSummary
}

/// A long-press shortcut's screen (Containers), found again by title from the card's machines.
struct ShortcutRoute: Hashable {
    let card: MachineSummary
    let title: String
}

/// The Servers tab: a card per machine from every machine source (Beszel, Portainer), with
/// Portainer environments joined to their Beszel machines, refreshed
/// every 30 seconds while on screen.
public struct ServersScreen: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.serversPopToRoot) private var popToRoot
    @Environment(\.openURL) private var openURL
    @State private var model = MachinesModel(sources: [])
    @State private var loadedFor: [InstanceLoadKey]?
    @State private var path = NavigationPath()
    @AppStorage("servers.cardDisks") private var diskChoices = CardDiskChoices()
    @AppStorage("servers.machineLinks") private var machineLinks = MachineLinks()
    @Environment(\.serversSection) private var serversSection
    @State private var overviewRefresher = OverviewRefresher()
    @Environment(\.scenePhase) private var scenePhase
    /// The Servers tab is the one showing (pushed screens inside it count).
    @State private var onScreen = false

    public init() {}

    public var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle(onlyMachine?.name ?? "Servers")
                .navigationDestination(for: MachineRoute.self) { route in
                    machineScreen(route.machine)
                }
                .navigationDestination(for: ShortcutRoute.self) { route in
                    shortcutScreen(route)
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
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        // Live numbers over SSH every 3 seconds, only while this tab is on screen and the app
        // is active (the person, 2026-12-18); leaving closes the connections.
        .task(id: LiveKey(machines: sshMachines.map(\.id), running: onScreen && scenePhase == .active)) {
            guard onScreen, scenePhase == .active else { return }
            await LiveMetricsCenter.shared.run(liveStreams())
        }
        .onChange(of: popToRoot) { path = NavigationPath() }
    }

    @ViewBuilder private var content: some View {
        if sources.isEmpty {
            ContentUnavailableView(
                "No Servers", systemImage: "server.rack",
                description: Text("Add Beszel, Portainer or an SSH host in Settings.")
            )
            .serversSwitchInset()
        } else if let only = onlyMachine {
            // One machine, one screen (the person, 2026-12-13): its tiles, then Overview's
            // links, status and warnings, with no Machines | Overview switch.
            machineScreen(only)
                .environment(\.machineFooter, MachineFooter(content: AnyView(OverviewSections(refresher: overviewRefresher))) {
                    await overviewRefresher.refresh()
                })
                .id(only.id)
                .onAppear { serversSection?.wrappedValue = ServersSection.machines.rawValue }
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
                        let machines = MachineMerge.merge(model.machines.value ?? [], links: machineLinks)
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
            .serversSwitchInset()
        }
    }

    private struct LiveKey: Hashable {
        let machines: [MachineID]
        let running: Bool
    }

    private var sshMachines: [MachineSummary] {
        (model.machines.value ?? []).filter { $0.role == .ssh }
    }

    private func liveStreams() -> [(id: MachineID, readings: AsyncStream<LiveReading>)] {
        let environment = environment
        return sshMachines.compactMap { machine in
            guard let instance = instance(for: machine),
                  let stream = environment.registry.module(for: instance.kindID)?
                      .liveMetrics(for: instance, address: { environment.activeRoutes[instance.id] ?? instance.baseURL })
            else { return nil }
            return (machine.id, stream)
        }
    }

    /// The only machine, when every source answered and there is exactly one card.
    private var onlyMachine: MachineSummary? {
        guard model.failures.isEmpty, let loaded = model.machines.value else { return nil }
        let machines = MachineMerge.merge(loaded, links: machineLinks)
        return machines.count == 1 ? machines.first : nil
    }

    @ViewBuilder private func menu(for machine: MachineSummary) -> some View {
        ForEach(shortcuts(for: machine), id: \.title) { shortcut in
            Button(shortcut.title, systemImage: shortcut.systemImage) {
                path.append(ShortcutRoute(card: machine, title: shortcut.title))
            }
        }
        ForEach([machine] + machine.joined) { part in
            if let instance = instance(for: part), let kind = environment.registry.module(for: instance.kindID)?.kind,
               let link = kind.machineLink {
                let base = environment.activeRoutes[instance.id] ?? instance.baseURL
                Button("Open in \(kind.displayName)", systemImage: "safari") {
                    let page = WebLink(title: kind.displayName, path: link.replacingOccurrences(of: "{id}", with: part.id.key), systemImage: "safari")
                    openURL(page.url(base: base))
                }
            }
        }
        if machine.role == .metrics, !dockerMachines.isEmpty {
            linkMenu(for: machine)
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

    /// "Link Portainer Environment": every Docker machine, plus None and Automatic.
    @ViewBuilder private func linkMenu(for machine: MachineSummary) -> some View {
        Picker("Link Portainer Environment", systemImage: "link", selection: Binding(
            get: { machineLinks.linked(for: machine.id) },
            set: { choice in
                switch choice {
                case .automatic: machineLinks.clear(machine.id)
                case .unlinked: machineLinks.link(nil, to: machine.id)
                case let .docker(id): machineLinks.link(id, to: machine.id)
                }
            }
        )) {
            Text("Automatic").tag(MachineLinks.Link.automatic)
            Text("None").tag(MachineLinks.Link.unlinked)
            ForEach(dockerMachines) { docker in
                Text(dockerMachines.count(where: { $0.name == docker.name }) > 1 ? "\(docker.name) (\(docker.serverName))" : docker.name)
                    .tag(MachineLinks.Link.docker(docker.id))
            }
        }
        .pickerStyle(.menu)
    }

    /// Every Docker machine loaded, before merging.
    private var dockerMachines: [MachineSummary] {
        (model.machines.value ?? []).filter { $0.role == .docker }
    }

    private func shortcuts(for card: MachineSummary) -> [MachineShortcut] {
        ([card] + card.joined).flatMap { part -> [MachineShortcut] in
            guard let instance = instance(for: part), let module = environment.registry.module(for: instance.kindID) else { return [] }
            return module.machineShortcuts(for: part, instance: instance, context: environment.context)
        }
    }

    @ViewBuilder private func shortcutScreen(_ route: ShortcutRoute) -> some View {
        if let shortcut = shortcuts(for: route.card).first(where: { $0.title == route.title }) {
            shortcut.destination
        } else {
            ContentUnavailableView("Server Removed", systemImage: "server.rack")
        }
    }

    @ViewBuilder private func machineScreen(_ machine: MachineSummary) -> some View {
        if let instance = instance(for: machine),
           let screen = environment.registry.module(for: instance.kindID)?.machineScreen(for: machine, instance: instance, context: environment.context) {
            screen
                .environment(\.machineTiles, tiles(for: machine))
                .environment(\.machineWebPages, webPages(for: machine))
                .environment(\.machineActions, actions(for: machine))
        } else {
            ContentUnavailableView("Server Removed", systemImage: "server.rack")
        }
    }

    /// Tiles from the machines joined to this card (Portainer's Containers and Stacks).
    private func tiles(for card: MachineSummary) -> [MachineTile] {
        card.joined.flatMap { part -> [MachineTile] in
            guard let instance = instance(for: part), let module = environment.registry.module(for: instance.kindID) else { return [] }
            return module.machineTiles(for: part, instance: instance, context: environment.context)
        }
    }

    /// More menu actions from the card and the machines joined to it (SSH's Reboot and Shut Down).
    private func actions(for card: MachineSummary) -> [MachineAction] {
        ([card] + card.joined).flatMap { part -> [MachineAction] in
            guard let instance = instance(for: part), let module = environment.registry.module(for: instance.kindID) else { return [] }
            return module.machineActions(for: part, instance: instance, context: environment.context)
        }
    }

    /// Pages for the services joined to this card (Portainer's containers page), for the web menu.
    private func webPages(for card: MachineSummary) -> [MachineWebPage] {
        card.joined.compactMap { part -> MachineWebPage? in
            guard let instance = instance(for: part), let kind = environment.registry.module(for: instance.kindID)?.kind,
                  let link = kind.machineLink else { return nil }
            let base = environment.activeRoutes[instance.id] ?? instance.baseURL
            let page = WebLink(title: kind.displayName, path: link.replacingOccurrences(of: "{id}", with: part.id.key), systemImage: "safari")
            return MachineWebPage(title: "Open in \(kind.displayName)", url: page.url(base: base))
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
