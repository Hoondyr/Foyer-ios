import Core
import Observation
import SwiftUI

/// One card on Home. Built-in cards come from SharedUI; a module adds its own through
/// `ServiceModule.homeCards`. Slots place cards by default (low first) and leave room
/// between them: Now Playing 50, Upcoming 100, Downloading 200, Storage 300, Machines 400,
/// Warnings 500, Quick Links 600, Services 700.
public struct HomeCard: Identifiable {
    public let id: String
    /// For the Edit Home list.
    public let title: String
    public let systemImage: String
    public let slot: Int
    public let content: AnyView

    public init(id: String, title: String, systemImage: String, slot: Int, content: some View) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.slot = slot
        self.content = AnyView(content)
    }
}

/// Home's card order and hidden cards, saved in UserDefaults like the machine tile layout.
@MainActor
@Observable
public final class HomeLayoutStore {
    public static let shared = HomeLayoutStore()

    public private(set) var layout: TileLayout
    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        layout = defaults.data(forKey: HomeLayout.defaultsKey).flatMap { try? JSONDecoder().decode(TileLayout.self, from: $0) } ?? TileLayout()
    }

    public func update(_ change: (inout TileLayout) -> Void) {
        change(&layout)
        if let data = try? JSONEncoder().encode(layout) { defaults.set(data, forKey: HomeLayout.defaultsKey) }
    }

    /// The cards in the person's order, split into shown and hidden.
    public func arrange(_ cards: [HomeCard]) -> (shown: [HomeCard], hidden: [HomeCard]) {
        let byID = Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let result = HomeLayout.arrange(slots: cards.map { (id: $0.id, slot: $0.slot) }, layout: layout)
        return (result.shown.compactMap { byID[$0] }, result.hidden.compactMap { byID[$0] })
    }
}
