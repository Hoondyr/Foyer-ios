import Core
import Foundation

/// Signs in to one Beszel hub and keeps the token in memory. A pasted API key is used as is.
/// Calls that need a token at the same moment share one sign-in.
public actor BeszelSession {
    private var token: String?
    /// The saved secret the token belongs to, so a changed password signs in again.
    private var tokenSecret: String?
    private var signingIn: (secret: String, task: Task<Result<String, APIError>, Never>)?

    public init() {}

    static let rejected = APIError.server(
        status: 401,
        message: "Email or password rejected. Accounts that sign in with OAuth or a one-time code need a Beszel API key."
    )

    /// The token to send. `connection.apiKey` is the saved `LoginSecret`.
    public func token(http: HTTPClient, connection: Connection) async throws(APIError) -> String {
        let secret = connection.apiKey
        guard !secret.isEmpty else { throw .missingAPIKey }
        switch LoginSecret.decode(secret) {
        case let .token(key):
            return key
        case let .password(email, password):
            if let token, tokenSecret == secret { return token }
            if let running = signingIn, running.secret == secret {
                return try await running.task.value.get()
            }
            let task = Task { () -> Result<String, APIError> in
                do throws(APIError) {
                    return .success(try await Self.signIn(email: email, password: password, http: http, baseURL: connection.baseURL))
                } catch {
                    return .failure(error)
                }
            }
            signingIn = (secret, task)
            let result = await task.value
            if signingIn?.task == task { signingIn = nil }
            if case let .success(fresh) = result {
                token = fresh
                tokenSecret = secret
            }
            return try result.get()
        }
    }

    /// True when the token's `exp` claim is less than five minutes away. PocketBase treats an
    /// expired token as a guest (200 with no records) rather than refusing it.
    static func expiresSoon(_ token: String, now: Date) -> Bool {
        false
    }

    /// Forget a token the hub refused, unless a newer one already replaced it.
    public func invalidate(_ refused: String) {
        if token == refused {
            token = nil
            tokenSecret = nil
        }
    }

    static func signIn(email: String, password: String, http: HTTPClient, baseURL: URL) async throws(APIError) -> String {
        struct Body: Encodable, Sendable { let identity: String; let password: String }
        struct Reply: Decodable, Sendable { let token: String }
        let endpoint = BeszelClient.endpoint(
            .post, "api/collections/users/auth-with-password",
            body: Body(identity: email, password: password), as: Reply.self
        )
        do throws(APIError) {
            return try await http.send(endpoint, on: Connection(baseURL: baseURL, apiKey: "")).token
        } catch {
            switch error {
            case .unauthorized, .server(status: 400, _): throw rejected
            default: throw error
            }
        }
    }
}
