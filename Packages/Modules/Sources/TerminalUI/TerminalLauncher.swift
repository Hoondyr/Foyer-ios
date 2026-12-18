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

/// Close Sessions for a Terminal tile's long-press menu; nothing when none are open.
/// No extra question: the person asked for a quick way, and the long press is the deliberate step.
public struct SessionMenuItems: View {
    let key: String

    public init(key: String) {
        self.key = key
    }

    public var body: some View {
        let count = TerminalSessions.shared.count(forKey: key)
        if count > 0 {
            Button(count == 1 ? "Close Session" : "Close \(count) Sessions", systemImage: "xmark.circle", role: .destructive) {
                TerminalSessions.shared.closeAll(forKey: key)
            }
        }
    }
}

/// The red count of open sessions on a Terminal tile; nothing when there are none.
public struct SessionCountBadge: View {
    let key: String
    /// Sessions counted elsewhere (tmux sessions running on the server).
    let extra: Int

    public init(key: String, extra: Int = 0) {
        self.key = key
        self.extra = extra
    }

    public var body: some View {
        let count = TerminalSessions.shared.count(forKey: key) + extra
        if count > 0 {
            Text("\(count)")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 20, minHeight: 20)
                .padding(.horizontal, count > 9 ? 4 : 0)
                .background(.red, in: Capsule())
                .accessibilityLabel("\(count) open")
        }
    }
}

/// Opens a place's terminal from a tile or shortcut: its last session, or a new one.
/// Back closes the session (the person, 2026-12-14). The More menu (the person, 2026-12-18)
/// has the session switcher, New Session, Text Size and Leave Without Closing, which goes back
/// and keeps the session open for the Terminal tile's count.
///
/// The bar, title and black background are there from the first frame; the terminal itself is
/// made just after the push animation, so the screen slides in smoothly (the person: opening
/// SSH stuttered more than other screens).
public struct TerminalLauncher: View {
    let transport: any TerminalTransport
    /// Always a new session (a temporary terminal that runs a command), never the last one.
    let fresh: Bool
    @State private var session: TerminalSession?
    @State private var askingToClose = false
    @State private var related: [TerminalChoice] = []
    @State private var askingRemoteClose = false
    @Environment(FeedbackCenter.self) private var feedback
    @Environment(\.dismiss) private var dismiss
    private var sessions: TerminalSessions { .shared }

    static let textSizes: [CGFloat] = [8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 22, 24]

    public init(transport: any TerminalTransport, fresh: Bool = false) {
        self.transport = transport
        self.fresh = fresh
    }

    private var mine: [TerminalSession] { sessions.sessions.filter { $0.key == transport.key } }

    public var body: some View {
        Group {
            if let session {
                TerminalScreen(session: session)
            } else {
                Color.black
                    .ignoresSafeArea()
                    .navigationTitle(transport.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.hidden, for: .tabBar)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back", systemImage: "chevron.backward") {
                    // A terminal running a command (Upgrade All) asks first, so Back doesn't stop
                    // it halfway (the person, 2026-12-18).
                    if let session, session.transport.asksBeforeClosing, session.isConnected {
                        askingToClose = true
                        return
                    }
                    if let session { sessions.close(session) }
                    dismiss()
                }
                .accessibilityHint("Closes the session")
                .confirmationDialog("Close This Terminal?", isPresented: $askingToClose, titleVisibility: .visible) {
                    Button("Close Terminal", role: .destructive) {
                        if let session { sessions.close(session) }
                        dismiss()
                    }
                    Button("Leave Without Closing") { dismiss() }
                } message: {
                    Text("Closing stops whatever is still running in it.")
                }
            }
            if let session {
                ToolbarItem(placement: .topBarTrailing) {
                    more(current: session)
                        .confirmationDialog(
                            "\(session.transport.remoteCloseTitle ?? "Close")?", isPresented: $askingRemoteClose, titleVisibility: .visible
                        ) {
                            Button(session.transport.remoteCloseTitle ?? "Close", role: .destructive) {
                                Task { await closeRemote(session) }
                            }
                        } message: {
                            Text("It stops on the server, with anything still running in it.")
                        }
                }
            }
        }
        // The related sessions (tmux) for the More menu, read again whenever the session changes.
        .task(id: session?.id) {
            // Once the session is there: before that it would open a second connection.
            guard let session else { return }
            related = await session.transport.related()
        }
        .task {
            guard session == nil || !sessions.sessions.contains(where: { $0 === session }) else {
                sessions.shown = session?.id
                return
            }
            try? await Task.sleep(for: .milliseconds(350))
            // Back during the wait: open nothing (a command terminal would still run its command).
            guard !Task.isCancelled else { return }
            show(fresh ? sessions.open(transport, shown: true) : sessions.reopen(transport, shown: true))
        }
        .onDisappear {
            if sessions.shown == session?.id { sessions.shown = nil }
        }
    }

    private func closeRemote(_ session: TerminalSession) async {
        do {
            try await session.transport.closeRemote()
            sessions.close(session)
            dismiss()
        } catch {
            feedback.fail(session.transport.message(for: error))
        }
    }

    private func show(_ next: TerminalSession) {
        sessions.shown = next.id
        session = next
    }

    private func more(current: TerminalSession) -> some View {
        MoreMenu {
            let mine = mine
            if mine.count > 1 {
                Section("Sessions") {
                    ForEach(Array(mine.enumerated()), id: \.element.id) { index, other in
                        Button {
                            show(other)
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
            Button("New Session", systemImage: "plus") { show(sessions.open(transport.withoutCommand(), shown: true)) }
            Picker(selection: Binding(get: { current.fontSize }, set: { current.setFontSize($0) })) {
                ForEach(Self.textSizes, id: \.self) { size in
                    Text("\(Int(size)) pt").tag(size)
                }
            } label: {
                Label("Text Size", systemImage: "textformat.size")
            }
            .pickerStyle(.menu)
            if !related.isEmpty {
                Section(current.transport.relatedTitle ?? transport.relatedTitle ?? "") {
                    ForEach(related) { choice in
                        Button(choice.title, systemImage: choice.systemImage) {
                            show(sessions.reopen(choice.transport, shown: true))
                        }
                    }
                }
            }
            Button("Leave Without Closing", systemImage: "arrow.uturn.backward") { dismiss() }
            if let title = current.transport.remoteCloseTitle {
                Divider()
                Button(title, systemImage: "xmark.circle", role: .destructive) { askingRemoteClose = true }
            }
        }
    }
}
