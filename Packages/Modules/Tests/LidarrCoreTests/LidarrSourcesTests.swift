import Core
import Foundation
import LibraryManagerCore
import TestSupport
import Testing
@testable import LidarrCore

@Suite struct LidarrSourcesTests {
    let host = uniqueHost()
    let secrets = InMemorySecretStore()
    var instance: ServiceInstance {
        ServiceInstance(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, kindID: "lidarr", name: "Lidarr",
                        baseURL: URL(string: "https://\(host)/")!)
    }
    var http: HTTPClient { HTTPClient(session: StubURLProtocol.session()) }
    var connections: StaticConnectionProvider {
        try! secrets.setSecret("k", for: instance.id.uuidString)
        return StaticConnectionProvider(secrets: secrets)
    }
    var range: DateInterval {
        DateInterval(start: try! Date("2026-12-01T00:00:00Z", strategy: .iso8601), duration: 30 * 86_400)
    }

    func load(_ name: String) throws -> Data { try fixture(name, in: .module) }

    @Test func calendarEvents() async throws {
        StubURLProtocol.route(host: host, ["GET /api/v1/calendar": .json(try load("calendar"))])
        let events = try await LidarrCalendarSource(instance: instance, http: http, connections: connections).events(in: range)
        #expect(events.count == 2)
        let fossora = try #require(events.first)
        #expect(fossora.id == "lidarr-00000000-0000-0000-0000-000000000001-alb-9")
        #expect(fossora.title == "Björk")
        #expect(fossora.subtitle == "Fossora")
        #expect(fossora.detail == "Album")
        #expect(fossora.mediaID == 9)
        #expect(fossora.kindID == "lidarr")
        #expect(fossora.hasFile == false)
        #expect(fossora.poster?.url.absoluteString == "https://\(host)/api/v1/mediacover/album/9/cover.jpg")
        let single = events[1]
        #expect(single.hasFile == true)
        // No album cover: the artist's poster.
        #expect(single.poster?.url.absoluteString == "https://\(host)/api/v1/mediacover/artist/1/poster.jpg")
    }

    @Test func queueItems() async throws {
        StubURLProtocol.route(host: host, ["GET /api/v1/queue": .json(try load("queue"))])
        let items = try await LidarrActivitySource(instance: instance, http: http, connections: connections).items()
        #expect(items.count == 2)
        #expect(items[0].id == "lidarr-00000000-0000-0000-0000-000000000001-q-77")
        #expect(items[0].title == "Björk")
        #expect(items[0].subtitle == "Fossora")
        #expect(items[0].progress == 0.75)
        #expect(items[0].downloadID == "ABC")
        #expect(items[1].title == "Unknown.Release.2024")
        #expect(items[1].subtitle == nil)
        #expect(items[1].needsImportAction)
    }

    @Test func removeSendsV1Delete() async throws {
        StubURLProtocol.route(host: host, ["DELETE /api/v1/queue/77": .json(Data())])
        try await LidarrActivitySource(instance: instance, http: http, connections: connections)
            .remove(itemID: "lidarr-00000000-0000-0000-0000-000000000001-q-77", blocklist: false)
        #expect(StubURLProtocol.requests(for: host).last?.httpMethod == "DELETE")
    }

    @Test func removeRejectsForeignID() async {
        await #expect(throws: APIError.notFound) {
            try await LidarrActivitySource(instance: instance, http: http, connections: connections).remove(itemID: "sonarr-x-q-1", blocklist: false)
        }
    }
}

@Suite struct LidarrHistoryTests {
    let host = uniqueHost()
    let secrets = InMemorySecretStore()
    var instance: ServiceInstance {
        ServiceInstance(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, kindID: "lidarr", name: "Lidarr",
                        baseURL: URL(string: "https://\(host)/")!)
    }
    var source: LidarrHistorySource {
        try! secrets.setSecret("k", for: instance.id.uuidString)
        return LidarrHistorySource(instance: instance, http: HTTPClient(session: StubURLProtocol.session()), connections: StaticConnectionProvider(secrets: secrets))
    }

    @Test func historyItems() async throws {
        StubURLProtocol.route(host: host, ["GET /api/v1/history": .json(try fixture("history", in: .module))])
        let page = try await source.history(page: 1, pageSize: 50, filter: .all)
        #expect(page.totalRecords == 2)
        let imported = try #require(page.items.first)
        #expect(imported.event == .imported)
        #expect(imported.mediaTitle == "Björk")
        #expect(imported.episode == "Homogenic · Hunter")
        #expect(imported.mediaID == 3)
        #expect(imported.quality == "FLAC")
        let grab = page.items[1]
        #expect(grab.event == .grabbed)
        #expect(grab.episode == "Homogenic")
    }

    @Test func missingArtistAndAlbum() throws {
        let data = Data(#"[{"id": 1, "sourceTitle": "x", "date": "2026-12-10T08:00:00Z", "eventType": "trackFileRetagged", "albumId": 0}]"#.utf8)
        let records = try JSONDecoder.server.decode([LidarrHistoryRecord].self, from: data)
        let item = try #require(LidarrHistory.items(records, instance: instance).first)
        #expect(item.mediaTitle == "Unknown Artist")
        #expect(item.episode == nil)
        #expect(item.mediaID == nil)
        #expect(item.event == .retagged)
    }

    @Test func albumScreenShowsTrackOnly() throws {
        let records = try JSONDecoder.server.decode(PagedRecords<LidarrHistoryRecord>.self, from: fixture("history", in: .module)).records
        #expect(LidarrHistory.albumItems(records, instance: instance).map(\.episode) == ["Hunter", nil])
    }

    @Test func historyFilterNumbers() {
        #expect(LidarrHistory.eventTypes(.all) == [])
        #expect(LidarrHistory.eventTypes(.grabbed) == [1])
        #expect(LidarrHistory.eventTypes(.imported) == [3])
        #expect(LidarrHistory.eventTypes(.failed) == [4])
        #expect(LidarrHistory.eventTypes(.deleted) == [5])
        #expect(LidarrHistory.eventTypes(.renamed) == [6])
        #expect(LidarrHistory.eventTypes(.ignored) == [10])
    }

    @Test func markFailedOnlyForGrabs() async throws {
        StubURLProtocol.route(host: host, ["GET /api/v1/history": .json(try fixture("history", in: .module))])
        let items = try await source.history(page: 1, pageSize: 50, filter: .all).items
        await #expect(throws: APIError.notFound) { try await source.markFailed(items[0]) }
    }
}
