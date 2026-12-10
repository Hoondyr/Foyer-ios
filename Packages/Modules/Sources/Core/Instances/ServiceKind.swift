import Foundation

/// A type of service the app can talk to (Sonarr, Radarr, …). Each module declares its own.
public struct ServiceKind: Hashable, Sendable, Identifiable {
    public let id: String
    public let displayName: String
    public let systemImage: String
    public let defaultPort: Int?
    /// Web UI sections the app doesn't cover, shown in Settings.
    public let webLinks: [WebLink]

    public init(id: String, displayName: String, systemImage: String, defaultPort: Int?, webLinks: [WebLink] = []) {
        self.id = id
        self.displayName = displayName
        self.systemImage = systemImage
        self.defaultPort = defaultPort
        self.webLinks = webLinks
    }
}
