import Foundation

/// Where journal lines come from (Servers S6c2).
public enum JournalSource: Hashable, Sendable {
    case system, auth, kernel
    case unit(String, user: Bool)

    public static let logs: [JournalSource] = [.system, .auth, .kernel]

    public var title: String {
        switch self {
        case .system: "System"
        case .auth: "SSH and Auth"
        case .kernel: "Kernel"
        case let .unit(name, _): name
        }
    }

    var arguments: String {
        switch self {
        case .system: ""
        // auth and authpriv: sshd, sudo, su, logins.
        case .auth: " SYSLOG_FACILITY=4 SYSLOG_FACILITY=10"
        case .kernel: " -k"
        case let .unit(name, user): (user ? " --user-unit " : " -u ") + InstallCommand.quoted(name)
        }
    }
}

public enum JournalLevel: String, CaseIterable, Sendable {
    case all, warnings, errors

    public var title: String {
        switch self {
        case .all: "All"
        case .warnings: "Warnings and Up"
        case .errors: "Errors"
        }
    }

    /// The highest (least severe) syslog priority shown.
    public var maxPriority: Int? {
        switch self {
        case .all: nil
        case .warnings: 4
        case .errors: 3
        }
    }
}

public enum JournalRange: String, CaseIterable, Sendable {
    case recent, hour, today, boot

    public var title: String {
        switch self {
        case .recent: "Latest"
        case .hour: "Last Hour"
        case .today: "Today"
        case .boot: "This Boot"
        }
    }

    var arguments: String {
        switch self {
        case .recent: ""
        case .hour: " --since=-1h"
        case .today: " --since=today"
        case .boot: " -b"
        }
    }
}

public struct JournalEntry: Identifiable, Hashable, Sendable {
    public let cursor: String
    public let date: Date
    /// Syslog priority: 0 emergency … 3 error, 4 warning … 7 debug.
    public let priority: Int
    public let identifier: String
    public let pid: Int?
    public let message: String
    public var id: String { cursor }

    public var isError: Bool { priority <= 3 }
    public var isWarning: Bool { priority == 4 }
}

public struct JournalRead: Hashable, Sendable {
    public let entries: [JournalEntry]
    /// No journalctl on the server.
    public let unavailable: Bool
}

public enum Journal {
    /// The journal as JSON lines. Not root: `sudo -n` first, so a server that allows it shows every
    /// log without asking, else the user's own view. Following passes the last cursor.
    public static func command(source: JournalSource, range: JournalRange, after cursor: String?, limit: Int = 500, asRoot: Bool) -> String {
        "" // RED stub
    }

    public static func parse(_ output: String) -> JournalRead {
        JournalRead(entries: [], unavailable: false) // RED stub
    }

    /// A string, or bytes when the line wasn't valid UTF-8 (journalctl then prints an array).
    static func message(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let numbers = value as? [NSNumber] {
            return String(decoding: numbers.map { UInt8(truncatingIfNeeded: $0.intValue) }, as: UTF8.self)
        }
        return ""
    }

    public static func counts(_ entries: [JournalEntry]) -> (warnings: Int, errors: Int) {
        (0, 0) // RED stub
    }

    public static func filtered(_ entries: [JournalEntry], level: JournalLevel, search: String) -> [JournalEntry] {
        [] // RED stub
    }
}
