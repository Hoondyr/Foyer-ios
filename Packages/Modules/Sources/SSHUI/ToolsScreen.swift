import Core
import SSHCore
import SharedUI
import SwiftUI

/// The host's server tools (Servers S6b): Processes and System Updates; S6c adds more here.
struct ToolsScreen: View {
    let instance: ServiceInstance

    var body: some View {
        List {
            NavigationLink { ProcessesScreen(instance: instance) } label: {
                Label("Processes", systemImage: "cpu")
            }
            NavigationLink { SystemUpdatesScreen(instance: instance) } label: {
                Label("System Updates", systemImage: "arrow.down.circle")
            }
        }
        .navigationTitle("Tools")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A tool's error: what went wrong, and Try Again.
struct ToolErrorView: View {
    let title: String
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
        }
    }
}

extension AppEnvironment {
    /// The address the app uses for this host now (the fallback when away).
    func sshAddress(for instance: ServiceInstance) -> @Sendable @MainActor () -> URL {
        { [self] in activeRoutes[instance.id] ?? instance.baseURL }
    }
}
