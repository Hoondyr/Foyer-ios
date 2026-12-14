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
    /// `configured` has the image name each container was created with (from inspecting it), for
    /// containers Docker lists by image id: that happens once a newer image took over the tag.
    public static func check(
        containers: [DockerContainer], images: [DockerImage], configured: [String: String] = [:],
        digest: @escaping @Sendable (String) async throws(APIError) -> String
    ) async -> [String: ImageUpdateStatus] {
        let imagesByID = Dictionary(images.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var statuses: [String: ImageUpdateStatus] = [:]
        var toAsk: [String: [DockerContainer]] = [:]
        for container in containers {
            var reference = container.image
            if reference.hasPrefix("sha256:"), let name = configured[container.id], !name.hasPrefix("sha256:") {
                let (configuredName, configuredTag) = ImageReference.split(name)
                let tagged = "\(configuredName):\(configuredTag)"
                // The tag already points at another local image: recreating picks it up.
                if !configuredTag.isEmpty, images.contains(where: { $0.id != container.imageID && $0.tags.contains(tagged) }) {
                    statuses[container.id] = .updateAvailable
                    continue
                }
                reference = name
            }
            let (name, tag) = ImageReference.split(reference)
            guard !tag.isEmpty, !name.hasPrefix("sha256"), let image = imagesByID[container.imageID] else {
                statuses[container.id] = .couldNotCheck
                continue
            }
            guard !image.digests.isEmpty else {
                statuses[container.id] = .builtLocally
                continue
            }
            toAsk["\(name):\(tag)", default: []].append(container)
        }
        let references = Array(toAsk.keys).sorted()
        let remote: [String: String] = await withTaskGroup(of: (String, String?).self) { group in
            var results: [String: String] = [:]
            var next = 0
            func add() {
                guard next < references.count else { return }
                let reference = references[next]
                next += 1
                group.addTask { (reference, try? await digest(reference)) }
            }
            for _ in 0..<4 { add() }
            for await (reference, value) in group {
                if let value { results[reference] = value }
                add()
            }
            return results
        }
        for (reference, users) in toAsk {
            for container in users {
                guard let latest = remote[reference], let image = imagesByID[container.imageID] else {
                    statuses[container.id] = .couldNotCheck
                    continue
                }
                statuses[container.id] = image.digests.contains(latest) ? .upToDate : .updateAvailable
            }
        }
        return statuses
    }
}

/// Where to see what changed in a newer image.
public enum UpdateLink {
    public static func url(image: String, labels: [String: String]) -> URL? {
        if let source = labels["org.opencontainers.image.source"]?.trimmingCharacters(in: .whitespaces),
           let url = URL(string: source.hasSuffix(".git") ? String(source.dropLast(4)) : source),
           let scheme = url.scheme, scheme == "https" || scheme == "http" {
            return url.host() == "github.com" ? url.appending(path: "releases") : url
        }
        let name = ImageReference.split(image).name
        guard !name.hasPrefix("sha256") else { return nil }
        var parts = name.split(separator: "/").map(String.init)
        guard !parts.isEmpty else { return nil }
        let first = parts[0]
        let hasRegistry = parts.count > 1 && (first.contains(".") || first.contains(":") || first == "localhost")
        if !hasRegistry || first == "docker.io" || first == "registry-1.docker.io" {
            if hasRegistry { parts.removeFirst() }
            if parts.count == 1 { parts.insert("_", at: 0) }
            if parts.first == "library" { parts[0] = "_" }
            return URL(string: "https://hub.docker.com/r/\(parts.joined(separator: "/"))/tags")
        }
        if first == "ghcr.io", parts.count >= 3 {
            return URL(string: "https://ghcr.io/\(parts.dropFirst().joined(separator: "/"))")
        }
        if first == "lscr.io", parts.count == 3, parts[1] == "linuxserver" {
            return URL(string: "https://github.com/linuxserver/docker-\(parts[2])/releases")
        }
        return nil
    }
}

/// Update results kept in memory for 15 minutes per environment, so the machine screen's
/// Updates tile can show a count without asking every registry each time. Observable, so
/// container rows and the tile pick up a new check without being rebuilt.
@MainActor
@Observable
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

    /// Whether the last fresh check found an update for this container.
    public func hasUpdate(server: UUID?, env: Int, container: String) -> Bool {
        guard let server else { return false }
        return results(server: server, env: env)?.statuses[container] == .updateAvailable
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
    /// Registry sign-ins for private images, read at each check so new ones apply at once.
    @ObservationIgnored private let credentials: @MainActor () -> [RegistryCredential]

    public init(server: UUID, env: Int, client: any PortainerServicing, cache: ImageUpdateCache = .shared,
                credentials: @escaping @MainActor () -> [RegistryCredential] = { [] }) {
        self.server = server
        self.env = env
        self.client = client
        self.cache = cache
        self.credentials = credentials
    }

    /// The name each id-listed container was created with, for `ImageUpdates.check`.
    private func configuredNames(_ containers: [DockerContainer]) async -> [String: String] {
        var names: [String: String] = [:]
        for container in containers where container.image.hasPrefix("sha256:") {
            if let details = try? await client.inspect(env: env, id: container.id) { names[container.id] = details.image }
        }
        return names
    }

    /// Uses the last results while they're fresh, unless `force`.
    public func check(force: Bool = false) async {
        let previous = state.value
        state = .loading(previous: previous)
        do throws(APIError) {
            let containers = try await client.containers(env: env)
            let configured = await configuredNames(containers)
            let statuses: [String: ImageUpdateStatus]
            if !force, let cached = cache.results(server: server, env: env),
               containers.allSatisfy({ cached.statuses[$0.id] != nil }) {
                statuses = cached.statuses
                checked = cached.date
            } else {
                let images = try await client.images(env: env)
                let client = client
                let env = env
                let credentials = credentials()
                statuses = await ImageUpdates.check(containers: containers, images: images, configured: configured) { reference async throws(APIError) in
                    try await client.registryDigest(env: env, reference: reference, auth: RegistryAuth.header(for: reference, credentials: credentials))
                }
                cache.store(statuses, server: server, env: env)
                checked = .now
            }
            state = .loaded(Self.rows(containers, statuses, configured: configured))
        } catch {
            state = error == .cancelled ? .restoring(previous) : .failed(error, previous: previous)
        }
    }

    /// Updates first, then the ones that couldn't be checked, then the rest; by name inside each.
    static func rows(_ containers: [DockerContainer], _ statuses: [String: ImageUpdateStatus], configured: [String: String] = [:]) -> [UpdateRow] {
        func rank(_ status: ImageUpdateStatus) -> Int {
            switch status {
            case .updateAvailable: 0
            case .couldNotCheck: 1
            case .builtLocally: 2
            case .upToDate: 3
            }
        }
        return containers
            .map { UpdateRow(container: $0, status: statuses[$0.id] ?? .couldNotCheck, link: UpdateLink.url(image: configured[$0.id] ?? $0.image, labels: $0.labels)) }
            .sorted { a, b in
                rank(a.status) != rank(b.status) ? rank(a.status) < rank(b.status)
                    : a.container.name.localizedCaseInsensitiveCompare(b.container.name) == .orderedAscending
            }
    }

    public var updateCount: Int { (state.value ?? []).filter { $0.status == .updateAvailable }.count }

    /// Recreates the container with the latest image, then checks everything again.
    public func recreate(_ row: UpdateRow) async throws(APIError) {
        do throws(APIError) {
            _ = try await client.recreate(env: env, id: row.container.id, pullImage: true)
        } catch {
            await check(force: true)
            throw error
        }
        await check(force: true)
    }
}
