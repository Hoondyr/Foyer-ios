import SSHCore
import SharedUI
import SwiftUI

/// The floating terminal button: on every screen while sessions are open, with their count.
/// Opens the session list. Going to the background disconnects the sessions.
public struct SessionsOverlay: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var showList = false
    @State private var opened: TerminalSession?
    private var sessions: TerminalSessions { .shared }

    public init() {}

    public var body: some View {
        Group {
            if !sessions.sessions.isEmpty {
                Button {
                    showList = true
                } label: {
                    Image(systemName: "terminal.fill")
                        .font(.title3)
                        .frame(width: 52, height: 52)
                        .background(.tint, in: Circle())
                        .foregroundStyle(.white)
                        .overlay(alignment: .topTrailing) {
                            Text("\(sessions.sessions.count)")
                                .font(.caption2.bold())
                                .padding(5)
                                .background(.red, in: Circle())
                                .foregroundStyle(.white)
                                .offset(x: 4, y: -4)
                        }
                        .shadow(radius: 4)
                }
                .accessibilityLabel("Terminal Sessions, \(sessions.sessions.count) open")
                .padding(.trailing, 16)
                .padding(.bottom, 96)
            }
        }
        .sheet(isPresented: $showList) {
            SessionListSheet { session in
                showList = false
                opened = session
            }
        }
        .fullScreenCover(item: $opened) { session in
            NavigationStack {
                TerminalScreen(session: session)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { opened = nil }
                        }
                    }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { sessions.suspendAll() }
        }
    }
}

/// The open sessions: switch to one, or close it (asks first).
struct SessionListSheet: View {
    let open: (TerminalSession) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var closing: TerminalSession?
    private var sessions: TerminalSessions { .shared }

    var body: some View {
        NavigationStack {
            List {
                ForEach(sessions.sessions) { session in
                    HStack {
                        Button {
                            open(session)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(session.title)
                                SessionStateLabel(state: session.state, host: session.host)
                            }
                        }
                        .tint(.primary)
                        Spacer()
                        Button("Close", systemImage: "xmark.circle") { closing = session }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .confirmationDialog(
                                "Close \(session.title)?",
                                isPresented: Binding(get: { closing === session }, set: { if !$0 { closing = nil } }),
                                titleVisibility: .visible
                            ) {
                                Button("Close Session", role: .destructive) {
                                    sessions.close(session)
                                    if sessions.sessions.isEmpty { dismiss() }
                                }
                            }
                    }
                }
            }
            .navigationTitle("Terminal Sessions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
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

/// Opens a place's terminal from a tile or shortcut: its last session, or a new one.
public struct TerminalLauncher: View {
    let transport: any TerminalTransport
    @State private var session: TerminalSession?

    public init(transport: any TerminalTransport) {
        self.transport = transport
    }

    public var body: some View {
        Group {
            if let session {
                TerminalScreen(session: session)
                    .toolbar {
                        ToolbarItem(placement: .secondaryAction) {
                            Button("New Session", systemImage: "plus") { self.session = TerminalSessions.shared.open(transport) }
                        }
                    }
            } else {
                ProgressView()
            }
        }
        .onAppear {
            if session == nil || !TerminalSessions.shared.sessions.contains(where: { $0 === session }) {
                session = TerminalSessions.shared.reopen(transport)
            }
        }
    }
}
