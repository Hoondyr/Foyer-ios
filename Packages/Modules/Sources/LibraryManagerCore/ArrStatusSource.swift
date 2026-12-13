import Core
import Foundation

/// Version, update and health for Sonarr, Radarr (v3) and Lidarr (v1).
public struct ArrStatusSource: ServiceStatusSource {
    let http: HTTPClient
    let instance: ServiceInstance
    let connections: any ConnectionProvider
    let version: APIVersion

    public init(http: HTTPClient, instance: ServiceInstance, connections: any ConnectionProvider, version: APIVersion) {
        self.http = http
        self.instance = instance
        self.connections = connections
        self.version = version
    }

    public func versionInfo() async throws(APIError) -> ServerVersionInfo { ServerVersionInfo(version: nil, update: nil) }
    public func healthWarnings() async throws(APIError) -> [HealthEntry] { [] }
}
