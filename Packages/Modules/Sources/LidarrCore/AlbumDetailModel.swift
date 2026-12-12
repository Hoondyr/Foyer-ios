import Core
import Foundation
import LibraryManagerCore
import Observation

/// One album with its tracks, grouped by disc.
@MainActor
@Observable
public final class AlbumDetailModel {
    public private(set) var album: Loadable<Album> = .idle
    public private(set) var artist: Artist?
    public private(set) var tracks: [Track] = []
    public var lastActionError: APIError?

    @ObservationIgnored public let albumID: Int
    @ObservationIgnored public let client: any LidarrServicing
    @ObservationIgnored private let writes = SerialQueue()

    public init(albumID: Int, client: any LidarrServicing, artist: Artist? = nil) {
        self.albumID = albumID
        self.client = client
        self.artist = artist
    }

    /// Track lists per disc, in track order.
    public var tracksByMedium: [Int: [Track]] {
        Dictionary(grouping: tracks, by: \.mediumNumber).mapValues { $0.sorted(by: Self.trackOrder) }
    }

    public var media: [Int] { Set(tracks.map(\.mediumNumber)).sorted() }

    static func trackOrder(_ lhs: Track, _ rhs: Track) -> Bool {
        switch (lhs.absoluteTrackNumber, rhs.absoluteTrackNumber) {
        case let (l?, r?) where l != r: l < r
        case (.some, nil): true
        case (nil, .some): false
        default: lhs.id < rhs.id
        }
    }

    public var canToggleMonitored: Bool {
        guard let album = album.value else { return false }
        return LidarrMonitorRules.canToggle(monitored: album.monitored, artistMonitored: artist?.monitored ?? true)
    }

    public func load() async {
        let previous = album.value
        album = .loading(previous: previous)
        do {
            async let albumTask = client.album(id: albumID)
            async let tracksTask = client.tracks(albumID: albumID)
            let (loaded, loadedTracks) = try await (albumTask, tracksTask)
            tracks = loadedTracks
            album = .loaded(loaded)
            // The album's own copy of its artist may be missing; the artist call has its monitored state.
            if let fetched = try? await client.artist(id: loaded.artistId) { artist = fetched }
        } catch let error as APIError {
            album = error == .cancelled || Task.isCancelled ? .restoring(previous) : .failed(error, previous: previous)
        } catch {
            album = Task.isCancelled || error is CancellationError
                ? .restoring(previous) : .failed(.unreachable(error.localizedDescription), previous: previous)
        }
    }

    public func toggleMonitored() async {
        await writes.run { await self.performToggle() }
    }

    private func performToggle() async {
        guard canToggleMonitored, var current = album.value else { return }
        let original = current
        current.monitored.toggle()
        album = .loaded(current)
        do {
            try await client.setAlbumsMonitored(ids: [albumID], current.monitored)
        } catch {
            album = .loaded(original)
            lastActionError = error
        }
    }
}
