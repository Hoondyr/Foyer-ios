import Core
import Foundation

/// Endpoints that are identical on Sonarr and Radarr.
public enum ManagerAPI {
    public static func systemStatus() -> Endpoint<SystemStatus> { .json(.get, "api/v3/system/status") }
    public static func qualityProfiles() -> Endpoint<[QualityProfile]> { .json(.get, "api/v3/qualityprofile") }
    public static func rootFolders() -> Endpoint<[RootFolder]> { .json(.get, "api/v3/rootfolder") }

    /// POST api/v3/command with a body such as `{"name": "SeriesSearch", "seriesId": 1}`.
    public static func command(_ body: JSONValue) -> Endpoint<JSONValue> { .raw(.post, "api/v3/command", body: body) }

    public static func deleteQueueItem(id: Int, blocklist: Bool) -> Endpoint<EmptyResponse> {
        .empty(.delete, "api/v3/queue/\(id)", query: [
            URLQueryItem(name: "removeFromClient", value: "true"),
            URLQueryItem(name: "blocklist", value: blocklist ? "true" : "false"),
        ])
    }

    /// GET api/v3/release: asks the server to search every indexer now, so it can take a while.
    public static func releases(_ query: [URLQueryItem]) -> Endpoint<[Release]> {
        var endpoint = Endpoint<[Release]>.json(.get, "api/v3/release", query: query)
        endpoint.timeout = 120
        return endpoint
    }

    /// POST api/v3/release sends a release from the server's search cache to the download client.
    public static func grab(_ release: Release) -> Endpoint<JSONValue> {
        .raw(.post, "api/v3/release", body: JSONValue.object([
            "guid": .string(release.guid), "indexerId": .number(Double(release.indexerId)),
        ]))
    }

    public static func commandStatus(id: Int) -> Endpoint<CommandStatus> { .json(.get, "api/v3/command/\(id)") }

    /// The id in a command POST reply, if the server sent one.
    public static func commandID(from reply: JSONValue) -> Int? {
        if case let .number(value)? = reply["id"] { return Int(exactly: value) }
        return nil
    }

    public static func get(_ path: String) -> Endpoint<JSONValue> { .raw(.get, path) }
    public static func put(_ path: String, _ body: JSONValue) -> Endpoint<JSONValue> { .raw(.put, path, body: body) }
}

extension HTTPClient {
    /// Fetches a resource as raw JSON, applies `change`, and PUTs the whole thing back,
    /// so fields the app does not model are sent back untouched.
    public func patch(_ path: String, on connection: Connection, _ change: (inout JSONValue) -> Void) async throws(APIError) {
        var resource = try await send(ManagerAPI.get(path), on: connection)
        change(&resource)
        _ = try await send(ManagerAPI.put(path, resource), on: connection)
    }
}
