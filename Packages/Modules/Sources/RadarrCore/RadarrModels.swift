import Core
import Foundation
import LibraryManagerCore

public enum MovieStatus: String, LenientEnum {
    case tba, announced, inCinemas, released, deleted, unknown
}

public struct MovieFile: Decodable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let size: Int64
    public let qualityName: String
    public let relativePath: String?

    public init(id: Int, size: Int64, qualityName: String, relativePath: String?) {
        self.id = id
        self.size = size
        self.qualityName = qualityName
        self.relativePath = relativePath
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        size = try c.decodeIfPresent(Int64.self, forKey: .size) ?? 0
        qualityName = c.decodeQualityName(forKey: .quality)
        relativePath = try c.decodeIfPresent(String.self, forKey: .relativePath)
    }

    private enum CodingKeys: String, CodingKey { case id, size, quality, relativePath }
}

public struct Movie: Decodable, Identifiable, Hashable, Sendable {
    public var id: Int
    public var title: String
    public var sortTitle: String?
    public var year: Int?
    public var status: MovieStatus
    public var overview: String?
    public var studio: String?
    public var runtime: Int?
    public var images: [MediaImage]
    public var monitored: Bool
    public var hasFile: Bool
    public var isAvailable: Bool?
    public var sizeOnDisk: Int64?
    public var qualityProfileId: Int
    public var tmdbId: Int
    public var added: Date?
    public var inCinemas: Date?
    public var physicalRelease: Date?
    public var digitalRelease: Date?
    public var movieFile: MovieFile?

    public init(
        id: Int, title: String, sortTitle: String? = nil, year: Int? = nil, status: MovieStatus = .released,
        overview: String? = nil, studio: String? = nil, runtime: Int? = nil, images: [MediaImage] = [],
        monitored: Bool = true, hasFile: Bool = false, isAvailable: Bool? = nil, sizeOnDisk: Int64? = nil,
        qualityProfileId: Int = 1, tmdbId: Int = 0, added: Date? = nil, inCinemas: Date? = nil,
        physicalRelease: Date? = nil, digitalRelease: Date? = nil, movieFile: MovieFile? = nil
    ) {
        self.id = id
        self.title = title
        self.sortTitle = sortTitle
        self.year = year
        self.status = status
        self.overview = overview
        self.studio = studio
        self.runtime = runtime
        self.images = images
        self.monitored = monitored
        self.hasFile = hasFile
        self.isAvailable = isAvailable
        self.sizeOnDisk = sizeOnDisk
        self.qualityProfileId = qualityProfileId
        self.tmdbId = tmdbId
        self.added = added
        self.inCinemas = inCinemas
        self.physicalRelease = physicalRelease
        self.digitalRelease = digitalRelease
        self.movieFile = movieFile
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        sortTitle = try c.decodeIfPresent(String.self, forKey: .sortTitle)
        year = try c.decodeIfPresent(Int.self, forKey: .year)
        status = try c.decodeIfPresent(MovieStatus.self, forKey: .status) ?? .unknown
        overview = try c.decodeIfPresent(String.self, forKey: .overview)
        studio = try c.decodeIfPresent(String.self, forKey: .studio)
        runtime = try c.decodeIfPresent(Int.self, forKey: .runtime)
        images = try c.decodeArray(MediaImage.self, forKey: .images)
        monitored = try c.decodeIfPresent(Bool.self, forKey: .monitored) ?? false
        hasFile = try c.decodeIfPresent(Bool.self, forKey: .hasFile) ?? false
        isAvailable = try c.decodeIfPresent(Bool.self, forKey: .isAvailable)
        sizeOnDisk = try c.decodeIfPresent(Int64.self, forKey: .sizeOnDisk)
        qualityProfileId = try c.decodeIfPresent(Int.self, forKey: .qualityProfileId) ?? 0
        tmdbId = try c.decodeIfPresent(Int.self, forKey: .tmdbId) ?? 0
        added = try c.decodeIfPresent(Date.self, forKey: .added)
        inCinemas = try c.decodeIfPresent(Date.self, forKey: .inCinemas)
        physicalRelease = try c.decodeIfPresent(Date.self, forKey: .physicalRelease)
        digitalRelease = try c.decodeIfPresent(Date.self, forKey: .digitalRelease)
        movieFile = try c.decodeIfPresent(MovieFile.self, forKey: .movieFile)
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, sortTitle, year, status, overview, studio, runtime, images, monitored, hasFile
        case isAvailable, sizeOnDisk, qualityProfileId, tmdbId, added, inCinemas, physicalRelease, digitalRelease, movieFile
    }
}

public struct RadarrQueueRecord: Decodable, Identifiable, Sendable {
    public let id: Int
    public let title: String?
    public let status: String?
    public let trackedDownloadState: String?
    public let size: Double
    public let sizeleft: Double
    public let timeleft: String?
    public let errorMessage: String?
    public let statusMessages: [QueueStatusMessage]
    public let downloadId: String?
    public let movie: Movie?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        trackedDownloadState = try c.decodeIfPresent(String.self, forKey: .trackedDownloadState)
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? 0
        sizeleft = try c.decodeIfPresent(Double.self, forKey: .sizeleft) ?? 0
        timeleft = try c.decodeIfPresent(String.self, forKey: .timeleft)
        errorMessage = try c.decodeIfPresent(String.self, forKey: .errorMessage)
        statusMessages = try c.decodeArray(QueueStatusMessage.self, forKey: .statusMessages)
        downloadId = try c.decodeIfPresent(String.self, forKey: .downloadId)
        movie = try c.decodeIfPresent(Movie.self, forKey: .movie)
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, status, trackedDownloadState, size, sizeleft, timeleft, errorMessage, statusMessages, downloadId, movie
    }
}

/// A search result. Keeps the raw JSON so adding can send it back complete.
public struct MovieLookup: Identifiable, Sendable {
    public let raw: JSONValue
    public let title: String
    public let year: Int?
    public let overview: String?
    public let images: [MediaImage]
    public let tmdbId: Int
    public let existingID: Int?
    public var id: Int { tmdbId }

    init(raw: JSONValue) throws {
        struct Fields: Decodable {
            let title: String
            let year: Int?
            let overview: String?
            let images: [MediaImage]?
            let tmdbId: Int
            let id: Int?
        }
        let fields = try raw.decode(Fields.self)
        self.raw = raw
        title = fields.title
        year = fields.year
        overview = fields.overview
        images = fields.images ?? []
        tmdbId = fields.tmdbId
        existingID = (fields.id ?? 0) > 0 ? fields.id : nil
    }
}

public enum MinimumAvailability: String, CaseIterable, Sendable {
    case announced, inCinemas, released
}
