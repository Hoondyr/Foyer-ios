import Core
import SwiftUI

/// Every service's download queue, refreshed every 5 seconds while on screen.
/// Actions live in each row's long-press menu.
public struct ActivityScreen: View {
    private struct PendingRemoval: Identifiable {
        let item: ActivityItem
        let blocklist: Bool
        var id: String { item.id }
    }

    @Environment(AppEnvironment.self) private var environment
    @Environment(FeedbackCenter.self) private var feedback
    @Binding private var downloadingCount: Int
    @State private var items: [ActivityItem] = []
    @State private var failures: [SourceFailure] = []
    @State private var hasLoaded = false
    @State private var pendingRemoval: PendingRemoval?
    /// A copy of the item, so the sheet stays open while the list refreshes underneath it.
    @State private var importing: ActivityItem?

    public init(downloadingCount: Binding<Int> = .constant(0)) {
        _downloadingCount = downloadingCount
    }

    public var body: some View {
        List {
            if !failures.isEmpty {
                FailureBanner(failures: failures)
                    .listRowInsets(EdgeInsets())
            }
            ForEach(items) { item in
                let canImport = importView(for: item) != nil
                ActivityRow(item: item, onManualImport: canImport ? { importing = item } : nil)
                    .contextMenu {
                        if canImport {
                            Button("Manual Import…", systemImage: "tray.and.arrow.down") { importing = item }
                        }
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            pendingRemoval = PendingRemoval(item: item, blocklist: false)
                        }
                        Button("Remove and Blocklist", systemImage: "hand.raised", role: .destructive) {
                            pendingRemoval = PendingRemoval(item: item, blocklist: true)
                        }
                    }
                    // Attached to the row so the confirmation points at this entry.
                    .confirmationDialog(
                        pendingRemoval?.blocklist == true ? "Remove and blocklist this download?" : "Remove this download?",
                        isPresented: Binding(
                            get: { pendingRemoval?.item.id == item.id },
                            set: { if !$0, pendingRemoval?.item.id == item.id { pendingRemoval = nil } }
                        ),
                        titleVisibility: .visible,
                        presenting: pendingRemoval
                    ) { pending in
                        Button(pending.blocklist ? "Remove and Blocklist" : "Remove", role: .destructive) {
                            Task { await remove(pending.item, blocklist: pending.blocklist) }
                        }
                    } message: { pending in
                        Text(pending.blocklist
                            ? "\(pending.item.title)\n\nIt is removed from the download client and won't be grabbed again."
                            : "\(pending.item.title)\n\nIt is removed from the download client.")
                    }
            }
        }
        .listStyle(.plain)
        .overlay {
            if !hasLoaded {
                ProgressView()
            } else if items.isEmpty {
                ContentUnavailableView("Nothing Downloading", systemImage: "arrow.down.circle")
            }
        }
        .animation(.default, value: items.map(\.id))
        .refreshable { await load() }
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .navigationTitle("Activity")
        .sheet(item: $importing) { item in
            importView(for: item)
        }
    }

    private var sources: [any ActivitySource] {
        environment.enabledInstances().compactMap { instance in
            environment.registry.module(for: instance.kindID)?.activitySource(for: instance, context: environment.context)
        }
    }

    private func importView(for item: ActivityItem) -> AnyView? {
        guard item.downloadID != nil,
              let instance = environment.enabledInstances().first(where: { $0.id == item.instanceID }),
              let module = environment.registry.module(for: item.kindID)
        else { return nil }
        return module.manualImportView(for: item, instance: instance, context: environment.context) {
            Task { await load() }
        }
    }

    private func load() async {
        let result = await ActivityAggregator.load(sources: sources)
        guard !Task.isCancelled else { return }
        items = result.items
        failures = result.failures
        hasLoaded = true
        downloadingCount = items.filter { $0.status == .downloading }.count
    }

    private func remove(_ item: ActivityItem, blocklist: Bool) async {
        guard let source = sources.first(where: { $0.instance.id == item.instanceID }) else { return }
        let removed = await feedback.run("Removing \(item.title)…", success: "Removed \(item.title)") { () async throws(APIError) in
            try await source.remove(itemID: item.id, blocklist: blocklist)
        }
        if removed {
            items.removeAll { $0.id == item.id }
            await load()
        }
    }
}

private struct ActivityRow: View {
    let item: ActivityItem
    let onManualImport: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.status.symbol)
                .font(.title3)
                .foregroundStyle(item.status.color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .lineLimit(2)
                if let subtitle = item.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if showsProgress {
                    ProgressView(value: item.progress)
                        .tint(item.status.color)
                        .padding(.vertical, 2)
                }
                statusLine
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                if let message = item.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .lineLimit(3)
                }
                if item.needsImportAction, let onManualImport {
                    Button("Manual Import", systemImage: "tray.and.arrow.down", action: onManualImport)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(.top, 4)
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }

    private var showsProgress: Bool {
        switch item.status {
        case .downloading, .paused, .queued: item.progress > 0
        default: false
        }
    }

    /// "Downloading · 1.2 GB of 4 GB · 12m left", built as one text so the separators stay even.
    private var statusLine: Text {
        var details = ""
        if item.sizeBytes > 0 {
            let done = Int64(Double(item.sizeBytes) * item.progress)
            let size = item.sizeBytes.formatted(.byteCount(style: .file))
            details += item.status == .downloading || item.status == .paused
                ? " · \(done.formatted(.byteCount(style: .file))) of \(size)"
                : " · \(size)"
        }
        if let timeLeft = item.timeLeft, item.status == .downloading {
            details += " · \(timeLeft.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))) left"
        }
        return Text("\(Text(item.status.label).foregroundStyle(item.status.color))\(details)")
    }
}

extension ActivityStatus {
    var label: String {
        switch self {
        case .downloading: "Downloading"
        case .queued: "Queued"
        case .paused: "Paused"
        case .importing: "Importing"
        case .completed: "Completed"
        case .warning: "Needs Attention"
        case .failed: "Failed"
        case .unknown: "Unknown"
        }
    }

    var symbol: String {
        switch self {
        case .downloading: "arrow.down.circle.fill"
        case .queued: "clock.fill"
        case .paused: "pause.circle.fill"
        case .importing: "tray.and.arrow.down.fill"
        case .completed: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .failed: "xmark.octagon.fill"
        case .unknown: "questionmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        // Sonarr and Radarr show downloads in purple.
        case .downloading: .purple
        case .queued, .paused, .unknown: .secondary
        case .importing, .completed: .green
        case .warning: .orange
        case .failed: .red
        }
    }
}
