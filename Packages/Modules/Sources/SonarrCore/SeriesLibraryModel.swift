import Core
import Foundation
import LibraryManagerCore
import Observation

@MainActor
@Observable
public final class SeriesLibraryModel {
    public private(set) var state: Loadable<[Series]> = .idle
    public var query = ""
    public var filter: SeriesFilterOption = .all
    public var sort: SeriesSortOption = .title
    public var lastActionError: APIError?
    /// Select mode for the mass editor.
    public var selection = FileSelection()
    /// True while a mass edit or delete is being sent and the list reloads.
    public private(set) var isBulkRunning = false

    @ObservationIgnored public let client: any SonarrServicing
    @ObservationIgnored private let writes = SerialQueue()

    public init(client: any SonarrServicing) {
        self.client = client
    }

    public var visible: [Series] {
        SeriesFilter.apply(state.value ?? [], query: query, filter: filter, sort: sort)
    }

    public func load() async {
        let previous = state.value
        state = .loading(previous: previous)
        do {
            let loaded = try await client.series()
            state = .loaded(loaded)
            selection.prune(to: Set(loaded.map(\.id)))
        } catch {
            state = error == .cancelled || Task.isCancelled ? .restoring(previous) : .failed(error, previous: previous)
        }
    }

    public func toggleMonitored(_ id: Int) async {
        await writes.run { await self.performToggleMonitored(id) }
    }

    private func performToggleMonitored(_ id: Int) async {
        guard let current = state.value?.first(where: { $0.id == id }) else { return }
        let target = !current.monitored
        update(id) { $0.monitored = target }
        do {
            try await client.setSeriesMonitored(id: id, target)
        } catch {
            update(id) { $0.monitored = current.monitored }
            lastActionError = error
        }
    }

    public func search(_ id: Int) async {
        do {
            try await client.searchSeries(id: id)
        } catch {
            lastActionError = error
        }
    }

    public func delete(_ id: Int, deleteFiles: Bool) async {
        do {
            try await client.deleteSeries(id: id, deleteFiles: deleteFiles)
            if let list = state.value { state = .loaded(list.filter { $0.id != id }) }
        } catch {
            lastActionError = error
        }
    }

    /// Selects every series the search and filter show; earlier picks that are hidden stay selected.
    public func selectAllVisible() {
        selection.ids.formUnion(visible.map(\.id))
    }

    /// The selected series: the shown ones in list order, then any hidden by search or filter.
    public var selectedSeries: [Series] {
        let shown = visible.filter { selection.ids.contains($0.id) }
        let shownIDs = Set(shown.map(\.id))
        let hidden = (state.value ?? []).filter { selection.ids.contains($0.id) && !shownIDs.contains($0.id) }
        return shown + hidden
    }

    /// Applies one change to every selected series. Success ends Select mode; either way the list reloads.
    public func bulkEdit(_ edit: SeriesBulkEdit) async -> Bool {
        await bulk { (ids: [Int]) async throws(APIError) in try await self.client.editSeries(ids: ids, edit) }
    }

    /// Removes every selected series from the library.
    public func bulkDelete(deleteFiles: Bool, addImportListExclusion: Bool) async -> Bool {
        await bulk { (ids: [Int]) async throws(APIError) in
            try await self.client.deleteSeries(ids: ids, deleteFiles: deleteFiles, addImportListExclusion: addImportListExclusion)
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

    /// Replaces one series after an edit elsewhere (for example the detail screen).
    public func replace(_ series: Series) {
        update(series.id) { $0 = series }
    }

    private func update(_ id: Int, _ change: (inout Series) -> Void) {
        guard var list = state.value, let index = list.firstIndex(where: { $0.id == id }) else { return }
        change(&list[index])
        switch state {
        case let .failed(error, _): state = .failed(error, previous: list)
        case .loading: state = .loading(previous: list)
        default: state = .loaded(list)
        }
    }
}
