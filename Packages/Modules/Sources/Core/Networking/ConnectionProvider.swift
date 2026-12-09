import Foundation

/// Resolves where to reach an instance right now. v1 uses one fixed URL; automatic
/// LAN/remote switching will be another provider behind this same protocol.
public protocol ConnectionProvider: Sendable {
    func connection(for instance: ServiceInstance) async throws(APIError) -> Connection
}

public struct StaticConnectionProvider: ConnectionProvider {
    private let secrets: any SecretStore

    public init(secrets: any SecretStore) {
        self.secrets = secrets
    }

    public func connection(for instance: ServiceInstance) async throws(APIError) -> Connection {
        Connection(baseURL: instance.baseURL, apiKey: try secrets.apiKey(for: instance))
    }
}

extension SecretStore {
    /// The instance's API key, or `.missingAPIKey`.
    func apiKey(for instance: ServiceInstance) throws(APIError) -> String {
        let key: String?
        do {
            key = try secret(for: instance.id.uuidString)
        } catch {
            throw .missingAPIKey
        }
        guard let key, !key.isEmpty else { throw .missingAPIKey }
        return key
    }
}

/// Picks between an instance's main and fallback URL by asking which one answers, and
/// remembers the choice so ordinary requests don't wait on a probe.
///
/// - Without a fallback, the main URL is used and nothing is probed.
/// - The remembered URL is tried first, then the other one. If neither answers, the main
///   URL is used so the normal error shows.
/// - A choice older than `recheckAfter`, or marked stale (network change, foreground),
///   is probed again before use.
public actor FailoverConnectionProvider: ConnectionProvider {
    private struct Route {
        let main: URL
        let fallback: URL
        var chosen: URL
        var checkedAt: ContinuousClock.Instant
        var stale = false
    }

    private struct Probe {
        let main: URL
        let fallback: URL
        let generation: Int
        let task: Task<URL, Never>
    }

    private let secrets: any SecretStore
    private let prober: any URLProber
    private let recheckAfter: Duration
    private let now: @Sendable () -> ContinuousClock.Instant
    private let onRouteChange: @Sendable (UUID, URL) -> Void
    private var routes: [UUID: Route] = [:]
    private var probes: [UUID: Probe] = [:]
    /// The URL pair each instance was last asked for, so a probe for edited-away URLs isn't saved.
    private var latest: [UUID: (main: URL, fallback: URL)] = [:]
    /// Goes up on every network change, so probes started on the old network don't count as fresh.
    private var generation = 0

    public init(
        secrets: any SecretStore,
        prober: any URLProber,
        recheckAfter: Duration = .seconds(30),
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now },
        onRouteChange: @escaping @Sendable (UUID, URL) -> Void = { _, _ in }
    ) {
        self.secrets = secrets
        self.prober = prober
        self.recheckAfter = recheckAfter
        self.now = now
        self.onRouteChange = onRouteChange
    }

    public func connection(for instance: ServiceInstance) async throws(APIError) -> Connection {
        let key = try secrets.apiKey(for: instance)
        guard let fallback = instance.fallbackURL else {
            return Connection(baseURL: instance.baseURL, apiKey: key)
        }
        return Connection(baseURL: await resolve(instance.id, main: instance.baseURL, fallback: fallback), apiKey: key)
    }

    /// Call after a network change or when the app comes back: every choice is checked again
    /// on next use, starting with the main URL so being back home switches back to it.
    public func markStale() {
        generation += 1
        for id in routes.keys { routes[id]?.stale = true }
    }

    public func activeURL(for id: UUID) -> URL? { routes[id]?.chosen }

    private func resolve(_ id: UUID, main: URL, fallback: URL) async -> URL {
        latest[id] = (main, fallback)
        if let route = routes[id], route.main != main || route.fallback != fallback {
            routes[id] = nil
        }
        let known = routes[id]
        if let route = known, !route.stale, now() - route.checkedAt < recheckAfter {
            return route.chosen
        }
        if let running = probes[id], running.main == main, running.fallback == fallback, running.generation == generation {
            return await running.task.value
        }

        // Periodic rechecks try the remembered URL first (no delay away from home); after a
        // network change, the main URL goes first.
        let first = (known?.stale ?? true) ? main : (known?.chosen ?? main)
        let second = first == main ? fallback : main
        let startedIn = generation
        let prober = prober
        let task = Task<URL, Never> {
            if await prober.answers(first) { return first }
            if await prober.answers(second) { return second }
            return main
        }
        probes[id] = Probe(main: main, fallback: fallback, generation: startedIn, task: task)
        let chosen = await task.value
        if probes[id]?.task == task { probes[id] = nil }

        // The URLs may have been edited while probing: only the current pair is remembered.
        if let wanted = latest[id], wanted.main == main, wanted.fallback == fallback {
            let current = routes[id].flatMap { $0.main == main && $0.fallback == fallback ? $0 : nil }
            if let previous = current?.chosen ?? known?.chosen, previous != chosen { onRouteChange(id, chosen) }
            routes[id] = Route(main: main, fallback: fallback, chosen: chosen, checkedAt: now(), stale: startedIn != generation)
        }
        return chosen
    }
}
