import Core
import Foundation
import Observation

/// A paged server list, such as Wanted → Missing: loads pages as the end scrolls into view,
/// drops rows a shifted page repeats, and ignores pages from before a reload.
@MainActor
@Observable
public final class MissingList<Item: Identifiable & Sendable> where Item.ID: Sendable {
    public private(set) var state: Loadable<[Item]> = .idle
    public private(set) var totalRecords = 0
    public private(set) var isLoadingMore = false
    public var loadMoreError: APIError?
    /// Counts finished load-mores, so a list can ask again when a page added no rows.
    public private(set) var pageLoads = 0
    /// Counts finished reloads, so a list asks for the next page again after one.
    public private(set) var reloads = 0

    @ObservationIgnored private let pageSize: Int
    @ObservationIgnored private let loader: @Sendable (_ page: Int, _ pageSize: Int) async throws(APIError) -> PagedRecords<Item>
    @ObservationIgnored private var nextPage = 2
    @ObservationIgnored private var lastPageEmpty = false
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var isReloading = false
    /// Rows dropped here since the last page; each moves later server records up one place.
    @ObservationIgnored private var removedSincePage = 0

    public init(pageSize: Int = 50, load: @escaping @Sendable (_ page: Int, _ pageSize: Int) async throws(APIError) -> PagedRecords<Item>) {
        self.pageSize = pageSize
        loader = load
    }

    public var hasMore: Bool {
        guard let rows = state.value, !lastPageEmpty else { return false }
        return rows.count < totalRecords
    }

    public func reload() async {
        generation += 1
        let current = generation
        isReloading = true
        isLoadingMore = false
        let previous = state.value
        state = .loading(previous: previous)
        let result: Result<PagedRecords<Item>, APIError>
        do throws(APIError) {
            result = .success(try await loader(1, pageSize))
        } catch {
            result = .failure(error)
        }
        guard current == generation else { return }
        isReloading = false
        switch result {
        case let .success(page):
            state = .loaded(page.records)
            totalRecords = page.totalRecords
            nextPage = 2
            removedSincePage = 0
            lastPageEmpty = page.records.isEmpty
            loadMoreError = nil
            reloads += 1
        case let .failure(error):
            state = error == .cancelled || Task.isCancelled ? .restoring(previous) : .failed(error, previous: previous)
        }
    }

    public func loadMore() async {
        guard !isLoadingMore, !isReloading, hasMore else { return }
        let current = generation
        // After rows were removed, step back so records that moved up a page aren't skipped.
        // Rows seen twice are dropped below.
        let stepBack = (removedSincePage + pageSize - 1) / pageSize
        let page = max(1, nextPage - stepBack)
        isLoadingMore = true
        loadMoreError = nil
        let result: Result<PagedRecords<Item>, APIError>
        do throws(APIError) {
            result = .success(try await loader(page, pageSize))
        } catch {
            result = .failure(error)
        }
        guard current == generation else { return }
        isLoadingMore = false
        switch result {
        case let .success(reply):
            pageLoads += 1
            removedSincePage = 0
            let rows = state.value ?? []
            let known = Set(rows.map(\.id))
            state = .loaded(rows + reply.records.filter { !known.contains($0.id) })
            totalRecords = reply.totalRecords
            nextPage = page + 1
            lastPageEmpty = reply.records.isEmpty
        case .failure(.cancelled):
            break
        case let .failure(error):
            pageLoads += 1
            loadMoreError = error
        }
    }

    /// Runs `call` (an unmonitor request) and, only when it succeeds, drops the row.
    public func unmonitor(_ id: Item.ID, using call: () async throws(APIError) -> Void) async throws(APIError) {
        try await call()
        guard var rows = state.value, let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows.remove(at: index)
        state = .loaded(rows)
        totalRecords = max(0, totalRecords - 1)
        removedSincePage += 1
    }
}
