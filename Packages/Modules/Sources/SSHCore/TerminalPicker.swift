import Foundation

/// What the Terminal tile's picker lists (Servers S6c, round 2).
public enum TerminalPicker {
    public static func terminals(in list: [SessionInfo], key: String) -> [(id: UUID, title: String)] {
        [] // RED stub
    }

    public static func isNeeded(openTerminals: Int, tmuxSessions: Int) -> Bool {
        false // RED stub
    }
}
