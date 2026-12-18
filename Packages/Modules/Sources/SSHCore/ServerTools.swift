import Foundation

/// One process from `ps`, for the Processes tool (Servers S6b).
public struct ProcessRow: Hashable, Sendable, Identifiable {
    public let pid: Int
    public let user: String
    /// Cumulative CPU time from `/proc/<pid>/stat`, in seconds (clock ticks / CLK_TCK).
    public var cpuSeconds: Double?
    /// top-style: 100 is one core. nil when the server's `ps` can't say (BusyBox).
    public var cpuPercent: Double?
    public let memoryPercent: Double?
    public let residentKB: Int
    public let command: String
    public var id: Int { pid }

    public init(pid: Int, user: String, cpuSeconds: Double?, cpuPercent: Double?, memoryPercent: Double?, residentKB: Int, command: String) {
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
    /// procps `ps` (CPU and memory share), else BusyBox's (no CPU or memory columns); lines cut
    /// to 512 characters. Then each process's CPU ticks from `/proc`, for a top-style CPU.
    public static let command = "{ ps -eo pid=,user:32=,pcpu=,pmem=,rss=,args= 2>/dev/null || ps -o pid,user,rss,args; } | cut -c1-512; "
        + "echo \"@@hz $(getconf CLK_TCK 2>/dev/null || echo 100)\"; cat /proc/[0-9]*/stat 2>/dev/null; true"

    public enum Sort: String, CaseIterable, Sendable {
        case cpu, memory
    }

    public static func parse(_ output: String) -> [ProcessRow] {
        [] // RED stub
    }

    /// `pid user pcpu pmem rss args`.
    private static func procpsRow(_ line: String) -> ProcessRow? {
        let f = line.split(maxSplits: 5, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace).map(String.init)
        guard f.count == 6, let pid = Int(f[0]), let cpu = Double(f[2]), let memory = Double(f[3]), let rss = Int(f[4]) else { return nil }
        return ProcessRow(pid: pid, user: f[1], cpuSeconds: nil, cpuPercent: cpu, memoryPercent: memory, residentKB: rss, command: f[5])
    }

    /// BusyBox `pid user rss args`, rss like `900`, `10m` or `1.2g`; its header line doesn't parse.
    private static func busyBoxRow(_ line: String) -> ProcessRow? {
        let f = line.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace).map(String.init)
        guard f.count == 4, let pid = Int(f[0]), let rss = kilobytes(f[2]) else { return nil }
        return ProcessRow(pid: pid, user: f[1], cpuSeconds: nil, cpuPercent: nil, memoryPercent: nil, residentKB: rss, command: f[3])
    }

    private static func kilobytes(_ text: String) -> Int? {
        let scale: Double
        var number = text.lowercased()
        switch number.last {
        case "k": scale = 1; number.removeLast()
        case "m": scale = 1024; number.removeLast()
        case "g": scale = 1024 * 1024; number.removeLast()
        default: scale = 1
        }
        return Double(number).map { Int($0 * scale) }
    }

    public static func withLiveCPU(previous: [ProcessRow], current: [ProcessRow], elapsed: Double) -> [ProcessRow] {
        guard elapsed > 0 else { return current }
        let before = Dictionary(previous.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        return current.map { row in
            guard let now = row.cpuSeconds, let then = before[row.pid]?.cpuSeconds else { return row }
            var copy = row
            copy.cpuPercent = max(0, 100 * (now - then) / elapsed)
            return copy
        }
    }

    public static func sorted(_ rows: [ProcessRow], by sort: Sort) -> [ProcessRow] {
        rows.sorted { a, b in
            let (x, y) = sort == .cpu ? (a.cpuPercent ?? -1, b.cpuPercent ?? -1) : (a.memoryPercent ?? -1, b.memoryPercent ?? -1)
            return x != y ? x > y : a.pid < b.pid
        }
    }

    public static func filtered(_ rows: [ProcessRow], search: String) -> [ProcessRow] {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return rows }
        return rows.filter { $0.command.localizedCaseInsensitiveContains(text) || $0.user.localizedCaseInsensitiveContains(text) }
    }

    public static func killCommand(pid: Int, signal: KillSignal) -> String {
        "kill -\(signal.rawValue) \(pid) 2>&1; echo \"@@exit $?\""
    }

    /// For the terminal, when a plain kill wasn't permitted.
    public static func sudoKillCommand(pid: Int, signal: KillSignal) -> String {
        "sudo kill -\(signal.rawValue) \(pid)"
    }

    public static func killOutcome(_ output: String) -> KillOutcome {
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        if lines.contains("@@exit 0") { return .done }
        if output.contains("Operation not permitted") { return .notPermitted }
        if output.contains("No such process") { return .gone }
        return .failed(lines.first { !$0.hasPrefix("@@exit") } ?? "")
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
    /// The check itself failed (a repository that can't be reached): what it printed.
    public var failure: String?

    public init(manager: PackageManager? = nil, updates: [PackageUpdate] = [], restartRequired: Bool = false, failure: String? = nil) {
        self.manager = manager
        self.updates = updates
        self.restartRequired = restartRequired
        self.failure = failure
    }
}

public enum SystemUpdates {
    /// Detects the package manager and lists pending updates without root. `@@status` is the
    /// list command's exit code: dnf exits 100 when there are updates, checkupdates 2 when there
    /// are none, and anything else means the check failed. The trailing `true` keeps the script
    /// itself from failing.
    public static let command = [
        "if command -v apt-get >/dev/null 2>&1; then echo '@@manager apt'; apt list --upgradable 2>/dev/null;",
        "elif command -v dnf >/dev/null 2>&1; then echo '@@manager dnf'; dnf -q check-update 2>&1; echo \"@@status $?\";",
        "if command -v needs-restarting >/dev/null 2>&1; then needs-restarting -r >/dev/null 2>&1; [ $? -eq 1 ] && echo '@@reboot'; fi;",
        "elif command -v pacman >/dev/null 2>&1; then echo '@@manager pacman';",
        "if command -v checkupdates >/dev/null 2>&1; then checkupdates 2>&1; echo \"@@status $?\"; else pacman -Qu 2>/dev/null; fi;",
        "fi; [ -f /var/run/reboot-required ] && echo '@@reboot'; true",
    ].joined(separator: " ")

    public static func parse(_ output: String) -> UpdateCheck {
        UpdateCheck() // RED stub
    }

    /// `command` with `sudo` in front, unless the login is root (Proxmox, minimal Debian).
    public static func elevated(_ command: String, asRoot: Bool) -> String {
        command // RED stub
    }

    public static func upgradeCommand(_ manager: PackageManager, asRoot: Bool) -> String {
        "" // RED stub
    }
}

public enum Power: Sendable {
    case reboot, shutDown

    /// `reboot` and `poweroff` work on systemd and on OpenRC (Alpine).
    public func command(asRoot: Bool) -> String {
        "" // RED stub
    }
}
