import Foundation

/// Which machine on which server. The same computer watched by two hubs is two of these.
public struct MachineID: Hashable, Sendable {
    public let server: UUID
    /// The source's own id for the machine (a Beszel system id).
    public let key: String

    public init(server: UUID, key: String) {
        self.server = server
        self.key = key
    }
}

/// A machine's state, coloured as Beszel's web UI does.
public enum MachineStatus: String, Sendable, Hashable, LenientEnum {
    case up, down, paused, pending, unknown

    /// Down machines come first, up machines last.
    public var sortRank: Int {
        switch self {
        case .down: 0
        case .paused: 1
        case .pending: 2
        case .unknown: 3
        case .up: 4
        }
    }
}

/// What a card in the Servers tab shows for one machine.
public struct MachineSummary: Identifiable, Hashable, Sendable {
    public let id: MachineID
    public var name: String
    public var host: String?
    public var status: MachineStatus
    /// Percentages, 0 to 100.
    public var cpu: Double?
    public var memory: Double?
    public var disk: Double?
    /// Every disk the machine reports, the main one ("Root") first.
    public var disks: [DiskUsage]
    /// Degrees Celsius.
    public var temperature: Double?
    public var uptime: TimeInterval?
    public var lastSeen: Date?
    public var kindID: String
    public var serverName: String

    public init(
        id: MachineID, name: String, host: String? = nil, status: MachineStatus,
        cpu: Double? = nil, memory: Double? = nil, disk: Double? = nil, disks: [DiskUsage] = [], temperature: Double? = nil,
        uptime: TimeInterval? = nil, lastSeen: Date? = nil, kindID: String, serverName: String
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.status = status
        self.cpu = cpu
        self.memory = memory
        self.disk = disk
        self.disks = disks
        self.temperature = temperature
        self.uptime = uptime
        self.lastSeen = lastSeen
        self.kindID = kindID
        self.serverName = serverName
    }
}

/// One disk's fill level on a card.
public struct DiskUsage: Hashable, Sendable {
    public let name: String
    /// 0 to 100.
    public let percent: Double

    public init(name: String, percent: Double) {
        self.name = name
        self.percent = percent
    }
}

extension MachineSummary {
    /// The disks a card shows: the chosen ones in the machine's order, or the main disk when
    /// nothing chosen is there any more.
    public func cardDisks(chosen: [String]) -> [DiskUsage] {
        []
    }
}

/// Which disks each machine's card shows, saved on this device (the person, 2026-12-13).
public struct CardDiskChoices: RawRepresentable, Hashable, Sendable {
    var byMachine: [String: [String]] = [:]

    public init() {}

    public init?(rawValue: String) {
        nil
    }

    public var rawValue: String { "" }

    public func chosen(for id: MachineID) -> [String] { [] }

    /// Shows or hides a disk on the card. The last shown disk stays.
    public mutating func toggle(_ name: String, for machine: MachineSummary) {}
}

/// A server that knows machines (a Beszel hub). Modules hand one out per enabled server.
public protocol MachineSource: Sendable {
    func machines() async throws(APIError) -> [MachineSummary]
}
