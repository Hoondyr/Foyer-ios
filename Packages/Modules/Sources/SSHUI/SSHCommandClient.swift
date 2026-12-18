import Citadel
import Core
import Foundation
import NIOCore
import SSHCore

/// A quiet SSH connection for the server tools (Servers S6b): connects on first use, runs
/// commands, and reconnects after any error. Like the live numbers it never asks about a host
/// key; the terminal does that.
actor SSHCommandClient {
    private let instance: ServiceInstance
    private let address: @Sendable @MainActor () -> URL
    private var client: SSHClient?
    /// A connect in flight, shared, so two runs starting together make one connection.
    private var connecting: Task<Unchecked<SSHClient>, any Error>?
    /// Set by `close()`: later runs fail instead of opening a connection nobody will close.
    private var closed = false

    init(instance: ServiceInstance, address: @escaping @Sendable @MainActor () -> URL) {
        self.instance = instance
        self.address = address
    }

    /// The command's output (stdout and stderr), within `limit` (a package check can take a while).
    /// `dropOnError: false` for one-off actions (a kill), so their failure doesn't take the
    /// connection away from the screen's refresh.
    func run(_ command: String, limit: Duration = .seconds(8), dropOnError: Bool = true) async throws -> String {
        let connected = try await connected()
        nonisolated(unsafe) let shared = connected.value
        do {
            let output = try await LiveLoop.withTimeout(limit) {
                try await shared.executeCommand(command, maxResponseSize: 4 * 1024 * 1024, mergeStreams: true)
            }
            return String(buffer: output)
        } catch {
            if dropOnError { await drop() }
            throw error
        }
    }

    func close() async {
        closed = true
        await drop()
    }

    /// Lets go of the connection; the next run connects again.
    private func drop() async {
        connecting = nil
        guard let old = client else { return }
        client = nil
        // The actor no longer holds it, so handing it over is safe.
        await Self.shutDown(Unchecked(old))
    }

    private nonisolated static func shutDown(_ box: Unchecked<SSHClient>) async {
        try? await box.value.close()
    }

    private func connected() async throws -> Unchecked<SSHClient> {
        if closed { throw CancellationError() }
        if let client { return Unchecked(client) }
        if let connecting { return try await connecting.value }
        let instance = instance
        let address = address
        let task = Task<Unchecked<SSHClient>, any Error> {
            guard let parts = SSHAddress.parts(of: await address()) else { throw SSHTransport.Failure.badAddress }
            let key = try SSHTransport.privateKey(for: instance)
            let method = try SSHTransport.authentication(username: parts.username, key: key)
            let validator = HostKeyValidator(host: parts.host, port: parts.port, ask: { _ in false })
            var settings = SSHClientSettings(host: parts.host, port: parts.port, authenticationMethod: { method.value },
                                             hostKeyValidator: .custom(validator))
            settings.connectTimeout = .seconds(10)
            return Unchecked(try await SSHClient.connect(to: settings))
        }
        connecting = task
        do {
            let fresh = try await task.value
            connecting = nil
            if closed {
                await Self.shutDown(fresh)
                throw CancellationError()
            }
            client = fresh.value
            return fresh
        } catch {
            connecting = nil
            throw error
        }
    }

    /// What to show when a tool couldn't run.
    static func message(for error: any Error, instance: ServiceInstance) -> String {
        if case SSHTransport.Failure.hostKeyRefused = error { return "Open the Terminal once to trust this server's key." }
        if String(describing: error).contains("hostKeyRefused") { return "Open the Terminal once to trust this server's key." }
        if error is LiveTimeout { return "The server didn't answer in time." }
        return SSHTransport(instance: instance, address: { instance.baseURL }).message(for: error)
    }
}
