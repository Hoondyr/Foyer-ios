import Core
import Foundation
import Observation

/// Which containers the list shows.
public enum ContainerFilter: String, CaseIterable, Sendable, Hashable {
    case all, running, stopped

    public var title: String {
        switch self {
        case .all: "All"
        case .running: "Running"
        case .stopped: "Stopped"
        }
    }
}

/// Containers of one stack; `stack` nil is everything started outside a stack.
public struct ContainerGroup: Hashable, Sendable, Identifiable {
    public let stack: String?
    public let containers: [DockerContainer]
    public var id: String { stack ?? "" }
    public var title: String { stack ?? "Other" }
}

/// One environment's containers: grouped by stack, filtered, searched, and acted on.
@MainActor
@Observable
public final class ContainersModel {
    public private(set) var containers: Loadable<[DockerContainer]> = .idle
    public var filter: ContainerFilter = .all
    public var search = ""

    public let env: Int
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, client: any PortainerServicing) {
        self.env = env
        self.client = client
    }

    public func load() async {
        let previous = containers.value
        containers = .loading(previous: previous)
        do throws(APIError) {
            containers = .loaded(try await client.containers(env: env))
        } catch {
            containers = error == .cancelled ? .restoring(previous) : .failed(error, previous: previous)
        }
    }

    public var groups: [ContainerGroup] { [] }

    /// Every action reloads the list afterwards, even when it failed, so no row is left stale.
    public func perform(_ action: ContainerAction, on container: DockerContainer) async throws(APIError) {
        try await reloading { () async throws(APIError) in try await client.perform(action, env: env, id: container.id) }
    }

    @discardableResult
    public func recreate(_ container: DockerContainer, pullImage: Bool) async throws(APIError) -> String {
        var newID = container.id
        try await reloading { () async throws(APIError) in newID = try await client.recreate(env: env, id: container.id, pullImage: pullImage) }
        return newID
    }

    public func rename(_ container: DockerContainer, to name: String) async throws(APIError) {
        try await reloading { () async throws(APIError) in try await client.rename(env: env, id: container.id, to: name) }
    }

    public func remove(_ container: DockerContainer, volumes: Bool) async throws(APIError) {
        try await reloading { () async throws(APIError) in try await client.remove(env: env, id: container.id, volumes: volumes) }
    }

    private func reloading(_ work: () async throws(APIError) -> Void) async throws(APIError) {}
}

/// One container's settings, live use and actions.
@MainActor
@Observable
public final class ContainerModel {
    public private(set) var details: Loadable<ContainerDetails> = .idle
    public private(set) var stats: StatsSample?
    public private(set) var rates: (received: Double, sent: Double)?
    /// Follows the container through a Recreate, which gives it a new id.
    public private(set) var id: String

    public let env: Int
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, id: String, client: any PortainerServicing) {
        self.env = env
        self.id = id
        self.client = client
    }

    public func load() async {
        let previous = details.value
        details = .loading(previous: previous)
        do throws(APIError) {
            details = .loaded(try await client.inspect(env: env, id: id))
        } catch {
            details = error == .cancelled ? .restoring(previous) : .failed(error, previous: previous)
        }
    }

    /// One reading; network rates come from the change since the last one.
    public func refreshStats() async {
        guard let sample = try? await client.stats(env: env, id: id) else { return }
        if let previous = stats { rates = StatsSample.rates(from: previous, to: sample) }
        stats = sample
    }

    public func perform(_ action: ContainerAction) async throws(APIError) {
        do throws(APIError) {
            try await client.perform(action, env: env, id: id)
        } catch {
            await load()
            throw error
        }
        await load()
    }

    public func recreate(pullImage: Bool) async throws(APIError) {
        _ = pullImage
    }

    public func rename(to name: String) async throws(APIError) {
        try await client.rename(env: env, id: id, to: name)
        await load()
    }

    public func remove(volumes: Bool) async throws(APIError) {
        try await client.remove(env: env, id: id, volumes: volumes)
    }
}

/// A container's log: how much, follow by polling, timestamps, search and share.
@MainActor
@Observable
public final class LogsModel {
    public private(set) var lines: [LogLine] = []
    public private(set) var state: Loadable<Int> = .idle
    public var tail: LogTail = .last(100)
    public var showTimestamps = false
    public var search = ""

    public let env: Int
    public let id: String
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, id: String, client: any PortainerServicing) {
        self.env = env
        self.id = id
        self.client = client
    }

    /// Replaces the lines with the last `tail` of the log.
    public func load() async {
        state = .loading(previous: state.value)
        do throws(APIError) {
            lines = try await client.logs(env: env, id: id, tail: .last(100), since: nil)
            state = .loaded(lines.count)
        } catch {
            state = error == .cancelled ? .restoring(state.value) : .failed(error, previous: state.value)
        }
    }

    public func poll() async {}

    public var visibleLines: [LogLine] { lines }

    /// The visible lines as text, with times when they're shown.
    public var shareText: String {
        ""
    }
}
