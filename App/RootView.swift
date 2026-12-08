import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack {
                    List {
                        LabeledContent("App", value: "Foyer")
                        LabeledContent("Version", value: Self.versionString)
                    }
                    .navigationTitle("Settings")
                }
            }
        }
    }

    static var versionString: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

#Preview {
    RootView()
}
