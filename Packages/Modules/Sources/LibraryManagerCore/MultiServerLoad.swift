import Core
import Foundation

/// Loading and changing several servers at once.
public enum MultiServerLoad {
    /// Asks every server at the same time. Items come back in server order, each tagged with
    /// its server; servers that failed are listed instead. A cancelled load throws `.cancelled`.
    public static func all<Client: Sendable, Item: Identifiable & Sendable>(
        _ servers: [ServerClient<Client>],
        _ call: @escaping @Sendable (Client) async throws(APIError) -> [Item]
    ) async throws(APIError) -> (items: [Served<Item>], failures: [ServerFailure]) where Item.ID == Int {
        let results = await withTaskGroup(of: (Int, Result<[Item], APIError>).self) { group in
            for (index, server) in servers.prefix(1).enumerated() { // RED stub: first server only
                group.addTask {
                    do throws(APIError) {
                        return (index, .success(try await call(server.client)))
                    } catch {
                        return (index, .failure(error))
                    }
                }
            }
            var collected: [(Int, Result<[Item], APIError>)] = []
            for await result in group { collected.append(result) }
            return collected.sorted { $0.0 < $1.0 }
        }
        var items: [Served<Item>] = []
        var failures: [ServerFailure] = []
        for (index, result) in results {
            let tag = servers[index].tag
            switch result {
            case let .success(list): items += list.map { Served(server: tag, item: $0) }
            case let .failure(error):
                if error == .cancelled { throw .cancelled }
                failures.append(ServerFailure(server: tag, error: error))
            }
        }
        if Task.isCancelled { throw .cancelled }
        return (items, failures)
    }

    /// Sends one change per server for the ids picked on it, all at once.
    public static func each<Client: Sendable>(
        _ servers: [ServerClient<Client>],
        ids: Set<ServedID>,
        _ call: @escaping @Sendable (Client, [Int]) async throws(APIError) -> Void
    ) async -> BulkOutcome {
        let groups: [(ServerClient<Client>, [Int])] = servers.prefix(1).compactMap { server in // RED stub
            let picked = ids.filter { $0.server == server.tag.id }.map(\.item).sorted()
            return picked.isEmpty ? nil : (server, picked)
        }
        let results = await withTaskGroup(of: (Int, Int, APIError?).self) { group in
            for (index, (server, picked)) in groups.enumerated() {
                group.addTask {
                    do throws(APIError) {
                        try await call(server.client, picked)
                        return (index, picked.count, nil)
                    } catch {
                        return (index, picked.count, error)
                    }
                }
            }
            var collected: [(Int, Int, APIError?)] = []
            for await result in group { collected.append(result) }
            return collected.sorted { $0.0 < $1.0 }
        }
        var outcome = BulkOutcome()
        for (index, count, error) in results {
            if let error {
                outcome.failures.append(ServerFailure(server: groups[index].0.tag, error: error))
            } else {
                outcome.succeeded += count
            }
        }
        return outcome
    }
}
