import Core
import Foundation

/// A series or movie in the person's library that a file can be matched to.
public struct ImportMediaChoice: Identifiable, Hashable, Sendable {
    public let id: Int
    public let title: String
    public let year: Int?

    public init(id: Int, title: String, year: Int?) {
        self.id = id
        self.title = title
        self.year = year
    }
}

/// Where the quality and language pickers get their lists.
public protocol QualityLanguageSource: Sendable {
    func qualities() async throws(APIError) -> [QualityOption]
    func languages() async throws(APIError) -> [LanguageOption]
}

/// What the manual import screens need from a server.
public protocol ManualImporting: QualityLanguageSource {
    var kind: ImportKind { get }
    func files(_ source: ImportSource) async throws(APIError) -> [ManualImportFile]
    /// The folders inside `path` on the server; an empty path lists its roots.
    func folders(in path: String) async throws(APIError) -> FolderListing
    /// Lets the server import everything in a folder on its own ("Import Automatically").
    func importAutomatically(folder: String) async throws(APIError) -> Int?
    func reprocess(_ files: [ManualImportFile]) async throws(APIError) -> [ManualImportFile]
    /// Starts the ManualImport command and returns its id, if the server sent one.
    func startImport(_ files: [ManualImportFile], mode: ImportMode) async throws(APIError) -> Int?
    func commandStatus(id: Int) async throws(APIError) -> CommandStatus
    func mediaChoices() async throws(APIError) -> [ImportMediaChoice]
    /// The series' episodes. Always empty for movies.
    func episodes(seriesID: Int) async throws(APIError) -> [ImportEpisode]
}

/// Manual import over the v3 endpoints that Sonarr and Radarr share. Each service supplies
/// its own library list and episode list.
public struct ManagerManualImporter: ManualImporting {
    public let kind: ImportKind
    private let http: HTTPClient
    private let connection: Connection
    private let loadMediaChoices: @Sendable () async throws(APIError) -> [ImportMediaChoice]
    private let loadEpisodes: @Sendable (Int) async throws(APIError) -> [ImportEpisode]

    public init(
        kind: ImportKind, http: HTTPClient, connection: Connection,
        mediaChoices: @escaping @Sendable () async throws(APIError) -> [ImportMediaChoice],
        episodes: @escaping @Sendable (Int) async throws(APIError) -> [ImportEpisode]
    ) {
        self.kind = kind
        self.http = http
        self.connection = connection
        loadMediaChoices = mediaChoices
        loadEpisodes = episodes
    }

    private func send<R>(_ endpoint: Endpoint<R>) async throws(APIError) -> R {
        try await http.send(endpoint, on: connection)
    }

    public func files(_ source: ImportSource) async throws(APIError) -> [ManualImportFile] {
        try await send(ManagerAPI.manualImportFiles(source))
    }

    public func folders(in path: String) async throws(APIError) -> FolderListing {
        try await send(ManagerAPI.fileSystem(path: path))
    }

    public func importAutomatically(folder: String) async throws(APIError) -> Int? {
        try await ManagerAPI.commandID(from: send(ManagerAPI.command(.object([
            "name": .string(kind.scanCommand), "path": .string(folder),
            // Hardlink or copy, never move: the same default as Manual Import.
            "importMode": .string(ImportMode.copy.rawValue),
        ]))))
    }

    public func reprocess(_ files: [ManualImportFile]) async throws(APIError) -> [ManualImportFile] {
        guard !files.isEmpty else { return [] }
        return try await send(ManagerAPI.reprocess(files.map { $0.reprocessItem(kind) }))
    }

    public func startImport(_ files: [ManualImportFile], mode: ImportMode) async throws(APIError) -> Int? {
        let body: JSONValue = .object([
            "name": .string("ManualImport"),
            "importMode": .string(mode.rawValue),
            "files": .array(files.map { $0.importItem(kind) }),
        ])
        return try await ManagerAPI.commandID(from: send(ManagerAPI.command(body)))
    }

    public func commandStatus(id: Int) async throws(APIError) -> CommandStatus { try await send(ManagerAPI.commandStatus(id: id)) }
    public func qualities() async throws(APIError) -> [QualityOption] { try await send(ManagerAPI.qualityDefinitions()) }
    public func languages() async throws(APIError) -> [LanguageOption] { try await send(ManagerAPI.languages()) }
    public func mediaChoices() async throws(APIError) -> [ImportMediaChoice] { try await loadMediaChoices() }
    public func episodes(seriesID: Int) async throws(APIError) -> [ImportEpisode] { try await loadEpisodes(seriesID) }
}
