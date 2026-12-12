import Core
import LibraryManagerCore
import LibraryManagerUI
import LidarrCore
import SharedUI
import SwiftUI

/// One album: cover, facts, tracks by disc, and history.
struct AlbumDetailScreen: View {
    let session: LidarrSession
    var onChange: ((Album) -> Void)?

    @State private var model: AlbumDetailModel
    @State private var successTick = 0
    @State private var history: ItemHistoryModel
    @State private var selectedEvent: HistoryItem?
    @State private var pendingFailure: HistoryItem?
    @Environment(FeedbackCenter.self) private var feedback

    init(albumID: Int, session: LidarrSession, artist: Artist? = nil, onChange: ((Album) -> Void)? = nil) {
        self.session = session
        self.onChange = onChange
        let model = AlbumDetailModel(albumID: albumID, client: session.client, artist: artist)
        _model = State(initialValue: model)
        let client = session.client
        let instance = session.instance
        let knownArtistID = artist?.id
        _history = State(initialValue: ItemHistoryModel(
            load: { () async throws(APIError) -> [HistoryItem] in
                // Opened from Calendar or History the artist isn't known yet, so the album names it.
                let artistID: Int
                if let knownArtistID { artistID = knownArtistID } else { artistID = try await client.album(id: albumID).artistId }
                return LidarrHistory.albumItems(try await client.history(artistID: artistID, albumID: albumID), instance: instance)
            },
            markFailed: { (item: HistoryItem) async throws(APIError) -> Void in try await client.markHistoryFailed(id: item.serverID) }
        ))
    }

    var body: some View {
        LoadableView(model.album, isEmpty: { _ in false }, emptyTitle: "", retry: { await model.load() }) { album in
            List {
                Section {
                    header(album)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                if model.tracks.isEmpty {
                    Section {
                        Text("No tracks listed for this album.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(model.media, id: \.self) { medium in
                    Section(model.media.count > 1 ? "Disc \(medium)" : "Tracks") {
                        ForEach(model.tracksByMedium[medium] ?? []) { track in
                            TrackRow(track: track, isMonitored: album.monitored && (model.artist?.monitored ?? true), isReleased: isReleased(album))
                        }
                    }
                }

                HistorySection(model: history, scope: .series, allTitle: "History", selected: $selectedEvent, pendingFailure: $pendingFailure)
            }
            .listStyle(.insetGrouped)
        }
        .refreshable {
            await model.load()
            await history.load()
        }
        .historyInteractions(selected: $selectedEvent, pendingFailure: $pendingFailure) { (item: HistoryItem) async throws(APIError) -> Void in
            try await history.markFailed(item)
        }
        .navigationTitle(model.album.value?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 0, height: 0).accessibilityHidden(true) }
            if let album = model.album.value {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button(album.monitored ? "Unmonitor" : "Monitor", systemImage: album.monitored ? "bookmark.fill" : "bookmark") {
                        Task { await run { await model.toggleMonitored() } }
                    }
                    .disabled(!model.canToggleMonitored)
                    Button("Search", systemImage: "magnifyingglass") { search(album) }
                }
            }
        }
        .sensoryFeedback(.success, trigger: successTick)
        .onChange(of: model.album.value) { _, album in
            if let album { onChange?(album) }
        }
        .task {
            if case .idle = model.album { await model.load() }
            if case .idle = history.state { await history.load() }
        }
    }

    private func isReleased(_ album: Album) -> Bool {
        album.releaseDate.map { $0 <= .now } ?? true
    }

    private func header(_ album: Album) -> some View {
        HStack(alignment: .bottom, spacing: 14) {
            PosterView(source: LidarrCovers.albumCover(album, artist: model.artist, connection: session.connection), width: 120, aspectRatio: 1)
                .shadow(radius: 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(album.title).font(.title2.bold()).lineLimit(3)
                if let name = model.artist?.artistName ?? album.artist?.artistName {
                    Text(name).font(.headline).foregroundStyle(.secondary)
                }
                Text(facts(album)).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                AlbumTrackCount(album: album, isMonitored: album.monitored && (model.artist?.monitored ?? true)).font(.subheadline)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
    }

    private func facts(_ album: Album) -> String {
        var parts: [String] = []
        if let date = album.releaseDate { parts.append(date.formatted(date: .abbreviated, time: .omitted)) }
        if let type = album.albumType { parts.append(type) }
        if let length = albumDuration(album.duration) { parts.append(length) }
        if let size = album.statistics?.sizeOnDisk, size > 0 { parts.append(size.formatted(.byteCount(style: .file))) }
        return parts.joined(separator: " · ")
    }

    private func search(_ album: Album) {
        let client = session.client
        Task {
            await feedback.search(
                album.title,
                start: { () async throws(APIError) -> Int? in try await client.searchAlbums(ids: [album.id]) },
                status: { id async throws(APIError) in try await client.commandStatus(id: id) }
            )
        }
    }

    private func run(_ action: () async -> Void) async {
        feedback.tap()
        model.lastActionError = nil
        await action()
        if let error = model.lastActionError {
            model.lastActionError = nil
            if error != .cancelled { feedback.fail(error) }
        } else {
            successTick += 1
        }
    }
}

struct TrackRow: View {
    let track: Track
    let isMonitored: Bool
    let isReleased: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(track.trackNumber ?? track.absoluteTrackNumber.map(String.init) ?? "")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 22, alignment: .trailing)
            Text(track.title ?? "TBA")
                .lineLimit(2)
                .foregroundStyle(isMonitored ? Color.primary : Color.secondary)
            Spacer(minLength: 0)
            if let length = trackDuration(track.duration) {
                Text(length).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            status
        }
    }

    @ViewBuilder
    private var status: some View {
        if track.hasFile {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Downloaded")
        } else if isMonitored && isReleased {
            Image(systemName: "xmark.circle").foregroundStyle(.red).accessibilityLabel("Missing")
        } else {
            Image(systemName: "circle").foregroundStyle(.tertiary).accessibilityLabel(isReleased ? "Not monitored" : "Not released")
        }
    }
}
