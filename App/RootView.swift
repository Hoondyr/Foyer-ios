import SharedUI
import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    @State private var downloading = 0
    @State private var tab = "home"
    /// Bumped when Library is tapped while already shown, so its section goes back to the list.
    @State private var libraryReselects = 0
    @State private var homeReselects = 0

    /// Notices a tap on the tab that's already shown (the setter gets the same value).
    private var selection: Binding<String> {
        Binding(get: { tab }, set: { new in
            if new == tab, new == "library" { libraryReselects += 1 }
            if new == tab, new == "home" { homeReselects += 1 }
            tab = new
        })
    }

    var body: some View {
        TabView(selection: selection) {
            Tab("Home", systemImage: "house", value: "home") {
                HomeScreen(downloadingCount: $downloading)
                    .environment(\.homePopToRoot, homeReselects)
            }
            Tab("Library", systemImage: "books.vertical", value: "library") {
                LibraryScreen(sections: environment.librarySections())
                    .environment(\.libraryPopToRoot, libraryReselects)
            }
            Tab("Calendar", systemImage: "calendar", value: "calendar") {
                NavigationStack { CalendarScreen() }
            }
            Tab("Activity", systemImage: "arrow.down.circle", value: "activity") {
                NavigationStack { ActivityScreen(downloadingCount: $downloading) }
            }
            .badge(downloading)
            Tab("Settings", systemImage: "gearshape", value: "settings") {
                NavigationStack { SettingsScreen() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        // Home's See All and queue rows switch tabs.
        .environment(\.selectTab, { tab = $0 })
        // Module overlays above the tab bar on every screen (the open terminal sessions).
        .overlay(alignment: .bottomTrailing) {
            ForEach(Array(environment.registry.appOverlays.enumerated()), id: \.offset) { $0.element }
        }
        // Sits above the tab bar; the only place haptics play, so sheets don't double them.
        .feedbackBanner(bottomPadding: 64, haptics: true)
        .onChange(of: scenePhase) { _, phase in
            // Back from the background: the phone may be on another network now.
            if phase == .active { Task { await environment.networkMayHaveChanged() } }
        }
    }
}
