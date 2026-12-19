import Core
import SSHCore
import SharedUI
import SwiftUI

/// Journal lines from one source (Servers S6c2): a unit's Journal Logs, or System Logs. Level
/// with counts, time range, search, and Follow, which reads new lines every 3 seconds while on
/// screen and the app is active.
struct JournalScreen: View {
    let instance: ServiceInstance
    let source: JournalSource
    let title: String
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    @State private var entries: [JournalEntry]?
    @State private var unavailable = false
    @State private var error: String?
    @State private var attempt = 0
    @State private var level: JournalLevel = .all
    @State private var range: JournalRange = .recent
    @State private var following = false
    @State private var search = ""

    /// The most lines kept on screen while following.
    static let keep = 2000

    struct LoadKey: Hashable {
        let attempt: Int
        let range: JournalRange
        let source: JournalSource
    }

    struct FollowKey: Hashable {
        let following: Bool
        let active: Bool
        let load: LoadKey
    }

    var body: some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(following ? "Stop Following" : "Follow", systemImage: following ? "pause.circle" : "play.circle") {
                        following.toggle()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu("Filter", systemImage: level == .all && range == .recent
                         ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                        let counts = Journal.counts(entries ?? [])
                        Picker("Level", selection: $level) {
                            Text("All (\(entries?.count ?? 0))").tag(JournalLevel.all)
                            Text("Warnings and Up (\(counts.warnings))").tag(JournalLevel.warnings)
                            Text("Errors (\(counts.errors))").tag(JournalLevel.errors)
                        }
                        Picker("Time", selection: $range) {
                            ForEach(JournalRange.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                    }
                }
            }
            .task(id: LoadKey(attempt: attempt, range: range, source: source)) { await load() }
            .task(id: FollowKey(following: following, active: scenePhase == .active, load: LoadKey(attempt: attempt, range: range, source: source))) {
                guard following, scenePhase == .active else { return }
                await follow()
            }
    }

    @ViewBuilder private var content: some View {
        if let error {
            ToolErrorView(title: "Couldn't Load Logs", message: error) {
                self.error = nil
                attempt += 1
            }
        } else if unavailable {
            ContentUnavailableView("No Journal", systemImage: "list.bullet.rectangle",
                                   description: Text("\(instance.name) has no journalctl."))
        } else if let entries {
            let shown = Journal.filtered(entries, level: level, search: search)
            if shown.isEmpty {
                if !search.isEmpty {
                    ContentUnavailableView.search(text: search)
                } else {
                    ContentUnavailableView {
                        Label("No Lines", systemImage: "list.bullet.rectangle")
                    } description: {
                        Text(entries.isEmpty && !SSHScreens.isRoot(instance)
                             ? "You may only see your own logs. Add your user to the systemd-journal group to see all."
                             : "Nothing at this level in this time range.")
                    }
                }
            } else {
                ScrollViewReader { proxy in
                    List(shown) { entry in
                        JournalRow(entry: entry)
                            .id(entry.id)
                    }
                    .listStyle(.plain)
                    .onAppear { proxy.scrollTo(shown.last?.id, anchor: .bottom) }
                    .onChange(of: shown.last?.id) { _, last in
                        withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                    }
                }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var address: @Sendable @MainActor () -> URL { environment.sshAddress(for: instance) }

    private func load() async {
        let client = SSHCommandClient(instance: instance, address: address)
        do {
            let output = try await client.run(Journal.command(source: source, range: range, after: nil, asRoot: SSHScreens.isRoot(instance)),
                                              limit: .seconds(20))
            let read = Journal.parse(output)
            unavailable = read.unavailable
            entries = read.entries
            error = nil
        } catch {
            self.error = SSHCommandClient.message(for: error, instance: instance)
        }
        await client.close()
    }

    /// New lines after the last one, every 3 seconds, over one connection. A failed read tries
    /// again once, then stops following.
    private func follow() async {
        let client = SSHCommandClient(instance: instance, address: address)
        var failures = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let cursor = entries?.last?.cursor else { continue }
            do {
                let output = try await client.run(Journal.command(source: source, range: range, after: cursor, asRoot: SSHScreens.isRoot(instance)))
                let new = Journal.parse(output).entries.filter { $0.cursor != cursor }
                if !new.isEmpty, var current = entries {
                    current.append(contentsOf: new)
                    entries = Array(current.suffix(Self.keep))
                }
                failures = 0
            } catch {
                failures += 1
                if failures > 1 {
                    following = false
                    break
                }
            }
        }
        await client.close()
    }
}

private struct JournalRow: View {
    let entry: JournalEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(entry.date, format: .dateTime.month(.abbreviated).day().hour().minute().second())
                Text(entry.pid.map { "\(entry.identifier)[\($0)]" } ?? entry.identifier)
                    .lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Text(entry.message)
                .font(.footnote.monospaced())
                .foregroundStyle(entry.isError ? .red : entry.isWarning ? .orange : .primary)
                .lineLimit(6)
                .textSelection(.enabled)
        }
    }
}

/// The server's logs (Servers S6c2): System, SSH and Auth, or Kernel.
struct SystemLogsScreen: View {
    let instance: ServiceInstance
    @State private var source: JournalSource = .system

    var body: some View {
        JournalScreen(instance: instance, source: source, title: "System Logs")
            .safeAreaInset(edge: .top) {
                Picker("Source", selection: $source) {
                    ForEach(JournalSource.logs, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(.bar)
            }
    }
}
