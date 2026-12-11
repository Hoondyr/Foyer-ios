import Foundation

/// Wanted → Missing from several servers as one list, in the service's own order. Each server
/// pages on its own; a row shows only once no server that still has pages could send a row
/// that belongs above it, so a new page never pushes rows in above what's on screen.
public struct MissingMerge<Item: Identifiable & Sendable> where Item.ID == Int {
    private struct Lane {
        let server: ServerTag
        var rows: [Item] = []
        var total = 0
        var loadedPage = 0
        var stopped = false
        /// Rows dropped since the last page; each moves later server records up one place.
        var removedSincePage = 0
        var pageSize = 50

        var isFinished: Bool { stopped || rows.count >= total }
    }

    private let order: @Sendable (Item, Item) -> Bool
    private var lanes: [Lane] = []

    public init(order: @escaping @Sendable (Item, Item) -> Bool) {
        self.order = order
    }

    /// Adds one server's page. Rows that server already sent (a shifted page) are dropped.
    public mutating func append(_ page: PagedRecords<Item>, from server: ServerTag, pageSize: Int) {
        let index = laneIndex(server)
        let known = Set(lanes[index].rows.map(\.id))
        lanes[index].rows += page.records.filter { !known.contains($0.id) }
        lanes[index].total = page.totalRecords
        lanes[index].loadedPage = page.page
        lanes[index].pageSize = max(1, pageSize)
        lanes[index].removedSincePage = 0
        if page.records.isEmpty { lanes[index].stopped = true }
    }

    /// The server sent an empty page or failed: show what it has and stop waiting on it.
    public mutating func stopPaging(_ server: UUID) {
        guard let index = lanes.firstIndex(where: { $0.server.id == server }) else { return }
        lanes[index].stopped = true
    }

    /// Drops a row after it was unmonitored on its server.
    public mutating func remove(_ id: ServedID) {
        guard let index = lanes.firstIndex(where: { $0.server.id == id.server }),
              let row = lanes[index].rows.firstIndex(where: { $0.id == id.item }) else { return }
        lanes[index].rows.remove(at: row)
        lanes[index].total = max(0, lanes[index].total - 1)
        lanes[index].removedSincePage += 1
    }

    /// The page to ask this server for next, a page back after rows were removed so records
    /// that moved up aren't skipped.
    public func nextPage(_ server: UUID) -> Int {
        guard let lane = lanes.first(where: { $0.server.id == server }) else { return 1 }
        let stepBack = (lane.removedSincePage + lane.pageSize - 1) / lane.pageSize
        return max(1, lane.loadedPage + 1 - stepBack)
    }

    /// The last row of the earliest server that still has pages; rows after it wait.
    private var cutoff: Item? {
        lanes.filter { !$0.isFinished }.compactMap(\.rows.last).min(by: order)
    }

    /// Every server's rows merged in order (each server's own order kept), up to the cutoff.
    public var visible: [Served<Item>] {
        if lanes.contains(where: { !$0.isFinished && $0.rows.isEmpty }) { return [] }
        let cut = cutoff
        var heads = Array(repeating: 0, count: lanes.count)
        var merged: [Served<Item>] = []
        while true {
            var best: Int?
            for (index, lane) in lanes.enumerated() where heads[index] < lane.rows.count {
                guard let current = best else { best = index; continue }
                let candidate = lane.rows[heads[index]]
                let leader = lanes[current].rows[heads[current]]
                if order(candidate, leader)
                    || (!order(leader, candidate) && lane.server.name.localizedStandardCompare(lanes[current].server.name) == .orderedAscending) {
                    best = index
                }
            }
            guard let index = best else { break }
            let row = lanes[index].rows[heads[index]]
            if let cut, order(cut, row) { break }
            merged.append(Served(server: lanes[index].server, item: row))
            heads[index] += 1
        }
        return merged
    }

    public var hasMore: Bool { lanes.contains { !$0.isFinished } }

    /// The servers whose next page could show more rows: the ones holding the cutoff.
    public var lanesToLoad: [UUID] {
        guard let cut = cutoff else { return lanes.filter { !$0.isFinished }.map(\.server.id) }
        return lanes.filter { lane in
            guard !lane.isFinished, let last = lane.rows.last else { return !lane.isFinished }
            return !order(cut, last) && !order(last, cut)
        }.map(\.server.id)
    }

    public var totalRecords: Int { lanes.reduce(0) { $0 + $1.total } }

    private mutating func laneIndex(_ server: ServerTag) -> Int {
        if let index = lanes.firstIndex(where: { $0.server.id == server.id }) { return index }
        lanes.append(Lane(server: server))
        return lanes.count - 1
    }
}
