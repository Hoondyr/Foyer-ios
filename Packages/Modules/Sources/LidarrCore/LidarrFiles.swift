import Core
import Foundation
import LibraryManagerCore

extension LidarrClient {
    /// Music files have no languages; Lidarr's qualities come from its quality definitions.
    public func qualities() async throws(APIError) -> [QualityOption] { try await http.send(ManagerAPI.qualityDefinitions(version: Self.version), on: connection) }
    public func languages() async throws(APIError) -> [LanguageOption] { [] }

    public func trackFiles(artistID: Int) async throws(APIError) -> [MediaFile] {
        try await http.send(.json(.get, "api/v1/trackfile", query: [URLQueryItem(name: "artistId", value: "\(artistID)")]), on: connection)
    }

    public func trackFiles(albumID: Int) async throws(APIError) -> [MediaFile] {
        try await http.send(.json(.get, "api/v1/trackfile", query: [URLQueryItem(name: "albumId", value: "\(albumID)")]), on: connection)
    }

    /// Lidarr has no bulk PUT for files; `trackfile/editor` changes only the fields it is sent.
    public func updateTrackFiles(ids: [Int], _ edit: FileEdit) async throws(APIError) {
        guard !ids.isEmpty else { return }
        var body: [String: JSONValue] = ["trackFileIds": .array(ids.map { .number(Double($0)) })]
        if let quality = edit.quality { body["quality"] = quality.modelJSON }
        if let group = edit.releaseGroup { body["releaseGroup"] = .string(group) }
        guard body.count > 1 else { return }
        _ = try await http.send(ManagerAPI.put("api/v1/trackfile/editor", .object(body)), on: connection)
    }

    public func deleteTrackFiles(ids: [Int]) async throws(APIError) {
        try await http.deleteFiles(.trackFile, ids: ids, on: connection)
    }

    public func renamePreviews(artistID: Int) async throws(APIError) -> [RenamePreview] {
        try await http.send(.json(.get, "api/v1/rename", query: [URLQueryItem(name: "artistId", value: "\(artistID)")]), on: connection)
    }

    public func renameFiles(artistID: Int, fileIDs: [Int]) async throws(APIError) -> Int? {
        try await ManagerAPI.commandID(from: http.send(ManagerAPI.command(.object([
            "name": .string("RenameFiles"), "artistId": .number(Double(artistID)),
            "files": .array(fileIDs.map { .number(Double($0)) }),
        ]), version: Self.version), on: connection))
    }

    public func refreshAlbum(id: Int) async throws(APIError) -> Int? {
        try await ManagerAPI.commandID(from: http.send(ManagerAPI.command(.object([
            "name": .string("RefreshAlbum"), "albumId": .number(Double(id)),
        ]), version: Self.version), on: connection))
    }

    public func releases(albumID: Int) async throws(APIError) -> [Release] {
        try await http.send(ManagerAPI.releases([URLQueryItem(name: "albumId", value: "\(albumID)")], version: Self.version), on: connection)
    }

    public func grab(_ release: Release) async throws(APIError) {
        _ = try await http.send(ManagerAPI.grab(release, version: Self.version), on: connection)
    }

    public func bulkEdit(ids: [Int], _ edit: ArtistBulkEdit) async throws(APIError) {
        _ = try await http.send(ManagerAPI.editor("artist", edit.body(ids: ids), version: Self.version), on: connection)
    }

    public func bulkDelete(ids: [Int], deleteFiles: Bool, addImportListExclusion: Bool) async throws(APIError) {
        _ = try await http.send(ManagerAPI.deleteEditor("artist", .object([
            "artistIds": .array(ids.map { .number(Double($0)) }),
            "deleteFiles": .bool(deleteFiles),
            "addImportListExclusion": .bool(addImportListExclusion),
        ]), version: Self.version), on: connection)
    }

    /// Manual import for music: artists A to Z, an artist's albums newest first, an album's tracks.
    public func manualImporter() -> ManagerManualImporter {
        let client = self
        return ManagerManualImporter(
            kind: .artist, http: http, connection: connection, version: Self.version,
            mediaChoices: { () async throws(APIError) -> [ImportMediaChoice] in
                try await client.artists()
                    .sorted { ($0.sortName ?? $0.artistName).localizedStandardCompare($1.sortName ?? $1.artistName) == .orderedAscending }
                    .map { ImportMediaChoice(id: $0.id, title: $0.artistName, year: nil) }
            },
            episodes: { (_: Int) async throws(APIError) -> [ImportEpisode] in [] },
            albums: { (artistID: Int) async throws(APIError) -> [ImportAlbum] in
                try await client.albums(artistID: artistID)
                    .sorted(by: Album.missingOrder)
                    .map { ImportAlbum(id: $0.id, title: $0.title, year: $0.releaseDate.map { Calendar.current.component(.year, from: $0) }) }
            },
            tracks: { (albumID: Int) async throws(APIError) -> [ImportEpisode] in
                try await client.tracks(albumID: albumID).map {
                    ImportEpisode(id: $0.id, seasonNumber: $0.mediumNumber, episodeNumber: $0.absoluteTrackNumber ?? 0,
                                  title: $0.title, hasFile: $0.hasFile)
                }
            }
        )
    }
}

/// "Track 3 · Title", or "Tracks 3–4" for a file on several tracks: the line a file card shows.
public enum TrackFileText {
    public static func label(fileID: Int, tracks: [Track]) -> String? {
        let mine = tracks.filter { $0.trackFileId == fileID }
        let numbers = mine.compactMap(\.absoluteTrackNumber).sorted()
        guard let first = numbers.first else { return nil }
        if numbers.count == 1 {
            return mine.first?.title.map { "Track \(first) · \($0)" } ?? "Track \(first)"
        }
        let last = numbers[numbers.count - 1]
        if last - first == numbers.count - 1 { return "Tracks \(first)–\(last)" }
        return "Tracks " + numbers.map(String.init).joined(separator: ", ")
    }
}
