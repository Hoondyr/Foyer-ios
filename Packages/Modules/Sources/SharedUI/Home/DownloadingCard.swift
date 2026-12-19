import Core
import SwiftUI

/// The live queue from every server: the first three items, downloading ones first.
/// Managing downloads stays in Activity; a tap goes there.
struct DownloadingCard: View {
    let refresher: HomeRefresher
    let failures: HomeFailures
    @Binding var downloadingCount: Int

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.selectTab) private var selectTab
    @State private var glance: QueueGlance?

    var body: some View {
        Group {
            if let glance, glance.total > 0 {
                VStack(alignment: .leading, spacing: 12) {
                    HomeSectionHeader(title: "Downloading (\(glance.total))", seeAll: openActivity)
                    VStack(spacing: 0) {
                        ForEach(Array(glance.rows.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().padding(.leading, 16) }
                            Button(action: openActivity) { DownloadGlanceRow(item: item) }
                                .buttonStyle(.plain)
                        }
                    }
                    .foyerCard()
                }
            }
        }
        .onAppear { refresher.register("downloading") { await load() } }
        // Every 5 seconds while Home is on screen, as Activity polls.
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func openActivity() {
        UserDefaults.standard.set("queue", forKey: "activity.segment")
        selectTab("activity")
    }

    private func load() async {
        let sources = environment.enabledInstances().compactMap { instance in
            environment.registry.module(for: instance.kindID)?.activitySource(for: instance, context: environment.context)
        }
        guard !sources.isEmpty else { glance = nil; return }
        let result = await ActivityAggregator.load(sources: sources)
        guard !Task.isCancelled else { return }
        failures.report("downloading", sources: result.failures)
        // Every server failing keeps the last answer instead of emptying the card.
        guard result.failures.count < sources.count else { return }
        let next = QueueGlance(items: result.items)
        if next != glance { glance = next }
        downloadingCount = next.downloading
    }
}

/// A queue item as one compact row: title, progress in Activity's colour, status and percent.
private struct DownloadGlanceRow: View {
    let item: ActivityItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title).font(.subheadline).lineLimit(1)
                Spacer(minLength: 8)
                Text(item.progress.formatted(.percent.precision(.fractionLength(0))))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            ProgressView(value: item.progress)
                .tint(item.status.color)
            Text(statusLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var statusLine: String {
        var parts = [item.status.label]
        if let timeLeft = item.timeLeft, item.status == .downloading {
            parts.append("\(timeLeft.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))) left")
        }
        return parts.joined(separator: " · ")
    }
}
