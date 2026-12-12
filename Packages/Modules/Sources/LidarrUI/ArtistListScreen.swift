import Core
import LibraryManagerCore
import LibraryManagerUI
import LidarrCore
import SharedUI
import SwiftUI

/// The Music section: every ticked Lidarr server's artists as one list or grid.
struct ArtistListScreen: View {
    let sessions: [LidarrSession]
    /// Ticked servers that couldn't be connected to.
    let connectFailures: [ServerFailure]

    @State private var model: ArtistLibraryModel
    @AppStorage("lidarr.filter") private var filter: ArtistFilterOption = .all
    @AppStorage("lidarr.sort") private var sort: ArtistSortOption = .name
    // One setting for every Library section (the person, 2026-12-11).
    @AppStorage("library.layout") private var layout: LibraryLayout = .list
    @State private var pendingDelete: Served<Artist>?
    @State private var successTick = 0
    @Environment(FeedbackCenter.self) private var feedback
    @State private var addTarget: LidarrSession?
    @State private var justAdded: ArtistRoute?
    @Environment(\.librarySwitch) private var librarySwitch
    @Environment(\.isLibrarySectionActive) private var isLibrarySectionActive
    @Environment(\.libraryPopToRoot) private var popToRoot
    /// Asks the root to try the servers that couldn't be reached again.
    @Environment(\.retryServerConnections) private var retryConnections
    @State private var searchPresented = false

    init(sessions: [LidarrSession], connectFailures: [ServerFailure] = []) {
        self.sessions = sessions
        self.connectFailures = connectFailures
        _model = State(initialValue: ArtistLibraryModel(servers: sessions.map { ServerClient<any LidarrServicing>(tag: $0.tag, client: $0.client) }))
    }

    private func session(for server: UUID) -> LidarrSession? {
        sessions.first { $0.id == server }
    }

    /// Server names show on rows and cards only when several servers are ticked.
    private var showsServer: Bool { sessions.count > 1 }

    private var failures: [ServerFailure] { connectFailures + model.failures }

    /// No rows yet and the first load is running.
    private var isFirstLoad: Bool {
        switch model.state {
        case .idle, .loading(.none): true
        default: false
        }
    }

    var body: some View {
        Group {
            if isFirstLoad {
                // The list itself (just the switch row) with a spinner, so nothing jumps when rows arrive.
                content.overlay { ProgressView() }
            } else {
                LoadableView(model.state, isEmpty: { $0.isEmpty }, emptyTitle: "No Artists", emptySystemImage: "music.note", retry: { await model.load() }) { _ in
                    content.overlay {
                        if model.visible.isEmpty, !model.query.isEmpty {
                            ContentUnavailableView.search(text: model.query)
                        } else if model.visible.isEmpty, filter != .all {
                            ContentUnavailableView {
                                Label(FilterEmptyText.title, systemImage: "line.3.horizontal.decrease.circle")
                            } description: {
                                Text(FilterEmptyText.description(items: "artists", filter: filter.title))
                            } actions: {
                                Button("Show All") { filter = .all }
                            }
                        }
                    }
                }
            }
        }
        // Failed or empty: the switch sits above, so the person can always switch away.
        .librarySwitchInset(!isFirstLoad && (model.state.value?.isEmpty ?? true))
        .searchable(text: $model.query, isPresented: $searchPresented, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Artists")
        .refreshable {
            if !connectFailures.isEmpty { retryConnections() }
            await model.load()
        }
        .navigationTitle("Music")
        .navigationDestination(for: ArtistRoute.self) { route in detail(route) }
        .navigationDestination(item: $justAdded) { route in detail(route) }
        .navigationDestination(for: AlbumRoute.self) { route in album(route) }
        .sheet(item: $addTarget) { target in
            AddArtistScreen(session: target) { artist in
                model.insert(artist, on: target.tag)
                justAdded = ArtistRoute(server: target.id, id: artist.id)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if sessions.count > 1 {
                    // With several servers ticked, + asks which one to add to.
                    Menu("Add Artist", systemImage: "plus") {
                        ForEach(sessions) { target in
                            Button(target.instance.name) { addTarget = target }
                        }
                    }
                } else {
                    Button("Add Artist", systemImage: "plus") { addTarget = sessions.first }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Sort and Filter", systemImage: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                    Picker("Layout", selection: $layout) {
                        ForEach(LibraryLayout.allCases, id: \.self) { Label($0.title, systemImage: $0.systemImage).tag($0) }
                    }
                    Picker("Filter", selection: $filter) {
                        ForEach(ArtistFilterOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Sort", selection: $sort) {
                        ForEach(ArtistSortOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
        }
        // Tapping the Library tab again also closes a screen opened after adding.
        .onChange(of: popToRoot) { if isLibrarySectionActive { justAdded = nil } }
        // Switching to another Library section closes search here, so the keyboard doesn't keep
        // typing into a hidden list. The search text is kept.
        .onChange(of: isLibrarySectionActive) { _, active in
            if !active { searchPresented = false }
        }
        .confirmationDialog(
            "Delete \(pendingDelete?.item.artistName ?? "artist")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { served in
            Button("Delete", role: .destructive) { Task { await run { await model.delete(served.id, deleteFiles: false) } } }
            Button("Delete and Remove Files", role: .destructive) { Task { await run { await model.delete(served.id, deleteFiles: true) } } }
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

    @ViewBuilder
    private var content: some View {
        switch layout {
        case .list: artistList
        case .grid: artistGrid
        }
    }

    private var artistList: some View {
        List {
            if librarySwitch != nil {
                LibrarySwitchRow().listHeaderRow()
            }
            if !failures.isEmpty {
                ServerFailuresBanner(failures: failures).listHeaderRow()
            }
            ForEach(model.visible) { served in
                NavigationLink(value: ArtistRoute(server: served.server.id, id: served.item.id)) {
                    ArtistRow(artist: served.item, connection: session(for: served.server.id)?.connection, serverName: showsServer ? served.server.name : nil)
                }
                .contextMenu { menu(for: served) } preview: { preview(for: served) }
            }
        }
        .listStyle(.plain)
    }

    private var artistGrid: some View {
        ScrollView {
            LibrarySwitchRow()
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            if !failures.isEmpty {
                ServerFailuresBanner(failures: failures)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            LazyVGrid(columns: posterGridColumns, spacing: 16) {
                ForEach(model.visible) { served in
                    NavigationLink(value: ArtistRoute(server: served.server.id, id: served.item.id)) {
                        ArtistCard(artist: served.item, connection: session(for: served.server.id)?.connection, serverName: showsServer ? served.server.name : nil)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { menu(for: served) } preview: { preview(for: served) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    @ViewBuilder
    private func detail(_ route: ArtistRoute) -> some View {
        if let target = session(for: route.server) {
            ArtistDetailScreen(
                artistID: route.id,
                session: target,
                onChange: { model.replace($0, on: route.server) },
                onDelete: { Task { await model.load() } }
            )
        }
    }

    @ViewBuilder
    private func album(_ route: AlbumRoute) -> some View {
        if let target = session(for: route.server) {
            AlbumDetailScreen(albumID: route.id, session: target, artist: route.artist)
        }
    }

    /// The long-press menu, the same in the list and the grid.
    @ViewBuilder
    private func menu(for served: Served<Artist>) -> some View {
        let artist = served.item
        Button(artist.monitored ? "Unmonitor" : "Monitor", systemImage: artist.monitored ? "bookmark.slash" : "bookmark") {
            Task { await run { await model.toggleMonitored(served.id) } }
        }
        if let client = session(for: served.server.id)?.client {
            Button("Search Monitored Albums", systemImage: "magnifyingglass") {
                Task {
                    await feedback.search(
                        artist.artistName,
                        start: { () async throws(APIError) -> Int? in try await client.searchArtist(id: artist.id) },
                        status: { id async throws(APIError) in try await client.commandStatus(id: id) }
                    )
                }
            }
        }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = served }
    }

    private func preview(for served: Served<Artist>) -> some View {
        let artist = served.item
        return MediaPreview(
            title: artist.artistName,
            subtitle: [artist.artistType, artist.genres.first, showsServer ? served.server.name : nil].compactMap { $0 }.joined(separator: " · "),
            overview: artist.overview,
            poster: session(for: served.server.id).flatMap { LidarrCovers.artistPoster(artist, connection: $0.connection) }
        )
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

/// An artist as a card in the grid: image, name and a progress bar tinted like the list's.
struct ArtistCard: View {
    let artist: Artist
    let connection: Connection?
    /// Shown when several servers are ticked.
    var serverName: String?

    var body: some View {
        PosterCard(
            poster: connection.flatMap { LidarrCovers.artistPoster(artist, connection: $0) },
            title: artist.artistName,
            monitored: artist.monitored,
            isSelected: nil
        ) {
            if let serverName {
                ServerNameLabel(name: serverName)
            }
            if let stats = artist.statistics, stats.trackCount > 0 {
                ArtistProgressBar(artist: artist, stats: stats)
            } else {
                // Keeps every card the same height.
                ProgressView(value: 0).hidden()
            }
        }
    }
}

struct ArtistRow: View {
    let artist: Artist
    let connection: Connection?
    /// Shown when several servers are ticked.
    var serverName: String?

    private var facts: String {
        var parts: [String] = []
        if let count = artist.statistics?.albumCount, count > 0 { parts.append(count == 1 ? "1 album" : "\(count) albums") }
        if let genre = artist.genres.first { parts.append(genre) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            PosterView(source: connection.flatMap { LidarrCovers.artistPoster(artist, connection: $0) }, width: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(artist.artistName)
                    .font(.headline)
                    .lineLimit(2)
                if !facts.isEmpty {
                    Text(facts)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let serverName {
                    ServerNameLabel(name: serverName)
                }
                if let stats = artist.statistics, stats.trackCount > 0 {
                    HStack(spacing: 8) {
                        ArtistProgressBar(artist: artist, stats: stats)
                            .frame(maxWidth: 120)
                        Text("\(stats.trackFileCount)/\(stats.trackCount)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: artist.monitored ? "bookmark.fill" : "bookmark.slash")
                .foregroundStyle(artist.monitored ? Color.orange : Color.secondary)
                .accessibilityLabel(artist.monitored ? "Monitored" : "Not monitored")
        }
        .padding(.vertical, 2)
    }
}

struct ArtistProgressBar: View {
    let artist: Artist
    let stats: ArtistStatistics

    var body: some View {
        ProgressView(value: Double(min(stats.trackFileCount, stats.trackCount)), total: Double(stats.trackCount))
            .tint(ArtistProgressKind(files: stats.trackFileCount, total: stats.trackCount, status: artist.status, monitored: artist.monitored).color)
            .accessibilityLabel("\(stats.trackFileCount) of \(stats.trackCount) tracks")
    }
}

extension ArtistProgressKind {
    /// The same colours as Sonarr's progress bars.
    var color: Color {
        switch self {
        case .completeEnded: .green
        case .completeContinuing: .blue
        case .missing: .red
        case .unmonitored: .orange
        }
    }
}
