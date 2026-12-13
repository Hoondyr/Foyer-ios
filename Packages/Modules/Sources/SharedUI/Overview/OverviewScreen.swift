import Core
import SwiftUI

/// The Servers tab's Overview: Quick Links, then the status board, then *arr health warnings.
public struct OverviewScreen: View {
    @State private var refresher = OverviewRefresher()
    @State private var addLink = 0

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                OverviewSections(refresher: refresher, addLink: addLink)
                    .padding(.horizontal)
                    .padding(.bottom, 24)
            }
            .serversSwitchInset()
            .refreshable { await refresher.refresh() }
            .navigationTitle("Servers")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Link", systemImage: "plus") { addLink += 1 }
                }
            }
        }
    }
}

/// Lets the screen around Overview's sections reload them on pull to refresh.
@MainActor
final class OverviewRefresher {
    var action: (@MainActor () async -> Void)?
    func refresh() async { await action?() }
}

/// Overview's content: Quick Links, the status board and warnings. Shown by Overview, and
/// under the tiles when there is only one machine.
struct OverviewSections: View {
    let refresher: OverviewRefresher
    /// Changes when a toolbar Add Link was tapped.
    var addLink = 0

    @Environment(AppEnvironment.self) private var environment
    @State private var model: OverviewModel?
    @State private var loadedFor: [InstanceLoadKey]?
    @State private var links = QuickLinkList.load(from: .standard)
    @State private var editing: QuickLinkEditor.Mode?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            QuickLinksGrid(list: $links, onAdd: { editing = .add }, onEdit: { editing = .edit($0) })
            if let model {
                if !model.rows.isEmpty {
                    StatusBoard(rows: model.rows)
                } else if !model.loaded, !environment.enabledInstances().isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                }
                if !model.warnings.isEmpty {
                    HealthWarningList(warnings: model.warnings)
                }
            }
        }
        .sheet(item: $editing) { mode in
            QuickLinkEditor(mode: mode) { saved in
                if case .add = mode { links.add(saved) } else { links.update(saved) }
            }
        }
        .onChange(of: addLink) { editing = .add }
        .onChange(of: links) { links.save(to: .standard) }
        .onAppear { refresher.action = { await model?.load() } }
        .task(id: reloadKey) {
            if loadedFor != reloadKey || model == nil {
                model = OverviewModel(servers: environment.overviewServers(), connections: environment.context.connections,
                                      prober: environment.prober)
                loadedFor = reloadKey
            }
            // Status always loads fresh; every 30 seconds while on screen, like Machines.
            while !Task.isCancelled {
                await model?.load()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// Rebuild when servers are added, removed, toggled, given a new key or switch URL.
    private var reloadKey: [InstanceLoadKey] {
        environment.enabledInstances().map {
            InstanceLoadKey(instance: $0, revision: environment.instances.revision, route: environment.routeRevision(for: $0.id))
        }
    }
}
