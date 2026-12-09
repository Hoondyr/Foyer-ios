import Core
import LibraryManagerCore
import LibraryManagerUI
import RadarrCore
import SharedUI
import SwiftUI

struct MovieListScreen: View {
    let session: RadarrSession

    @State private var model: MovieLibraryModel
    @AppStorage("radarr.filter") private var filter: MovieFilterOption = .all
    @AppStorage("radarr.sort") private var sort: MovieSortOption = .title
    @State private var pendingDelete: Movie?
    @State private var successTick = 0
    @Environment(FeedbackCenter.self) private var feedback
    @State private var showAdd = false
    @State private var justAdded: MovieRoute?

    init(session: RadarrSession) {
        self.session = session
        _model = State(initialValue: MovieLibraryModel(client: session.client))
    }

    var body: some View {
        LoadableView(model.state, isEmpty: { $0.isEmpty }, emptyTitle: "No Movies", emptySystemImage: "film", retry: { await model.load() }) { _ in
            List(model.visible) { movie in
                NavigationLink(value: MovieRoute(id: movie.id)) {
                    MovieRow(movie: movie, connection: session.connection)
                }
                .swipeActions(edge: .leading) {
                    Button(movie.monitored ? "Unmonitor" : "Monitor", systemImage: movie.monitored ? "bookmark.slash" : "bookmark") {
                        Task { await run { await model.toggleMonitored(movie.id) } }
                    }
                    .tint(.orange)
                }
                .swipeActions(edge: .trailing) {
                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = movie }
                    Button("Search", systemImage: "magnifyingglass") {
                        startSearch(movie.title) { () async throws(APIError) -> Int? in try await session.client.searchMovie(id: movie.id) }
                    }
                    .tint(.blue)
                }
                .contextMenu {
                    Button(movie.monitored ? "Unmonitor" : "Monitor", systemImage: movie.monitored ? "bookmark.slash" : "bookmark") {
                        Task { await run { await model.toggleMonitored(movie.id) } }
                    }
                    Button("Search", systemImage: "magnifyingglass") {
                        startSearch(movie.title) { () async throws(APIError) -> Int? in try await session.client.searchMovie(id: movie.id) }
                    }
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = movie }
                } preview: {
                    MediaPreview(
                        title: movie.title,
                        subtitle: [movie.year.map(String.init), movie.studio].compactMap { $0 }.joined(separator: " · "),
                        overview: movie.overview,
                        poster: CoverImages.source(movie.images, type: .poster, connection: session.connection)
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
        .searchable(text: $model.query, prompt: "Search Movies")
        .refreshable { await model.load() }
        .navigationTitle("Movies")
        .navigationDestination(for: MovieRoute.self) { route in
            MovieDetailScreen(movieID: route.id, session: session, onChange: { model.replace($0) }, onDelete: { Task { await model.load() } })
        }
        .navigationDestination(item: $justAdded) { route in
            MovieDetailScreen(movieID: route.id, session: session, onChange: { model.replace($0) }, onDelete: { Task { await model.load() } })
        }
        .sheet(isPresented: $showAdd) {
            AddMovieScreen(session: session) { movie in
                Task {
                    await model.load()
                    justAdded = MovieRoute(id: movie.id)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Movie", systemImage: "plus") { showAdd = true }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Sort and Filter", systemImage: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                    Picker("Filter", selection: $filter) {
                        ForEach(MovieFilterOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Sort", selection: $sort) {
                        ForEach(MovieSortOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete \(pendingDelete?.title ?? "movie")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { movie in
            Button("Delete", role: .destructive) { Task { await run { await model.delete(movie.id, deleteFiles: false) } } }
            Button("Delete and Remove Files", role: .destructive) { Task { await run { await model.delete(movie.id, deleteFiles: true) } } }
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

struct MovieRow: View {
    let movie: Movie
    let connection: Connection

    var body: some View {
        HStack(spacing: 12) {
            PosterView(source: CoverImages.source(movie.images, type: .poster, connection: connection), width: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(movie.title).font(.headline).lineLimit(2)
                Text([movie.year.map(String.init), movie.runtime.flatMap { $0 > 0 ? "\($0) min" : nil }].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                MovieFileStatus(movie: movie)
                    .font(.caption)
            }
            Spacer(minLength: 0)
            Image(systemName: movie.monitored ? "bookmark.fill" : "bookmark.slash")
                .foregroundStyle(movie.monitored ? Color.orange : Color.secondary)
                .accessibilityLabel(movie.monitored ? "Monitored" : "Not monitored")
        }
        .padding(.vertical, 2)
    }
}

/// "1080p · 8.4 GB", "Missing" or "Not released".
struct MovieFileStatus: View {
    let movie: Movie

    var body: some View {
        if movie.hasFile {
            let size = movie.movieFile?.size ?? movie.sizeOnDisk ?? 0
            Text([movie.movieFile?.qualityName, size > 0 ? size.formatted(.byteCount(style: .file)) : nil].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(.green)
        } else if movie.isAvailable == true {
            Text(movie.monitored ? "Missing" : "Not downloaded").foregroundStyle(movie.monitored ? Color.red : Color.secondary)
        } else {
            Text("Not released").foregroundStyle(.secondary)
        }
    }
}
