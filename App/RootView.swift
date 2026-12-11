import SharedUI
import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    @State private var downloading = 0

    var body: some View {
        TabView {
            ForEach(environment.librarySections()) { tab in
                Tab(tab.title, systemImage: tab.systemImage) {
                    tab.content
                }
            }
            Tab("Calendar", systemImage: "calendar") {
                NavigationStack { CalendarScreen() }
            }
            Tab("Activity", systemImage: "arrow.down.circle") {
                NavigationStack { ActivityScreen(downloadingCount: $downloading) }
            }
            .badge(downloading)
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack { SettingsScreen() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        // Sits above the tab bar; the only place haptics play, so sheets don't double them.
        .feedbackBanner(bottomPadding: 64, haptics: true)
        .onChange(of: scenePhase) { _, phase in
            // Back from the background: the phone may be on another network now.
            if phase == .active { Task { await environment.networkMayHaveChanged() } }
        }
    }
}
