/// Remembers the key a screen last loaded for. `.task(id:)` runs again every time a tab comes
/// back on screen; the gate lets it skip the reload when nothing changed.
public struct LoadGate<Key: Equatable> {
    public private(set) var loaded: Key?

    public init() {}

    public func needsLoad(_ key: Key) -> Bool {
        key != loaded
    }

    public mutating func markLoaded(_ key: Key) {
        loaded = key
    }
}
