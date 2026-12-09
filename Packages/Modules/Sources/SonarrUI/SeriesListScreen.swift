import Core
import LibraryManagerCore
import LibraryManagerUI
import SharedUI
import SonarrCore
import SwiftUI

struct SeriesListScreen: View {
    let session: SonarrSession

    @State private var model: SeriesLibraryModel
    @AppStorage("sonarr.filter") private var filter: SeriesFilterOption = .all
    @AppStorage("sonarr.sort") private var sort: SeriesSortOption = .title
    @State private var pendingDelete: Series?
    @State private var successTick = 0
    @Environment(FeedbackCenter.self) private var feedback
    @State private var showAdd = false
    @State private var justAdded: SeriesRoute?

    init(session: SonarrSession) {
        self.session = session
        _model = State(initialValue: SeriesLibraryModel(client: session.client))
    }

    var body: some View {
        LoadableView(model.state, isEmpty: { $0.isEmpty }, emptyTitle: "No Series", emptySystemImage: "tv", retry: { await model.load() }) { _ in
            List(model.visible) { series in
                NavigationLink(value: SeriesRoute(id: series.id)) {
                    SeriesRow(series: series, connection: session.connection)
                }
                .swipeActions(edge: .leading) {
                    Button(series.monitored ? "Unmonitor" : "Monitor", systemImage: series.monitored ? "bookmark.slash" : "bookmark") {
                        Task { await run { await model.toggleMonitored(series.id) } }
                    }
                    .tint(.orange)
                }
                .swipeActions(edge: .trailing) {
                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = series }
                    Button("Search", systemImage: "magnifyingglass") {
                        startSearch(series.title) { () async throws(APIError) -> Int? in try await session.client.searchSeries(id: series.id) }
                    }
                    .tint(.blue)
                }
                .contextMenu {
                    Button(series.monitored ? "Unmonitor" : "Monitor", systemImage: series.monitored ? "bookmark.slash" : "bookmark") {
                        Task { await run { await model.toggleMonitored(series.id) } }
                    }
                    Button("Search Monitored Episodes", systemImage: "magnifyingglass") {
                        startSearch(series.title) { () async throws(APIError) -> Int? in try await session.client.searchSeries(id: series.id) }
                    }
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = series }
                } preview: {
                    MediaPreview(
                        title: series.title,
                        subtitle: [series.year.map(String.init), series.network].compactMap { $0 }.joined(separator: " · "),
                        overview: series.overview,
                        poster: CoverImages.source(series.images, type: .poster, connection: session.connection)
                    )
                }
            }
            .listStyle(.plain)
            .overlay {
                if model.visible.isEmpty, !model.query.isEmpty {
                    ContentUnavailableView.search(text: model.query)
                }
            }
        }
        .searchable(text: $model.query, prompt: "Search Series")
        .refreshable { await model.load() }
        .navigationTitle("Series")
        .navigationDestination(for: SeriesRoute.self) { route in
            SeriesDetailScreen(
                seriesID: route.id,
                session: session,
                onChange: { model.replace($0) },
                onDelete: { Task { await model.load() } }
            )
        }
        .navigationDestination(item: $justAdded) { route in
            SeriesDetailScreen(seriesID: route.id, session: session, onChange: { model.replace($0) }, onDelete: { Task { await model.load() } })
        }
        .sheet(isPresented: $showAdd) {
            AddSeriesScreen(session: session) { series in
                Task {
                    await model.load()
                    justAdded = SeriesRoute(id: series.id)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Series", systemImage: "plus") { showAdd = true }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Sort and Filter", systemImage: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                    Picker("Filter", selection: $filter) {
                        ForEach(SeriesFilterOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Sort", selection: $sort) {
                        ForEach(SeriesSortOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete \(pendingDelete?.title ?? "series")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { series in
            Button("Delete", role: .destructive) { Task { await run { await model.delete(series.id, deleteFiles: false) } } }
            Button("Delete and Remove Files", role: .destructive) { Task { await run { await model.delete(series.id, deleteFiles: true) } } }
        }
        .sensoryFeedback(.success, trigger: successTick)
        .onAppear {
            model.filter = filter
            model.sort = sort
        }
        .onChange(of: filter) { model.filter = filter }
        .onChange(of: sort) { model.sort = sort }
        .task {
            if case .idle = model.state { await model.load() }
        }
    }

    /// Starts a server search and follows it in the feedback banner.
    private func startSearch(_ label: String, _ start: @escaping () async throws(APIError) -> Int?) {
        let client = session.client
        Task {
            await feedback.search(label, start: start, status: { id async throws(APIError) in try await client.commandStatus(id: id) })
        }
    }

    /// Runs an action and gives haptic feedback when it succeeded.
    private func run(_ action: () async -> Void) async {
        feedback.tap()
        model.lastActionError = nil
        await action()
        if let error = model.lastActionError {
            model.lastActionError = nil
            if error != .cancelled { feedback.fail(error) }
        } else {
            successTick += 1
        }
    }
}

struct SeriesRow: View {
    let series: Series
    let connection: Connection

    private var progress: (files: Int, total: Int)? {
        guard let stats = series.statistics, stats.episodeCount > 0 else { return nil }
        return (stats.episodeFileCount, stats.episodeCount)
    }

    var body: some View {
        HStack(spacing: 12) {
            PosterView(source: CoverImages.source(series.images, type: .poster, connection: connection), width: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(series.title)
                    .font(.headline)
                    .lineLimit(2)
                Text([series.year.map(String.init), series.network].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let progress {
                    HStack(spacing: 8) {
                        ProgressView(value: Double(progress.files), total: Double(progress.total))
                            .tint(progress.files >= progress.total ? .green : (series.monitored ? .blue : .gray))
                            .frame(maxWidth: 120)
                        Text("\(progress.files)/\(progress.total)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: series.monitored ? "bookmark.fill" : "bookmark.slash")
                .foregroundStyle(series.monitored ? Color.orange : Color.secondary)
                .accessibilityLabel(series.monitored ? "Monitored" : "Not monitored")
        }
        .padding(.vertical, 2)
    }
}
