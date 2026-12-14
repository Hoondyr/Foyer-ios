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
    public func arrange(keys: [String]) -> (shown: [String], hidden: [String]) {
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let defaultIndex = Dictionary(keys.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let sorted = keys.sorted { a, b in
            switch (rank[a], rank[b]) {
            case let (x?, y?): x < y
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): defaultIndex[a, default: 0] < defaultIndex[b, default: 0]
            }
        }
        return (sorted.filter { !hidden.contains($0) }, sorted.filter { hidden.contains($0) })
    }

    public mutating func hide(_ key: String) { hidden.insert(key) }
    public mutating func show(_ key: String) { hidden.remove(key) }

    /// Moves within `keys` (every tile, in the order the person sees them) and saves that order.
    public mutating func move(keys: [String], from source: IndexSet, to destination: Int) {
        var keys = keys
        let moving = source.sorted().map { keys[$0] }
        let before = source.filter { $0 < destination }.count
        for index in source.sorted(by: >) { keys.remove(at: index) }
        keys.insert(contentsOf: moving, at: destination - before)
        order = keys
    }
}
