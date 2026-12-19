import Core
import SwiftUI

/// Upcoming releases from every calendar source, as a row of posters scrolling sideways.
struct UpcomingCard: View {
    let refresher: HomeRefresher
    let failures: HomeFailures

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.selectTab) private var selectTab
    @State private var events: [CalendarEvent]?
    /// The first load failed for every source: hide rather than show placeholders forever.
    @State private var neverLoaded = false

    private var calendar: Calendar { .current }

    var body: some View {
        Group {
            if !neverLoaded { content }
        }
        .onAppear { refresher.register("upcoming") { await load() } }
        .task(id: reloadKey) { await load() }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: "Upcoming", seeAll: { selectTab("calendar") })
            if let events {
                if events.isEmpty {
                    Text("Nothing in the next \(UpcomingPick.daysAhead) days.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    strip(events)
                }
            } else {
                strip(nil)
            }
        }
    }

    /// The posters, or grey placeholders of the same size before the first answer.
    private func strip(_ events: [CalendarEvent]?) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                if let events {
                    ForEach(events) { event in
                        if let destination = destination(for: event) {
                            NavigationLink(value: destination) { UpcomingTile(event: event) }
                                .buttonStyle(.plain)
                        } else {
                            UpcomingTile(event: event)
                        }
                    }
                } else {
                    ForEach(0..<4, id: \.self) { _ in UpcomingTile(event: nil) }
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
    }

    private func destination(for event: CalendarEvent) -> CalendarDestination? {
        event.mediaID.map { CalendarDestination(kindID: event.kindID, instanceID: event.instanceID, mediaID: $0) }
    }

    private var reloadKey: [InstanceLoadKey] {
        environment.enabledInstances().map {
            InstanceLoadKey(instance: $0, revision: environment.instances.revision, route: environment.routeRevision(for: $0.id))
        }
    }

    private func load() async {
        let sources = environment.enabledInstances().compactMap { instance in
            environment.registry.module(for: instance.kindID)?.calendarSource(for: instance, context: environment.context)
        }
        let now = Date.now
        let result = await CalendarAggregator.load(sources: sources, range: UpcomingPick.range(now: now, calendar: calendar), calendar: calendar)
        guard !Task.isCancelled else { return }
        failures.report("upcoming", sources: result.failures)
        let allFailed = !sources.isEmpty && result.failures.count == sources.count
        if allFailed {
            // Keep what was shown; with nothing shown yet, hide the card.
            if events == nil { neverLoaded = true }
        } else {
            events = UpcomingPick.pick(result.days, now: now, calendar: calendar)
            neverLoaded = false
        }
    }
}

/// One poster on the Upcoming strip: the poster, the title, and the episode and day.
private struct UpcomingTile: View {
    let event: CalendarEvent?
    private static let width: CGFloat = 100

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topTrailing) {
                PosterView(source: event?.poster, width: Self.width)
                if event?.hasFile == true {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .green)
                        .font(.title3)
                        .padding(6)
                        .accessibilityLabel("Downloaded")
                }
            }
            Text(event?.title ?? "Title")
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
            Group {
                Text(event?.subtitle ?? event?.detail ?? "Episode")
                Text(event.map { UpcomingPick.dayLabel(for: $0.date, now: .now, calendar: .current) } ?? "Day")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .frame(width: Self.width, alignment: .leading)
        .redacted(reason: event == nil ? .placeholder : [])
        .accessibilityElement(children: .combine)
    }

}
