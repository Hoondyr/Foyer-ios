import Core
import LibraryManagerCore
import SharedUI
import SwiftUI

/// Ticked servers that didn't answer while the others did: "Couldn't reach X: …", with an X
/// like every other failure.
public struct ServerFailuresBanner: View {
    let failures: [ServerFailure]

    public init(failures: [ServerFailure]) {
        self.failures = failures
    }

    public var body: some View {
        if !failures.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(failures, id: \.server.id) { failure in
                    Label("Couldn't reach \(failure.server.name): \(failure.error.userMessage)", systemImage: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension FeedbackCenter {
    /// Shows what a mass change did: "Updated 12 series", or which server failed and why.
    public func report(_ outcome: BulkOutcome, verb: String, singular: String, plural: String) {
        let failures = outcome.failures.filter { $0.error != .cancelled }
        if outcome.failures.isEmpty {
            succeed(outcome.message(verb: verb, singular: singular, plural: plural))
        } else if !failures.isEmpty {
            fail(BulkOutcome(succeeded: outcome.succeeded, failures: failures).message(verb: verb, singular: singular, plural: plural))
        }
    }
}

/// The server an item is on, under its title when several servers are ticked.
public struct ServerNameLabel: View {
    let name: String

    public init(name: String) {
        self.name = name
    }

    public var body: some View {
        Label(name, systemImage: "server.rack")
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
    }
}

/// Mass edits that only make sense on one server (profiles, folders and tags differ between
/// servers). With picks on several servers they're disabled and the section says why.
public struct BulkServerSection<Content: View>: View {
    let isOneServer: Bool
    let content: Content

    public init(isOneServer: Bool, @ViewBuilder content: () -> Content) {
        self.isOneServer = isOneServer
        self.content = content()
    }

    public var body: some View {
        if isOneServer {
            content
        } else {
            Section("Pick items from one server to change profile, folder or tags") {
                content.disabled(true)
            }
        }
    }
}
