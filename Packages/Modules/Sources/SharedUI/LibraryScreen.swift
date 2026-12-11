import SwiftUI

/// The switch between Library sections, handed to the section that is showing.
public struct LibrarySwitch {
    public struct Option: Identifiable, Sendable {
        public let id: String
        public let title: String
    }

    public let options: [Option]
    public let selection: Binding<String>
    /// The section just switched away from, for a moment, so the new section's switch can
    /// slide its pill over from there.
    public let from: String?
}

extension EnvironmentValues {
    /// The Library switch, or nil outside the Library or when there is only one section.
    @Entry public var librarySwitch: LibrarySwitch?
    /// False for a Library section kept alive behind the one that is showing.
    @Entry public var isLibrarySectionActive = true
}

/// The Library tab: one service at a time, with a switch at the top of its list. Every opened
/// section keeps its navigation stack, so switching back returns to the same place.
public struct LibraryScreen: View {
    private let sections: [LibrarySection]
    @AppStorage("library.section") private var saved = ""
    @State private var visited: Set<String> = []
    /// The section switched away from, while the new section's pill slides over.
    @State private var from: String?
    @State private var switching: Task<Void, Never>?

    public init(sections: [LibrarySection]) {
        self.sections = sections
    }

    private var shown: String? {
        LibrarySelection.resolve(saved: saved, available: sections.map(\.id))
    }

    public var body: some View {
        if sections.isEmpty {
            ContentUnavailableView("No Services", systemImage: "books.vertical", description: Text("Add a server in Settings."))
        } else {
            let current = shown
            let switcher = sections.count > 1
                ? LibrarySwitch(options: sections.map { .init(id: $0.id, title: $0.title) }, selection: Binding(get: { current ?? "" }, set: { switchTo($0) }), from: from)
                : nil
            ZStack {
                // Only sections opened at least once are built, so a hidden service doesn't load.
                ForEach(sections.filter { visited.contains($0.id) || $0.id == current }) { section in
                    let isShown = section.id == current
                    section.content
                        .opacity(isShown ? 1 : 0)
                        .animation(nil, value: isShown)
                        .allowsHitTesting(isShown)
                        .accessibilityHidden(!isShown)
                        .environment(\.isLibrarySectionActive, isShown)
                        .environment(\.librarySwitch, switcher)
                }
            }
            .onAppear { if let current { visited.insert(current) } }
            .onChange(of: current) { _, new in if let new { visited.insert(new) } }
        }
    }

    /// Each section has its own switch. The list changes at once, with no animation, and the
    /// new section's switch (in the same place on screen) slides its pill over from the section
    /// you left, so it reads as one switch.
    private func switchTo(_ id: String) {
        guard id != shown else { return }
        switching?.cancel()
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            from = shown
            saved = id
        }
        switching = Task {
            // Long enough for the slide; then a row that scrolls back into view doesn't replay it.
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            from = nil
        }
    }
}

/// The segmented Library switch, or nothing when there is no switch to show.
public struct LibrarySwitchRow: View {
    @Environment(\.librarySwitch) private var librarySwitch
    @Environment(\.isLibrarySectionActive) private var isActive

    /// The pill's position while it slides over from the section you left.
    @State private var sliding: String?

    public init() {}

    public var body: some View {
        if let librarySwitch {
            Picker("Library", selection: Binding(get: { sliding ?? librarySwitch.selection.wrappedValue }, set: {
                sliding = nil
                librarySwitch.selection.wrappedValue = $0
            })) {
                ForEach(librarySwitch.options) { Text($0.title).tag($0.id) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            // Each section has its own switch. The tap that switches away hides this one in the
            // middle of its glass animation, and it would come back still stretched. A fresh
            // switch each time the section is shown or hidden starts clean.
            .id(isActive)
            .onAppear {
                if isActive, let from = librarySwitch.from, from != librarySwitch.selection.wrappedValue {
                    sliding = from
                }
            }
            .task(id: isActive) {
                // One frame at the old position, then slide to this section.
                try? await Task.sleep(for: .milliseconds(16))
                guard sliding != nil else { return }
                withAnimation(.smooth(duration: 0.3)) { sliding = nil }
            }
        }
    }
}

extension View {
    /// A control at the top of a plain list: no separator or background, with page margins.
    public func listHeaderRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    /// Shows the Library switch above a screen that isn't showing its list yet (loading,
    /// failed or empty), so the person can always switch away.
    public func librarySwitchInset(_ isShown: Bool) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if isShown {
                LibrarySwitchRow()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
    }
}
