import Core
import LibraryManagerCore
import LibraryManagerUI
import RadarrCore
import SharedUI
import SwiftUI

struct MissingRoute: Hashable {}

/// A movie opened from Missing, so deleting it there reloads Missing.
struct MissingMovieRoute: Hashable {
    let id: Int
}

/// Wanted → Missing: monitored movies without a file, A to Z.
struct MissingMoviesScreen: View {
    let session: RadarrSession

    @Environment(FeedbackCenter.self) private var feedback
    @State private var list: MissingList<Movie>
    @State private var releaseSearch: ReleaseSearchRequest?
    @State private var confirmSearchAll = false
    @State private var showImport = false
    /// Set from the long-press menu, where a navigation link can't push.
    @State private var opened: MissingMovieRoute?

    /// Passed on from the library list, so a change made from Missing shows there too.
    let onChange: (Movie) -> Void
    let onDelete: () -> Void

    init(session: RadarrSession, onChange: @escaping (Movie) -> Void, onDelete: @escaping () -> Void) {
        self.session = session
        self.onChange = onChange
        self.onDelete = onDelete
        let client = session.client
        _list = State(initialValue: MissingList { page, size async throws(APIError) in try await client.missing(page: page, pageSize: size) })
    }

    var body: some View {
        LoadableView(list.state, isEmpty: { $0.isEmpty }, emptyTitle: "Nothing Missing", emptySystemImage: "checkmark.circle", retry: { await list.reload() }) { movies in
            List {
                ForEach(movies) { movie in
                    row(movie)
                }
                MissingPagingRow(list: list)
            }
            .listStyle(.plain)
        }
        .refreshable { await list.reload() }
        .navigationTitle("Missing")
        .navigationSubtitle(list.state.value == nil ? "" : missingCount(list.totalRecords, singular: "movie", plural: "movies"))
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
        .confirmationDialog("Search for all missing movies?", isPresented: $confirmSearchAll, titleVisibility: .visible) {
            Button("Search All") { searchAll() }
        } message: {
            Text("Radarr searches your indexers for every monitored movie without a file (\(list.totalRecords)). This can take a while.")
        }
        .navigationDestination(for: MissingMovieRoute.self) { movieScreen($0) }
        .navigationDestination(item: $opened) { movieScreen($0) }
        .sheet(item: $releaseSearch) { InteractiveSearchScreen(search: $0.search) }
        .sheet(isPresented: $showImport) {
            let client = session.client
            ImportFolderSheet(serviceName: "Radarr", instanceID: session.instance.id, onImported: { Task { await list.reload() } }) {
                () async throws(APIError) -> any ManualImporting in client.manualImporter()
            }
        }
        .task {
            if case .idle = list.state { await list.reload() }
        }
    }

    private func movieScreen(_ route: MissingMovieRoute) -> some View {
        MovieDetailScreen(movieID: route.id, session: session, onChange: onChange, onDelete: {
            onDelete()
            Task { await list.reload() }
        })
    }

    private func row(_ movie: Movie) -> some View {
        NavigationLink(value: MissingMovieRoute(id: movie.id)) {
            HStack(spacing: 12) {
                PosterView(source: CoverImages.source(movie.images, type: .poster, connection: session.connection), width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(MissingText.title(movie)).font(.headline).lineLimit(1)
                    if let releases = MissingText.releases(movie) {
                        Text(releases)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    if movie.isAvailable == false {
                        Text("Not available yet")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button("Search", systemImage: "magnifyingglass") { search(movie) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
        .contextMenu {
            Button("Search", systemImage: "magnifyingglass") { search(movie) }
            Button("Interactive Search", systemImage: "list.bullet.rectangle") {
                releaseSearch = ReleaseSearchRequest(MovieReleaseSearch(client: session.client, movie: movie))
            }
            Button("Unmonitor", systemImage: "bookmark.slash") { unmonitor(movie) }
            Button("Open Movie", systemImage: "film") { opened = MissingMovieRoute(id: movie.id) }
        }
    }

    private func search(_ movie: Movie) {
        let client = session.client
        Task {
            await feedback.search(movie.title, start: { () async throws(APIError) -> Int? in try await client.searchMovie(id: movie.id) },
                                  status: { id async throws(APIError) in try await client.commandStatus(id: id) })
        }
    }

    private func searchAll() {
        let client = session.client
        Task {
            await feedback.search("missing movies", start: { () async throws(APIError) -> Int? in try await client.searchAllMissing() },
                                  status: { id async throws(APIError) in try await client.commandStatus(id: id) })
        }
    }

    private func unmonitor(_ movie: Movie) {
        let client = session.client
        let list = list
        Task {
            await feedback.run("Unmonitoring \(movie.title)…", success: "Unmonitored \(movie.title)") { () async throws(APIError) in
                try await list.unmonitor(movie.id) { () async throws(APIError) in try await client.setMovieMonitored(id: movie.id, false) }
            }
        }
    }
}
