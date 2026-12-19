import Core
import SwiftUI

/// The modules the app was built with, in registration order.
@MainActor
public final class ServiceRegistry {
    private let modules: [any ServiceModule]

    public init(modules: [any ServiceModule]) {
        self.modules = modules
    }

    public var kinds: [ServiceKind] { modules.map(\.kind) }

    /// Every module's Settings rows (SSH Keys), in registration order.
    public var settingsLinks: [SettingsLink] { modules.flatMap { $0.settingsLinks() } }

    /// Every module's app-wide overlay (the terminal sessions button).
    public var appOverlays: [AnyView] { modules.compactMap { $0.appOverlay() } }

    /// Every module's Home cards, each module given its own kind's servers; modules with none are skipped.
    public func homeCards(instances: [ServiceInstance], context: ServiceContext) -> [HomeCard] {
        modules.flatMap { module -> [HomeCard] in
            let mine = instances.filter { $0.kindID == module.kind.id }
            return mine.isEmpty ? [] : module.homeCards(for: mine, context: context)
        }
    }

    public func module(for kindID: String) -> (any ServiceModule)? {
        modules.first { $0.kind.id == kindID }
    }
}
