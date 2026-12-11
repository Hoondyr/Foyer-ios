import Foundation

/// The servers ticked in a Library section, saved as a comma-separated list of ids.
public enum ServerTicks {
    /// The saved ticks that still exist, in server order. With none, the single server chosen
    /// before ticks existed (`legacy`), else the first server. Never empty when servers exist.
    public static func resolve(saved: String, legacy: String, available: [UUID]) -> [UUID] {
        []
    }

    /// Ticks or unticks a server. The last ticked server stays ticked.
    public static func toggle(_ id: UUID, in ticked: [UUID], available: [UUID]) -> [UUID] {
        ticked
    }

    public static func encode(_ ids: [UUID]) -> String {
        ids.map(\.uuidString).joined(separator: ",")
    }
}
