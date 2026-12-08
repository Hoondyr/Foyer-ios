import Foundation

/// The state of something loaded from a server. Loading and failure keep the previous
/// value so screens can keep showing it while refreshing or after a failed refresh.
public enum Loadable<Value: Sendable>: Sendable {
    case idle
    case loading(previous: Value?)
    case loaded(Value)
    case failed(APIError, previous: Value?)

    public var value: Value? {
        switch self {
        case .idle: nil
        case let .loading(previous): previous
        case let .loaded(value): value
        case let .failed(_, previous): previous
        }
    }
}
