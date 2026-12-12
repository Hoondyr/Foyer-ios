import Core
import Foundation

/// Every Bazarr call the screens need. Models depend on this, so tests can fake it.
public protocol BazarrServicing: Sendable {
    func status() async throws(APIError) -> String
    /// Nil when Bazarr hasn't picked the movie up from Radarr yet.
    func movie(radarrID: Int) async throws(APIError) -> BazarrSubtitleState?
    func episodes(seriesID: Int) async throws(APIError) -> [BazarrEpisodeState]
    /// Nil when Bazarr hasn't picked the episode up from Sonarr yet.
    func episode(id: Int) async throws(APIError) -> BazarrEpisodeState?
    func seriesProfileID(seriesID: Int) async throws(APIError) -> Int?
    func search(_ item: BazarrItem, language: BazarrLanguage) async throws(APIError)
    /// Searches every missing language of one movie or episode.
    func searchMissing(_ item: BazarrItem) async throws(APIError)
    func searchMissing(seriesID: Int) async throws(APIError)
    /// Searches everything Bazarr wants, for all movies or all series.
    func searchAllWanted(movies: Bool) async throws(APIError)
    func providers(for item: BazarrItem) async throws(APIError) -> [BazarrProviderResult]
    func download(_ result: BazarrProviderResult, for item: BazarrItem) async throws(APIError)
    func delete(_ subtitle: BazarrSubtitle, of item: BazarrItem) async throws(APIError)
    func sync(_ subtitle: BazarrSubtitle, of item: BazarrItem) async throws(APIError)
    func profiles() async throws(APIError) -> [BazarrProfile]
    /// Nil clears the profile. An episode's profile is its series' profile.
    func setProfile(_ id: Int?, for item: BazarrItem) async throws(APIError)
    func wantedEpisodes(start: Int, length: Int) async throws(APIError) -> BazarrPage<BazarrWantedEpisode>
    func wantedMovies(start: Int, length: Int) async throws(APIError) -> BazarrPage<BazarrWantedMovie>
}

public struct BazarrClient: BazarrServicing {
    let http: HTTPClient
    let connection: Connection

    public init(http: HTTPClient, connection: Connection) {
        self.http = http
        self.connection = connection
    }

    // RED stubs: every call answers wrongly until the client is written.
    public func status() async throws(APIError) -> String { "" }
    public func movie(radarrID: Int) async throws(APIError) -> BazarrSubtitleState? { nil }
    public func episodes(seriesID: Int) async throws(APIError) -> [BazarrEpisodeState] { [] }
    public func episode(id: Int) async throws(APIError) -> BazarrEpisodeState? { nil }
    public func seriesProfileID(seriesID: Int) async throws(APIError) -> Int? { nil }
    public func search(_ item: BazarrItem, language: BazarrLanguage) async throws(APIError) {}
    public func searchMissing(_ item: BazarrItem) async throws(APIError) {}
    public func searchMissing(seriesID: Int) async throws(APIError) {}
    public func searchAllWanted(movies: Bool) async throws(APIError) {}
    public func providers(for item: BazarrItem) async throws(APIError) -> [BazarrProviderResult] { [] }
    public func download(_ result: BazarrProviderResult, for item: BazarrItem) async throws(APIError) {}
    public func delete(_ subtitle: BazarrSubtitle, of item: BazarrItem) async throws(APIError) {}
    public func sync(_ subtitle: BazarrSubtitle, of item: BazarrItem) async throws(APIError) {}
    public func profiles() async throws(APIError) -> [BazarrProfile] { [] }
    public func setProfile(_ id: Int?, for item: BazarrItem) async throws(APIError) {}
    public func wantedEpisodes(start: Int, length: Int) async throws(APIError) -> BazarrPage<BazarrWantedEpisode> { BazarrPage(items: [], total: 0) }
    public func wantedMovies(start: Int, length: Int) async throws(APIError) -> BazarrPage<BazarrWantedMovie> { BazarrPage(items: [], total: 0) }
}

extension BazarrClient {
    // RED stubs.
    static func searchEndpoint(_ item: BazarrItem, language: BazarrLanguage) -> Endpoint<EmptyResponse> { .empty(.patch, "") }
    static func providersEndpoint(_ item: BazarrItem) -> Endpoint<JSONValue> { .raw(.get, "") }
}
