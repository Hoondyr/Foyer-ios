import Core
import Observation
import SwiftUI

/// The status board and health warnings share one load (each server's status call returns
/// both). Home owns it, so both cards show one answer, every 30 seconds while on screen.
@MainActor
@Observable
final class OverviewHost {
    private(set) var model: OverviewModel?
    @ObservationIgnored private var loadedFor: [InstanceLoadKey]?

    /// Builds a new model when servers changed; returns it for loading.
    func model(for key: [InstanceLoadKey], environment: AppEnvironment) -> OverviewModel {
        if let model, loadedFor == key { return model }
        let fresh = OverviewModel(servers: environment.overviewServers(), connections: environment.context.connections,
                                  prober: environment.prober)
        model = fresh
        loadedFor = key
        return fresh
    }
}

/// The *arr health warnings; hidden when there are none.
struct WarningsCard: View {
    let host: OverviewHost

    var body: some View {
        if let warnings = host.model?.warnings, !warnings.isEmpty {
            HealthWarningList(warnings: warnings)
        }
    }
}

/// One row per server: whether it answered, how fast, its version and updates.
struct StatusCard: View {
    let host: OverviewHost
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        if let model = host.model {
            if !model.rows.isEmpty {
                StatusBoard(rows: model.rows)
            } else if !model.loaded, !environment.enabledInstances().isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }
}

/// Quick Links, with its editor. `addLink` changes when the toolbar's Add Link is tapped.
struct QuickLinksCard: View {
    var addLink = 0
    @Environment(AppEnvironment.self) private var environment
    @State private var links = QuickLinkList.load(from: .standard)
    @State private var editing: QuickLinkEditor.Mode?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            QuickLinksGrid(list: $links, onAdd: { editing = .add }, onEdit: { editing = .edit($0) })
            if environment.enabledInstances().isEmpty {
                Text("Add your servers in Settings.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .sheet(item: $editing) { mode in
            QuickLinkEditor(mode: mode) { saved in
                if case .add = mode { links.add(saved) } else { links.update(saved) }
            }
        }
        .onChange(of: addLink) { editing = .add }
        .onChange(of: links) { links.save(to: .standard) }
    }
}
