import Core
import Foundation
import LibraryManagerCore

/// Interactive search for one album.
public struct AlbumReleaseSearch: ReleaseSearching {
    public let client: any LidarrServicing
    public let album: Album
    public let artistName: String?

    public init(client: any LidarrServicing, album: Album, artistName: String? = nil) {
        self.client = client
        self.album = album
        self.artistName = artistName ?? album.artist?.artistName
    }

    public var title: String { artistName.map { "\($0) – \(album.title)" } ?? album.title }
    /// Sizes per minute say little for music, so the list doesn't show them.
    public var runtimeMinutes: Int? { nil }
    public func search() async throws(APIError) -> [Release] { try await client.releases(albumID: album.id) }
    public func grab(_ release: Release) async throws(APIError) { try await client.grab(release) }
}
