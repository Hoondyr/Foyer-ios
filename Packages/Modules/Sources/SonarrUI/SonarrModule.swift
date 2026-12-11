import Core
import Foundation
import LibraryManagerCore
import LibraryManagerUI
import SharedUI
import SonarrCore
import SwiftUI

/// Registers Sonarr with the app: the Series tab, calendar episodes and queue items.
public struct SonarrModule: ServiceModule {
    public static let kind = ServiceKind(id: "sonarr", displayName: "Sonarr", systemImage: "tv", defaultPort: 8989, webLinks: webLinks)

    static let webLinks: [WebLink] = [
        WebLink(title: "Media Management", path: "settings/mediamanagement", systemImage: "folder"),
        WebLink(title: "Profiles", path: "settings/profiles", systemImage: "slider.horizontal.3"),
        WebLink(title: "Custom Formats", path: "settings/customformats", systemImage: "list.bullet.rectangle"),
        WebLink(title: "Indexers", path: "settings/indexers", systemImage: "magnifyingglass"),
        WebLink(title: "Download Clients", path: "settings/downloadclients", systemImage: "arrow.down.circle"),
        WebLink(title: "Import Lists", path: "settings/importlists", systemImage: "list.bullet"),
        WebLink(title: "Connect", path: "settings/connect", systemImage: "bell"),
        WebLink(title: "Tags", path: "settings/tags", systemImage: "tag"),
        WebLink(title: "System", path: "system/status", systemImage: "gearshape"),
        WebLink(title: "Library Import", path: "add/import", systemImage: "square.and.arrow.down"),
    ]

    public init() {}

    public var kind: ServiceKind { Self.kind }

    public func librarySection(for instances: [ServiceInstance], context: ServiceContext) -> LibrarySection? {
        guard !instances.isEmpty else { return nil }
        return LibrarySection(id: kind.id, title: "Series", systemImage: "tv", content: SonarrLibraryRoot(instances: instances, context: context))
    }

    public func calendarSource(for instance: ServiceInstance, context: ServiceContext) -> (any CalendarSource)? {
        SonarrCalendarSource(instance: instance, http: context.http, connections: context.connections)
    }

    public func activitySource(for instance: ServiceInstance, context: ServiceContext) -> (any ActivitySource)? {
        SonarrActivitySource(instance: instance, http: context.http, connections: context.connections)
    }

    public func historySource(for instance: ServiceInstance, context: ServiceContext) -> (any HistorySource)? {
        SonarrHistorySource(instance: instance, http: context.http, connections: context.connections)
    }

    public func testConnection(baseURL: URL, apiKey: String, context: ServiceContext) async throws(APIError) -> String {
        try await SonarrClient(http: context.http, connection: Connection(baseURL: baseURL, apiKey: apiKey)).status().version
    }

    public func manualImportView(
        for item: ActivityItem, instance: ServiceInstance, context: ServiceContext,
        onImported: @escaping @MainActor () -> Void
    ) -> AnyView? {
        guard let downloadID = item.downloadID else { return nil }
        return AnyView(ManualImportScreen(title: item.title, source: .download(downloadID), onImported: onImported) {
            () async throws(APIError) -> any ManualImporting in
            let connection = try await context.connections.connection(for: instance)
            return SonarrClient(http: context.http, connection: connection).manualImporter()
        })
    }

    public func detailView(mediaID: Int, instance: ServiceInstance, context: ServiceContext) -> AnyView? {
        AnyView(SonarrDetailLoader(mediaID: mediaID, instance: instance, context: context))
    }
}

/// Opens one series's detail screen on its own, for example from the calendar.
struct SonarrDetailLoader: View {
    let mediaID: Int
    let instance: ServiceInstance
    let context: ServiceContext

    @State private var session: SonarrSession?
    @State private var error: APIError?

    var body: some View {
        Group {
            if let session {
                SeriesDetailScreen(seriesID: mediaID, session: session, onChange: { _ in }, onDelete: {})
            } else if let error {
                ContentUnavailableView("Can't Open \(instance.name)", systemImage: "exclamationmark.triangle", description: Text(error.userMessage))
            } else {
                ProgressView()
            }
        }
        .task(id: instance) {
            do throws(APIError) {
                let connection = try await context.connections.connection(for: instance)
                session = SonarrSession(client: SonarrClient(http: context.http, connection: connection), connection: connection, instance: instance)
            } catch {
                self.error = error
            }
        }
    }
}

/// A resolved Sonarr instance: its client plus the connection (for authenticated images).
struct SonarrSession {
    let client: SonarrClient
    let connection: Connection
    /// The server this session talks to, for history items.
    let instance: ServiceInstance
}

struct SeriesRoute: Hashable {
    let id: Int
}

/// The Series tab: resolves the chosen instance, then shows its library.
struct SonarrLibraryRoot: View {
    let instances: [ServiceInstance]
    let context: ServiceContext

    @AppStorage("sonarr.selectedInstance") private var selectedID = ""
    @State private var session: SonarrSession?
    @State private var error: APIError?
    @State private var gate = LoadGate<InstanceLoadKey>()
    @State private var path = NavigationPath()
    @Environment(\.libraryPopToRoot) private var popToRoot
    @Environment(\.isLibrarySectionActive) private var isActive
    @State private var shownKey: InstanceLoadKey?
    @Environment(AppEnvironment.self) private var environment

    private var loadKey: InstanceLoadKey {
        InstanceLoadKey(instance: instance, revision: environment.instances.revision, route: environment.routeRevision(for: instance.id))
    }

    private var instance: ServiceInstance {
        instances.first { $0.id.uuidString == selectedID } ?? instances[0]
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let session {
                    SeriesListScreen(session: session)
                        // Keyed by the server on screen, not the one just picked, so the old list
                        // stays until the new server answers instead of the whole screen blanking.
                        .id(shownKey)
                } else if let error {
                    ContentUnavailableView("Can't Open \(instance.name)", systemImage: "exclamationmark.triangle", description: Text(error.userMessage))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .librarySwitchInset(true)
                        // The title shows while loading too, so the first open doesn't flash without it.
                        .navigationTitle("Series")
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .librarySwitchInset(true)
                        // The title shows while loading too, so the first open doesn't flash without it.
                        .navigationTitle("Series")
                }
            }
            .toolbar {
                if instances.count > 1 {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu(instance.name, systemImage: "server.rack") {
                            Picker("Server", selection: $selectedID) {
                                ForEach(instances) { Text($0.name).tag($0.id.uuidString) }
                            }
                        }
                    }
                }
            }
        }
        // Tapping the Library tab again goes back to the list, as other tabs do.
        .onChange(of: popToRoot) { if isActive { path = NavigationPath() } }
        .task(id: loadKey) {
            // Coming back to the Library runs this again with the same key: keep what's on screen.
            guard gate.start(loadKey) else { return }
            let key = loadKey
            // Keep the current list on screen while the new server connects (usually a moment),
            // so switching servers only changes the list, not the whole screen.
            error = nil
            do throws(APIError) {
                let connection = try await context.connections.connection(for: instance)
                // A slow answer for a server you've since switched away from is dropped.
                guard gate.finish(key, current: loadKey) else { return }
                session = SonarrSession(client: SonarrClient(http: context.http, connection: connection), connection: connection, instance: instance)
                shownKey = key
            } catch {
                guard key == loadKey else { return }
                session = nil
                self.error = error
            }
        }
    }
}
