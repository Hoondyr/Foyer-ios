import Core
import SwiftUI

/// A square on the machine screen that opens one of the machine's screens (Charts,
/// Containers, Stacks, and later Images, Updates, Terminal and the rest).
public struct MachineTile: Identifiable {
    /// Where a tile sits: the same kinds of tile land in the same place on every machine.
    public enum Order: Int, Comparable, Sendable {
        case charts = 0, containers = 10, stacks = 20, images = 30, updates = 40
        case terminal = 50, tools = 60, snippets = 70, media = 80, other = 90

        public static func < (a: Order, b: Order) -> Bool { a.rawValue < b.rawValue }
    }

    public let id: String
    public let title: String
    public let systemImage: String
    /// A count or short value under the title.
    public let badge: String?
    /// Shown in red with an X, such as a failed container.
    public let troubled: Bool
    public let order: Order
    public let destination: AnyView

    public init(id: String, title: String, systemImage: String, badge: String? = nil, troubled: Bool = false,
                order: Order, destination: AnyView) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.badge = badge
        self.troubled = troubled
        self.order = order
        self.destination = destination
    }

    public static func arranged(_ tiles: [MachineTile]) -> [MachineTile] {
        tiles.sorted { a, b in
            a.order != b.order ? a.order < b.order : a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
    }
}

/// What the Servers tab puts under a machine screen's tiles when there is only one machine:
/// Overview's sections, and how to reload them with the rest on pull to refresh.
public struct MachineFooter {
    public let content: AnyView
    public let refresh: @MainActor () async -> Void

    public init(content: AnyView, refresh: @escaping @MainActor () async -> Void) {
        self.content = content
        self.refresh = refresh
    }
}

extension EnvironmentValues {
    @Entry public var machineFooter: MachineFooter?
}
