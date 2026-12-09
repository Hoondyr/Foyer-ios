import Core
import LibraryManagerCore
import SwiftUI

/// Every field the server reports for a file.
public struct FileDetailsScreen: View {
    let file: MediaFile
    let episodes: String?

    public init(file: MediaFile, episodes: String?) {
        self.file = file
        self.episodes = episodes
    }

    public var body: some View {
        List {
            if FileText.showsScore(file) {
                Section("Custom Formats") {
                    FileFormatChips(file: file)
                }
            }
            Section {
                if let episodes {
                    LabeledContent("Episodes", value: episodes)
                }
                ForEach(FileText.detailRows(file), id: \.self) { row in
                    LabeledContent(row.label) {
                        Text(row.value)
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("File Details")
        .navigationBarTitleDisplayMode(.inline)
    }
}
