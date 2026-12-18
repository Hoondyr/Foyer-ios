import Core
import Foundation
import SSHCore
import SharedUI
import SwiftUI
import TerminalUI

/// Registers SSH: one host per server, signed in with a key from the SSH Keys list. The host
/// joins a machine card (picked in its form) and adds a Terminal there.
public struct SSHModule: ServiceModule {
    public static let kind = ServiceKind(
        id: "ssh", displayName: "SSH", systemImage: "terminal", defaultPort: 22,
        signIn: .sshKey, probe: .tcpConnect
    )

    public init() {}

    public var kind: ServiceKind { Self.kind }

    public func librarySection(for instances: [ServiceInstance], context: ServiceContext) -> LibrarySection? { nil }
    public func calendarSource(for instance: ServiceInstance, context: ServiceContext) -> (any CalendarSource)? { nil }
    public func activitySource(for instance: ServiceInstance, context: ServiceContext) -> (any ActivitySource)? { nil }

    /// The port answers and the picked key is saved.
    public func testConnection(baseURL: URL, apiKey: String, context: ServiceContext) async throws(APIError) -> String {
        guard let id = UUID(uuidString: apiKey), SSHKeyStore(secrets: KeychainStore()).privateKey(for: id) != nil else { throw .missingAPIKey }
        let result = await TCPProbe.check(baseURL, timeout: .seconds(5))
        guard result.answered else { throw .unreachable(result.detail) }
        return result.detail
    }

    @MainActor public func appOverlay() -> AnyView? {
        AnyView(TerminalLifecycle())
    }

    @MainActor public func settingsLinks() -> [SettingsLink] {
        [SettingsLink(id: "ssh.keys", title: "SSH Keys", systemImage: "key", destination: AnyView(SSHKeysScreen()))]
    }

    @MainActor public func signInSection(secret: Binding<String>) -> AnyView? {
        AnyView(SSHKeyPickerSection(selection: secret))
    }

    public func machineSource(for instance: ServiceInstance, context: ServiceContext) -> (any MachineSource)? {
        SSHMachines(instance: instance)
    }

    @MainActor public func machineScreen(for machine: MachineSummary, instance: ServiceInstance, context: ServiceContext) -> AnyView? {
        AnyView(SSHMachineScreen(machine: machine, instance: instance))
    }

    @MainActor public func machineTiles(for machine: MachineSummary, instance: ServiceInstance, context: ServiceContext) -> [MachineTile] {
        [MachineTile(
            id: "ssh.terminal.\(instance.id)", key: "terminal", title: "Terminal", systemImage: "terminal",
            badge: machine.status == .up ? nil : "Can't reach", troubled: machine.status == .down,
            order: .terminal, destination: AnyView(SSHScreens.terminal(instance: instance)),
            accessory: AnyView(SessionCountBadge(key: SSHTransport.key(for: instance))),
            menu: AnyView(SessionMenuItems(key: SSHTransport.key(for: instance)))
        )]
    }

    @MainActor public func liveMetrics(for instance: ServiceInstance, address: @escaping @Sendable @MainActor () -> URL) -> AsyncStream<LiveReading>? {
        SSHLiveMetrics.stream(instance: instance, address: address)
    }

    @MainActor public func machineShortcuts(for machine: MachineSummary, instance: ServiceInstance, context: ServiceContext) -> [MachineShortcut] {
        [MachineShortcut(title: "Terminal", systemImage: "terminal", destination: AnyView(SSHScreens.terminal(instance: instance)))]
    }
}

/// An SSH host as a machine: up when its port answers (the address, then the fallback).
struct SSHMachines: MachineSource {
    let instance: ServiceInstance

    func machines() async throws(APIError) -> [MachineSummary] {
        let parts = SSHAddress.parts(of: instance.baseURL)
        var up = await TCPProbe.check(instance.baseURL, timeout: .seconds(3)).answered
        if !up, let fallback = instance.fallbackURL {
            up = await TCPProbe.check(fallback, timeout: .seconds(5)).answered
        }
        return [MachineSummary(
            id: MachineID(server: instance.id, key: "ssh"), name: instance.name, host: parts?.host,
            status: up ? .up : .down, kindID: instance.kindID, serverName: instance.name,
            role: .ssh, pick: MachinePick(saved: instance.machine)
        )]
    }
}

/// An SSH host with no machine card of its own: its status and the Terminal tile.
struct SSHMachineScreen: View {
    let machine: MachineSummary
    let instance: ServiceInstance
    @Environment(\.machineFooter) private var footer
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                MachineHeader(machine: machine) {
                    Text(SSHAddress.parts(of: instance.baseURL).map { "\($0.username)@\($0.host)" } ?? instance.name)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                MachineTileGrid(tiles: SSHModule().machineTiles(for: machine, instance: instance, context: environment.context))
                footer?.content
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .refreshable { await footer?.refresh() }
        .navigationTitle(machine.name)
    }
}

/// Builds SSH screens.
enum SSHScreens {
    @MainActor
    static func terminal(instance: ServiceInstance) -> some View {
        SSHTerminalEntry(instance: instance)
    }
}

/// The host's terminal, at the address the app is using for it now (the fallback when away).
struct SSHTerminalEntry: View {
    let instance: ServiceInstance
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        let environment = environment
        let instance = instance
        TerminalLauncher(transport: SSHTransport(instance: instance, address: { environment.activeRoutes[instance.id] ?? instance.baseURL }))
    }
}
