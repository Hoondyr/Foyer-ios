import Core
import PortainerCore
import SharedUI
import SwiftUI

/// Which containers have a newer image on their registry, with a link to see what changed
/// and Recreate with Latest Image.
struct UpdatesScreen: View {
    @Environment(FeedbackCenter.self) private var feedback
    @Environment(\.openURL) private var openURL
    @State private var model: UpdatesModel
    @State private var recreating: UpdateRow?

    init(server: UUID, env: Int, client: any PortainerServicing) {
        _model = State(initialValue: UpdatesModel(server: server, env: env, client: client))
    }

    var body: some View {
        LoadableView(model.state, isEmpty: { $0.isEmpty }, emptyTitle: "No Containers", emptySystemImage: "shippingbox") {
            await model.check(force: true)
        } content: { rows in
            List {
                Section {
                    ForEach(rows) { row in
                        UpdateRowView(row: row) {
                            if let link = row.link { openURL(link) }
                        } recreate: {
                            recreating = row
                        }
                    }
                } header: {
                    Text(model.updateCount == 0 ? "All up to date" : model.updateCount == 1 ? "1 update" : "\(model.updateCount) updates")
                } footer: {
                    if let checked = model.checked {
                        Text("Checked \(checked.formatted(.relative(presentation: .named))). Compares each image's tag on its registry with the image on this machine.")
                    }
                }
            }
        }
        .navigationTitle("Updates")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Check Again", systemImage: "arrow.clockwise") {
                    Task { await model.check(force: true) }
                }
                .disabled({ if case .loading = model.state { true } else { false } }())
            }
        }
        .confirmationDialog(
            "Recreate \(recreating?.container.name ?? "container") with the latest image?",
            isPresented: Binding(get: { recreating != nil }, set: { if !$0 { recreating = nil } }),
            titleVisibility: .visible, presenting: recreating
        ) { row in
            Button("Recreate with Latest Image") {
                Task {
                    await feedback.run("Updating \(row.container.name)", success: "Updated \(row.container.name)") { () async throws(APIError) in
                        try await model.recreate(row)
                    }
                }
            }
        } message: { row in
            Text("Pulls \(row.container.image) and recreates the container with the same settings. It stops for a moment while that happens.")
        }
        .task { await model.check() }
        .refreshable { await model.check(force: true) }
    }
}

/// A container, its image and update status; updates get See What's New and Recreate.
struct UpdateRowView: View {
    let row: UpdateRow
    let seeWhatsNew: () -> Void
    let recreate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.container.name)
                    Text(row.container.image)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                UpdateStatusLabel(status: row.status)
            }
            if row.status == .updateAvailable {
                HStack(spacing: 10) {
                    if row.link != nil {
                        Button("See What's New", systemImage: "safari", action: seeWhatsNew)
                    }
                    Button("Recreate with Latest Image", systemImage: "arrow.triangle.2.circlepath", action: recreate)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.footnote)
            }
        }
        .padding(.vertical, 2)
    }
}

/// The status as a short label; anything that went wrong shows an X.
struct UpdateStatusLabel: View {
    let status: ImageUpdateStatus

    var body: some View {
        Label(title, systemImage: image)
            .font(.caption)
            .foregroundStyle(tint)
            .labelStyle(.titleAndIcon)
    }

    private var title: String {
        switch status {
        case .updateAvailable: "Update"
        case .upToDate: "Up to date"
        case .builtLocally: "Built locally"
        case .couldNotCheck: "Couldn't check"
        }
    }

    private var image: String {
        switch status {
        case .updateAvailable: "arrow.up.circle.fill"
        case .upToDate: "checkmark.circle"
        case .builtLocally: "hammer"
        case .couldNotCheck: "xmark.circle"
        }
    }

    private var tint: Color {
        switch status {
        case .updateAvailable: .blue
        case .couldNotCheck: .red
        case .upToDate, .builtLocally: .secondary
        }
    }
}
