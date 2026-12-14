import Core
import Foundation

/// A Portainer server's Docker environments as Servers tab machines, with live container counts.
public struct PortainerMachines: MachineSource {
    let server: ServerTag
    let client: any PortainerServicing

    public init(server: ServerTag, client: any PortainerServicing) {
        self.server = server
        self.client = client
    }

    public func machines() async throws(APIError) -> [MachineSummary] {
        let environments = try await client.environments()
        let client = client
        // Each child returns its own environment with its answer: never match back by order.
        let found = await withTaskGroup(of: (Int, [DockerContainer]?, String?).self) { group in
            for environment in environments where environment.status == .up {
                group.addTask {
                    async let containers = try? client.containers(env: environment.id)
                    async let name = try? client.dockerInfoName(env: environment.id)
                    let dockerName = await name
                    return (environment.id, await containers, dockerName ?? nil)
                }
            }
            var answers: [Int: (containers: [DockerContainer]?, name: String?)] = [:]
            for await (id, containers, name) in group { answers[id] = (containers, name) }
            return answers
        }
        if Task.isCancelled { throw .cancelled }
        return environments.map { environment in
            let answer = found[environment.id]
            // Portainer can still call an environment up after its agent stopped answering.
            let answered = environment.status != .up || answer?.containers != nil
            return MachineSummary(
                id: MachineID(server: server.id, key: String(environment.id)),
                name: environment.name,
                host: environment.host,
                status: answered ? environment.status : .unknown,
                kindID: "portainer",
                serverName: server.name,
                role: .docker,
                docker: answer?.containers.map(Self.summary),
                dockerName: answer?.name
            )
        }
    }

    static func summary(_ containers: [DockerContainer]) -> DockerSummary {
        let stacks = Dictionary(grouping: containers.filter { $0.stack != nil }, by: { $0.stack ?? "" })
        return DockerSummary(
            running: containers.filter { $0.state.isRunning }.count,
            stopped: containers.filter { !$0.state.isRunning }.count,
            unhealthy: containers.filter { $0.health == .unhealthy }.count,
            failed: containers.filter(\.failed).count,
            stacks: stacks.count,
            runningStacks: stacks.values.filter { $0.contains { $0.state.isRunning } }.count
        )
    }
}
