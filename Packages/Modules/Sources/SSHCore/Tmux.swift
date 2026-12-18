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
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 3, !fields[0].isEmpty, let windows = Int(fields[1]), let attached = Int(fields[2]) else { return nil }
            return TmuxSession(name: fields[0], windows: windows, attached: attached)
        }
    }

    /// Attaches, or starts the session when it isn't running (so a reconnect always lands in it).
    public static func attachCommand(_ name: String) -> String {
        "tmux new-session -A -s " + InstallCommand.quoted(name)
    }

    public static func killCommand(_ name: String) -> String {
        "tmux kill-session -t " + InstallCommand.quoted("=" + name)
    }

    public static func closeCommand(_ name: String) -> String {
        "" // RED stub
    }

    public static func renameCommand(_ name: String, to newName: String) -> String {
        "tmux rename-session -t " + InstallCommand.quoted("=" + name) + " " + InstallCommand.quoted(newName)
    }

    /// tmux refuses `.` and `:` in names.
    public static func isValidName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && !trimmed.contains(".") && !trimmed.contains(":")
    }

    public static func nextName(existing: [String]) -> String {
        var number = 1
        while existing.contains("foyer-\(number)") { number += 1 }
        return "foyer-\(number)"
    }
}
