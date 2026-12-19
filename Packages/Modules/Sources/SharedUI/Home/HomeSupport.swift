import Core
import Observation
import SwiftUI

extension EnvironmentValues {
    /// Switches the app's tab ("home", "library", "calendar", "activity", "settings"); set by the app.
    @Entry public var selectTab: @MainActor (String) -> Void = { _ in }
    /// Bumped when Home is tapped while shown, so it goes back to the top.
    @Entry public var homePopToRoot = 0
}

/// A card's title row: the title, and See All when the card has a full screen elsewhere.
struct HomeSectionHeader: View {
    let title: String
    var seeAll: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline)
            Spacer()
            if let seeAll {
                Button("See All", action: seeAll)
                    .buttonStyle(.borderless)
                    .font(.subheadline)
            }
        }
    }
}

/// Lets pull to refresh reload every card on Home at once.
@MainActor
final class HomeRefresher {
    private var actions: [String: @MainActor () async -> Void] = [:]

    func register(_ id: String, _ action: @escaping @MainActor () async -> Void) {
        actions[id] = action
    }

    func refreshAll() async {
        // Started together so one slow server doesn't hold up the other cards.
        let running = actions.values.map { action in Task { await action() } }
        for task in running { await task.value }
    }
}

/// The servers that didn't answer, from every card, shown once at the top of Home.
@MainActor
@Observable
final class HomeFailures {
    private var byCard: [String: [ServerFailure]] = [:]

    func report(_ card: String, _ failures: [ServerFailure]) {
        if byCard[card] != failures { byCard[card] = failures }
    }

    func report(_ card: String, sources failures: [SourceFailure]) {
        report(card, failures.map { ServerFailure(server: ServerTag(id: $0.instance.id, name: $0.instance.name), error: $0.error) })
    }

    /// Each server once, in the order the cards reported them.
    var all: [ServerFailure] {
        var seen = Set<UUID>()
        return byCard.keys.sorted().flatMap { byCard[$0] ?? [] }.filter { seen.insert($0.server.id).inserted }
    }
}

/// The drives the person turned off on the Storage card, saved as JSON.
struct HiddenDrives: RawRepresentable, Hashable {
    var ids: Set<String> = []

    init() {}

    init?(rawValue: String) {
        guard let saved = try? JSONDecoder().decode(Set<String>.self, from: Data(rawValue.utf8)) else { return nil }
        ids = saved
    }

    var rawValue: String {
        guard let data = try? JSONEncoder().encode(ids) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}
