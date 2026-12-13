import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Finds a site's icon the way a browser's speed dial does, straight from the site.
public enum SiteIcons {
    public static func candidates(html: String, page: URL) -> [URL] { [] }
    public static func title(html: String) -> String? { nil }
}

public struct SiteIconResult: Sendable, Equatable {
    public let image: Data?
    public let title: String?
    public init(image: Data?, title: String?) {
        self.image = image
        self.title = title
    }
}

public struct SiteIconFetcher: Sendable {
    private let session: URLSession
    private let timeout: TimeInterval
    public init(session: URLSession = .shared, timeout: TimeInterval = 8) {
        self.session = session
        self.timeout = timeout
    }
    public func fetch(_ page: URL) async -> SiteIconResult { SiteIconResult(image: nil, title: nil) }
}
