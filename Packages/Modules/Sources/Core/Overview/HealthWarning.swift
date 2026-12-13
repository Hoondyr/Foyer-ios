import Foundation

public enum HealthLevel: Int, Sendable, Comparable {
    case notice = 1, warning = 2, error = 3
    public init?(serverType: String) { return nil }
    public static func < (lhs: HealthLevel, rhs: HealthLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One entry of an *arr's `health` list, read leniently.
public struct HealthEntry: Decodable, Sendable, Equatable {
    public let source: String?
    public let type: String?
    public let message: String?
    public let wikiUrl: String?
}

public struct HealthWarning: Hashable, Sendable, Identifiable {
    public let server: ServerTag
    public let source: String
    public let level: HealthLevel
    public let message: String
    public let wikiURL: URL?
    public var id: String { "\(server.id)|\(source)|\(message)" }

    public init(server: ServerTag, source: String, level: HealthLevel, message: String, wikiURL: URL?) {
        self.server = server
        self.source = source
        self.level = level
        self.message = message
        self.wikiURL = wikiURL
    }

    public static func from(_ entries: [HealthEntry], server: ServerTag) -> [HealthWarning] { [] }
    public static func fixPath(source: String) -> String { "?" }
    public static func sorted(_ warnings: [HealthWarning]) -> [HealthWarning] { warnings }
}
