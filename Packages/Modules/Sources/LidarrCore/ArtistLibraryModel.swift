import Core
import Foundation
import LibraryManagerCore
import Observation

/// The Music list for one or more ticked Lidarr servers. Every row carries its server, so the
/// same artist on two servers is two rows, and every action goes to the row's own server.
@MainActor
@Observable
public final class ArtistLibraryModel {
    public private(set) var state: Loadable<[Served<Artist>]> = .idle
    /// Ticked servers that didn't answer on the last load, while others did.
    public private(set) var failures: [ServerFailure] = []
    public var query = ""
    public var filter: ArtistFilterOption = .all
    public var sort: ArtistSortOption = .name
    public var lastActionError: APIError?
    /// Select mode for the mass editor (14b).
    public var selection = ItemSelection<ServedID>()

    @ObservationIgnored public let servers: [ServerClient<any LidarrServicing>]
    @ObservationIgnored private let writes = SerialQueue()

    public init(servers: [ServerClient<any LidarrServicing>]) {
        self.servers = servers
    }

    public var visible: [Served<Artist>] {
        ArtistFilter.apply(state.value ?? [], query: query, filter: filter, sort: sort)
    }

    public func client(for server: UUID) -> (any LidarrServicing)? {
        servers.first { $0.tag.id == server }?.client
    }

    public func load() async {
        let previous = state.value
        state = .loading(previous: previous)
        do throws(APIError) {
            let result = try await MultiServerLoad.all(servers) { (client: any LidarrServicing) async throws(APIError) -> [Artist] in
                try await client.artists()
            }
            if result.items.isEmpty, let first = result.failures.first, result.failures.count == servers.count {
                failures = []
                state = .failed(first.error, previous: previous)
                return
            }
            failures = result.failures
            state = .loaded(result.items)
            let unanswered = Set(result.failures.map(\.server.id))
            selection.prune(to: Set(result.items.map(\.id)).union(selection.ids.filter { unanswered.contains($0.server) }))
        } catch {
            state = error == .cancelled || Task.isCancelled ? .restoring(previous) : .failed(error, previous: previous)
        }
    }

    public func toggleMonitored(_ id: ServedID) async {
        await writes.run { await self.performToggleMonitored(id) }
    }

    private func performToggleMonitored(_ id: ServedID) async {
        guard let current = state.value?.first(where: { $0.id == id }), let client = client(for: id.server) else { return }
        let target = !current.item.monitored
        update(id) { $0.monitored = target }
        do {
            try await client.setArtistMonitored(id: id.item, target)
        } catch {
            update(id) { $0.monitored = current.item.monitored }
            lastActionError = error
        }
    }

    /// Starts ArtistSearch and returns the command id.
    public func search(_ id: ServedID) async -> Int? {
        do {
            return try await client(for: id.server)?.searchArtist(id: id.item)
        } catch {
            lastActionError = error
            return nil
        }
    }

    public func delete(_ id: ServedID, deleteFiles: Bool) async {
        do {
            try await client(for: id.server)?.deleteArtist(id: id.item, deleteFiles: deleteFiles, addImportListExclusion: false)
            if let list = state.value { state = .loaded(list.filter { $0.id != id }) }
        } catch {
            lastActionError = error
        }
    }

    /// Replaces one artist after an edit elsewhere (for example the artist screen).
    public func replace(_ artist: Artist, on server: UUID) {
        update(ServedID(server: server, item: artist.id)) { $0 = artist }
    }

    /// Adds a freshly added artist without a reload.
    public func insert(_ artist: Artist, on server: ServerTag) {
        guard var list = state.value, !list.contains(where: { $0.id == ServedID(server: server.id, item: artist.id) }) else { return }
        list.append(Served(server: server, item: artist))
        state = .loaded(list)
    }

    private func update(_ id: ServedID, _ change: (inout Artist) -> Void) {
        guard var list = state.value, let index = list.firstIndex(where: { $0.id == id }) else { return }
        change(&list[index].item)
        switch state {
        case let .failed(error, _): state = .failed(error, previous: list)
        case .loading: state = .loading(previous: list)
        default: state = .loaded(list)
        }
    }
}
