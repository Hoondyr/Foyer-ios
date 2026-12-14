import Foundation
import Observation

public enum SessionState: Hashable, Sendable {
    case connecting, connected
    /// With the reason, when there is one.
    case disconnected(String?)
}

public struct SessionInfo: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let host: String
    public var state: SessionState
}

/// The open terminal sessions, for the floating button and the session list.
@MainActor
@Observable
public final class SessionList {
    public static let shared = SessionList()
    public private(set) var sessions: [SessionInfo] = []

    public init() {}

    public var count: Int { sessions.count }

    @discardableResult
    public func open(title: String, host: String, id: UUID = UUID()) -> UUID {
        return id // RED stub
        sessions.append(SessionInfo(id: id, title: title, host: host, state: .connecting))
        return id
    }

    public func setState(_ state: SessionState, for id: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].state = state
    }

    public func close(_ id: UUID) {
        sessions.removeAll { $0.id == id }
    }

    /// The app went to the background: iOS drops the connections, so none is shown as connected.
    public func markAllDisconnected() {
        return // RED stub
        for index in sessions.indices {
            if case .disconnected = sessions[index].state { continue }
            sessions[index].state = .disconnected(nil)
        }
    }
}
