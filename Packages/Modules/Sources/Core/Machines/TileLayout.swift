import Foundation

/// The person's arrangement of machine-screen tiles: their order and which are hidden,
/// by tile key. One layout for every machine.
public struct TileLayout: Codable, Hashable, Sendable {
    /// Keys in the person's order. Tiles not in it follow, in their default order.
    public var order: [String]
    public var hidden: Set<String>

    public init(order: [String] = [], hidden: Set<String> = []) {
        self.order = order
        self.hidden = hidden
    }

    /// `keys` in their default order, split into the tiles shown and the ones hidden.
    public func arrange(keys: [String]) -> (shown: [String], hidden: [String]) { (keys, []) }
    public mutating func hide(_ key: String) {}
    public mutating func show(_ key: String) {}
    public mutating func move(keys: [String], from source: IndexSet, to destination: Int) {}
}
