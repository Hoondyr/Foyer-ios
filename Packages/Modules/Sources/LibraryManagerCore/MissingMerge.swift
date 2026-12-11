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

    public mutating func append(_ page: PagedRecords<Item>, from server: ServerTag, pageSize: Int) {}

    public mutating func stopPaging(_ server: UUID) {}

    public mutating func remove(_ id: ServedID) {}

    public func nextPage(_ server: UUID) -> Int { 1 }

    public var visible: [Served<Item>] { [] }

    public var hasMore: Bool { false }

    public var lanesToLoad: [UUID] { [] }

    public var totalRecords: Int { 0 }
}
