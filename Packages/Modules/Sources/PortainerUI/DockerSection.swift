import Core
import PortainerCore
import SharedUI
import SwiftUI

/// The machine screen's Docker card: a row per Docker screen, each with its count.
/// Stacks, images, volumes and networks join in later builds.
struct DockerSection: View {
    let machine: MachineSummary
    let instance: ServiceInstance
    let client: any PortainerServicing
    let webBase: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Docker").font(.headline).padding(.bottom, 8)
            NavigationLink {
                PortainerScreens.containers(machine: machine, instance: instance, client: client, webBase: webBase)
            } label: {
                HStack {
                    Label("Containers", systemImage: "shippingbox")
                    Spacer()
                    if let docker = machine.docker {
                        if docker.isTroubled {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                        }
                        Text("\(docker.running + docker.stopped)").foregroundStyle(.secondary).monospacedDigit()
                    }
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let docker = machine.docker {
                DockerSummaryText(docker: docker)
            } else {
                Label("Portainer can't reach this environment.", systemImage: "xmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
    }
}

private struct DockerSummaryText: View {
    let docker: DockerSummary

    var body: some View {
        let parts = ["\(docker.running) running", "\(docker.stopped) stopped"]
            + (docker.unhealthy > 0 ? ["\(docker.unhealthy) unhealthy"] : [])
            + (docker.failed > 0 ? ["\(docker.failed) failed"] : [])
        Text(parts.joined(separator: " · "))
            .font(.footnote)
            .foregroundStyle(docker.isTroubled ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
    }
}

/// A Portainer environment with no Beszel machine: its status and the Docker card.
struct PortainerMachineScreen: View {
    let machine: MachineSummary
    let instance: ServiceInstance
    let client: any PortainerServicing
    let webBase: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 6) {
                    Circle().fill(machine.status == .up ? Color.green : machine.status == .down ? .red : .gray).frame(width: 9, height: 9)
                    Text(machine.status == .up ? "Up" : machine.status.rawValue.capitalized)
                    Text("· \(instance.name)").foregroundStyle(.secondary)
                }
                .font(.subheadline)
                if let host = machine.host ?? machine.dockerName {
                    Text(host).font(.footnote).foregroundStyle(.secondary)
                }
                DockerSection(machine: machine, instance: instance, client: client, webBase: webBase)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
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
}
