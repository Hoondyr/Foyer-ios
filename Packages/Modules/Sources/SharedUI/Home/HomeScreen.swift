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

/// Home: one scrolling page of cards (Upcoming, Downloading, Storage, Machines, Warnings,
/// Quick Links, Status, and any a module adds), in the person's order from Edit Home.
/// With exactly one machine, that machine's screen is shown with the other cards above and
/// below its tiles (the person, 2026-12-13 and 2026-12-19). Machines refresh every 30 seconds
/// while on screen; live SSH numbers run only while Home shows and the app is active.
public struct HomeScreen: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.homePopToRoot) private var popToRoot
    @Environment(\.openURL) private var openURL
    @Binding private var downloadingCount: Int
    @State private var model = MachinesModel(sources: [])
    @State private var loadedFor: [InstanceLoadKey]?
    @State private var path = NavigationPath()
    @AppStorage("servers.cardDisks") private var diskChoices = CardDiskChoices()
    @AppStorage("servers.machineLinks") private var machineLinks = MachineLinks()
    @State private var refresher = HomeRefresher()
    @State private var failures = HomeFailures()
    @State private var overview = OverviewHost()
    @State private var upcoming = UpcomingHost()
    @State private var queue = QueueHost()
    @State private var layout = HomeLayoutStore.shared
    @State private var addLink = 0
    @State private var editingHome = false
    @State private var choosingDrives = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Home is the tab showing (pushed screens inside it count).
    @State private var onScreen = false

    public init(downloadingCount: Binding<Int> = .constant(0)) {
        _downloadingCount = downloadingCount
    }

    public var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Home")
                .toolbar { toolbar }
                .navigationDestination(for: MachineRoute.self) { route in
                    machineScreen(route.machine)
                }
                .navigationDestination(for: ShortcutRoute.self) { route in
                    shortcutScreen(route)
                }
                .navigationDestination(for: CalendarDestination.self) { destination in
                    calendarDetail(destination)
                }
        }
        .sheet(isPresented: $editingHome) { EditHomeSheet(cards: cards, store: layout) }
        .sheet(isPresented: $choosingDrives) { ChooseDrivesSheet(machines: mergedMachines) }
        .task(id: reloadKey) {
            if loadedFor != reloadKey {
                model = MachinesModel(sources: sources.map { (server: ServerTag(id: $0.instance.id, name: $0.instance.name), source: $0.source) })
                loadedFor = reloadKey
            }
            refresher.register("machines") {
                await model.load()
                failures.report("machines", model.failures)
            }
            // Beszel's agents report about once a minute; every 30 seconds keeps cards fresh.
            while !Task.isCancelled {
                await model.load()
                failures.report("machines", model.failures)
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .task(id: overviewKey) {
            let current = overview.model(for: overviewKey, environment: environment)
            refresher.register("overview") { await current.load() }
            // Status always loads fresh; every 30 seconds while on screen, like machines.
            while !Task.isCancelled {
                await current.load()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .task(id: overviewKey) {
            refresher.register("upcoming") { await upcoming.load(environment: environment, failures: failures) }
            await upcoming.load(environment: environment, failures: failures)
        }
        // The queue every 5 seconds while Home shows and the app is active, as Activity polls.
        .task(id: QueueKey(servers: overviewKey, running: onScreen && scenePhase == .active)) {
            refresher.register("downloading") { await queue.load(environment: environment, failures: failures, downloadingCount: $downloadingCount) }
            guard onScreen, scenePhase == .active else { return }
            while !Task.isCancelled {
                await queue.load(environment: environment, failures: failures, downloadingCount: $downloadingCount)
                try? await Task.sleep(for: .seconds(5))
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

    // MARK: - Cards

    /// Every card that could show here, built-in and from modules, before the person's order.
    private var cards: [HomeCard] {
        var cards: [HomeCard] = []
        let instances = environment.enabledInstances()
        let modules = instances.compactMap { environment.registry.module(for: $0.kindID).map { module in (module, $0) } }
        if modules.contains(where: { $0.0.calendarSource(for: $0.1, context: environment.context) != nil }) {
            cards.append(HomeCard(id: "upcoming", title: "Upcoming", systemImage: "calendar", slot: 100,
                                  content: UpcomingCard(host: upcoming)))
        }
        if modules.contains(where: { $0.0.activitySource(for: $0.1, context: environment.context) != nil }) {
            cards.append(HomeCard(id: "downloading", title: "Downloading", systemImage: "arrow.down.circle", slot: 200,
                                  content: DownloadingCard(host: queue)))
        }
        if !sources.isEmpty {
            cards.append(HomeCard(id: "storage", title: "Storage", systemImage: "internaldrive", slot: 300,
                                  content: StorageCard(machines: mergedMachines)))
            cards.append(HomeCard(id: "machines", title: "Machines", systemImage: "server.rack", slot: 400,
                                  content: machinesCard))
        }
        if !instances.isEmpty {
            cards.append(HomeCard(id: "warnings", title: "Warnings", systemImage: "exclamationmark.triangle", slot: 500,
                                  content: WarningsCard(host: overview)))
        }
        cards.append(HomeCard(id: "quickLinks", title: "Quick Links", systemImage: "link", slot: 600,
                              content: QuickLinksCard(addLink: addLink)))
        if !instances.isEmpty {
            cards.append(HomeCard(id: "status", title: "Status", systemImage: "checklist", slot: 700,
                                  content: StatusCard(host: overview)))
        }
        return cards + environment.registry.homeCards(instances: instances, context: environment.context)
    }

    private var shownCards: [HomeCard] { layout.arrange(cards).shown }

    @ViewBuilder private var content: some View {
        let shown = shownCards
        if let only = onlyMachine, let split = shown.firstIndex(where: { $0.id == "machines" }) {
            // One machine, one screen: its header and tiles in the Machines card's place.
            machineScreen(only)
                .environment(\.machineFooter, MachineFooter(
                    lead: AnyView(cardStack(Array(shown[..<split]), banner: true)),
                    content: AnyView(cardStack(Array(shown[(split + 1)...]), banner: false)),
                    menu: AnyView(homeMenuItems),
                    refresh: { await refresher.refreshAll() }
                ))
                .id(only.id)
        } else {
            ScrollView {
                cardStack(shown, banner: true)
                    .padding(.horizontal)
                    .padding(.bottom, 24)
            }
            .refreshable { await refresher.refreshAll() }
        }
    }

    private func cardStack(_ cards: [HomeCard], banner: Bool) -> some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            if banner { ServerFailuresBanner(failures: failures.all) }
            ForEach(cards) { $0.content }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Add Link", systemImage: "plus") { addLink += 1 }
        }
        // With one machine, the machine screen's More menu carries these.
        if onlyMachine == nil || !shownCards.contains(where: { $0.id == "machines" }) {
            ToolbarItem(placement: .primaryAction) {
                MoreMenu { homeMenuItems }
            }
        }
    }

    @ViewBuilder private var homeMenuItems: some View {
        Button("Edit Home", systemImage: "square.grid.2x2") { editingHome = true }
        if shownCards.contains(where: { $0.id == "storage" }) {
            Button("Choose Drives", systemImage: "internaldrive") { choosingDrives = true }
        }
    }

    /// The machine cards, one column on iPhone and side by side on iPad.
    @ViewBuilder private var machinesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: "Machines")
            switch model.machines {
            case .idle, .loading(previous: nil):
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
            case .failed(_, previous: nil):
                // The banner at the top says which server failed.
                EmptyView()
            default:
                let machines = mergedMachines
                if machines.isEmpty {
                    Text("Beszel isn't watching any systems yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                LazyVGrid(columns: machineColumns, spacing: 12) {
                    ForEach(machines) { machine in
                        NavigationLink(value: MachineRoute(machine: machine)) {
                            MachineCard(machine: machine, disks: machine.cardDisks(chosen: diskChoices.chosen(for: machine.id)))
                        }
                        .buttonStyle(.plain)
                        .contextMenu { menu(for: machine) }
                    }
                }
            }
        }
    }

    private var machineColumns: [GridItem] {
        sizeClass == .regular ? [GridItem(.adaptive(minimum: 320), spacing: 12)] : [GridItem(.flexible())]
    }

    private var mergedMachines: [MachineSummary] {
        MachineMerge.merge(model.machines.value ?? [], links: machineLinks)
    }

    @ViewBuilder private func calendarDetail(_ destination: CalendarDestination) -> some View {
        if let instance = environment.instances.instances.first(where: { $0.id == destination.instanceID }),
           let view = environment.registry.module(for: destination.kindID)?
            .detailView(mediaID: destination.mediaID, instance: instance, context: environment.context) {
            view
        } else {
            ContentUnavailableView("Not Available", systemImage: "questionmark.circle")
        }
    }

    /// Rebuild the status board when servers are added, removed, toggled, given a new key or switch URL.
    private var overviewKey: [InstanceLoadKey] {
        environment.enabledInstances().map {
            InstanceLoadKey(instance: $0, revision: environment.instances.revision, route: environment.routeRevision(for: $0.id))
        }
    }

    private struct QueueKey: Hashable {
        let servers: [InstanceLoadKey]
        let running: Bool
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


