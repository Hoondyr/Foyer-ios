import Core
import Foundation
import Observation

@MainActor
@Observable
public final class SeriesLibraryModel {
    public private(set) var state: Loadable<[Series]> = .idle
    public var query = ""
    public var filter: SeriesFilterOption = .all
    public var sort: SeriesSortOption = .title
    public var lastActionError: APIError?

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
            state = .loaded(try await client.series())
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
