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
    // One setting for every Library section (the person, 2026-12-11).
    @AppStorage("library.layout") private var layout: LibraryLayout = .list
    @State private var pendingDelete: Movie?
    @State private var successTick = 0
    @Environment(FeedbackCenter.self) private var feedback
    @State private var showAdd = false
    @State private var justAdded: MovieRoute?
    @State private var bulkSheet: MovieBulkSheet?
    @State private var pendingRoot: String?
    @State private var askMove = false
    @Environment(\.librarySwitch) private var librarySwitch
    @Environment(\.isLibrarySectionActive) private var isLibrarySectionActive
    @State private var searchPresented = false

    init(session: RadarrSession) {
        self.session = session
        _model = State(initialValue: MovieLibraryModel(client: session.client))
    }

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
                // The first load shows the list itself (just the switch row) with a spinner, so
                // the switch, Select and search don't move or flicker when the rows arrive.
                Group {
                    switch layout {
                    case .list: movieList
                    case .grid: movieGrid
                    }
                }
                .overlay { ProgressView() }
            } else {
            LoadableView(model.state, isEmpty: { $0.isEmpty }, emptyTitle: "No Movies", emptySystemImage: "film", retry: { await model.load() }) { _ in
                Group {
                    switch layout {
                    case .list: movieList
                    case .grid: movieGrid
                    }
                }
                .overlay {
                    if model.visible.isEmpty, !model.query.isEmpty {
                        ContentUnavailableView.search(text: model.query)
                    }
                }
            }
            }
        }
        // Failed or empty: the switch sits above, so the person can always switch away.
        .librarySwitchInset(!isFirstLoad && (model.state.value?.isEmpty ?? true))
        // Always shown, so Series and Movies line up and the switch sits in the same place.
        .searchable(text: $model.query, isPresented: $searchPresented, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Movies")
        .refreshable { await model.load() }
        .navigationTitle("Movies")
        .navigationDestination(for: MissingRoute.self) { _ in
            MissingMoviesScreen(session: session, onChange: { model.replace($0) }, onDelete: { Task { await model.load() } })
        }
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
            if model.selection.isSelecting {
                ToolbarItemGroup(placement: .primaryAction) {
                    let allShown = model.visible.allSatisfy { model.selection.ids.contains($0.id) } && !model.visible.isEmpty
                    Button(allShown ? "Deselect All" : "Select All") {
                        if allShown { model.selection.ids.subtract(model.visible.map(\.id)) } else { model.selectAllVisible() }
                    }
                    Button("Done") { withAnimation { model.selection.end() } }
                }
            } else {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: MissingRoute()) {
                    Label("Missing", systemImage: "exclamationmark.magnifyingglass")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add Movie", systemImage: "plus") { showAdd = true }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Select", systemImage: "checkmark.circle") { withAnimation { model.selection.isSelecting = true } }
                    // Not while the first load runs, so it doesn't flicker when the rows arrive.
                    .disabled(!isFirstLoad && model.visible.isEmpty)
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Sort and Filter", systemImage: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                    Picker("Layout", selection: $layout) {
                        ForEach(LibraryLayout.allCases, id: \.self) { Label($0.title, systemImage: $0.systemImage).tag($0) }
                    }
                    Picker("Filter", selection: $filter) {
                        ForEach(MovieFilterOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Sort", selection: $sort) {
                        ForEach(MovieSortOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.selection.isSelecting {
                BulkActionButtons(count: model.selection.ids.count, isRunning: model.isBulkRunning, delete: { bulkSheet = .delete }) {
                    Button("Monitor", systemImage: "bookmark") { applyEdit(MovieBulkEdit(monitored: true)) }
                    Button("Unmonitor", systemImage: "bookmark.slash") { applyEdit(MovieBulkEdit(monitored: false)) }
                    Button("Quality Profile", systemImage: "slider.horizontal.3") { bulkSheet = .profile }
                    Button("Root Folder", systemImage: "folder") { bulkSheet = .rootFolder }
                    Button("Tags", systemImage: "tag") { bulkSheet = .tags }
                    Button("Minimum Availability", systemImage: "calendar") { bulkSheet = .availability }
                }
            }
        }
        // Leaving the tab ends Select mode, so stale picks can't be deleted later. Sheets don't trigger this.
        .onDisappear { model.selection.end() }
        // Switching to another Library section ends Select mode and closes search here too,
        // so the keyboard doesn't keep typing into a hidden list. The search text is kept.
        .onChange(of: isLibrarySectionActive) { _, active in
            if !active {
                model.selection.end()
                searchPresented = false
            }
        }
        .sheet(item: $bulkSheet, onDismiss: { if pendingRoot != nil { askMove = true } }) { sheet in
            bulkSheetView(sheet)
        }
        .confirmationDialog("Move files to the new folder?", isPresented: $askMove, titleVisibility: .visible) {
            Button("Move") { if let root = pendingRoot { applyEdit(MovieBulkEdit(rootFolderPath: root, moveFiles: true)) }; pendingRoot = nil }
            Button("Don't Move") { if let root = pendingRoot { applyEdit(MovieBulkEdit(rootFolderPath: root, moveFiles: false)) }; pendingRoot = nil }
            Button("Cancel", role: .cancel) { pendingRoot = nil }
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

    private var movieList: some View {
        List {
            if librarySwitch != nil {
                LibrarySwitchRow().listHeaderRow()
            }
            ForEach(model.visible) { movie in
                if model.selection.isSelecting {
                    SelectableRow(isSelected: model.selection.ids.contains(movie.id), toggle: { model.selection.toggle(movie.id) }) {
                        MovieRow(movie: movie, connection: session.connection)
                    }
                } else {
                    NavigationLink(value: MovieRoute(id: movie.id)) {
                        MovieRow(movie: movie, connection: session.connection)
                    }
                    .contextMenu { menu(for: movie) } preview: { preview(for: movie) }
                }
            }
        }
        .listStyle(.plain)
    }

    private var movieGrid: some View {
        ScrollView {
            LibrarySwitchRow()
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            LazyVGrid(columns: posterGridColumns, spacing: 16) {
                ForEach(model.visible) { movie in
                    if model.selection.isSelecting {
                        Button { model.selection.toggle(movie.id) } label: {
                            MovieCard(movie: movie, connection: session.connection, isSelected: model.selection.ids.contains(movie.id))
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink(value: MovieRoute(id: movie.id)) {
                            MovieCard(movie: movie, connection: session.connection, isSelected: nil)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { menu(for: movie) } preview: { preview(for: movie) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    /// The long-press menu, the same in the list and the grid.
    @ViewBuilder
    private func menu(for movie: Movie) -> some View {
        Button(movie.monitored ? "Unmonitor" : "Monitor", systemImage: movie.monitored ? "bookmark.slash" : "bookmark") {
            Task { await run { await model.toggleMonitored(movie.id) } }
        }
        Button("Search", systemImage: "magnifyingglass") {
            startSearch(movie.title) { () async throws(APIError) -> Int? in try await session.client.searchMovie(id: movie.id) }
        }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = movie }
    }

    private func preview(for movie: Movie) -> some View {
        MediaPreview(
            title: movie.title,
            subtitle: [movie.year.map(String.init), movie.studio].compactMap { $0 }.joined(separator: " · "),
            overview: movie.overview,
            poster: CoverImages.source(movie.images, type: .poster, connection: session.connection)
        )
    }

    @ViewBuilder
    private func bulkSheetView(_ sheet: MovieBulkSheet) -> some View {
        let client = session.client
        switch sheet {
        case .profile:
            BulkChoiceSheet(title: "Quality Profile", load: { () async throws(APIError) -> [QualityProfile] in try await client.qualityProfiles() }, label: \.name) {
                applyEdit(MovieBulkEdit(qualityProfileID: $0.id))
            }
        case .rootFolder:
            BulkChoiceSheet(title: "Root Folder", load: { () async throws(APIError) -> [String] in try await client.rootFolders().map(\.path) }, label: { $0 }) {
                pendingRoot = $0
            }
        case .availability:
            BulkChoiceSheet(title: "Minimum Availability", options: MinimumAvailability.allCases, label: \.label) {
                applyEdit(MovieBulkEdit(minimumAvailability: $0))
            }
        case .tags:
            BulkTagsSheet(source: client) { tags, mode in applyEdit(MovieBulkEdit(tags: tags, applyTags: mode)) }
        case .delete:
            BulkDeleteSheet(titles: model.selectedMovies.map(\.title), noun: "movie", nounPlural: "movies") { files, exclude in
                let count = model.selection.ids.count
                model.lastActionError = nil
                if await model.bulkDelete(deleteFiles: files, addImportExclusion: exclude) {
                    feedback.succeed(count == 1 ? "Deleted 1 movie" : "Deleted \(count) movies")
                    return true
                }
                if let error = model.lastActionError {
                    model.lastActionError = nil
                    if error != .cancelled { feedback.fail(error) }
                }
                return false
            }
        }
    }

    /// Applies one change to every selected movie and reports it in the banner.
    private func applyEdit(_ edit: MovieBulkEdit) {
        let count = model.selection.ids.count
        Task {
            feedback.tap()
            model.lastActionError = nil
            if await model.bulkEdit(edit) {
                feedback.succeed(count == 1 ? "Updated 1 movie" : "Updated \(count) movies")
            } else if let error = model.lastActionError {
                model.lastActionError = nil
                if error != .cancelled { feedback.fail(error) }
            }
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

/// "1080p · 8.4 GB", "Missing", "Not downloaded" or "Not released".
struct MovieFileStatus: View {
    let movie: Movie

    var body: some View {
        let state = MovieFileState(movie)
        switch state {
        case .downloaded:
            let size = movie.movieFile?.size ?? movie.sizeOnDisk ?? 0
            Text([movie.movieFile?.qualityName, size > 0 ? size.formatted(.byteCount(style: .file)) : nil].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(state.color)
        case .missing, .notDownloaded, .notReleased:
            Text(state.cardText).foregroundStyle(state.color)
        }
    }
}

/// A movie as a card in the grid: poster, title and one coloured status word.
struct MovieCard: View {
    let movie: Movie
    let connection: Connection
    let isSelected: Bool?

    var body: some View {
        let state = MovieFileState(movie)
        PosterCard(
            poster: CoverImages.source(movie.images, type: .poster, connection: connection),
            title: movie.title,
            monitored: movie.monitored,
            isSelected: isSelected
        ) {
            Text(state.cardText).foregroundStyle(state.color)
        }
    }
}

extension MovieFileState {
    /// The same colours as the list: green on disk, red missing, grey otherwise.
    var color: Color {
        switch self {
        case .downloaded: .green
        case .missing: .red
        case .notDownloaded, .notReleased: .secondary
        }
    }
}

/// The sheets the mass editor opens.
enum MovieBulkSheet: String, Identifiable {
    case profile, rootFolder, availability, tags, delete
    var id: String { rawValue }
}
