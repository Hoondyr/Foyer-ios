import Core
import Foundation

public enum CoverImages {
    /// Prefers the server's own cached copy (needs the API key header), falling back to
    /// the public remote URL. The key is only ever sent to the server's own host.
    public static func source(_ images: [MediaImage], type: CoverType, connection: Connection, version: APIVersion = .v3) -> ImageSource? {
        guard let image = images.first(where: { $0.coverType == type }) else { return nil }
        if let path = image.url.map({ apiPath($0, version: version) }), !path.isEmpty, let url = resolve(path, against: connection.baseURL) {
            let headers = sameServer(url, connection.baseURL) ? ["X-Api-Key": connection.apiKey] : [:]
            return ImageSource(url: url, headers: headers)
        }
        if let remote = image.remoteUrl {
            return ImageSource(url: remote)
        }
        return nil
    }

    /// The server's own cover path ("/MediaCover/12/poster.jpg", maybe after a URL base) needs a
    /// login when the server doesn't count the phone as local, for example over a VPN. The same
    /// file under the API ("api/v3/mediacover/12/poster.jpg") accepts the API key instead.
    static func apiPath(_ path: String, version: APIVersion = .v3) -> String {
        guard URL(string: path)?.scheme == nil, let range = path.range(of: "MediaCover/", options: .caseInsensitive) else { return path }
        let rest = path[range.upperBound...]
        guard version == .v1 else { return "\(version.prefix)/mediacover/" + rest }
        // Lidarr: album covers sit under "Albums/{id}", artist covers directly under "{id}".
        if rest.lowercased().hasPrefix("albums/") { return "api/v1/mediacover/album/" + rest.dropFirst("albums/".count) }
        return "api/v1/mediacover/artist/" + rest
    }

    /// Server paths may or may not already include the URL base (`/sonarr/MediaCover/...`).
    static func resolve(_ path: String, against base: URL) -> URL? {
        if let absolute = URL(string: path), absolute.scheme != nil { return absolute }
        var basePath = base.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        if path.hasPrefix("/"), basePath.isEmpty || path.hasPrefix(basePath + "/") {
            guard var origin = URLComponents(url: base, resolvingAgainstBaseURL: true) else { return nil }
            origin.path = ""
            origin.query = nil
            origin.fragment = nil
            guard let root = origin.url else { return nil }
            return URL(string: path, relativeTo: root)?.absoluteURL
        }
        let relative = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let directory = base.absoluteString.hasSuffix("/") ? base : base.appendingPathComponent("")
        return URL(string: relative, relativeTo: directory)?.absoluteURL
    }

    static func sameServer(_ url: URL, _ base: URL) -> Bool {
        url.scheme?.lowercased() == base.scheme?.lowercased()
            && url.host?.lowercased() == base.host?.lowercased()
            && url.port == base.port
    }
}
