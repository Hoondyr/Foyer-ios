import Core
import Foundation
import LibraryManagerCore

public enum LidarrCovers {
    /// The album's cover, or its artist's poster when the album has none.
    public static func albumCover(_ album: Album, artist: Artist? = nil, connection: Connection) -> ImageSource? {
        CoverImages.source(album.images, type: .cover, connection: connection, version: .v1)
            ?? (artist ?? album.artist).flatMap { artistPoster($0, connection: connection) }
    }

    public static func artistPoster(_ artist: Artist, connection: Connection) -> ImageSource? {
        CoverImages.source(artist.images, type: .poster, connection: connection, version: .v1)
    }

    /// A search result's poster, usually only the remote one since the artist isn't added yet.
    public static func lookupPoster(_ lookup: ArtistLookup, connection: Connection) -> ImageSource? {
        CoverImages.source(lookup.images, type: .poster, connection: connection, version: .v1)
    }

    public static func artistBackdrop(_ artist: Artist, connection: Connection) -> ImageSource? {
        CoverImages.source(artist.images, type: .fanart, connection: connection, version: .v1)
    }
}

public struct LidarrCalendarSource: CalendarSource {
    public let instance: ServiceInstance
    private let http: HTTPClient
    private let connections: any ConnectionProvider

    public init(instance: ServiceInstance, http: HTTPClient, connections: any ConnectionProvider) {
        self.instance = instance
        self.http = http
        self.connections = connections
    }

    public func events(in range: DateInterval) async throws(APIError) -> [CalendarEvent] {
        let connection = try await connections.connection(for: instance)
        let albums = try await LidarrClient(http: http, connection: connection).calendar(start: range.start, end: range.end)
        return LidarrCalendar.events(albums, instance: instance, connection: connection)
    }
}

public enum LidarrCalendar {
    public static func events(_ albums: [Album], instance: ServiceInstance, connection: Connection) -> [CalendarEvent] {
        albums.compactMap { album in
            guard let date = album.releaseDate else { return nil }
            return CalendarEvent(
                id: "lidarr-\(instance.id.uuidString.lowercased())-alb-\(album.id)",
                date: date,
                title: album.artist?.artistName ?? "Unknown Artist",
                subtitle: album.title,
                detail: album.albumType,
                poster: LidarrCovers.albumCover(album, connection: connection),
                hasFile: album.statistics?.isComplete ?? false,
                instanceID: instance.id,
                kindID: instance.kindID,
                mediaID: album.id
            )
        }
    }
}

public struct LidarrActivitySource: ActivitySource {
    public let instance: ServiceInstance
    private let http: HTTPClient
    private let connections: any ConnectionProvider

    public init(instance: ServiceInstance, http: HTTPClient, connections: any ConnectionProvider) {
        self.instance = instance
        self.http = http
        self.connections = connections
    }

    private var prefix: String { "lidarr-\(instance.id.uuidString.lowercased())-q-" }

    public func items() async throws(APIError) -> [ActivityItem] {
        let connection = try await connections.connection(for: instance)
        return try await LidarrClient(http: http, connection: connection).queue().map { record in
            ActivityItem(
                id: prefix + "\(record.id)",
                title: record.artist?.artistName ?? record.title ?? "Unknown",
                subtitle: record.album?.title,
                progress: downloadProgress(size: record.size, sizeLeft: record.sizeleft),
                status: activityStatus(status: record.status, trackedDownloadState: record.trackedDownloadState),
                timeLeft: TimeLeftParser.parse(record.timeleft),
                sizeBytes: Int64(record.size),
                message: queueMessage(errorMessage: record.errorMessage, statusMessages: record.statusMessages),
                instanceID: instance.id,
                kindID: instance.kindID,
                downloadID: record.downloadId,
                needsImportAction: needsImportAction(status: record.status, trackedDownloadState: record.trackedDownloadState)
            )
        }
    }

    public func remove(itemID: String, blocklist: Bool) async throws(APIError) {
        guard itemID.hasPrefix(prefix), let id = Int(itemID.dropFirst(prefix.count)) else { throw .notFound }
        let connection = try await connections.connection(for: instance)
        try await LidarrClient(http: http, connection: connection).removeQueueItem(id: id, blocklist: blocklist)
    }
}
