import BazarrCore
import Core
import Observation
import SharedUI
import SwiftUI

/// Bazarr's parts on a series screen: tags on episode rows, an episode's Subtitles sheet and
/// the Subtitles screen for the series or a season.
@MainActor
@Observable
final class BazarrSeriesAddOn: SeriesAddOn {
    let model: SeriesSubtitlesModel
    let title = "Subtitles"
    let systemImage = "captions.bubble"

    init(seriesID: Int, client: any BazarrServicing) {
        model = SeriesSubtitlesModel(seriesID: seriesID, client: client)
    }

    func load() async { await model.load() }

    func tags(forEpisode id: Int) -> [EpisodeTagView.Tag] {
        model.tags(forEpisode: id).map(\.view)
    }

    func episodeSheet(episodeID: Int, title: String) -> AnyView {
        AnyView(EpisodeSubtitlesSheet(model: model, episodeID: episodeID, title: title))
    }

    func seriesScreen(season: Int?) -> AnyView {
        AnyView(SeriesSubtitlesScreen(model: model, season: season))
    }
}

/// One episode's Subtitles card in a sheet.
struct EpisodeSubtitlesSheet: View {
    let model: SeriesSubtitlesModel
    let episodeID: Int
    let title: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                SubtitlesCard(
                    item: .episode(seriesID: model.seriesID, episodeID: episodeID),
                    client: model.client,
                    profileNote: "The language profile applies to the whole series."
                ) { Task { await model.load() } }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .feedbackBanner()
        }
    }
}

/// Seasons, then episodes with their subtitle tags, for the whole series or one season.
struct SeriesSubtitlesScreen: View {
    let model: SeriesSubtitlesModel
    let season: Int?

    @Environment(FeedbackCenter.self) private var feedback
    @State private var sheet: EpisodeSheet?

    private struct EpisodeSheet: Identifiable {
        let id: Int
        let title: String
    }

    var body: some View {
        LoadableView(model.episodes, isEmpty: { _ in model.episodes(inSeason: season).isEmpty },
                     emptyTitle: "No Episodes in Bazarr", emptySystemImage: "captions.bubble",
                     retry: { await model.load() }) { _ in
            List {
                ForEach(seasons, id: \.self) { number in
                    Section(number == 0 ? "Specials" : "Season \(number)") {
                        ForEach(model.episodes(inSeason: number)) { episode in
                            row(episode)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
        .refreshable { await model.load() }
        .navigationTitle(season.map { $0 == 0 ? "Specials Subtitles" : "Season \($0) Subtitles" } ?? "Subtitles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            let missing = model.missingCount(inSeason: season)
            if missing > 0 {
                ToolbarItem(placement: .primaryAction) {
                    Button("Search Missing", systemImage: "magnifyingglass") { searchAll(missing) }
                }
            }
        }
        .sheet(item: $sheet) { request in
            EpisodeSubtitlesSheet(model: model, episodeID: request.id, title: request.title)
        }
        .task {
            if case .idle = model.episodes { await model.load() }
        }
    }

    private var seasons: [Int] {
        if let season { return [season] }
        return Array(Set(model.episodes(inSeason: nil).map(\.season))).sorted()
    }

    private func code(_ episode: BazarrEpisodeState) -> String {
        String(format: "S%02dE%02d", episode.season, episode.episode)
    }

    private func row(_ episode: BazarrEpisodeState) -> some View {
        HStack {
            Button {
                sheet = EpisodeSheet(id: episode.id, title: code(episode))
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("\(episode.episode)").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        Text(episode.title ?? "Episode \(episode.episode)").lineLimit(1)
                    }
                    let tags = model.tags(forEpisode: episode.id).map(\.view)
                    if !tags.isEmpty { EpisodeTagView(tags: tags) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !episode.state.missing.isEmpty {
                Button("Search \(code(episode))", systemImage: "magnifyingglass") { search(episode) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
        .contextMenu {
            Button("Subtitles", systemImage: "captions.bubble") { sheet = EpisodeSheet(id: episode.id, title: code(episode)) }
            if !episode.state.missing.isEmpty {
                Button("Search Missing", systemImage: "magnifyingglass") { search(episode) }
            }
        }
    }

    private func search(_ episode: BazarrEpisodeState) {
        let label = code(episode)
        Task {
            await feedback.subtitleSearch(
                "Searching subtitles for \(label)…",
                notFound: "No subtitles found for \(label)",
                success: "Downloaded subtitles for \(label)"
            ) { () async throws(APIError) -> Bool in
                try await model.searchMissing(episodeID: episode.id)
                return model.episodes(inSeason: nil).first { $0.id == episode.id }?.state.missing.isEmpty ?? true
            }
        }
    }

    private func searchAll(_ before: Int) {
        Task {
            await feedback.subtitleSearch(
                "Searching for missing subtitles…",
                notFound: "No subtitles found",
                success: "Downloaded missing subtitles"
            ) { () async throws(APIError) -> Bool in
                try await model.searchMissing(season: season)
                return model.missingCount(inSeason: season) < before
            }
        }
    }
}
