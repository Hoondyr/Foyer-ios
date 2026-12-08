import SharedUI
import SwiftUI

@main
struct FoyerApp: App {
    /// Register service modules here. Adding a service is one line in this array.
    @State private var environment = AppEnvironment.live(modules: [])

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
        }
    }
}
