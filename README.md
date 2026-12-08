# Foyer

A fast, native SwiftUI app for managing a self-hosted media server. v1 covers Sonarr and Radarr: libraries, details, adding new titles, a calendar of upcoming releases and the download queue. It is built so more services (qBittorrent, Prowlarr, Overseerr/Jellyseerr and others) can be added as separate modules.

Requires **iOS 27** or later.

## Getting the IPA

Every push builds an unsigned IPA on GitHub Actions.

1. Open the repository's **Actions** tab and pick the latest green **Build** run.
2. Download the **Foyer-ipa** artifact at the bottom of the run page.
3. Unzip the downloaded file. Inside is `Foyer.ipa`.

## Sideloading with AltStore

1. Copy `Foyer.ipa` to your iPhone or iPad (Files, AirDrop, or iCloud Drive).
2. In AltStore, open **My Apps**, tap **+**, and pick `Foyer.ipa`.
3. AltStore signs it with your Apple ID. Free accounts need a refresh every 7 days, which AltStore does in the background.

## Building

There is no Mac in the loop. The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) on CI, so `Foyer.xcodeproj` is not committed. The workflow is `.github/workflows/build.yml`:

- **Test** runs the `FoyerKit` package tests and the app tests on an iOS simulator.
- **Unsigned IPA** builds with `CODE_SIGNING_ALLOWED=NO`, zips `Payload/Foyer.app` into `Foyer.ipa`, checks it with `scripts/verify-ipa.sh`, and uploads it.

## Code layout

- `App/` is the thin app target. It only wires modules together.
- `Packages/FoyerKit/` holds all the code. `*Core` targets (Foundation only) hold networking, models and logic. `*UI` targets hold the SwiftUI screens.

## Adding a service

Each service is a `XCore` + `XUI` target pair in `Packages/FoyerKit/Package.swift`. The UI target provides a `ServiceModule` (library tab, optional calendar and activity sources, connection test), and the app registers it with one line in `App/FoyerApp.swift`. See the plan in `docs/superpowers/plans/` for details.
