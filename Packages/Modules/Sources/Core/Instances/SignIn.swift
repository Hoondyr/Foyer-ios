import Foundation

/// How a kind's servers sign in. The server form shows the matching fields.
public enum SignIn: Sendable, Hashable {
    /// An API key, sent by the service's client (the arr kinds, Bazarr, Portainer).
    case apiKey
    /// Email and password, or a pasted API key instead (Beszel).
    case emailPassword
}

/// What an `.emailPassword` server keeps in the Keychain under its id: a login, or a pasted
/// token. Saved as JSON for a login; a token is saved as itself, like an API key.
public enum LoginSecret: Codable, Sendable, Hashable {
    case password(email: String, password: String)
    case token(String)

    private struct Login: Codable { let email: String; let password: String }

    public func encoded() -> String {
        ""
    }

    public static func decode(_ secret: String) -> LoginSecret {
        .token(secret)
    }
}
