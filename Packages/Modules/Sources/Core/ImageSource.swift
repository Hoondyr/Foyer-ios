import Foundation

/// An image URL plus any headers needed to fetch it (for example the API key).
public struct ImageSource: Hashable, Sendable {
    public let url: URL
    public let headers: [String: String]

    public init(url: URL, headers: [String: String] = [:]) {
        self.url = url
        self.headers = headers
    }
}
