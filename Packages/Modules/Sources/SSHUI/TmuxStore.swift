import Core
import Foundation
import SSHCore
import SharedUI
import SwiftUI
import TerminalUI

/// How many tmux sessions run on each SSH host (Servers S6c), for the Terminal tile's count.
@MainActor
@Observable
final class TmuxStore {
    static let shared = TmuxStore()
    private(set) var counts: [UUID: Int] = [:]

    func set(_ count: Int, for id: UUID) {
        counts[id] = count
    }

    func refresh(instance: ServiceInstance, address: @escaping @Sendable @MainActor () -> URL) async {
        let client = SSHCommandClient(instance: instance, address: address)
        if let output = try? await client.run(Tmux.listWithCheckCommand) {
            counts[instance.id] = output.contains("@@none") ? 0 : Tmux.parse(output).count
        }
        await client.close()
    }
}

/// The Terminal tile's red count: open terminals plus tmux sessions running on the server
/// (the person, 2026-12-18: tmux "treated like a terminal").
struct SSHTerminalBadge: View {
    let instance: ServiceInstance
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        SessionCountBadge(key: SSHTransport.key(for: instance), extra: TmuxStore.shared.counts[instance.id] ?? 0)
            .task { await TmuxStore.shared.refresh(instance: instance, address: environment.sshAddress(for: instance)) }
    }
}
