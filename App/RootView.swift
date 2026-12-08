import SharedUI
import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        TabView {
            ForEach(environment.libraryTabs()) { tab in
                Tab(tab.title, systemImage: tab.systemImage) {
                    tab.content
                }
            }
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack {
                    SettingsScreen()
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
