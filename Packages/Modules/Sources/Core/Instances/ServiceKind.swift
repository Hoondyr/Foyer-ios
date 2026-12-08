import Foundation

/// A type of service the app can talk to (Sonarr, Radarr, …). Each module declares its own.
public struct ServiceKind: Hashable, Sendable, Identifiable {
    public let id: String
    public let displayName: String
    public let systemImage: String
    public let defaultPort: Int?

    public init(id: String, displayName: String, systemImage: String, defaultPort: Int?) {
        self.id = id
        self.displayName = displayName
        self.systemImage = systemImage
        self.defaultPort = defaultPort
    }
}
