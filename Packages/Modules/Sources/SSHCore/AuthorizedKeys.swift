import CryptoKit
import Foundation

/// One line of the server's `~/.ssh/authorized_keys` (Servers S6c).
public struct AuthorizedKey: Hashable, Sendable, Identifiable {
    /// The file's own line number, from 1.
    public let line: Int
    public let options: String?
    public let type: String
    public let blob: String
    public let comment: String
    /// As `ssh-keygen -l` prints it: `SHA256:` and unpadded base64.
    public let fingerprint: String
    public var id: Int { line }
}

public enum AuthorizedKeys {
    public static let listCommand = "cat ~/.ssh/authorized_keys 2>/dev/null; true"

    static let types: Set<String> = [
        "ssh-ed25519", "ssh-rsa", "ssh-dss", "ecdsa-sha2-nistp256", "ecdsa-sha2-nistp384", "ecdsa-sha2-nistp521",
        "sk-ssh-ed25519@openssh.com", "sk-ecdsa-sha2-nistp256@openssh.com",
    ]

    public static func parse(_ text: String) -> [AuthorizedKey] {
        [] // RED stub
    }

    public static func fingerprint(ofBlob blob: String) -> String? {
        guard let data = Data(base64Encoded: blob) else { return nil }
        let digest = Data(SHA256.hash(data: data)).base64EncodedString()
        return "SHA256:" + digest.replacingOccurrences(of: "=", with: "")
    }

    /// The base64 part of an OpenSSH public key line.
    public static func blob(ofPublicKey publicKey: String) -> String? {
        nil // RED stub
    }

    /// Every line without that key; written back with `cat >` so the file keeps its permissions.
    public static func removeCommand(blob: String) -> String {
        "" // RED stub
    }
}
