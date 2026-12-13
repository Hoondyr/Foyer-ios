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
            disks: isUp ? disks(system.info) : [],
            temperature: isUp ? system.info.temperature : nil,
            uptime: isUp ? system.info.uptime : nil,
            lastSeen: system.updated,
            kindID: "beszel",
            serverName: server.name
        )
    }

    /// The main disk as "Root", then the agent's other disks by name.
    static func disks(_ info: SystemInfo) -> [DiskUsage] {
        let root = info.diskPercent.map { [DiskUsage(name: "Root", percent: $0)] } ?? []
        let others = info.extraDiskPercent
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { DiskUsage(name: $0.key, percent: $0.value) }
        return root + others
    }
}
