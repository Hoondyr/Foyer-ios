import Core
import LibraryManagerCore
import SwiftUI
import UIKit

/// One release with every field the server reports, laid out for a phone.
struct ReleaseCard: View {
    let release: Release
    let bitrateMbps: Double?
    let grabState: GrabTracker.State
    let grab: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                statusBadge
                Spacer()
                Text(release.qualityName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(release.title)
                .font(.callout.weight(.medium))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if !release.rejections.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(release.rejections, id: \.self) { reason in
                        Label(reason, systemImage: "xmark.octagon")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    field("Score", "number.square", score).gridCellColumns(2)
                }
                GridRow {
                    field("Size", "internaldrive", release.size.formatted(.byteCount(style: .file)))
                    field("Bitrate", "speedometer", bitrateMbps.map { "≈ \($0.formatted(.number.precision(.fractionLength(1)))) Mbps" } ?? "—")
                }
                GridRow {
                    field("Languages", "globe", release.languages.isEmpty ? "—" : release.languages.joined(separator: ", "))
                        .gridCellColumns(2)
                }
                if release.protocol == .torrent {
                    GridRow {
                        field("Seeders", "arrow.up.circle", release.seeders.map(String.init) ?? "—")
                        field("Leechers", "arrow.down.circle", release.leechers.map(String.init) ?? "—")
                    }
                }
                GridRow {
                    field("Indexer", "server.rack", release.indexer).gridCellColumns(2)
                }
                GridRow {
                    field("Source", "arrow.up.arrow.down", release.protocol.title)
                    field("Age", "clock", age)
                }
            }

            HStack(spacing: 10) {
                Button(action: grab) {
                    Group {
                        switch grabState {
                        case .idle: Label("Download", systemImage: "arrow.down.circle.fill")
                        case .inFlight: ProgressView()
                        case .sent: Label("Sent", systemImage: "checkmark")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(release.rejected ? .orange : .accentColor)
                .controlSize(.large)
                .disabled(grabState != .idle)

                if let infoUrl = release.infoUrl {
                    Link(destination: infoUrl) {
                        Image(systemName: "safari")
                            .accessibilityLabel("Open Indexer Page")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        }
        .padding(.vertical, 6)
        .buttonStyle(.borderless)
        .swipeActions(edge: .trailing) {
            if grabState == .idle {
                Button("Download", systemImage: "arrow.down.circle", action: grab).tint(.accentColor)
            }
        }
        .contextMenu {
            if grabState == .idle {
                Button("Download", systemImage: "arrow.down.circle", action: grab)
            }
            if let infoUrl = release.infoUrl {
                Link(destination: infoUrl) { Label("Open Indexer Page", systemImage: "safari") }
            }
            Button("Copy Title", systemImage: "doc.on.doc") { UIPasteboard.general.string = release.title }
        }
    }

    private var statusBadge: some View {
        Label(release.rejected ? "Rejected" : "Approved",
              systemImage: release.rejected ? "xmark.circle.fill" : "checkmark.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(release.rejected ? Color.red : Color.green)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background((release.rejected ? Color.red : Color.green).opacity(0.12), in: Capsule())
    }

    private var score: String {
        let signed = release.customFormatScore > 0 ? "+\(release.customFormatScore)" : "\(release.customFormatScore)"
        return release.customFormats.isEmpty ? signed : "\(signed) · \(release.customFormats.joined(separator: ", "))"
    }

    private var age: String {
        if let date = release.publishDate { return date.formatted(.relative(presentation: .named)) }
        let hours = release.ageHours
        if hours < 1 { return "Just now" }
        if hours < 48 { return "\(Int(hours)) hours ago" }
        return "\(Int(hours / 24)) days ago"
    }

    private func field(_ label: String, _ symbol: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption2).foregroundStyle(.secondary)
                Text(value).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
