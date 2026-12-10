import Core
import LibraryManagerCore
import LibraryManagerUI
import SharedUI
import SonarrCore
import SwiftUI

/// Every file of a series, grouped by season, with Select mode for bulk edit and delete.
struct SeriesFilesScreen: View {
    @Bindable var model: SeriesDetailModel
    /// Only this season's files, or every season when nil.
    var season: Int?
    @State private var bulkPrompt: FileDeletePrompt?
    @State private var editRequest: FileEditRequest?
    @State private var successTick = 0
    @Environment(FeedbackCenter.self) private var feedback

    var body: some View {
        List {
            ForEach(seasons) { season in
                Section {
                    ForEach(season.files) { file in
                        row(file)
                    }
                } header: {
                    Text(sectionTitle(season))
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if seasons.isEmpty {
                ContentUnavailableView("No Files", systemImage: "doc", description: Text("This series has no files on disk."))
            }
        }
        .refreshable {
            await model.load()
            // The series screen behind this one would otherwise be the only place the error shows.
            if case let .failed(error, _) = model.series, error != .cancelled { feedback.fail(error) }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.selection.isSelecting {
                    let all = seasons.flatMap(\.files).map(\.id)
                    Button(model.selection.ids.count == all.count ? "Deselect All" : "Select All") {
                        if model.selection.ids.count == all.count { model.selection.ids = [] } else { model.selection.selectAll(all) }
                    }
                    Button("Done") { withAnimation { model.selection.end() } }
                } else if !seasons.isEmpty {
                    Button("Select") { withAnimation { model.selection.isSelecting = true } }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            // A plain floating button: no bar behind it, so nothing blurs the tab bar.
            if model.selection.isSelecting {
                let count = model.selection.ids.count
                HStack(spacing: 12) {
                    Button("Edit \(count)", systemImage: "pencil") {
                        editRequest = FileEditRequest(files: selectedFiles)
                    }
                    .buttonStyle(.glass)
                    Button("Delete \(count)", systemImage: "trash", role: .destructive) {
                        bulkPrompt = FileDeletePrompt(files: selectedFiles)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .fileDeleteConfirmation($bulkPrompt) { ids in Task { await delete(ids) } }
                }
                .controlSize(.large)
                .disabled(count == 0)
                .padding(.bottom, 8)
            }
        }
        .sheet(item: $editRequest) { request in
            FileEditForm(files: request.files, source: model.client, showsReleaseType: true) { edit in
                await save(edit, ids: request.files.map(\.id))
            }
        }
        .sensoryFeedback(.success, trigger: successTick)
        .onDisappear { model.selection.end() }
    }

    @ViewBuilder
    private func row(_ file: EpisodeFile) -> some View {
        let episodes = FileText.episodes(model.episodeNumbers(forFile: file.id))
        if model.selection.isSelecting {
            Button {
                model.selection.toggle(file.id)
            } label: {
                FileCard(file: file, episodes: episodes, isSelecting: true, isSelected: model.selection.ids.contains(file.id))
            }
            .buttonStyle(.plain)
        } else {
            FileRow(file: file, episodes: episodes, edit: { editRequest = FileEditRequest(files: [file]) }) { ids in Task { await delete(ids) } }
        }
    }

    private var seasons: [SeasonFiles] {
        model.fileSeasons.filter { season == nil || $0.seasonNumber == season }
    }

    private var title: String {
        guard let season else { return "Files" }
        return season == 0 ? "Specials Files" : "Season \(season) Files"
    }

    private var selectedFiles: [EpisodeFile] {
        seasons.flatMap(\.files).filter { model.selection.ids.contains($0.id) }
    }

    private func sectionTitle(_ season: SeasonFiles) -> String {
        let name = season.seasonNumber == 0 ? "Specials" : "Season \(season.seasonNumber)"
        let count = season.files.count == 1 ? "1 file" : "\(season.files.count) files"
        return "\(name) · \(count) · \(season.totalSize.formatted(.byteCount(style: .file)))"
    }

    private func save(_ edit: FileEdit, ids: [Int]) async -> Bool {
        feedback.tap()
        model.lastActionError = nil
        if await model.updateFiles(ids: ids, with: edit) {
            feedback.succeed(ids.count == 1 ? "Saved file" : "Saved \(ids.count) files")
            return true
        }
        if let error = model.lastActionError {
            model.lastActionError = nil
            if error != .cancelled { feedback.fail(error) }
        }
        return false
    }

    private func delete(_ ids: [Int]) async {
        feedback.tap()
        model.lastActionError = nil
        if await model.deleteFiles(ids: ids) {
            successTick += 1
        } else if let error = model.lastActionError {
            model.lastActionError = nil
            if error != .cancelled { feedback.fail(error) }
        }
    }
}

/// A file that opens File Details on tap and confirms its own delete from the long-press menu.
private struct FileRow: View {
    let file: EpisodeFile
    let episodes: String?
    let edit: () -> Void
    let delete: ([Int]) -> Void
    @State private var prompt: FileDeletePrompt?

    var body: some View {
        NavigationLink {
            FileDetailsScreen(file: file, episodes: episodes)
        } label: {
            FileCard(file: file, episodes: episodes)
        }
        .contextMenu {
            FileContextMenu(file: file, edit: edit) { prompt = FileDeletePrompt(files: [file]) }
        }
        .fileDeleteConfirmation($prompt, delete: delete)
    }
}
