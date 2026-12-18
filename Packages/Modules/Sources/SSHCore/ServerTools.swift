import Foundation

/// One process from `ps`, for the Processes tool (Servers S6b).
public struct ProcessRow: Hashable, Sendable, Identifiable {
    public let pid: Int
    public let user: String
    /// Cumulative CPU time; nil when `ps` can't print it (BusyBox).
    public let cpuSeconds: Double?
    /// top-style: 100 is one core.
    public var cpuPercent: Double
    public let memoryPercent: Double
    public let residentKB: Int
    public let command: String
    public var id: Int { pid }

    public init(pid: Int, user: String, cpuSeconds: Double?, cpuPercent: Double, memoryPercent: Double, residentKB: Int, command: String) {
        self.pid = pid
        self.user = user
        self.cpuSeconds = cpuSeconds
        self.cpuPercent = cpuPercent
        self.memoryPercent = memoryPercent
        self.residentKB = residentKB
        self.command = command
    }

    /// The program's name: the command's first word without its path.
    public var name: String {
        let first = command.split(separator: " ").first.map(String.init) ?? command
        return first.split(separator: "/").last.map(String.init) ?? first
    }
}

public enum KillSignal: String, Sendable {
    case term = "TERM", kill = "KILL"
}

public enum KillOutcome: Equatable, Sendable {
    case done, notPermitted, gone, failed(String)
}

public enum Processes {
    public static let command = "ps -eo pid=,user:32=,times=,pcpu=,pmem=,rss=,args= 2>/dev/null || ps -eo pid=,user=,pcpu=,pmem=,rss=,args="

    public enum Sort: String, CaseIterable, Sendable {
        case cpu, memory
    }

    public static func parse(_ output: String) -> [ProcessRow] {
        [] // RED stub
    }

    public static func withLiveCPU(previous: [ProcessRow], current: [ProcessRow], elapsed: Double) -> [ProcessRow] {
        current // RED stub
    }

    public static func sorted(_ rows: [ProcessRow], by sort: Sort) -> [ProcessRow] {
        rows // RED stub
    }

    public static func filtered(_ rows: [ProcessRow], search: String) -> [ProcessRow] {
        rows // RED stub
    }

    public static func killCommand(pid: Int, signal: KillSignal) -> String {
        "" // RED stub
    }

    public static func sudoKillCommand(pid: Int, signal: KillSignal) -> String {
        "sudo kill -\(signal.rawValue) \(pid)"
    }

    public static func killOutcome(_ output: String) -> KillOutcome {
        .failed("") // RED stub
    }
}

public enum PackageManager: String, Sendable {
    case apt, dnf, pacman
}

public struct PackageUpdate: Hashable, Sendable, Identifiable {
    public let name: String
    public let current: String?
    public let available: String
    public var id: String { name }

    public init(name: String, current: String?, available: String) {
        self.name = name
        self.current = current
        self.available = available
    }
}

public struct UpdateCheck: Equatable, Sendable {
    public var manager: PackageManager?
    public var updates: [PackageUpdate]
    public var restartRequired: Bool

    public init(manager: PackageManager? = nil, updates: [PackageUpdate] = [], restartRequired: Bool = false) {
        self.manager = manager
        self.updates = updates
        self.restartRequired = restartRequired
    }
}

public enum SystemUpdates {
    /// Detects the package manager and lists pending updates without root. `dnf check-update`
    /// exits 100 when there are updates; the trailing `true` keeps that from reading as a failure.
    public static let command = [
        "if command -v apt-get >/dev/null 2>&1; then echo '@@manager apt'; apt list --upgradable 2>/dev/null;",
        "elif command -v dnf >/dev/null 2>&1; then echo '@@manager dnf'; dnf -q check-update 2>/dev/null;",
        "if command -v needs-restarting >/dev/null 2>&1; then needs-restarting -r >/dev/null 2>&1; [ $? -eq 1 ] && echo '@@reboot'; fi;",
        "elif command -v pacman >/dev/null 2>&1; then echo '@@manager pacman'; checkupdates 2>/dev/null || pacman -Qu 2>/dev/null;",
        "fi; [ -f /var/run/reboot-required ] && echo '@@reboot'; true",
    ].joined(separator: " ")

    public static func parse(_ output: String) -> UpdateCheck {
        UpdateCheck() // RED stub
    }

    public static func upgradeCommand(_ manager: PackageManager) -> String {
        "" // RED stub
    }
}

public enum Power: Sendable {
    case reboot, shutDown

    public var command: String {
        "" // RED stub
    }
}
