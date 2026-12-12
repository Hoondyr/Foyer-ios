import Core
import Foundation
import Observation

/// One Bazarr wanted list (Missing Subtitles), loaded in pages as the end scrolls into view.
/// Pages from before a reload are ignored.
@MainActor
@Observable
public final class WantedList<Item: Identifiable & Sendable> {
    public typealias Loader = @Sendable (_ start: Int, _ length: Int) async throws(APIError) -> BazarrPage<Item>

    public private(set) var state: Loadable<[Item]> = .idle
    public private(set) var total = 0
    public private(set) var isLoadingMore = false
    public var loadMoreError: APIError?

    @ObservationIgnored private let pageSize: Int
    @ObservationIgnored private let loader: Loader

    public init(pageSize: Int = 50, load: @escaping Loader) {
        self.pageSize = pageSize
        loader = load
    }

    // RED stubs.
    public var hasMore: Bool { false }
    public func reload() async {}
    public func loadMore() async {}
    public func remove(_ id: Item.ID) {}
}
