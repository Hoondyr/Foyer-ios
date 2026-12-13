import Core
import Foundation
@testable import PortainerCore

/// A scripted Portainer for model tests.
actor FakePortainer: PortainerServicing {
    var environmentList: [PortainerEnvironment] = []
    var containersByEnv: [Int: [DockerContainer]] = [:]
    var failingEnvs: Set<Int> = []
    var dockerNames: [Int: String] = [:]
    var actionError: APIError?
    var logReplies: [[LogLine]] = []
    var statsReplies: [StatsSample] = []
    var detailsByID: [String: ContainerDetails] = [:]
    private(set) var calls: [String] = []
    private(set) var logSinces: [String?] = []
    private(set) var logTails: [LogTail] = []
    var recreatedID = "new"

    func set(environments: [PortainerEnvironment]) { environmentList = environments }
    func set(containers: [DockerContainer], env: Int) { containersByEnv[env] = containers }
    func fail(env: Int) { failingEnvs.insert(env) }
    func set(dockerName: String, env: Int) { dockerNames[env] = dockerName }
    func failActions(_ error: APIError?) { actionError = error }
    func queueLogs(_ lines: [LogLine]) { logReplies.append(lines) }
    func queueStats(_ sample: StatsSample) { statsReplies.append(sample) }
    func set(details: ContainerDetails, id: String) { detailsByID[id] = details }
    func set(recreatedID: String) { self.recreatedID = recreatedID }
    func count(_ prefix: String) -> Int { calls.filter { $0.hasPrefix(prefix) }.count }

    func environments() async throws(APIError) -> [PortainerEnvironment] { environmentList }
    func dockerInfoName(env: Int) async throws(APIError) -> String? { dockerNames[env] }
    func containers(env: Int) async throws(APIError) -> [DockerContainer] {
        calls.append("containers \(env)")
        if failingEnvs.contains(env) { throw .timedOut }
        return containersByEnv[env] ?? []
    }
    func inspect(env: Int, id: String) async throws(APIError) -> ContainerDetails {
        calls.append("inspect \(id)")
        guard let details = detailsByID[id] else { throw .notFound }
        return details
    }
    func perform(_ action: ContainerAction, env: Int, id: String) async throws(APIError) {
        calls.append("\(action.rawValue) \(id)")
        if let actionError { throw actionError }
    }
    func recreate(env: Int, id: String, pullImage: Bool) async throws(APIError) -> String {
        calls.append("recreate \(id) pull=\(pullImage)")
        if let actionError { throw actionError }
        return recreatedID
    }
    func rename(env: Int, id: String, to name: String) async throws(APIError) {
        calls.append("rename \(id) \(name)")
        if let actionError { throw actionError }
    }
    func remove(env: Int, id: String, volumes: Bool) async throws(APIError) {
        calls.append("remove \(id) volumes=\(volumes)")
        if let actionError { throw actionError }
    }
    func logs(env: Int, id: String, tail: LogTail, since: String?) async throws(APIError) -> [LogLine] {
        logSinces.append(since)
        logTails.append(tail)
        return logReplies.isEmpty ? [] : logReplies.removeFirst()
    }
    func stats(env: Int, id: String) async throws(APIError) -> StatsSample {
        statsReplies.isEmpty ? StatsSample() : statsReplies.removeFirst()
    }
    func version() async throws(APIError) -> String { "2.27.3" }
}
