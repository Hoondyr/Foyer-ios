import Core
import LibraryManagerCore
import LibraryManagerUI
import SharedUI
import RadarrCore
import SwiftUI

/// Edit Movie: monitoring, minimum availability, quality profile, path and tags.
struct MovieEditForm: View {
    let movie: Movie
    let client: any RadarrServicing
    let save: (MovieEditDraft, Bool) async -> Bool

    @State private var draft: MovieEditDraft
    @State private var profiles: [QualityProfile] = []
    @State private var roots: [RootFolder] = []
    @State private var tags: [MediaTag] = []
    @Environment(FeedbackCenter.self) private var feedback

    init(movie: Movie, client: any RadarrServicing, save: @escaping (MovieEditDraft, Bool) async -> Bool) {
        self.movie = movie
        self.client = client
        self.save = save
        _draft = State(initialValue: MovieEditDraft(movie: movie))
    }

    var body: some View {
        MediaEditSheet(title: "Edit Movie", hasChanges: !draft.isEmpty && hasFolder, pathChanged: draft.pathChanged, save: { await save(draft, $0) }) {
            Section {
                Toggle("Monitored", isOn: $draft.monitored)
                Picker("Minimum Availability", selection: $draft.minimumAvailability) {
                    if draft.minimumAvailability == nil { Text("Other").tag(MinimumAvailability?.none) }
                    ForEach(MinimumAvailability.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                }
                Picker("Quality Profile", selection: $draft.qualityProfileID) {
                    ForEach(profileOptions) { Text($0.name).tag($0.id) }
                }
            }
            Section("Path") {
                MediaPathRows(path: $draft.path, roots: roots)
            }
            Section {
                NavigationLink {
                    TagPicker(source: client, selection: $draft.tagIDs, tags: $tags)
                } label: {
                    LabeledContent("Tags", value: tagSummary(draft.tagIDs, in: tags))
                }
            }
        }
        .task { await loadLists() }
    }

    /// A cleared folder name would point the path at its root folder, so Save waits for one.
    private var hasFolder: Bool { FolderPath.split(draft.path, roots: roots.map(\.path)).isComplete }

    private var profileOptions: [QualityProfile] {
        profiles.isEmpty ? [QualityProfile(id: draft.qualityProfileID, name: "Current")] : profiles
    }

    private func loadLists() async {
        do throws(APIError) {
            profiles = try await client.qualityProfiles()
            roots = try await client.rootFolders()
            tags = try await client.tags()
        } catch {
            feedback.fail(error)
        }
    }
}
