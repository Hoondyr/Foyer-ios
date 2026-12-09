import Core
import LibraryManagerCore
import SharedUI
import SwiftUI

/// Edits one file's match, quality, languages and release group. Saving hands back only what changed.
struct ImportFileEditor: View {
    let file: ManualImportFile
    let kind: ImportKind
    let data: ImportPickerData
    let onSave: ([ImportEdit]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var media: ImportMediaChoice?
    @State private var season: Int?
    @State private var episodeIDs: Set<Int>
    @State private var quality: QualityOption?
    @State private var languageIDs: Set<Int>
    @State private var releaseGroup: String

    init(file: ManualImportFile, kind: ImportKind, data: ImportPickerData, onSave: @escaping ([ImportEdit]) -> Void) {
        self.file = file
        self.kind = kind
        self.data = data
        self.onSave = onSave
        _media = State(initialValue: file.mediaID.map { ImportMediaChoice(id: $0, title: file.mediaTitle ?? "", year: file.mediaYear) })
        _season = State(initialValue: file.seasonNumber)
        _episodeIDs = State(initialValue: Set(file.episodes.map(\.id)))
        _languageIDs = State(initialValue: file.languageIDs)
        _releaseGroup = State(initialValue: file.releaseGroup ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(file.relativePath).font(.subheadline).textSelection(.enabled)
                    if !file.rejections.isEmpty {
                        ForEach(file.rejections, id: \.self) { reason in
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Image(systemName: "xmark.octagon")
                                Text(reason)
                            }
                            .font(.footnote)
                            .foregroundStyle(.red)
                        }
                    }
                }

                Section("Match") {
                    NavigationLink {
                        MediaPickerList(kind: kind, data: data, selectedID: media?.id) { choice in
                            if choice.id != media?.id {
                                media = choice
                                season = nil
                                episodeIDs = []
                            }
                        }
                    } label: {
                        LabeledContent(kind == .series ? "Series" : "Movie", value: mediaText)
                    }
                    if kind == .series, let seriesID = media?.id {
                        seasonAndEpisodes(seriesID: seriesID)
                    }
                }

                Section("Details") {
                    NavigationLink {
                        QualityPickerList(data: data, selectedID: quality?.id ?? file.qualityID) { quality = $0 }
                    } label: {
                        LabeledContent("Quality", value: quality?.name ?? file.qualityName)
                    }
                    NavigationLink {
                        LanguagePickerList(data: data, selection: $languageIDs)
                    } label: {
                        LabeledContent("Languages", value: languageText)
                    }
                    TextField("Release Group", text: $releaseGroup)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle("Edit File")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(edits)
                        dismiss()
                    }
                }
            }
            .task {
                await data.loadLanguages()
                if let seriesID = media?.id, kind == .series { await data.loadEpisodes(seriesID: seriesID) }
            }
            .task(id: media?.id) {
                if kind == .series, let seriesID = media?.id { await data.loadEpisodes(seriesID: seriesID) }
            }
        }
    }

    @ViewBuilder
    private func seasonAndEpisodes(seriesID: Int) -> some View {
        let seasons = data.seasons(seriesID: seriesID)
        Picker("Season", selection: Binding(get: { season ?? -1 }, set: { newValue in
            guard newValue != season else { return }
            season = newValue
            episodeIDs = []
        })) {
            if season == nil { Text("Choose").tag(-1) }
            ForEach(seasons, id: \.self) { number in
                Text(number == 0 ? "Specials" : "Season \(number)").tag(number)
            }
        }
        if let season {
            NavigationLink {
                EpisodePickerList(
                    episodes: (data.episodes[seriesID] ?? []).filter { $0.seasonNumber == season },
                    selection: $episodeIDs
                )
            } label: {
                LabeledContent("Episodes", value: episodeText(seriesID: seriesID))
            }
        }
    }

    private var mediaText: String {
        guard let media else { return "Choose" }
        return media.title.isEmpty ? "#\(media.id)" : media.title
    }

    private var languageText: String {
        guard let languages = data.languages else { return file.languageNames.joined(separator: ", ") }
        let names = languages.filter { languageIDs.contains($0.id) }.map(\.name)
        return names.isEmpty ? "None" : names.joined(separator: ", ")
    }

    private func episodeText(seriesID: Int) -> String {
        let all = data.episodes[seriesID] ?? file.episodes
        let numbers = all.filter { episodeIDs.contains($0.id) }.map(\.episodeNumber).sorted()
        return numbers.isEmpty ? "None" : numbers.map { "E\($0)" }.joined(separator: ", ")
    }

    /// What changed, in the order the model applies them (a new match clears season and episodes).
    private var edits: [ImportEdit] {
        var edits: [ImportEdit] = []
        if let media, media.id != file.mediaID {
            edits.append(.media(id: media.id, title: media.title, year: media.year))
        }
        if let season, season != file.seasonNumber || media?.id != file.mediaID {
            edits.append(.season(season))
        }
        if episodeIDs != Set(file.episodes.map(\.id)) || !edits.isEmpty, !episodeIDs.isEmpty {
            let pool = (media.flatMap { data.episodes[$0.id] } ?? []) + file.episodes
            var seen = Set<Int>()
            let chosen = pool.filter { episodeIDs.contains($0.id) && seen.insert($0.id).inserted }
            edits.append(.episodes(chosen))
        } else if episodeIDs.isEmpty, !file.episodes.isEmpty, edits.isEmpty {
            edits.append(.episodes([]))
        }
        if let quality, quality.id != file.qualityID {
            edits.append(.quality(quality))
        }
        if languageIDs != file.languageIDs, let languages = data.languages {
            edits.append(.languages(languages.filter { languageIDs.contains($0.id) }))
        }
        if releaseGroup.trimmingCharacters(in: .whitespaces) != (file.releaseGroup ?? "") {
            edits.append(.releaseGroup(releaseGroup))
        }
        return edits
    }
}

/// Picks any number of episodes from one season.
struct EpisodePickerList: View {
    let episodes: [ImportEpisode]
    @Binding var selection: Set<Int>

    var body: some View {
        List(episodes.sorted { $0.episodeNumber < $1.episodeNumber }) { episode in
            Button {
                if selection.contains(episode.id) { selection.remove(episode.id) } else { selection.insert(episode.id) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: selection.contains(episode.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selection.contains(episode.id) ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Episode \(episode.episodeNumber)").foregroundStyle(.primary)
                        if let title = episode.title { Text(title).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    if episode.hasFile {
                        Text("Has file").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay {
            if episodes.isEmpty { ContentUnavailableView("No Episodes", systemImage: "tv") }
        }
        .navigationTitle("Episodes")
        .navigationBarTitleDisplayMode(.inline)
    }
}
