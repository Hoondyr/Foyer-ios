import Core
import Foundation

/// A Portainer server's Docker environments as Servers tab machines, with live container counts.
public struct PortainerMachines: MachineSource {
    let server: ServerTag
    let client: any PortainerServicing

    public init(server: ServerTag, client: any PortainerServicing) {
        self.server = server
        self.client = client
    }

    public func machines() async throws(APIError) -> [MachineSummary] { [] }

    static func summary(_ containers: [DockerContainer]) -> DockerSummary {
        DockerSummary(running: 0, stopped: 0)
    }
}
