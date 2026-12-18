import Core
import Foundation

/// One read of a Linux host's load: CPU counters, memory and the hottest sensor.
public struct LiveSample: Hashable, Sendable {
    public let cpuTotal: UInt64
    public let cpuIdle: UInt64
    public let memory: Double?
    public let temperature: Double?
}

/// The command the live numbers run over SSH, and how its output becomes a `LiveReading`.
/// Plain files every Linux has; nothing to install on the server.
public enum LiveStats {
    public static let command = "head -n 1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo; "
        + "cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null; true"

    public static func parse(_ output: String) -> LiveSample? {
        nil // RED stub
    }

    public static func reading(previous: LiveSample?, current: LiveSample) -> LiveReading {
        LiveReading() // RED stub
    }
}
