import SwiftUI

/// A More menu action on the machine screen (Servers S6b: Reboot, Shut Down). Always
/// destructive: it asks first, then opens `destination`.
public struct MachineAction: Identifiable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let confirmMessage: String
    public let destination: AnyView

    public init(id: String, title: String, systemImage: String, confirmMessage: String, destination: AnyView) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.confirmMessage = confirmMessage
        self.destination = destination
    }
}

extension View {
    /// The machine screen's More menu, when a module gives it actions.
    public func machineActionsMenu() -> some View {
        modifier(MachineActionsMenu())
    }

    /// A machine screen's title and More menu. Shown on Home for the only machine, the
    /// title is Home's large one and More also holds Home's items (Edit Home); otherwise it's
    /// the machine's name, inline.
    public func machineScreenChrome(title: String) -> some View {
        modifier(MachineScreenChrome(title: title))
    }
}

struct MachineScreenChrome: ViewModifier {
    let title: String
    @Environment(\.machineFooter) private var footer

    func body(content: Content) -> some View {
        content
            .navigationTitle(footer == nil ? title : "Home")
            .navigationBarTitleDisplayMode(footer == nil ? .inline : .large)
            .machineActionsMenu()
    }
}

struct MachineActionsMenu: ViewModifier {
    @Environment(\.machineActions) private var actions
    /// Home's own More items, when this screen is Home's only machine.
    @Environment(\.machineFooter) private var footer
    @State private var asking: String?
    @State private var running: String?

    func body(content: Content) -> some View {
        let current = actions.first { $0.id == asking }
        content
            .toolbar {
                if !actions.isEmpty || footer?.menu != nil {
                    ToolbarItem(placement: .primaryAction) {
                        MoreMenu {
                            if let menu = footer?.menu {
                                Section { menu }
                            }
                            Section {
                                ForEach(actions) { action in
                                    Button(action.title, systemImage: action.systemImage, role: .destructive) { asking = action.id }
                                }
                            }
                        }
                        .confirmationDialog(
                            current.map { "\($0.title)?" } ?? "",
                            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
                            titleVisibility: .visible,
                            presenting: current
                        ) { action in
                            Button(action.title, role: .destructive) { running = action.id }
                        } message: { action in
                            Text(action.confirmMessage)
                        }
                    }
                }
            }
            .navigationDestination(item: $running) { id in
                if let action = actions.first(where: { $0.id == id }) {
                    action.destination
                } else {
                    ContentUnavailableView("Server Removed", systemImage: "server.rack")
                }
            }
    }
}
