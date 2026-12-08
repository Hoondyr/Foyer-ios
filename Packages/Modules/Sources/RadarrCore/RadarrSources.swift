import Core
import Foundation
import LibraryManagerCore

public struct RadarrCalendarSource: CalendarSource {
    public let instance: ServiceInstance
    private let http: HTTPClient
    private let connections: any ConnectionProvider

    public init(instance: ServiceInstance, http: HTTPClient, connections: any ConnectionProvider) {
        self.instance = instance
        self.http = http
        self.connections = connections
    }

    /// One event per release type (cinema, digital, physical) that falls inside the range.
    public func events(in range: DateInterval) async throws(APIError) -> [CalendarEvent] {
        let connection = try await connections.connection(for: instance)
        let movies = try await RadarrClient(http: http, connection: connection).calendar(start: range.start, end: range.end)
        return movies.flatMap { movie -> [CalendarEvent] in
            let releases: [(key: String, label: String, date: Date?)] = [
                ("cinema", "In Cinemas", movie.inCinemas),
                ("digital", "Digital Release", movie.digitalRelease),
                ("physical", "Physical Release", movie.physicalRelease),
            ]
            return releases.compactMap { release in
                guard let date = release.date, range.contains(date) else { return nil }
                return CalendarEvent(
                    id: "radarr-\(instance.id.uuidString.lowercased())-movie-\(movie.id)-\(release.key)",
                    date: date,
                    title: movie.title,
                    subtitle: release.label,
                    detail: movie.studio,
                    poster: CoverImages.source(movie.images, type: .poster, connection: connection),
                    hasFile: movie.hasFile,
                    instanceID: instance.id,
                    kindID: instance.kindID
                )
            }
        }
    }
}

public struct RadarrActivitySource: ActivitySource {
    public let instance: ServiceInstance
    private let http: HTTPClient
    private let connections: any ConnectionProvider

    public init(instance: ServiceInstance, http: HTTPClient, connections: any ConnectionProvider) {
        self.instance = instance
        self.http = http
        self.connections = connections
    }

    private var prefix: String { "radarr-\(instance.id.uuidString.lowercased())-q-" }

    public func items() async throws(APIError) -> [ActivityItem] {
        let connection = try await connections.connection(for: instance)
        return try await RadarrClient(http: http, connection: connection).queue().map { record in
            ActivityItem(
                id: prefix + "\(record.id)",
                title: record.movie?.title ?? record.title ?? "Unknown",
                subtitle: record.movie?.year.map(String.init),
                progress: downloadProgress(size: record.size, sizeLeft: record.sizeleft),
                status: activityStatus(status: record.status, trackedDownloadState: record.trackedDownloadState),
                timeLeft: TimeLeftParser.parse(record.timeleft),
                sizeBytes: Int64(record.size),
                message: queueMessage(errorMessage: record.errorMessage, statusMessages: record.statusMessages),
                instanceID: instance.id,
                kindID: instance.kindID
            )
        }
    }

    public func remove(itemID: String, blocklist: Bool) async throws(APIError) {
        guard itemID.hasPrefix(prefix), let id = Int(itemID.dropFirst(prefix.count)) else { throw .notFound }
        let connection = try await connections.connection(for: instance)
        try await RadarrClient(http: http, connection: connection).removeQueueItem(id: id, blocklist: blocklist)
    }
}
