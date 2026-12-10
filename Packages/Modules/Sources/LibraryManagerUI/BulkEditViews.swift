import Core
import LibraryManagerCore
import SharedUI
import SwiftUI

/// A library row in Select mode: a checkmark circle in front of the usual row.
public struct SelectableRow<Content: View>: View {
    let isSelected: Bool
    let toggle: () -> Void
    let content: Content

    public init(isSelected: Bool, toggle: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.isSelected = isSelected
        self.toggle = toggle
        self.content = content()
    }

    public var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                content
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The floating Edit and Delete buttons under a library in Select mode. No bar behind them.
public struct BulkActionButtons<EditMenu: View>: View {
    let count: Int
    let isRunning: Bool
    let delete: () -> Void
    let editMenu: EditMenu

    /// `isRunning` disables both buttons while a mass change is being sent.
    public init(count: Int, isRunning: Bool = false, delete: @escaping () -> Void, @ViewBuilder editMenu: () -> EditMenu) {
        self.count = count
        self.isRunning = isRunning
        self.delete = delete
        self.editMenu = editMenu()
    }

    public var body: some View {
        HStack(spacing: 12) {
            Menu {
                editMenu
            } label: {
                Label("Edit \(count)", systemImage: "slider.horizontal.3")
            }
            // Plain glass like Done and Select All: red stays the only accent, on Delete.
            .buttonStyle(.glass)
            Button("Delete \(count)", systemImage: "trash", role: .destructive, action: delete)
                .buttonStyle(.borderedProminent)
                .tint(.red)
        }
        .controlSize(.large)
        .disabled(count == 0 || isRunning)
        .padding(.bottom, 8)
    }
}

/// Picks one value to apply to every selected item: a quality profile, root folder, type and so on.
public struct BulkChoiceSheet<Option: Hashable & Sendable>: View {
    let title: String
    let load: () async throws(APIError) -> [Option]
    let label: (Option) -> String
    let apply: (Option) -> Void

    @State private var options: [Option]?
    @State private var error: APIError?
    @Environment(\.dismiss) private var dismiss

    public init(title: String, load: @escaping () async throws(APIError) -> [Option], label: @escaping (Option) -> String, apply: @escaping (Option) -> Void) {
        self.title = title
        self.load = load
        self.label = label
        self.apply = apply
    }

    /// For a fixed list of choices.
    public init(title: String, options: [Option], label: @escaping (Option) -> String, apply: @escaping (Option) -> Void) {
        self.init(title: title, load: { () async throws(APIError) -> [Option] in options }, label: label, apply: apply)
    }

    public var body: some View {
        NavigationStack {
            Group {
                if let options {
                    List(options, id: \.self) { option in
                        Button(label(option)) {
                            apply(option)
                            dismiss()
                        }
                        .foregroundStyle(.primary)
                    }
                } else if let error {
                    ContentUnavailableView("Couldn't Load", systemImage: "exclamationmark.triangle", description: Text(error.userMessage))
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                guard options == nil else { return }
                do throws(APIError) { options = try await load() } catch { self.error = error }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Adds, removes or replaces tags on every selected item.
public struct BulkTagsSheet: View {
    let source: any TagSource
    let apply: (_ tags: [Int], _ mode: TagMode) -> Void

    @State private var mode: TagMode = .add
    @State private var selection: Set<Int> = []
    @State private var tags: [MediaTag] = []
    @Environment(\.dismiss) private var dismiss
    @Environment(FeedbackCenter.self) private var feedback

    public init(source: any TagSource, apply: @escaping (_ tags: [Int], _ mode: TagMode) -> Void) {
        self.source = source
        self.apply = apply
    }

    public var body: some View {
        NavigationStack {
            TagPicker(source: source, selection: $selection, tags: $tags)
                .safeAreaInset(edge: .top) {
                    Picker("Change", selection: $mode) {
                        ForEach(TagMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }
                .navigationTitle("Tags")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") {
                            apply(selection.sorted(), mode)
                            dismiss()
                        }
                        // Replace with nothing picked clears every tag; Add and Remove need at least one.
                        .disabled(selection.isEmpty && mode != .replace)
                    }
                }
                .task {
                    do throws(APIError) { tags = try await source.tags() } catch { feedback.fail(error) }
                }
        }
    }
}

/// Names every series or movie about to be removed, with the two options the servers offer.
public struct BulkDeleteSheet: View {
    // Kept as opened: the selection empties when the delete succeeds, before the sheet closes.
    @State private var titles: [String]
    let noun: String
    let nounPlural: String
    let delete: (_ deleteFiles: Bool, _ addExclusion: Bool) async -> Bool

    @State private var deleteFiles = false
    @State private var addExclusion = false
    @State private var isDeleting = false
    @Environment(\.dismiss) private var dismiss

    public init(titles: [String], noun: String, nounPlural: String, delete: @escaping (_ deleteFiles: Bool, _ addExclusion: Bool) async -> Bool) {
        _titles = State(initialValue: titles)
        self.noun = noun
        self.nounPlural = nounPlural
        self.delete = delete
    }

    private var prompt: MediaDeletePrompt? {
        MediaDeletePrompt(titles: titles, nounPlural: nounPlural, deleteFiles: deleteFiles)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Delete Files", isOn: $deleteFiles)
                    Toggle("Add Import List Exclusion", isOn: $addExclusion)
                } footer: {
                    Text(prompt?.filesNote ?? "")
                }
                Section(titles.count == 1 ? noun.capitalized : "\(titles.count) \(nounPlural.capitalized)") {
                    ForEach(Array(titles.enumerated()), id: \.offset) { Text($0.element) }
                }
            }
            .navigationTitle(prompt?.title ?? "Delete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(isDeleting) } }
            .safeAreaInset(edge: .bottom) {
                Button(titles.count == 1 ? "Delete \(noun.capitalized)" : "Delete \(titles.count) \(nounPlural.capitalized)", systemImage: "trash", role: .destructive) {
                    isDeleting = true
                    Task {
                        let deleted = await delete(deleteFiles, addExclusion)
                        isDeleting = false
                        if deleted { dismiss() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(isDeleting || titles.isEmpty)
                .padding(.bottom, 8)
            }
            .feedbackBanner()
        }
        .interactiveDismissDisabled(isDeleting)
    }
}
