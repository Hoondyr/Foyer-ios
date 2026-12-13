import Foundation

/// Reads Docker's log replies.
public enum DockerLogs {
    public static func lines(from data: Data) -> [LogLine] { [] }
    public static func unixTime(_ timestamp: String) -> String? { nil }
    public static func instant(_ timestamp: String) -> (seconds: Int, nanoseconds: Int)? { nil }
}

/// One reading from `containers/{id}/stats?stream=false`.
public struct StatsSample: Hashable, Sendable {
    /// Docker's formula: CPU time used ÷ system time passed × online CPUs × 100.
    public var cpuPercent: Double?
    /// Without the page cache (`inactive_file` on cgroup v2, `cache` on v1), as `docker stats` shows.
    public var memoryUsed: Double?
    public var memoryLimit: Double?
    /// Totals since the container started, every interface together.
    public var networkReceived: Double
    public var networkSent: Double
    public var read: Date?

    public init(cpuPercent: Double? = nil, memoryUsed: Double? = nil, memoryLimit: Double? = nil, networkReceived: Double = 0, networkSent: Double = 0, read: Date? = nil) {
        self.cpuPercent = cpuPercent
        self.memoryUsed = memoryUsed
        self.memoryLimit = memoryLimit
        self.networkReceived = networkReceived
        self.networkSent = networkSent
        self.read = read
    }

    static func decode(_ data: Data) throws -> StatsSample { StatsSample() }

    /// Bytes per second received and sent between two readings; zero when time didn't move.
    public static func rates(from earlier: StatsSample, to later: StatsSample) -> (received: Double, sent: Double) {
        (0, 0)
    }
}
