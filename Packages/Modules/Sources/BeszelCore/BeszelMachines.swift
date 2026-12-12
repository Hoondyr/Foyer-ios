import Core
import Foundation

/// A Beszel hub's systems as Servers tab cards.
public struct BeszelMachines: MachineSource {
    let server: ServerTag
    let client: any BeszelServicing

    public init(server: ServerTag, client: any BeszelServicing) {
        self.server = server
        self.client = client
    }

    public func machines() async throws(APIError) -> [MachineSummary] {
        try await client.systems().map { Self.summary($0, server: server) }
    }

    static func summary(_ system: BeszelSystem, server: ServerTag) -> MachineSummary {
        let isUp = system.status == .up
        return MachineSummary(
            id: MachineID(server: server.id, key: system.id),
            name: system.name,
            host: system.host,
            status: system.status,
            cpu: isUp ? system.info.cpu : nil,
            memory: isUp ? system.info.memoryPercent : nil,
            disk: isUp ? system.info.diskPercent : nil,
            temperature: isUp ? system.info.temperature : nil,
            uptime: isUp ? system.info.uptime : nil,
            lastSeen: system.updated,
            kindID: "beszel",
            serverName: server.name
        )
    }
}
