import Core
import SSHCore
import SharedUI
import SwiftUI

/// A top-style process list (Servers S6b), read every 3 seconds over one quiet connection
/// while on screen. Long-press a row to Kill or Force Kill (asks first); another user's
/// process is killed with `sudo` in a terminal.
struct ProcessesScreen: View {
    let instance: ServiceInstance
    @Environment(AppEnvironment.self) private var environment
    @Environment(FeedbackCenter.self) private var feedback
    @AppStorage("ssh.processes.sort") private var sort: Processes.Sort = .cpu
    @State private var rows: [ProcessRow]?
    @State private var error: String?
    @State private var attempt = 0
    @State private var search = ""
    @State private var client: SSHCommandClient?
    @State private var killing: Kill?
    @State private var sudoKilling: Kill?
    @State private var terminal: String?

    /// A kill waiting for its answer. One per row, so the dialog hangs on that row.
    struct Kill: Identifiable {
        let row: ProcessRow
        var signal: KillSignal = .term
        var id: Int { row.pid }
    }

    var body: some View {
        content
            .navigationTitle("Processes")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Sort", systemImage: "line.3.horizontal.decrease.circle") {
                        Picker("Sort", selection: $sort) {
                            Label("CPU", systemImage: "cpu").tag(Processes.Sort.cpu)
                            Label("Memory", systemImage: "memorychip").tag(Processes.Sort.memory)
                        }
                    }
                }
            }
            .task(id: attempt) { await watch() }
            .navigationDestination(item: $terminal) { command in
                SSHScreens.commandTerminal(instance: instance, command: command)
            }
    }

    @ViewBuilder private var content: some View {
        if let error {
            ToolErrorView(title: "Couldn't Load Processes", message: error) {
                self.error = nil
                attempt += 1
            }
        } else if let rows {
            let shown = Processes.sorted(Processes.filtered(rows, search: search), by: sort)
            if shown.isEmpty {
                ContentUnavailableView.search(text: search)
            } else {
                List(shown) { row in
                    ProcessRowView(row: row)
                        .contextMenu {
                            Button("Kill", systemImage: "xmark.circle", role: .destructive) {
                                killing = Kill(row: row, signal: .term)
                            }
                            Button("Force Kill", systemImage: "bolt.circle", role: .destructive) {
                                killing = Kill(row: row, signal: .kill)
                            }
                        }
                        .confirmation(killing?.signal == .kill ? "Force Kill \(row.name)?" : "Kill \(row.name)?",
                                      for: Kill(row: row), pending: $killing) { pending in
                            Button(pending.signal == .kill ? "Force Kill" : "Kill", role: .destructive) {
                                Task { await kill(pending) }
                            }
                        } message: { pending in
                            Text("PID \(pending.row.pid), \(pending.row.user)")
                        }
                        .confirmation("Kill With Sudo?", for: Kill(row: row), pending: $sudoKilling) { pending in
                            Button("Kill With Sudo", role: .destructive) {
                                terminal = Processes.sudoKillCommand(pid: pending.row.pid, signal: pending.signal)
                            }
                        } message: { pending in
                            Text("\(pending.row.name) belongs to \(pending.row.user). Foyer opens a terminal to run sudo kill. Type your password there.")
                        }
                }
                .listStyle(.plain)
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Reads the list every 3 seconds until the screen goes away, then closes the connection.
    private func watch() async {
        let client = SSHCommandClient(instance: instance, address: environment.sshAddress(for: instance))
        self.client = client
        let clock = ContinuousClock()
        var previous: [ProcessRow] = []
        var last = clock.now
        while !Task.isCancelled {
            do {
                let output = try await client.run(Processes.command)
                let now = clock.now
                let parsed = Processes.parse(output)
                let elapsed = now - last
                let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                rows = previous.isEmpty ? parsed : Processes.withLiveCPU(previous: previous, current: parsed, elapsed: seconds)
                previous = parsed
                last = now
            } catch {
                if !Task.isCancelled {
                    self.error = SSHCommandClient.message(for: error, instance: instance)
                    rows = nil
                }
                break
            }
            try? await Task.sleep(for: .seconds(3))
        }
        await client.close()
    }

    private func kill(_ pending: Kill) async {
        guard let client else { return }
        let name = pending.row.name
        do {
            let output = try await client.run(Processes.killCommand(pid: pending.row.pid, signal: pending.signal))
            switch Processes.killOutcome(output) {
            case .done: feedback.succeed("Killed \(name)")
            case .gone: feedback.succeed("\(name) had already ended")
            case .notPermitted: sudoKilling = pending
            case let .failed(message): feedback.fail(message.isEmpty ? "Couldn't kill \(name)" : message)
            }
        } catch {
            feedback.fail(SSHCommandClient.message(for: error, instance: instance))
        }
    }
}

private struct ProcessRowView: View {
    let row: ProcessRow

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.command)
                    .font(.subheadline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(row.user) · PID \(row.pid)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("CPU \(row.cpuPercent, format: .number.precision(.fractionLength(1)))%")
                Text("RAM \(row.memoryPercent, format: .number.precision(.fractionLength(1)))%")
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
