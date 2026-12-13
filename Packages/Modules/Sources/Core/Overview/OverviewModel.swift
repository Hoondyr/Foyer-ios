import Foundation
import Observation

public struct ServerVersionInfo: Sendable, Equatable {
    public let version: String?
    public let update: String?
    public init(version: String?, update: String?) {
        self.version = version
        self.update = update
    }
}

/// What a server can say about itself for the Overview: its version and its health list.
public protocol ServiceStatusSource: Sendable {
    func versionInfo() async throws(APIError) -> ServerVersionInfo
    func healthWarnings() async throws(APIError) -> [HealthEntry]
}

public struct OverviewServer: Sendable {
    public let instance: ServiceInstance
    public let probe: ProbeRule
    public let status: (any ServiceStatusSource)?
    public init(instance: ServiceInstance, probe: ProbeRule, status: (any ServiceStatusSource)?) {
        self.instance = instance
        self.probe = probe
        self.status = status
    }
}

public struct ServerStatusRow: Identifiable, Sendable, Equatable {
    public enum State: Sendable, Equatable {
        case up(milliseconds: Int)
        case down(String)
    }
    public let server: ServerTag
    public let kindID: String
    public let state: State
    public let usingFallback: Bool
    public let version: String?
    public let update: String?
    public var id: UUID { server.id }
}

@MainActor
@Observable
public final class OverviewModel {
    public private(set) var rows: [ServerStatusRow] = []
    public private(set) var warnings: [HealthWarning] = []
    public private(set) var loaded = false

    public init(servers: [OverviewServer], connections: any ConnectionProvider, prober: any URLProber,
                now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }) {}

    public func load() async {}
}
