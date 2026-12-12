import Core
import Foundation

/// Which kind of library a manual import matches files against.
public enum ImportKind: Sendable {
    case series, movie

    /// The id key the server uses for the matched item.
    public var mediaKey: String {
        switch self {
        case .series: "seriesId"
        case .movie: "movieId"
        }
    }

    /// The command that imports a folder on its own ("Import Automatically").
    public var scanCommand: String {
        switch self {
        case .series: "DownloadedEpisodesScan"
        case .movie: "DownloadedMoviesScan"
        }
    }
}

/// How the server puts files into the library: the same two choices as Radarr's and Sonarr's own
/// Manual Import. There is no "Auto"; Hardlink/Copy is the default (the person, 2026-12-12).
public enum ImportMode: String, CaseIterable, Sendable {
    case move, copy

    public var title: String {
        switch self {
        case .move: "Move Files"
        case .copy: "Hardlink/Copy Files"
        }
    }
}

public struct ImportEpisode: Decodable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let seasonNumber: Int
    public let episodeNumber: Int
    public let title: String?
    public let hasFile: Bool

    public init(id: Int, seasonNumber: Int, episodeNumber: Int, title: String?, hasFile: Bool) {
        self.id = id
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
        self.title = title
        self.hasFile = hasFile
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        seasonNumber = try c.decodeIfPresent(Int.self, forKey: .seasonNumber) ?? 0
        episodeNumber = try c.decodeIfPresent(Int.self, forKey: .episodeNumber) ?? 0
        title = try c.decodeIfPresent(String.self, forKey: .title)
        hasFile = try c.decodeIfPresent(Bool.self, forKey: .hasFile) ?? false
    }

    private enum CodingKeys: String, CodingKey { case id, seasonNumber, episodeNumber, title, hasFile }
}

/// One quality from the server's quality definitions. `raw` is the definition's `quality` object.
public struct QualityOption: Decodable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let raw: JSONValue

    public init(id: Int, name: String, raw: JSONValue) {
        self.id = id
        self.name = name
        self.raw = raw
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        raw = try c.decode(JSONValue.self, forKey: .quality)
        guard case let .number(id)? = raw["id"], case let .string(name)? = raw["name"] else {
            throw DecodingError.dataCorruptedError(forKey: .quality, in: c, debugDescription: "Quality without id or name")
        }
        self.id = Int(id)
        self.name = name
    }

    /// The quality model a file carries when the person picks this quality.
    public var modelJSON: JSONValue {
        .object([
            "quality": raw,
            "revision": .object(["version": .number(1), "real": .number(0), "isRepack": .bool(false)]),
        ])
    }

    private enum CodingKeys: String, CodingKey { case quality }
}

public struct LanguageOption: Decodable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }

    /// The languages a file can have: Radarr's "Any" (-1) and "Original" (-2) are profile
    /// settings, not languages, so they're left out.
    public static func forFiles(_ all: [LanguageOption]) -> [LanguageOption] {
        all.filter { $0.id >= 0 }
    }
}

/// A file the server found for a download, with its current match. Quality and languages stay
/// as the server's JSON so they go back unchanged unless the person picks new ones.
public struct ManualImportFile: Decodable, Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let path: String
    public let relativePath: String
    public let folderName: String?
    public let size: Int64
    public let downloadID: String?
    public var mediaID: Int?
    public var mediaTitle: String?
    public var mediaYear: Int?
    public var seasonNumber: Int?
    public var episodes: [ImportEpisode]
    public var quality: JSONValue?
    public var languages: JSONValue
    public var releaseGroup: String?
    public let indexerFlags: Int
    public let releaseType: JSONValue?
    public var rejections: [String]

    private struct Media: Decodable {
        let id: Int?
        let title: String?
        let year: Int?
    }

    private enum CodingKeys: String, CodingKey {
        case path, relativePath, folderName, size, downloadId, series, seriesId, movie, movieId, seasonNumber, episodes
        case quality, languages, releaseGroup, indexerFlags, releaseType, rejections
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        path = try c.decode(String.self, forKey: .path)
        relativePath = try c.decodeIfPresent(String.self, forKey: .relativePath)
            ?? path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? path
        folderName = try c.decodeIfPresent(String.self, forKey: .folderName)
        size = try c.decodeIfPresent(Int64.self, forKey: .size) ?? 0
        downloadID = try c.decodeIfPresent(String.self, forKey: .downloadId)
        let media = try c.decodeIfPresent(Media.self, forKey: .series) ?? c.decodeIfPresent(Media.self, forKey: .movie)
        let looseID = try c.decodeIfPresent(Int.self, forKey: .seriesId) ?? c.decodeIfPresent(Int.self, forKey: .movieId)
        mediaID = media?.id ?? looseID.flatMap { $0 > 0 ? $0 : nil }
        mediaTitle = media?.title
        mediaYear = media?.year
        seasonNumber = try c.decodeIfPresent(Int.self, forKey: .seasonNumber)
        episodes = try c.decodeArray(ImportEpisode.self, forKey: .episodes)
        quality = try c.decodeIfPresent(JSONValue.self, forKey: .quality).flatMap { $0 == .null ? nil : $0 }
        languages = try c.decodeIfPresent(JSONValue.self, forKey: .languages).flatMap { $0 == .null ? nil : $0 } ?? .array([])
        releaseGroup = try c.decodeIfPresent(String.self, forKey: .releaseGroup).flatMap { $0.isEmpty ? nil : $0 }
        indexerFlags = try c.decodeIfPresent(Int.self, forKey: .indexerFlags) ?? 0
        releaseType = try c.decodeIfPresent(JSONValue.self, forKey: .releaseType)
        rejections = try c.decodeArray(RejectionText.self, forKey: .rejections).compactMap(\.text)
    }

    public var qualityName: String {
        if case let .string(name)? = quality?["quality"]?["name"] { return name }
        return "Unknown"
    }

    public var languageNames: [String] {
        guard case let .array(items) = languages else { return [] }
        return items.compactMap { (item: JSONValue) -> String? in if case let .string(name)? = item["name"] { name } else { nil } }
    }

    /// "Show · S1 · E5–E6" for series, "Movie (2001)" for movies.
    public func matchLine(_ kind: ImportKind) -> String {
        switch kind {
        case .movie:
            guard mediaID != nil, let mediaTitle else { return "No movie chosen" }
            return mediaYear.map { "\(mediaTitle) (\($0))" } ?? mediaTitle
        case .series:
            guard mediaID != nil else { return "No series chosen" }
            let title = mediaTitle ?? "Series"
            guard let seasonNumber else { return "\(title) · No season" }
            let numbers = episodes.map(\.episodeNumber).sorted()
            return "\(title) · S\(seasonNumber) · \(numbers.isEmpty ? "No episodes" : Self.ranges(numbers))"
        }
    }

    /// [1, 2, 3, 5] → "E1–E3, E5".
    static func ranges(_ numbers: [Int]) -> String {
        var parts: [String] = []
        var start = numbers[0], end = numbers[0]
        for number in numbers.dropFirst() {
            if number == end + 1 { end = number; continue }
            parts.append(start == end ? "E\(start)" : "E\(start)–E\(end)")
            start = number
            end = number
        }
        parts.append(start == end ? "E\(start)" : "E\(start)–E\(end)")
        return parts.joined(separator: ", ")
    }

    /// One entry of the re-check POST body.
    public func reprocessItem(_ kind: ImportKind) -> JSONValue {
        var item = common(kind)
        item["downloadId"] = downloadID.map(JSONValue.string) ?? .null
        if kind == .series {
            item["seasonNumber"] = seasonNumber.map { .number(Double($0)) } ?? .null
            item["releaseType"] = releaseType ?? .string("unknown")
        }
        return .object(item)
    }

    /// One entry of the ManualImport command's `files`.
    public func importItem(_ kind: ImportKind) -> JSONValue {
        var item = common(kind)
        item["folderName"] = folderName.map(JSONValue.string) ?? .null
        item["downloadId"] = downloadID.map(JSONValue.string) ?? .null
        if kind == .series { item["releaseType"] = releaseType ?? .string("unknown") }
        return .object(item)
    }

    private func common(_ kind: ImportKind) -> [String: JSONValue] {
        var item: [String: JSONValue] = [
            "path": .string(path),
            kind.mediaKey: mediaID.map { .number(Double($0)) } ?? .number(0),
            "languages": languages,
            "releaseGroup": releaseGroup.map(JSONValue.string) ?? .null,
            "indexerFlags": .number(Double(indexerFlags)),
        ]
        if let quality { item["quality"] = quality }
        if kind == .series { item["episodeIds"] = .array(episodes.map { .number(Double($0.id)) }) }
        return item
    }
}
