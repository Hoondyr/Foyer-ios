import SSHCore
import SharedUI
import SwiftUI

/// Keeps terminal sessions through short trips to the background and reconnects the ones
/// that dropped when the app comes back. Draws nothing.
public struct TerminalLifecycle: View {
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: TerminalSessions.shared.enteredBackground()
                case .active: TerminalSessions.shared.becameActive()
                default: break
                }
            }
    }
}

/// The red count of open sessions on a Terminal tile; nothing when there are none.
public struct SessionCountBadge: View {
    let key: String

    public init(key: String) {
        self.key = key
    }

    public var body: some View {
        let count = TerminalSessions.shared.count(forKey: key)
        if count > 0 {
            Text("\(count)")
                .font(.caption2.bold())
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 20, minHeight: 20)
                .padding(.horizontal, count > 9 ? 4 : 0)
                .background(.red, in: Capsule())
                .accessibilityLabel("\(count) open")
        }
    }
}

struct SessionStateLabel: View {
    let state: SessionState
    let host: String

    var body: some View {
        Group {
            switch state {
            case .connecting:
                Label("Connecting · \(host)", systemImage: "ellipsis.circle")
            case .connected:
                Label("Connected · \(host)", systemImage: "checkmark.circle")
            case .disconnected:
                Label("Disconnected · \(host)", systemImage: "xmark.circle.fill")
                    .foregroundStyle(.red)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

/// Opens a place's terminal from a tile or shortcut: its last session, or a new one. The
/// Sessions menu switches between the place's sessions, opens another or closes this one.
public struct TerminalLauncher: View {
    let transport: any TerminalTransport
    @State private var session: TerminalSession?
    @State private var confirmClose = false
    @Environment(\.dismiss) private var dismiss
    private var sessions: TerminalSessions { .shared }

    public init(transport: any TerminalTransport) {
        self.transport = transport
    }

    private var mine: [TerminalSession] { sessions.sessions.filter { $0.key == transport.key } }

    public var body: some View {
        Group {
            if let session {
                TerminalScreen(session: session)
                    .toolbar {
                        ToolbarItem(placement: .secondaryAction) { menu(current: session) }
                    }
            } else {
                ProgressView()
            }
        }
        .onAppear {
            if session == nil || !sessions.sessions.contains(where: { $0 === session }) {
                session = sessions.reopen(transport)
            }
        }
    }

    private func menu(current: TerminalSession) -> some View {
        Menu("Sessions", systemImage: "rectangle.stack") {
            let mine = mine
            if mine.count > 1 {
                Section("Sessions") {
                    ForEach(Array(mine.enumerated()), id: \.element.id) { index, other in
                        Button {
                            session = other
                        } label: {
                            if other === current {
                                Label("Session \(index + 1)", systemImage: "checkmark")
                            } else {
                                Text("Session \(index + 1)")
                            }
                        }
                    }
                }
            }
            Button("New Session", systemImage: "plus") { session = sessions.open(transport) }
            Button("Close Session", systemImage: "xmark.circle", role: .destructive) { confirmClose = true }
        }
        .confirmationDialog("Close this session?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Close Session", role: .destructive) { close(current) }
        }
    }

    private func close(_ current: TerminalSession) {
        sessions.close(current)
        if let next = mine.last {
            session = next
        } else {
            dismiss()
        }
    }
}
