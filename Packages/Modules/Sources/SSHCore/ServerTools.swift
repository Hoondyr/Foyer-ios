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
        output.split(whereSeparator: \.isNewline).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            let full = line.split(maxSplits: 6, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace).map(String.init)
            if full.count == 7, let pid = Int(full[0]), let seconds = Int(full[2]), let cpu = Double(full[3]),
               let memory = Double(full[4]), let rss = Int(full[5]) {
                return ProcessRow(pid: pid, user: full[1], cpuSeconds: Double(seconds), cpuPercent: cpu,
                                  memoryPercent: memory, residentKB: rss, command: full[6])
            }
            let short = line.split(maxSplits: 5, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace).map(String.init)
            if short.count == 6, let pid = Int(short[0]), let cpu = Double(short[2]), let memory = Double(short[3]),
               let rss = Int(short[4]) {
                return ProcessRow(pid: pid, user: short[1], cpuSeconds: nil, cpuPercent: cpu,
                                  memoryPercent: memory, residentKB: rss, command: short[5])
            }
            return nil
        }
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
            let (x, y) = sort == .cpu ? (a.cpuPercent, b.cpuPercent) : (a.memoryPercent, b.memoryPercent)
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
        var check = UpdateCheck()
        var obsoleting = false
        for raw in output.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("@@manager ") {
                check.manager = PackageManager(rawValue: String(line.dropFirst("@@manager ".count)))
                continue
            }
            if line == "@@reboot" { check.restartRequired = true; continue }
            let fields = line.split(whereSeparator: \.isWhitespace).map(String.init)
            switch check.manager {
            case .apt:
                guard let slash = fields.first?.firstIndex(of: "/"), fields.count >= 2 else { continue }
                let name = String(fields[0][..<slash])
                var current: String?
                if let range = line.range(of: "[upgradable from: ") {
                    current = String(line[range.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: "] "))
                }
                check.updates.append(PackageUpdate(name: name, current: current, available: fields[1]))
            case .dnf:
                if line.hasPrefix("Obsoleting") { obsoleting = true }
                guard !obsoleting, fields.count >= 3 else { continue }
                let full = fields[0]
                let name = full.lastIndex(of: ".").map { String(full[..<$0]) } ?? full
                check.updates.append(PackageUpdate(name: name, current: nil, available: fields[1]))
            case .pacman:
                guard fields.count == 4, fields[2] == "->" else { continue }
                check.updates.append(PackageUpdate(name: fields[0], current: fields[1], available: fields[3]))
            case nil:
                continue
            }
        }
        return check
    }

    public static func upgradeCommand(_ manager: PackageManager) -> String {
        switch manager {
        case .apt: "sudo apt-get update && sudo apt-get upgrade"
        case .dnf: "sudo dnf upgrade"
        case .pacman: "sudo pacman -Syu"
        }
    }
}

public enum Power: Sendable {
    case reboot, shutDown

    public var command: String {
        switch self {
        case .reboot: "sudo systemctl reboot"
        case .shutDown: "sudo systemctl poweroff"
        }
    }
}
