# Foyer v1 — Design

A personal, native iOS replacement for Helmarr: a fast SwiftUI client for a self-hosted media stack.
The app is called **Foyer**. The name is set in one place (`project.yml` → `name` and `CFBundleDisplayName`).

## Requirements (from the project brief)

- SwiftUI, targeting the latest iOS (iOS 27 as of Dec 2026).
- No Mac available. All builds run on GitHub Actions macOS runners.
- The workflow outputs an **unsigned** `.ipa` (`CODE_SIGNING_ALLOWED=NO`, `.app` zipped inside `Payload/`) as a build artifact, sideloaded with AltStore.
- Minimal dependencies, preferably none.
- Must feel fast, responsive and truly native to iOS.
- Modular, so services can be added later.

### v1 features
1. Connect to Sonarr and Radarr (v4 API, served under `/api/v3`), URL + API key, API key stored in Keychain.
2. Library lists for series and movies with posters, search and filtering.
3. Detail screens: seasons/episodes, file status, monitored toggle.
4. Search for and add new series/movies with quality profile and root folder pickers.
5. Calendar of upcoming releases.
6. Activity/queue view with progress.
7. Pull to refresh, native navigation, swipe actions, context menus.

### Later (design must make these easy, not build them)
- More services: qBittorrent, Prowlarr, Overseerr/Jellyseerr, Tracearr, Qui, Autobrr.
- Home screen widgets (calendar, queue).
- Automatic switching between LAN and remote URLs.
- Multiple instances per service.

## Architecture decisions

**Project generation.** The Xcode project is generated on CI with XcodeGen from a committed `project.yml`. Nobody edits a `.pbxproj` by hand (impossible to review without a Mac). XcodeGen is a build tool installed on the runner, not an app dependency. The app itself has zero third-party dependencies.

**One local Swift package, `Modules`, split into layers.**

| Target | Imports | Builds on Linux | Holds |
|---|---|---|---|
| `Core` | Foundation, Observation | yes | HTTP client, URL normalization, JSON helpers, instances + secret store protocol, service kinds, calendar/activity models and aggregators, `Loadable` |
| `LibraryManagerCore` | Core | yes | Models and endpoints shared by all Sonarr and Radarr (quality profiles, root folders, images, queue paging, commands) |
| `SonarrCore`, `RadarrCore` | LibraryManagerCore | yes | Models, API clients, view models, filtering, mapping to calendar/activity items |
| `SharedUI` | Core, SwiftUI, UIKit, Security | no | Keychain store, image loader, poster view, shared state views, `ServiceModule` protocol, Calendar/Activity/Settings screens |
| `LibraryManagerUI` | SharedUI, LibraryManagerCore | no | Shared add-media form (profile + root folder pickers) |
| `SonarrUI`, `RadarrUI` | *Core + LibraryManagerUI | no | Screens and the `SonarrModule` / `RadarrModule` registrations |

The app target only composes: `ServiceRegistry(modules: [SonarrModule(), RadarrModule()])`. A new service is a new `XCore` + `XUI` pair plus one line in that array.

**Extension points designed in v1.**
- *Services:* `ServiceModule` contributes a library tab, an optional `CalendarSource` and an optional `ActivitySource` per instance, and a connection test.
- *Multiple instances:* instances are stored as an array of `ServiceInstance` (each with its own UUID and Keychain entry) from day one. v1 UI allows several per kind.
- *LAN/remote switching:* every request resolves its base URL through `ConnectionProvider`. v1 ships `StaticConnectionProvider` (one URL). The later feature adds an optional URL field to `ServiceInstance` (a backward-compatible Codable change) and a new provider.
- *Widgets:* calendar and activity are produced by Foundation-only aggregators in `Core`, which a widget extension can reuse. Instance JSON lives behind a `UserDefaults` injected into `InstanceStore`, so it can move to an App Group suite later. Keychain items use `kSecAttrAccessibleAfterFirstUnlock` so a widget can read them.

**Safe writes.** Sonarr/Radarr `PUT` endpoints replace the whole resource. Updates (monitored toggles) fetch the resource as raw JSON, change only the targeted keys, and send it back, so fields the app does not model (tags, language settings, etc.) are never dropped. Adds work the same way from the raw lookup result.

**Performance.** Posters load through one image loader with request de-duplication, a memory cache, a disk `URLCache`, and ImageIO downsampling to display size. Lists use `List` with stable IDs. Filtering is a pure function over an in-memory array.

**Networking rules.** Plain `http://` on the LAN must work (App Transport Security relaxed; local network usage description set). The API key travels in the `X-Api-Key` header, never in the URL.
