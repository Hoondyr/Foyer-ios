import Foundation

/// Writes and repairs unencrypted OpenSSH private keys (`-----BEGIN OPENSSH PRIVATE KEY-----`).
/// Citadel's own writer pads a full extra block when the private section is already a multiple
/// of 8 bytes, which its reader then refuses; a generated key with the comment "foyer" always hit it.
public enum OpenSSHKeyFormat {
    static let header = "-----BEGIN OPENSSH PRIVATE KEY-----"
    static let footer = "-----END OPENSSH PRIVATE KEY-----"
    static let magic = Array("openssh-key-v1".utf8) + [0]
    static let blockSize = 8

    /// An Ed25519 key in OpenSSH's format, with no cipher. `privateKey` and `publicKey` are the raw 32 bytes.
    public static func ed25519(privateKey: [UInt8], publicKey: [UInt8], comment: String,
                               checkInt: UInt32 = .random(in: .min ... .max)) -> String {
        armor([]) // RED stub
    }

    /// The same key with a full block of padding taken off, or nil when the key doesn't have that fault.
    /// Keys made by earlier test builds have it.
    public static func repairingPadding(_ pem: String) -> String? {
        nil // RED stub
    }

    static func payload(of pem: String) -> [UInt8]? {
        let body = pem.replacingOccurrences(of: "\r", with: "").split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != header && $0 != footer }
            .joined()
        guard pem.contains(header), let data = Data(base64Encoded: body) else { return nil }
        return Array(data)
    }

    static func armor(_ payload: [UInt8]) -> String {
        let base64 = Data(payload).base64EncodedString()
        var lines: [String] = []
        var index = base64.startIndex
        while index < base64.endIndex {
            let end = base64.index(index, offsetBy: 70, limitedBy: base64.endIndex) ?? base64.endIndex
            lines.append(String(base64[index..<end]))
            index = end
        }
        return ([header] + lines + [footer]).joined(separator: "\n") + "\n"
    }

    static func bigEndian(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }

    static func appendInt(_ value: UInt32, to bytes: inout [UInt8]) {
        bytes += bigEndian(value)
    }

    static func appendString(_ value: [UInt8], to bytes: inout [UInt8]) {
        appendInt(UInt32(value.count), to: &bytes)
        bytes += value
    }

    static func readInt(_ bytes: [UInt8], _ offset: inout Int) -> UInt32? {
        guard offset + 4 <= bytes.count else { return nil }
        let value = bytes[offset..<offset + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        offset += 4
        return value
    }

    static func readString(_ bytes: [UInt8], _ offset: inout Int) -> [UInt8]? {
        guard let length = readInt(bytes, &offset), offset + Int(length) <= bytes.count else { return nil }
        defer { offset += Int(length) }
        return Array(bytes[offset..<offset + Int(length)])
    }
}
