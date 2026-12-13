import Core
import PortainerCore
import SharedUI
import SwiftUI

/// Portainer's tiles on a machine screen: Containers and Stacks for the machine's environment.
/// Images, Volumes, Networks and Updates join in later builds.
enum PortainerTiles {
    @MainActor
    static func tiles(machine: MachineSummary, instance: ServiceInstance, client: any PortainerServicing, webBase: URL?) -> [MachineTile] {
        let docker = machine.docker
        let containersBadge: String? = docker.map { docker in
            docker.isTroubled
                ? [docker.unhealthy > 0 ? "\(docker.unhealthy) unhealthy" : nil, docker.failed > 0 ? "\(docker.failed) failed" : nil].compactMap(\.self).joined(separator: ", ")
                : "\(docker.running) of \(docker.running + docker.stopped) running"
        } ?? "Can't reach"
        return [
            MachineTile(
                id: "portainer.containers.\(machine.id.server).\(machine.id.key)", title: "Containers", systemImage: "shippingbox",
                badge: containersBadge, troubled: docker?.isTroubled ?? true, order: .containers,
                destination: AnyView(PortainerScreens.containers(machine: machine, instance: instance, client: client, webBase: webBase))
            ),
            MachineTile(
                id: "portainer.stacks.\(machine.id.server).\(machine.id.key)", title: "Stacks", systemImage: "square.stack.3d.up",
                order: .stacks,
                destination: AnyView(PortainerScreens.stacks(machine: machine, client: client, webBase: webBase))
            ),
        ]
    }
}

/// A Portainer environment with no Beszel machine: its status and Portainer's tiles.
struct PortainerMachineScreen: View {
    let machine: MachineSummary
    let instance: ServiceInstance
    let client: any PortainerServicing
    let webBase: URL?
    @Environment(\.machineFooter) private var footer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                MachineHeader(machine: machine) {
                    Text([instance.name, machine.host ?? machine.dockerName].compactMap(\.self).joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                MachineTileGrid(tiles: PortainerTiles.tiles(machine: machine, instance: instance, client: client, webBase: webBase))
                footer?.content
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .refreshable { await footer?.refresh() }
        .navigationTitle(machine.name)
    }
}

/// Builds Portainer screens for a machine.
enum PortainerScreens {
    @MainActor
    static func containers(machine: MachineSummary, instance: ServiceInstance, client: any PortainerServicing, webBase: URL?) -> some View {
        ContainersScreen(
            title: machine.name, env: Int(machine.id.key) ?? 0, host: machine.host ?? webBase?.host(),
            client: client, webBase: webBase
        )
    }

    @MainActor
    static func stacks(machine: MachineSummary, client: any PortainerServicing, webBase: URL?) -> some View {
        StacksScreen(title: machine.name, env: Int(machine.id.key) ?? 0, host: machine.host ?? webBase?.host(), client: client, webBase: webBase)
    }
}
