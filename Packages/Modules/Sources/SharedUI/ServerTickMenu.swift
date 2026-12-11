import Core
import Foundation
import SwiftUI

/// The Library's server menu: a tick per server, so several can show at once. The label is the
/// ticked server's name, or "2 Servers" with several. The last ticked server can't be unticked.
public struct ServerTickMenu: View {
    let instances: [ServiceInstance]
    let ticked: [UUID]
    let onChange: ([UUID]) -> Void

    public init(instances: [ServiceInstance], ticked: [UUID], onChange: @escaping ([UUID]) -> Void) {
        self.instances = instances
        self.ticked = ticked
        self.onChange = onChange
    }

    private var label: String {
        if ticked.count == 1, let one = instances.first(where: { $0.id == ticked[0] }) { return one.name }
        return "\(ticked.count) Servers"
    }

    public var body: some View {
        Menu(label, systemImage: "server.rack") {
            ForEach(instances) { instance in
                Toggle(instance.name, isOn: Binding(
                    get: { ticked.contains(instance.id) },
                    set: { _ in onChange(ServerTicks.toggle(instance.id, in: ticked, available: instances.map(\.id))) }
                ))
                .disabled(ticked == [instance.id])
            }
        }
        .menuActionDismissBehavior(.disabled)
    }
}

/// Opens a connection to each ticked server at the same time, in server order.
public enum TickedConnections {
    public static func connect(_ instances: [ServiceInstance], context: ServiceContext) async -> [(ServiceInstance, Result<Connection, APIError>)] {
        await withTaskGroup(of: (Int, Result<Connection, APIError>).self) { group in
            for (index, instance) in instances.enumerated() {
                group.addTask {
                    do throws(APIError) {
                        return (index, .success(try await context.connections.connection(for: instance)))
                    } catch {
                        return (index, .failure(error))
                    }
                }
            }
            var results: [(Int, Result<Connection, APIError>)] = []
            for await result in group { results.append(result) }
            return results.sorted { $0.0 < $1.0 }.map { (instances[$0.0], $0.1) }
        }
    }
}

/// What a Library root last showed: the ticked servers' keys and which of them connected.
public struct ShownServers: Hashable {
    public let key: [InstanceLoadKey]
    public let connected: [UUID]

    public init(key: [InstanceLoadKey], connected: [UUID]) {
        self.key = key
        self.connected = connected
    }
}

/// A Library root's load task id: the ticked servers, plus a counter to retry unreachable ones.
public struct RootLoadID: Hashable {
    public let key: [InstanceLoadKey]
    public let retry: Int

    public init(key: [InstanceLoadKey], retry: Int) {
        self.key = key
        self.retry = retry
    }
}

extension EnvironmentValues {
    /// Set by a Library root: tries ticked servers that couldn't be reached again.
    @Entry public var retryServerConnections: @MainActor () -> Void = {}
}
