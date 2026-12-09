import Core
import SwiftUI

/// Every service's download queue, refreshed every 5 seconds while on screen.
public struct ActivityScreen: View {
    @Environment(AppEnvironment.self) private var environment
    @Binding private var downloadingCount: Int
    @State private var items: [ActivityItem] = []
    @State private var failures: [SourceFailure] = []
    @State private var hasLoaded = false
    @State private var pendingRemoval: ActivityItem?
    @State private var actionError: String?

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
                HStack(alignment: .top, spacing: 8) {
                    ActivityRow(item: item)
                    Menu {
                        Button("Remove…", systemImage: "trash", role: .destructive) { pendingRemoval = item }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 32, minHeight: 32)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Actions for \(item.title)")
                    .buttonStyle(.borderless)
                }
                    .contextMenu {
                        Button("Remove", systemImage: "trash", role: .destructive) { Task { await remove(item, blocklist: false) } }
                        Button("Remove and Blocklist", systemImage: "hand.raised", role: .destructive) { Task { await remove(item, blocklist: true) } }
                    }
            }
        }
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
        .confirmationDialog(
            "Remove \(pendingRemoval?.title ?? "download")?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { item in
            Button("Remove", role: .destructive) { Task { await remove(item, blocklist: false) } }
            Button("Remove and Blocklist", role: .destructive) { Task { await remove(item, blocklist: true) } }
        } message: { _ in
            Text("The download is removed from the download client. Blocklisting stops this release from being grabbed again.")
        }
        .alert("Couldn't Remove", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private var sources: [any ActivitySource] {
        environment.enabledInstances().compactMap { instance in
            environment.registry.module(for: instance.kindID)?.activitySource(for: instance, context: environment.context)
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
        do throws(APIError) {
            try await source.remove(itemID: item.id, blocklist: blocklist)
            items.removeAll { $0.id == item.id }
            await load()
        } catch {
            actionError = error.userMessage
        }
    }
}

private struct ActivityRow: View {
    let item: ActivityItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: item.status.symbol)
                    .foregroundStyle(item.status.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.headline).lineLimit(1)
                    if let subtitle = item.subtitle {
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            ProgressView(value: item.progress)
                .tint(item.status.color)
            HStack {
                Text(item.status.label)
                Spacer()
                if item.sizeBytes > 0 {
                    Text(Int64(Double(item.sizeBytes) * item.progress), format: .byteCount(style: .file))
                    Text("of")
                    Text(item.sizeBytes, format: .byteCount(style: .file))
                }
                if let timeLeft = item.timeLeft, item.status == .downloading {
                    Text("·")
                    Text(timeLeft, format: .units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            if let message = item.message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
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
        case .downloading: .blue
        case .queued, .paused, .unknown: .secondary
        case .importing, .completed: .green
        case .warning: .orange
        case .failed: .red
        }
    }
}
