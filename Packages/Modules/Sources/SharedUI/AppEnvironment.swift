import Core
import Foundation
import Observation

/// Shared app state, injected with `.environment(_:)`.
@MainActor
@Observable
public final class AppEnvironment {
    public let registry: ServiceRegistry
    public let instances: InstanceStore
    public let context: ServiceContext

    public init(registry: ServiceRegistry, instances: InstanceStore, context: ServiceContext) {
        self.registry = registry
        self.instances = instances
        self.context = context
    }

    /// The production setup: Keychain for API keys, standard defaults, one URL per instance.
    public static func live(modules: [any ServiceModule]) -> AppEnvironment {
        let secrets = KeychainStore()
        return AppEnvironment(
            registry: ServiceRegistry(modules: modules),
            instances: InstanceStore(defaults: .standard, secrets: secrets),
            context: ServiceContext(http: HTTPClient(), connections: StaticConnectionProvider(secrets: secrets))
        )
    }

    /// Enabled instances of every registered kind, in registration order.
    public func enabledInstances() -> [ServiceInstance] {
        registry.kinds.flatMap { kind in instances.instances(ofKind: kind.id).filter(\.isEnabled) }
    }

    public func libraryTabs() -> [LibraryTab] {
        registry.kinds.compactMap { kind in
            let enabled = instances.instances(ofKind: kind.id).filter(\.isEnabled)
            guard !enabled.isEmpty else { return nil }
            return registry.module(for: kind.id)?.libraryTab(for: enabled, context: context)
        }
    }
}
