import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Checks whether a server answers at an address.
public protocol URLProber: Sendable {
    func answers(_ baseURL: URL) async -> Bool
}

/// Asks `<baseURL>/ping`, which Sonarr and Radarr answer without an API key.
/// Only a 2xx reply with the servers' `{"status": "OK"}` body counts, so a captive portal,
/// login redirect or router page that answers every path doesn't win.
public struct HTTPProber: URLProber {
    private let session: URLSession
    private let timeout: TimeInterval

    public init(session: URLSession = .shared, timeout: TimeInterval = 2) {
        self.session = session
        self.timeout = timeout
    }

    public func answers(_ baseURL: URL) async -> Bool {
        var request = URLRequest(url: baseURL.appending(path: "ping"), timeoutInterval: timeout)
        request.httpMethod = "GET"
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return false }
            struct Ping: Decodable { let status: String }
            guard let ping = try? JSONDecoder().decode(Ping.self, from: data) else { return false }
            return ping.status.lowercased() == "ok"
        } catch {
            return false
        }
    }
}
