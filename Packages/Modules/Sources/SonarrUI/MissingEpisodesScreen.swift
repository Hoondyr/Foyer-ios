import Core
import LibraryManagerCore
import LibraryManagerUI
import SharedUI
import SonarrCore
import SwiftUI

struct MissingRoute: Hashable {}

/// A series opened from Missing, so deleting it there reloads Missing.
struct MissingSeriesRoute: Hashable {
    let id: Int
}

/// Wanted → Missing: monitored episodes without a file, newest air date first.
struct MissingEpisodesScreen: View {
    let session: SonarrSession

    @Environment(FeedbackCenter.self) private var feedback
    @State private var list: MissingList<Episode>
    @State private var releaseSearch: ReleaseSearchRequest?
    @State private var confirmSearchAll = false
    @State private var showImport = false
    /// Set from the long-press menu, where a navigation link can't push.
    @State private var opened: MissingSeriesRoute?

    /// Passed on from the library list, so a change made from Missing shows there too.
    let onChange: (Series) -> Void
    let onDelete: () -> Void

    init(session: SonarrSession, onChange: @escaping (Series) -> Void, onDelete: @escaping () -> Void) {
        self.session = session
        self.onChange = onChange
        self.onDelete = onDelete
        let client = session.client
        _list = State(initialValue: MissingList { page, size async throws(APIError) in try await client.missing(page: page, pageSize: size) })
    }

    var body: some View {
        LoadableView(list.state, isEmpty: { $0.isEmpty }, emptyTitle: "Nothing Missing", emptySystemImage: "checkmark.circle", retry: { await list.reload() }) { episodes in
            List {
                ForEach(episodes) { episode in
                    row(episode)
                }
                MissingPagingRow(list: list)
            }
            .listStyle(.plain)
        }
        .refreshable { await list.reload() }
        .navigationTitle("Missing")
        .navigationSubtitle(list.state.value == nil ? "" : missingCount(list.totalRecords, singular: "episode", plural: "episodes"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Manual Import", systemImage: "tray.and.arrow.down") { showImport = true }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Search All", systemImage: "magnifyingglass") { confirmSearchAll = true }
                    .disabled(list.totalRecords == 0)
            }
        }
        .confirmationDialog("Search for all missing episodes?", isPresented: $confirmSearchAll, titleVisibility: .visible) {
            Button("Search All") { searchAll() }
        } message: {
            Text("Sonarr searches your indexers for every monitored episode without a file (\(list.totalRecords)). This can take a while.")
        }
        .navigationDestination(for: MissingSeriesRoute.self) { seriesScreen($0) }
        .navigationDestination(item: $opened) { seriesScreen($0) }
        .sheet(item: $releaseSearch) { InteractiveSearchScreen(search: $0.search) }
        .sheet(isPresented: $showImport) {
            let client = session.client
            ImportFolderSheet(serviceName: "Sonarr", instanceID: session.instance.id, onImported: { Task { await list.reload() } }) {
                () async throws(APIError) -> any ManualImporting in client.manualImporter()
            }
        }
        .task {
            if case .idle = list.state { await list.reload() }
        }
    }

    private func seriesScreen(_ route: MissingSeriesRoute) -> some View {
        SeriesDetailScreen(seriesID: route.id, session: session, onChange: onChange, onDelete: {
            onDelete()
            Task { await list.reload() }
        })
    }

    /// Rows link to their series; an episode whose series is gone has nothing to open.
    @ViewBuilder private func row(_ episode: Episode) -> some View {
        if episode.series != nil {
            NavigationLink(value: MissingSeriesRoute(id: episode.seriesId)) { rowContent(episode) }
                .contextMenu { menu(episode) }
        } else {
            rowContent(episode)
                .contextMenu { menu(episode) }
        }
    }

    private func rowContent(_ episode: Episode) -> some View {
        HStack(spacing: 12) {
            PosterView(source: episode.series.flatMap { CoverImages.source($0.images, type: .poster, connection: session.connection) }, width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(episode.series?.title ?? "Unknown Series").font(.headline).lineLimit(1)
                Text(episodeLabel(season: episode.seasonNumber, episode: episode.episodeNumber, title: episode.title))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let aired = episode.airDateUtc {
                    Text("Aired \(aired.formatted(date: .abbreviated, time: .omitted))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Button("Search", systemImage: "magnifyingglass") { search(episode) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
    }

    @ViewBuilder private func menu(_ episode: Episode) -> some View {
        Button("Search", systemImage: "magnifyingglass") { search(episode) }
        if let series = episode.series {
            Button("Interactive Search", systemImage: "list.bullet.rectangle") {
                releaseSearch = ReleaseSearchRequest(EpisodeReleaseSearch(client: session.client, series: series, episode: episode))
            }
        }
        Button("Unmonitor", systemImage: "bookmark.slash") { unmonitor(episode) }
        if episode.series != nil {
            Button("Open Series", systemImage: "tv") { opened = MissingSeriesRoute(id: episode.seriesId) }
        }
    }

    private func code(_ episode: Episode) -> String {
        String(format: "S%02dE%02d", episode.seasonNumber, episode.episodeNumber)
    }

    private func search(_ episode: Episode) {
        let client = session.client
        Task {
            await feedback.search(searchLabel(episode), start: { () async throws(APIError) -> Int? in try await client.searchEpisodes(ids: [episode.id]) },
                                  status: { id async throws(APIError) in try await client.commandStatus(id: id) })
        }
    }

    /// "Severance S02E05" in the banner, or the code alone when the series is gone.
    private func searchLabel(_ episode: Episode) -> String {
        episode.series.map { "\($0.title) \(code(episode))" } ?? code(episode)
    }

    private func searchAll() {
        let client = session.client
        Task {
            await feedback.search("missing episodes", start: { () async throws(APIError) -> Int? in try await client.searchAllMissing() },
                                  status: { id async throws(APIError) in try await client.commandStatus(id: id) })
        }
    }

    private func unmonitor(_ episode: Episode) {
        let client = session.client
        let list = list
        Task {
            await feedback.run("Unmonitoring \(code(episode))…", success: "Unmonitored \(code(episode))") { () async throws(APIError) in
                try await list.unmonitor(episode.id) { () async throws(APIError) in try await client.setEpisodesMonitored(ids: [episode.id], false) }
            }
        }
    }
}
