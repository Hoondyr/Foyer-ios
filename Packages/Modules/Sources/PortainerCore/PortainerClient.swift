import Core
import Foundation

/// Every Portainer call the screens need. Models depend on this, so tests can fake it.
public protocol PortainerServicing: Sendable {
    /// Docker standalone environments (Docker API and agent).
    func environments() async throws(APIError) -> [PortainerEnvironment]
    /// The Docker host's own name (`docker info`), for matching with Beszel.
    func dockerInfoName(env: Int) async throws(APIError) -> String?
    func containers(env: Int) async throws(APIError) -> [DockerContainer]
    func inspect(env: Int, id: String) async throws(APIError) -> ContainerDetails
    func perform(_ action: ContainerAction, env: Int, id: String) async throws(APIError)
    /// Recreates the container and returns the new container's id.
    func recreate(env: Int, id: String, pullImage: Bool) async throws(APIError) -> String
    func rename(env: Int, id: String, to name: String) async throws(APIError)
    func remove(env: Int, id: String, volumes: Bool) async throws(APIError)
    /// Log lines with Docker's timestamps; `since` is a timestamp from an earlier line.
    func logs(env: Int, id: String, tail: LogTail, since: String?) async throws(APIError) -> [LogLine]
    func stats(env: Int, id: String) async throws(APIError) -> StatsSample
    /// Portainer's version, for Test Connection.
    func version() async throws(APIError) -> String
}

/// Talks to Portainer with an access token (`X-API-Key`), and to Docker through Portainer's
/// `api/endpoints/{id}/docker/…` pass-through.
public struct PortainerClient: PortainerServicing {
    let http: HTTPClient
    let connection: Connection

    public init(http: HTTPClient, connection: Connection) {
        self.http = http
        self.connection = connection
    }

    public func environments() async throws(APIError) -> [PortainerEnvironment] { throw .notFound }
    public func dockerInfoName(env: Int) async throws(APIError) -> String? { throw .notFound }
    public func containers(env: Int) async throws(APIError) -> [DockerContainer] { throw .notFound }
    public func inspect(env: Int, id: String) async throws(APIError) -> ContainerDetails { throw .notFound }
    public func perform(_ action: ContainerAction, env: Int, id: String) async throws(APIError) { throw .notFound }
    public func recreate(env: Int, id: String, pullImage: Bool) async throws(APIError) -> String { throw .notFound }
    public func rename(env: Int, id: String, to name: String) async throws(APIError) { throw .notFound }
    public func remove(env: Int, id: String, volumes: Bool) async throws(APIError) { throw .notFound }
    public func logs(env: Int, id: String, tail: LogTail, since: String?) async throws(APIError) -> [LogLine] { throw .notFound }
    public func stats(env: Int, id: String) async throws(APIError) -> StatsSample { throw .notFound }
    public func version() async throws(APIError) -> String { throw .notFound }
}
