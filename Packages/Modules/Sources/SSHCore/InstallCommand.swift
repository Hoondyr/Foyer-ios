import Foundation

/// The one-line command that adds a public key to `~/.ssh/authorized_keys` on a host: creates the
/// folder and file with the right permissions, and adds the key only if it isn't there yet.
public enum InstallCommand {
    public static func make(publicKey: String) -> String {
        return "" // RED stub
        let key = quoted(publicKey.trimmingCharacters(in: .whitespacesAndNewlines))
        return "mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
            + " && (grep -qxF \(key) ~/.ssh/authorized_keys || echo \(key) >> ~/.ssh/authorized_keys)"
    }

    /// Single quotes for the shell; a quote inside becomes `'\''`.
    static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
