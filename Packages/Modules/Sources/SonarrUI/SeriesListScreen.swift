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
    // One setting for every Library section (the person, 2026-12-11).
    @AppStorage("library.layout") private var layout: LibraryLayout = .list
    @State private var pendingDelete: Series?
    @State private var successTick = 0
    @Environment(FeedbackCenter.self) private var feedback
    @State private var showAdd = false
    @State private var justAdded: SeriesRoute?
    @State private var bulkSheet: SeriesBulkSheet?
    @State private var pendingRoot: String?
    @State private var askMove = false
    @Environment(\.librarySwitch) private var librarySwitch
    @Environment(\.isLibrarySectionActive) private var isLibrarySectionActive
    @State private var searchPresented = false

    init(session: SonarrSession) {
        self.session = session
        _model = State(initialValue: SeriesLibraryModel(client: session.client))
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
                    case .list: seriesList
                    case .grid: seriesGrid
                    }
                }
                .overlay { ProgressView() }
            } else {
            LoadableView(model.state, isEmpty: { $0.isEmpty }, emptyTitle: "No Series", emptySystemImage: "tv", retry: { await model.load() }) { _ in
                Group {
                    switch layout {
                    case .list: seriesList
                    case .grid: seriesGrid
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
        .searchable(text: $model.query, isPresented: $searchPresented, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Series")
        .refreshable { await model.load() }
        .navigationTitle("Series")
        .navigationDestination(for: MissingRoute.self) { _ in
            MissingEpisodesScreen(session: session, onChange: { model.replace($0) }, onDelete: { Task { await model.load() } })
        }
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
                Button("Add Series", systemImage: "plus") { showAdd = true }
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
                        ForEach(SeriesFilterOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Sort", selection: $sort) {
                        ForEach(SeriesSortOption.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.selection.isSelecting {
                BulkActionButtons(count: model.selection.ids.count, isRunning: model.isBulkRunning, delete: { bulkSheet = .delete }) {
                    Button("Monitor", systemImage: "bookmark") { applyEdit(SeriesBulkEdit(monitored: true)) }
                    Button("Unmonitor", systemImage: "bookmark.slash") { applyEdit(SeriesBulkEdit(monitored: false)) }
                    Button("Quality Profile", systemImage: "slider.horizontal.3") { bulkSheet = .profile }
                    Button("Root Folder", systemImage: "folder") { bulkSheet = .rootFolder }
                    Button("Tags", systemImage: "tag") { bulkSheet = .tags }
                    Button("Series Type", systemImage: "list.number") { bulkSheet = .seriesType }
                    Menu("Season Folders", systemImage: "folder.badge.gearshape") {
                        Button("On") { applyEdit(SeriesBulkEdit(seasonFolder: true)) }
                        Button("Off") { applyEdit(SeriesBulkEdit(seasonFolder: false)) }
                    }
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
            Button("Move") { if let root = pendingRoot { applyEdit(SeriesBulkEdit(rootFolderPath: root, moveFiles: true)) }; pendingRoot = nil }
            Button("Don't Move") { if let root = pendingRoot { applyEdit(SeriesBulkEdit(rootFolderPath: root, moveFiles: false)) }; pendingRoot = nil }
            Button("Cancel", role: .cancel) { pendingRoot = nil }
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

    private var seriesList: some View {
        List {
            if librarySwitch != nil {
                LibrarySwitchRow().listHeaderRow()
            }
            ForEach(model.visible) { series in
                if model.selection.isSelecting {
                    SelectableRow(isSelected: model.selection.ids.contains(series.id), toggle: { model.selection.toggle(series.id) }) {
                        SeriesRow(series: series, connection: session.connection)
                    }
                } else {
                    NavigationLink(value: SeriesRoute(id: series.id)) {
                        SeriesRow(series: series, connection: session.connection)
                    }
                    .contextMenu { menu(for: series) } preview: { preview(for: series) }
                }
            }
        }
        .listStyle(.plain)
    }

    private var seriesGrid: some View {
        ScrollView {
            LibrarySwitchRow()
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            LazyVGrid(columns: posterGridColumns, spacing: 16) {
                ForEach(model.visible) { series in
                    if model.selection.isSelecting {
                        Button { model.selection.toggle(series.id) } label: {
                            SeriesCard(series: series, connection: session.connection, isSelected: model.selection.ids.contains(series.id))
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink(value: SeriesRoute(id: series.id)) {
                            SeriesCard(series: series, connection: session.connection, isSelected: nil)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { menu(for: series) } preview: { preview(for: series) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    /// The long-press menu, the same in the list and the grid.
    @ViewBuilder
    private func menu(for series: Series) -> some View {
        Button(series.monitored ? "Unmonitor" : "Monitor", systemImage: series.monitored ? "bookmark.slash" : "bookmark") {
            Task { await run { await model.toggleMonitored(series.id) } }
        }
        Button("Search Monitored Episodes", systemImage: "magnifyingglass") {
            startSearch(series.title) { () async throws(APIError) -> Int? in try await session.client.searchSeries(id: series.id) }
        }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = series }
    }

    private func preview(for series: Series) -> some View {
        MediaPreview(
            title: series.title,
            subtitle: [series.year.map(String.init), series.network].compactMap { $0 }.joined(separator: " · "),
            overview: series.overview,
            poster: CoverImages.source(series.images, type: .poster, connection: session.connection)
        )
    }

    @ViewBuilder
    private func bulkSheetView(_ sheet: SeriesBulkSheet) -> some View {
        let client = session.client
        switch sheet {
        case .profile:
            BulkChoiceSheet(title: "Quality Profile", load: { () async throws(APIError) -> [QualityProfile] in try await client.qualityProfiles() }, label: \.name) {
                applyEdit(SeriesBulkEdit(qualityProfileID: $0.id))
            }
        case .rootFolder:
            BulkChoiceSheet(title: "Root Folder", load: { () async throws(APIError) -> [String] in try await client.rootFolders().map(\.path) }, label: { $0 }) {
                pendingRoot = $0
            }
        case .seriesType:
            BulkChoiceSheet(title: "Series Type", options: SeriesType.allCases, label: \.title) { applyEdit(SeriesBulkEdit(seriesType: $0)) }
        case .tags:
            BulkTagsSheet(source: client) { tags, mode in applyEdit(SeriesBulkEdit(tags: tags, applyTags: mode)) }
        case .delete:
            BulkDeleteSheet(titles: model.selectedSeries.map(\.title), noun: "series", nounPlural: "series") { files, exclude in
                let count = model.selection.ids.count
                model.lastActionError = nil
                if await model.bulkDelete(deleteFiles: files, addImportListExclusion: exclude) {
                    feedback.succeed("Deleted \(count) series")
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

    /// Applies one change to every selected series and reports it in the banner.
    private func applyEdit(_ edit: SeriesBulkEdit) {
        let count = model.selection.ids.count
        Task {
            feedback.tap()
            model.lastActionError = nil
            if await model.bulkEdit(edit) {
                feedback.succeed("Updated \(count) series")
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

/// A series as a card in the grid: poster, title and a progress bar tinted like the list's.
struct SeriesCard: View {
    let series: Series
    let connection: Connection
    let isSelected: Bool?

    var body: some View {
        PosterCard(
            poster: CoverImages.source(series.images, type: .poster, connection: connection),
            title: series.title,
            monitored: series.monitored,
            isSelected: isSelected
        ) {
            if let stats = series.statistics, stats.episodeCount > 0 {
                ProgressView(value: Double(stats.episodeFileCount), total: Double(stats.episodeCount))
                    .tint(SeriesProgressKind(files: stats.episodeFileCount, total: stats.episodeCount, status: series.status, monitored: series.monitored).color)
                    .accessibilityLabel("\(stats.episodeFileCount) of \(stats.episodeCount) episodes")
            } else {
                // Keeps every card the same height.
                ProgressView(value: 0).hidden()
            }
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
                            .tint(SeriesProgressKind(files: progress.files, total: progress.total, status: series.status, monitored: series.monitored).color)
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

extension SeriesProgressKind {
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

/// The sheets the mass editor opens.
enum SeriesBulkSheet: String, Identifiable {
    case profile, rootFolder, seriesType, tags, delete
    var id: String { rawValue }
}
