import Core
import Foundation
import Observation

/// What the Subtitles card shows for one movie or episode.
public enum SubtitleCardContent: Hashable, Sendable {
    /// Bazarr hasn't picked the item up from Sonarr or Radarr yet.
    case notInBazarr
    case ready(BazarrSubtitleState)

    public var state: BazarrSubtitleState? {
        if case let .ready(state) = self { return state }
        return nil
    }
}

/// The Subtitles card for one movie or episode: what's there, what's missing, and its actions.
@MainActor
@Observable
public final class SubtitleCardModel {
    public private(set) var content: Loadable<SubtitleCardContent> = .idle
    public private(set) var profiles: [BazarrProfile] = []

    @ObservationIgnored public let item: BazarrItem
    @ObservationIgnored private let client: any BazarrServicing

    public init(item: BazarrItem, client: any BazarrServicing) {
        self.item = item
        self.client = client
    }

    // RED stubs.
    public func load() async {}
    public func search(_ language: BazarrLanguage) async throws(APIError) -> Bool { false }
    public func searchMissing() async throws(APIError) -> Int { -1 }
    public func delete(_ subtitle: BazarrSubtitle) async throws(APIError) {}
    public func sync(_ subtitle: BazarrSubtitle) async throws(APIError) {}
    public func setProfile(_ id: Int?) async throws(APIError) {}
    public func providers() async throws(APIError) -> [BazarrProviderResult] { [] }
    public func download(_ result: BazarrProviderResult) async throws(APIError) {}
}
