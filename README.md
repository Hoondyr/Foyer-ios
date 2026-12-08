# Foyer

A fast, native SwiftUI app for managing a self-hosted media server. v1 covers Sonarr and Radarr: libraries, details, adding new titles, a calendar of upcoming releases and the download queue. It is built so more services (qBittorrent, Prowlarr, Overseerr/Jellyseerr and others) can be added as separate modules.

Requires **iOS 27** or later.

## Features (v1)

- Sonarr and Radarr (v4 API), with as many servers of each as you like. API keys live in the Keychain.
- Series and movie libraries with posters, search, filters and sorting.
- Details: seasons and episodes with file status, monitored toggles for series, seasons, episodes and movies, and manual searches.
- Search for and add new series and movies, with quality profile and root folder pickers.
- A calendar of upcoming episodes and releases across all servers.
- An activity view of every download queue, refreshed every 5 seconds.
- Pull to refresh, swipe actions and context menus throughout.

## Getting the IPA

Every push builds an unsigned IPA on GitHub Actions. Pushing a tag like `v1.0.0` also publishes it on the Releases page.

1. Open the repository's **Actions** tab and pick the latest green **Build** run.
2. Download the **Foyer-ipa** artifact at the bottom of the run page.
3. Unzip the downloaded file. Inside is `Foyer.ipa`.

## Sideloading with AltStore

1. Copy `Foyer.ipa` to your iPhone or iPad (Files, AirDrop, or iCloud Drive).
2. In AltStore, open **My Apps**, tap **+**, and pick `Foyer.ipa`.
3. AltStore signs it with your Apple ID. Free accounts need a refresh every 7 days, which AltStore does in the background.

## Building

There is no Mac in the loop. The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) on CI, so `Foyer.xcodeproj` is not committed. The workflow is `.github/workflows/build.yml`:

- **Test** runs the `Modules` package tests and the app tests on an iOS simulator.
- **Unsigned IPA** builds with `CODE_SIGNING_ALLOWED=NO`, zips `Payload/Foyer.app` into `Foyer.ipa`, checks it with `scripts/verify-ipa.sh`, and uploads it.

## Code layout

- `App/` is the thin app target. It only wires modules together.
- `Packages/Modules/` holds all the code. `*Core` targets (Foundation only) hold networking, models and logic. `*UI` targets hold the SwiftUI screens.

## Adding a service

Each service is a pair of targets in `Packages/Modules/Package.swift`:

1. `XCore` (Foundation only): the API client, models, and optionally a `CalendarSource` and an `ActivitySource` (see `SonarrCore/SonarrSources.swift`).
2. `XUI`: screens plus a type conforming to `ServiceModule` (`SharedUI/ServiceModule.swift`). It declares a `ServiceKind`, returns a library tab, its calendar and activity sources, and a connection test.
3. Register it in `App/FoyerApp.swift`: `AppEnvironment.live(modules: [SonarrModule(), RadarrModule(), XModule()])`.

Settings, the calendar and the activity view pick the new service up automatically.
