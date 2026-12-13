import Foundation

/// A bookmark on the Overview screen, usually an indexer's site.
public struct QuickLink: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var url: URL

    public init(id: UUID = UUID(), name: String, url: URL) {
        self.id = id
        self.name = name
        self.url = url
    }

    public static func address(from text: String) -> URL? { nil }
    public var displayName: String { "" }
    public var initial: String { "" }
    public var colorIndex: Int { -1 }
}

/// The person's links in their order, kept in `UserDefaults`.
public struct QuickLinkList: Codable, Equatable, Sendable {
    public private(set) var links: [QuickLink] = []
    public init() {}
    public mutating func add(_ link: QuickLink) {}
    public mutating func update(_ link: QuickLink) {}
    public mutating func remove(id: UUID) {}
    public mutating func move(id: UUID, before target: UUID?) {}
    public static func load(from defaults: UserDefaults) -> QuickLinkList { QuickLinkList() }
    public func save(to defaults: UserDefaults) {}
}
