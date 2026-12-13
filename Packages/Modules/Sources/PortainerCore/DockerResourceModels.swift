import Core
import Foundation
import Observation

/// An image and the containers (running or not) that use it.
public struct ImageRow: Identifiable, Hashable, Sendable {
    public let image: DockerImage
    public let usedBy: [String]
    public var id: String { image.id }
    public var isUnused: Bool { usedBy.isEmpty }
    /// The first tag, or "Untagged".
    public var title: String { image.tags.first ?? "Untagged" }
}

/// A volume and the containers that mount it.
public struct VolumeRow: Identifiable, Hashable, Sendable {
    public let volume: DockerVolume
    public let usedBy: [String]
    public var id: String { volume.name }
    public var isUnused: Bool { usedBy.isEmpty }
}

/// A network and the containers on it.
public struct NetworkRow: Identifiable, Hashable, Sendable {
    public let network: DockerNetwork
    public let containers: [String]
    public var id: String { network.id }
    public var canRemove: Bool { !network.isBuiltIn }
}

/// Runs an action, then reloads even when it failed, so no row is left stale.
@MainActor
private func reloading(_ work: () async throws(APIError) -> Void, reload: () async -> Void) async throws(APIError) {
    do throws(APIError) {
        try await work()
    } catch {
        await reload()
        throw error
    }
    await reload()
}

private func sortedNames(_ containers: [DockerContainer]) -> [String] {
    containers.map(\.name).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
}

/// One environment's images: which are unused, pull, remove and Remove Unused.
@MainActor
@Observable
public final class ImagesModel {
    public private(set) var state: Loadable<[ImageRow]> = .idle
    public var search = ""
    public let env: Int
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, client: any PortainerServicing) {
        self.env = env
        self.client = client
    }

    public func load() async {}

    public var visibleRows: [ImageRow] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return state.value ?? [] }
        return (state.value ?? []).filter { row in row.image.tags.contains { $0.localizedCaseInsensitiveContains(needle) } }
    }

    public func pull(_ reference: String) async throws(APIError) {}

    public func remove(_ row: ImageRow) async throws(APIError) {}

    public func pruneUnused() async throws(APIError) -> PruneResult { PruneResult(count: 0, reclaimed: 0) }
}

/// One environment's volumes: which are unused, remove and Remove Unused.
@MainActor
@Observable
public final class VolumesModel {
    public private(set) var state: Loadable<[VolumeRow]> = .idle
    public let env: Int
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, client: any PortainerServicing) {
        self.env = env
        self.client = client
    }

    public func load() async {}

    public func remove(_ row: VolumeRow) async throws(APIError) {}

    public func pruneUnused() async throws(APIError) -> PruneResult { PruneResult(count: 0, reclaimed: 0) }
}

/// One environment's networks with their containers; built-in ones can't be removed.
@MainActor
@Observable
public final class NetworksModel {
    public private(set) var state: Loadable<[NetworkRow]> = .idle
    public let env: Int
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, client: any PortainerServicing) {
        self.env = env
        self.client = client
    }

    public func load() async {}

    public func remove(_ row: NetworkRow) async throws(APIError) {}
}
