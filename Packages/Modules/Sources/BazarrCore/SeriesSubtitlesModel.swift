import Core
import Foundation
import Observation

/// A small subtitle tag on an episode row: "EN", or a missing "FR F".
public struct EpisodeTag: Hashable, Sendable {
    public let text: String
    public let isMissing: Bool

    public init(text: String, isMissing: Bool) {
        self.text = text
        self.isMissing = isMissing
    }
}

/// Bazarr's view of one series: tags for the episode rows and the Subtitles screen.
@MainActor
@Observable
public final class SeriesSubtitlesModel {
    public private(set) var episodes: Loadable<[BazarrEpisodeState]> = .idle

    @ObservationIgnored public let seriesID: Int
    @ObservationIgnored public let client: any BazarrServicing

    public init(seriesID: Int, client: any BazarrServicing) {
        self.seriesID = seriesID
        self.client = client
    }

    // RED stubs.
    public func load() async {}
    public func tags(forEpisode id: Int) -> [EpisodeTag] { [] }
    public func episodes(inSeason season: Int?) -> [BazarrEpisodeState] { [] }
    public func missingCount(inSeason season: Int?) -> Int { -1 }
    public func searchMissing(season: Int?) async throws(APIError) {}
    public func searchMissing(episodeID: Int) async throws(APIError) {}
}
