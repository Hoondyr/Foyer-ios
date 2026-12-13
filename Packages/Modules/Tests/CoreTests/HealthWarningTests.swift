import Foundation
import Testing
@testable import Core

@Suite struct HealthWarningTests {
    let server = ServerTag(id: UUID(), name: "Sonarr")

    @Test func levelsFromServer() {
        #expect(HealthLevel(serverType: "Error") == .error)
        #expect(HealthLevel(serverType: "notice") == .notice)
        #expect(HealthLevel(serverType: "warning") == .warning)
        #expect(HealthLevel(serverType: "ok") == nil)
        #expect(HealthLevel(serverType: "weird") == .warning)
    }

    @Test func fromDropsOkAndEmpty() throws {
        let json = """
        [{"source":"IndexerStatusCheck","type":"warning","message":"Indexers unavailable due to failures: x","wikiUrl":"https://wiki.servarr.com/sonarr/system#indexers"},
         {"source":"UpdateCheck","type":"ok","message":"fine"},
         {"source":"RootFolderCheck","type":"error","message":""},
         {"source":"MountCheck","type":"error","message":"Mount is read-only"}]
        """
        let entries = try JSONDecoder().decode([HealthEntry].self, from: Data(json.utf8))
        let warnings = HealthWarning.from(entries, server: server)
        #expect(warnings.map(\.source) == ["IndexerStatusCheck", "MountCheck"])
        #expect(warnings[0].wikiURL?.absoluteString == "https://wiki.servarr.com/sonarr/system#indexers")
        #expect(warnings[1].wikiURL == nil)
        #expect(warnings[1].level == .error)
    }

    @Test func fixPathTable() {
        let expected: [String: String] = [
            "IndexerStatusCheck": "settings/indexers", "IndexerLongTermStatusCheck": "settings/indexers",
            "IndexerRssCheck": "settings/indexers", "IndexerSearchCheck": "settings/indexers",
            "IndexerJackettAllCheck": "settings/indexers", "IndexerDownloadClientCheck": "settings/indexers",
            "RedactedGazelleCheck": "settings/indexers", "PTPOldSettingsCheck": "settings/indexers",
            "DownloadClientCheck": "settings/downloadclients", "DownloadClientSortingCheck": "settings/downloadclients",
            "RemotePathMappingCheck": "settings/downloadclients", "ImportMechanismCheck": "settings/downloadclients",
            "ImportListStatusCheck": "settings/importlists", "ImportListRootFolderCheck": "settings/importlists",
            "RootFolderCheck": "settings/mediamanagement", "RecyclingBinCheck": "settings/mediamanagement",
            "MountCheck": "settings/mediamanagement", "NamingConfigCheck": "settings/mediamanagement",
            "NotificationStatusCheck": "settings/connect", "SlackUrlCheck": "settings/connect",
            "ProxyCheck": "settings/general", "ApiKeyValidationCheck": "settings/general",
            "AllowedHostsCheck": "settings/general", "OidcConfigurationCheck": "settings/general",
            "PasswordResetTokenCheck": "settings/general", "ReleaseBranchCheck": "settings/general",
            "UpdateCheck": "system/updates", "PackageGlobalMessageCheck": "system/updates",
            "MovieCollectionRootFolderCheck": "collections",
            "RemovedSeriesCheck": "", "RemovedMovieCheck": "", "RemovedArtistCheck": "",
            "AppDataLocationCheck": "system/status", "FpcalcCheck": "system/status", "SomethingNew": "system/status",
        ]
        for (source, path) in expected {
            #expect(HealthWarning.fixPath(source: source) == path, "\(source)")
        }
    }

    @Test func sortsErrorsFirst() {
        let other = ServerTag(id: UUID(), name: "Radarr")
        let list = [
            HealthWarning(server: server, source: "A", level: .notice, message: "n", wikiURL: nil),
            HealthWarning(server: server, source: "B", level: .warning, message: "w", wikiURL: nil),
            HealthWarning(server: server, source: "C", level: .error, message: "e2", wikiURL: nil),
            HealthWarning(server: other, source: "D", level: .error, message: "e1", wikiURL: nil),
        ]
        #expect(HealthWarning.sorted(list).map(\.message) == ["e1", "e2", "w", "n"])
    }

    @Test func fixURLKeepsBase() {
        let base = URL(string: "https://h/sonarr")!
        #expect(WebLink(title: "Fix", path: "settings/indexers", systemImage: "x").url(base: base).absoluteString == "https://h/sonarr/settings/indexers")
        #expect(WebLink(title: "Fix", path: "", systemImage: "x").url(base: base).absoluteString == "https://h/sonarr/")
    }
}
