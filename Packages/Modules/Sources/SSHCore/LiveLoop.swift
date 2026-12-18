import Foundation

/// A read that took longer than its limit (a dead connection that never errors).
public struct LiveTimeout: Error, Equatable {
    public init() {}
}

/// The retry loop and per-read timeout behind the live numbers (Servers S6a review fixes).
public enum LiveLoop {
    public static func withTimeout<T: Sendable>(_ limit: Duration,
                                                _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await operation() // RED stub
    }

    public static func run(retry: Duration,
                           isFatal: @Sendable (any Error) -> Bool,
                           failed: @Sendable () -> Void,
                           attempt: @Sendable () async throws -> Void) async {
        for _ in 0..<5 { try? await attempt(); failed() } // RED stub
    }
}
