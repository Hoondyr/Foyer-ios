import Core
import Foundation
import Observation

/// A row of the Stacks list: a stack Portainer manages, or a Compose project it only sees
/// through its containers ("Limited", view only, as in Portainer's web UI).
public struct StackRow: Identifiable, Hashable, Sendable {
    public let name: String
    public let stack: PortainerStack?
    public let containers: [DockerContainer]

    public var id: String { name }
    public var running: Int { containers.filter { $0.state == .running }.count }
    public var isLimited: Bool { stack == nil }

    public init(name: String, stack: PortainerStack?, containers: [DockerContainer]) {
        self.name = name
        self.stack = stack
        self.containers = containers
    }
}

public enum StackList {
    /// This environment's stacks and the Compose projects on its containers, by name.
    public static func rows(stacks: [PortainerStack], containers: [DockerContainer], env: Int) -> [StackRow] { [] }
}

/// The rule Docker Compose has for project names, checked before Portainer is asked.
public enum StackName {
    public static func problem(_ name: String) -> String? { nil }
}

/// One environment's stacks, searched.
@MainActor
@Observable
public final class StacksModel {
    public private(set) var state: Loadable<[StackRow]> = .idle
    public var search = ""

    public let env: Int
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, client: any PortainerServicing) {
        self.env = env
        self.client = client
    }

    public func load() async {}

    public var visibleRows: [StackRow] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        let rows = state.value ?? []
        guard !needle.isEmpty else { return rows }
        return rows.filter { $0.name.localizedCaseInsensitiveContains(needle) }
    }
}

/// One stack: its settings, compose file, containers and actions.
@MainActor
@Observable
public final class StackModel {
    public private(set) var stacks: Loadable<[PortainerStack]> = .idle
    public private(set) var file: String?
    /// The stack's containers, with the same actions as the Containers list.
    public let containers: ContainersModel

    public let env: Int
    public let name: String
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, name: String, client: any PortainerServicing) {
        self.env = env
        self.name = name
        self.client = client
        containers = ContainersModel(env: env, client: client)
    }

    public var row: StackRow? {
        StackList.rows(stacks: stacks.value ?? [], containers: containers.containers.value ?? [], env: env).first { $0.name == name }
    }

    public var stack: PortainerStack? { row?.stack }

    public func load() async {}

    public func start() async throws(APIError) {}

    public func stop() async throws(APIError) {}

    /// Deploys the stack again with its own file and variables.
    public func redeploy(options: StackDeployOptions) async throws(APIError) {}

    /// Pulls a Git stack's file from its own branch and deploys it.
    public func pullAndRedeploy(options: StackDeployOptions) async throws(APIError) {}

    /// Deletes the stack; true when it's gone.
    @discardableResult
    public func delete() async throws(APIError) -> Bool { false }

    private func currentFile(for stack: PortainerStack) async throws(APIError) -> String {
        if let file { return file }
        let text = try await client.stackFile(id: stack.id)
        file = text
        return text
    }

    /// Every action reloads afterwards, even when it failed, so nothing is left stale.
    private func reloading(_ work: () async throws(APIError) -> Void) async throws(APIError) {
        do throws(APIError) {
            try await work()
        } catch {
            await load()
            throw error
        }
        await load()
    }
}

/// The compose editor's draft: a new stack (with a name) or an edit of an existing one.
@MainActor
@Observable
public final class StackEditorModel {
    public var name = ""
    public var file: String
    public var variables: [StackVariable]

    public let env: Int
    /// nil when creating a stack.
    public let stack: PortainerStack?
    @ObservationIgnored private var savedFile: String
    @ObservationIgnored private var savedVariables: [StackVariable]
    @ObservationIgnored private let client: any PortainerServicing

    public init(env: Int, client: any PortainerServicing, stack: PortainerStack?, file: String) {
        self.env = env
        self.client = client
        self.stack = stack
        self.file = file
        variables = stack?.variables ?? []
        savedFile = file
        savedVariables = stack?.variables ?? []
    }

    public var isCreating: Bool { stack == nil }

    public var isDirty: Bool { false }

    public var nameProblem: String? { isCreating ? StackName.problem(name) : nil }

    public var variablesProblem: String? { nil }

    public var fileProblem: String? {
        file.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Enter the compose file." : nil
    }

    public var canSave: Bool { nameProblem == nil && variablesProblem == nil && fileProblem == nil }

    /// Where the deploy options start: no re-pull, and the stack's own prune setting.
    public var defaultOptions: StackDeployOptions { StackDeployOptions(repull: false, prune: stack?.prune ?? false) }

    /// Updates the stack; the draft stays as it is when Portainer refuses.
    public func save(options: StackDeployOptions) async throws(APIError) {
        guard let stack else { return }
        _ = stack
    }

    public func create() async throws(APIError) -> PortainerStack {
        let created = try await client.createStack(env: env, name: name, file: file, variables: variables)
        savedFile = file
        savedVariables = variables
        name = ""
        return created
    }
}
