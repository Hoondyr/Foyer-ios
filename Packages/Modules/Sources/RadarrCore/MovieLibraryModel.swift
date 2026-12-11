import Core
import Foundation
import LibraryManagerCore
import Observation

@MainActor
@Observable
public final class MovieLibraryModel {
    public private(set) var state: Loadable<[Movie]> = .idle
    public var query = ""
    public var filter: MovieFilterOption = .all
    public var sort: MovieSortOption = .title
    public var lastActionError: APIError?
    /// Select mode for the mass editor.
    public var selection = FileSelection()
    /// True while a mass edit or delete is being sent and the list reloads.
    public private(set) var isBulkRunning = false

    @ObservationIgnored public let client: any RadarrServicing
    @ObservationIgnored private let writes = SerialQueue()

    public init(client: any RadarrServicing) {
        self.client = client
    }

    public var visible: [Movie] {
        MovieFilter.apply(state.value ?? [], query: query, filter: filter, sort: sort)
    }

    public func load() async {
        let previous = state.value
        state = .loading(previous: previous)
        do {
            let loaded = try await client.movies()
            state = .loaded(loaded)
            selection.prune(to: Set(loaded.map(\.id)))
        } catch {
            state = error == .cancelled || Task.isCancelled ? .restoring(previous) : .failed(error, previous: previous)
        }
    }

    /// Selects every movie the search and filter show; earlier picks that are hidden stay selected.
    public func selectAllVisible() {
        selection.ids.formUnion(visible.map(\.id))
    }

    /// The selected movies: the shown ones in list order, then any hidden by search or filter.
    public var selectedMovies: [Movie] {
        let shown = visible.filter { selection.ids.contains($0.id) }
        let shownIDs = Set(shown.map(\.id))
        let hidden = (state.value ?? []).filter { selection.ids.contains($0.id) && !shownIDs.contains($0.id) }
        return shown + hidden
    }

    /// Applies one change to every selected movie. Success ends Select mode; either way the list reloads.
    public func bulkEdit(_ edit: MovieBulkEdit) async -> Bool {
        await bulk { (ids: [Int]) async throws(APIError) in try await self.client.editMovies(ids: ids, edit) }
    }

    /// Removes every selected movie from the library.
    public func bulkDelete(deleteFiles: Bool, addImportExclusion: Bool) async -> Bool {
        await bulk { (ids: [Int]) async throws(APIError) in
            try await self.client.deleteMovies(ids: ids, deleteFiles: deleteFiles, addImportExclusion: addImportExclusion)
        }
    }

    private func bulk(_ call: (_ ids: [Int]) async throws(APIError) -> Void) async -> Bool {
        // One mass change at a time: a second one could land first and undo the first.
        guard !isBulkRunning else { return false }
        let ids = selection.ids.sorted()
        guard !ids.isEmpty else { return true }
        isBulkRunning = true
        defer { isBulkRunning = false }
        do throws(APIError) {
            try await call(ids)
        } catch {
            lastActionError = error
            await load()
            return false
        }
        selection.end()
        await load()
        return true
    }

    public func toggleMonitored(_ id: Int) async {
        await writes.run { await self.performToggleMonitored(id) }
    }

    private func performToggleMonitored(_ id: Int) async {
        guard let current = state.value?.first(where: { $0.id == id }) else { return }
        let target = !current.monitored
        update(id) { $0.monitored = target }
        do {
            try await client.setMovieMonitored(id: id, target)
        } catch {
            update(id) { $0.monitored = current.monitored }
            lastActionError = error
        }
    }

    public func search(_ id: Int) async {
        do { try await client.searchMovie(id: id) } catch { lastActionError = error }
    }

    public func delete(_ id: Int, deleteFiles: Bool) async {
        do {
            try await client.deleteMovie(id: id, deleteFiles: deleteFiles)
            if let list = state.value { state = .loaded(list.filter { $0.id != id }) }
        } catch {
            lastActionError = error
        }
    }

    public func replace(_ movie: Movie) {
        update(movie.id) { $0 = movie }
    }

    private func update(_ id: Int, _ change: (inout Movie) -> Void) {
        guard var list = state.value, let index = list.firstIndex(where: { $0.id == id }) else { return }
        change(&list[index])
        switch state {
        case let .failed(error, _): state = .failed(error, previous: list)
        case .loading: state = .loading(previous: list)
        default: state = .loaded(list)
        }
    }
}

@MainActor
@Observable
public final class MovieDetailModel {
    public private(set) var movie: Loadable<Movie> = .idle
    public private(set) var files: [MovieFile] = []
    public private(set) var extras: [ExtraFile] = []
    public var selection = FileSelection()
    public var lastActionError: APIError?

    @ObservationIgnored public let movieID: Int
    @ObservationIgnored public let client: any RadarrServicing
    @ObservationIgnored private let writes = SerialQueue()

    public init(movieID: Int, client: any RadarrServicing) {
        self.movieID = movieID
        self.client = client
    }

    public func load() async {
        let previous = movie.value
        movie = .loading(previous: previous)
        do {
            async let movieTask = client.movie(id: movieID)
            async let filesTask = client.movieFiles(movieID: movieID)
            async let extrasTask = try? client.extraFiles(movieID: movieID)
            let (loaded, loadedFiles) = try await (movieTask, filesTask)
            extras = await extrasTask ?? []
            files = loadedFiles
            selection.prune(to: Set(loadedFiles.map(\.id)))
            // The screen only offers Select for two or more files.
            if loadedFiles.count < 2 { selection.end() }
            movie = .loaded(loaded)
        } catch let error as APIError {
            movie = error == .cancelled || Task.isCancelled ? .restoring(previous) : .failed(error, previous: previous)
        } catch {
            movie = Task.isCancelled || error is CancellationError
                ? .restoring(previous) : .failed(.unreachable(error.localizedDescription), previous: previous)
        }
    }

    public func toggleMonitored() async {
        await writes.run { await self.performToggleMonitored() }
    }

    private func performToggleMonitored() async {
        guard var current = movie.value else { return }
        let original = current
        current.monitored.toggle()
        movie = .loaded(current)
        do {
            try await client.setMovieMonitored(id: movieID, current.monitored)
        } catch {
            movie = .loaded(original)
            lastActionError = error
        }
    }

    public func search() async {
        do { try await client.searchMovie(id: movieID) } catch { lastActionError = error }
    }

    /// Saves the Edit Movie form. An unchanged draft sends nothing.
    public func save(_ draft: MovieEditDraft, moveFiles: Bool) async -> Bool {
        guard !draft.isEmpty else { return true }
        do {
            try await client.updateMovie(id: movieID, draft, moveFiles: moveFiles)
        } catch {
            lastActionError = error
            return false
        }
        await load()
        return true
    }

    /// Saves an edit to files. Like a delete: on success the selection ends; either way the screen reloads.
    public func updateFiles(ids: [Int], with edit: FileEdit) async -> Bool {
        do {
            try await client.updateMovieFiles(ids: ids, with: edit)
        } catch {
            lastActionError = error
            await load()
            return false
        }
        selection.end()
        await load()
        return true
    }

    /// Deletes files from disk. On success the selection ends and the movie reloads.
    public func deleteFiles(ids: [Int]) async -> Bool {
        do {
            try await client.deleteMovieFiles(ids: ids)
        } catch {
            // A bulk delete can fail partway, so reload to show what's really left. The reload prunes
            // the selection to the files still there, and ends it when fewer than two are left.
            lastActionError = error
            await load()
            return false
        }
        selection.end()
        await load()
        return true
    }

    public func delete(deleteFiles: Bool) async -> Bool {
        do {
            try await client.deleteMovie(id: movieID, deleteFiles: deleteFiles)
            return true
        } catch {
            lastActionError = error
            return false
        }
    }
}
