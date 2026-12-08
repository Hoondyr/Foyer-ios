import Core

/// The modules the app was built with, in registration order.
@MainActor
public final class ServiceRegistry {
    private let modules: [any ServiceModule]

    public init(modules: [any ServiceModule]) {
        self.modules = modules
    }

    public var kinds: [ServiceKind] { modules.map(\.kind) }

    public func module(for kindID: String) -> (any ServiceModule)? {
        modules.first { $0.kind.id == kindID }
    }
}
