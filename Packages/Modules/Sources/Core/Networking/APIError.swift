import Foundation

/// Every failure the networking layer can report, with a message fit to show the person.
public enum APIError: Error, Equatable, Sendable {
    case invalidURL(String)
    case missingAPIKey
    case unauthorized
    case notFound
    case server(status: Int, message: String?)
    case unreachable(String)
    case timedOut
    case decoding(String)
    case encoding(String)
    case cancelled

    public var userMessage: String {
        switch self {
        case .invalidURL: "That doesn't look like a valid server address"
        case .missingAPIKey: "No API key saved"
        case .unauthorized: "API key rejected"
        case .notFound: "Not found on the server"
        case let .server(status, message): message ?? "Server error (\(status))"
        case .unreachable: "Can't reach server"
        case .timedOut: "The server took too long to respond"
        case .decoding: "Unexpected response from the server"
        case .encoding: "Couldn't prepare the request"
        case .cancelled: "Cancelled"
        }
    }
}
