import Core
import Foundation
import Observation

/// Whether a container's image has a newer version on its registry.
public enum ImageUpdateStatus: Hashable, Sendable {
    case upToDate, updateAvailable, builtLocally, couldNotCheck
}

/// Works out updates without Portainer's image status (Business Edition only): the registry's
/// current digest for the container's image tag against the digests of the local image.
public enum ImageUpdates {
    /// Statuses by container id. Each image reference is asked about once, at most 4 at a time.
    public static func check(
        containers: [DockerContainer], images: [DockerImage],
        digest: @escaping @Sendable (String) async throws(APIError) -> String
    ) async -> [String: ImageUpdateStatus] { [:] }
}

/// Where to see what changed in a newer image.
public enum UpdateLink {
    public static func url(image: String, labels: [String: String]) -> URL? { nil }
}

/// Update results kept in memory for 15 minutes per environment, so the machine screen's
/// Updates tile can show a count without asking every registry each time.
@MainActor
public final class ImageUpdateCache {
    public static let shared = ImageUpdateCache()
    public static let lifetime: TimeInterval = 15 * 60

    private struct Key: Hashable { let server: UUID; let env: Int }
    private var entries: [Key: (date: Date, statuses: [String: ImageUpdateStatus])] = [:]

    public init() {}

    public func results(server: UUID, env: Int, now: Date = .now) -> (date: Date, statuses: [String: ImageUpdateStatus])? {
        guard let entry = entries[Key(server: server, env: env)], now.timeIntervalSince(entry.date) < Self.lifetime else { return nil }
        return entry
    }

    public func store(_ statuses: [String: ImageUpdateStatus], server: UUID, env: Int, at date: Date = .now) {
        entries[Key(server: server, env: env)] = (date, statuses)
    }
}

/// A container and whether its image has an update.
public struct UpdateRow: Identifiable, Hashable, Sendable {
    public let container: DockerContainer
    public let status: ImageUpdateStatus
    public let link: URL?
    public var id: String { container.id }
}

/// The Updates screen: every container's update status, updates first.
@MainActor
@Observable
public final class UpdatesModel {
    public private(set) var state: Loadable<[UpdateRow]> = .idle
    public private(set) var checked: Date?

    public let server: UUID
    public let env: Int
    @ObservationIgnored private let client: any PortainerServicing
    @ObservationIgnored private let cache: ImageUpdateCache

    public init(server: UUID, env: Int, client: any PortainerServicing, cache: ImageUpdateCache = .shared) {
        self.server = server
        self.env = env
        self.client = client
        self.cache = cache
    }

    /// Uses the last results while they're fresh, unless `force`.
    public func check(force: Bool = false) async {}

    /// Updates first, then the ones that couldn't be checked, then the rest; by name inside each.
    static func rows(_ containers: [DockerContainer], _ statuses: [String: ImageUpdateStatus]) -> [UpdateRow] { [] }

    public var updateCount: Int { (state.value ?? []).filter { $0.status == .updateAvailable }.count }

    /// Recreates the container with the latest image, then checks everything again.
    public func recreate(_ row: UpdateRow) async throws(APIError) {}
}
