import Core
import LibraryManagerCore
import LibraryManagerUI
import SharedUI
import SonarrCore
import SwiftUI

/// Every file of a series, grouped by season, with Select mode for bulk delete.
struct SeriesFilesScreen: View {
    @Bindable var model: SeriesDetailModel
    /// Only this season's files, or every season when nil.
    var season: Int?
    @State private var bulkPrompt: FileDeletePrompt?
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
        .refreshable { await model.load() }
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
            if model.selection.isSelecting {
                HStack {
                    Text(model.selection.ids.isEmpty ? "No files selected" : "\(model.selection.ids.count) selected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        bulkPrompt = FileDeletePrompt(files: selectedFiles)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(model.selection.ids.isEmpty)
                    .fileDeleteConfirmation($bulkPrompt) { ids in Task { await delete(ids) } }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.bar)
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
            FileRow(file: file, episodes: episodes) { ids in Task { await delete(ids) } }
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
    let delete: ([Int]) -> Void
    @State private var prompt: FileDeletePrompt?

    var body: some View {
        NavigationLink {
            FileDetailsScreen(file: file, episodes: episodes)
        } label: {
            FileCard(file: file, episodes: episodes)
        }
        .contextMenu {
            FileContextMenu(file: file) { prompt = FileDeletePrompt(files: [file]) }
        }
        .fileDeleteConfirmation($prompt, delete: delete)
    }
}
