import LidarrUI
import BazarrUI
import BeszelUI
import PortainerUI
import SSHUI
import RadarrUI
import SharedUI
import SonarrUI
import SwiftUI

@main
struct FoyerApp: App {
    /// Register service modules here. Adding a service is one line in this array.
    @State private var environment = AppEnvironment.live(modules: [SonarrModule(), RadarrModule(), LidarrModule(), BazarrModule(), BeszelModule(), PortainerModule(), SSHModule()])
    @State private var feedback = FeedbackCenter()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
                .environment(feedback)
        }
    }
}
