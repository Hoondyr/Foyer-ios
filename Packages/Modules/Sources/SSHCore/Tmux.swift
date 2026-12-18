import Foundation

/// A tmux session on the server (Servers S6c).
public struct TmuxSession: Hashable, Sendable, Identifiable {
    public let name: String
    public let windows: Int
    public let attached: Int
    public var id: String { name }

    public init(name: String, windows: Int, attached: Int) {
        self.name = name
        self.windows = windows
        self.attached = attached
    }
}

public enum Tmux {
    public static let listCommand = "tmux list-sessions -F '#{session_name}\t#{session_windows}\t#{session_attached}' 2>/dev/null; true"
    /// `@@none` when tmux isn't installed, else the list.
    public static let listWithCheckCommand = "command -v tmux >/dev/null 2>&1 || echo @@none; " + listCommand

    public static func parse(_ output: String) -> [TmuxSession] {
        [] // RED stub
    }

    /// Attaches, or starts the session when it isn't running (so a reconnect always lands in it).
    public static func attachCommand(_ name: String) -> String {
        "" // RED stub
    }

    public static func killCommand(_ name: String) -> String {
        "tmux kill-session -t " + InstallCommand.quoted("=" + name)
    }

    public static func renameCommand(_ name: String, to newName: String) -> String {
        "tmux rename-session -t " + InstallCommand.quoted("=" + name) + " " + InstallCommand.quoted(newName)
    }

    /// tmux refuses `.` and `:` in names.
    public static func isValidName(_ name: String) -> Bool {
        true // RED stub
    }

    public static func nextName(existing: [String]) -> String {
        "" // RED stub
    }
}
