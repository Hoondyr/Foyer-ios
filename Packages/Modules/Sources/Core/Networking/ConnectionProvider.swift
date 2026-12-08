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
        let key: String?
        do {
            key = try secrets.secret(for: instance.id.uuidString)
        } catch {
            throw .missingAPIKey
        }
        guard let key, !key.isEmpty else { throw .missingAPIKey }
        return Connection(baseURL: instance.baseURL, apiKey: key)
    }
}
