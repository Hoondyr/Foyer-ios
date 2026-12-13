# Overview (Quick Links, status board, health warnings): design

**Status:** approved by the person on 2026-12-13 in chat (thread "Add Overview with quick links"). Built on `feat/overview`; first test build sent 2026-12-13 (CI run 49108032690).

## Why

The person asked for "quick links … essentially bookmarks that we open, mainly i would use it for my indexers so i can have quick access to them", with the site icon "like Opera gets it" (a speed-dial tile: icon, name under it). A section only for links felt like a waste, so it is joined by two at-a-glance checks of the person's services (the person, 2026-12-13: "yea add 1 and 2 aswell").

## Decisions made with the person

1. **Place:** the Servers tab gets a segmented switch at the top, **Machines | Overview**, styled like the Library switch. The tab bar stays at five tabs. (The person picked "Switch in Servers tab".)
2. **Overview holds, top to bottom:** Quick Links, the service status board, health warnings.
3. **Health warnings are tappable** and open the exact page in that *arr's web UI where the warning is fixed (the person: "clickable somewhere where it takes you to that exact page in the arr instance so you can resolve it in there").
4. **Not now:** up/down dots on link tiles, disk space per root folder. **Dropped:** Wake-on-LAN (iOS needs Apple's multicast entitlement, which a sideloaded app can't get).

## Quick Links

```
[ 🔺 ]     [ ◆ ]     [ S ]     [ + ]
seedpool   TorrentL  Some…     Add
```

- A grid of tiles: the site's icon on a rounded square, its name under it (one line, truncated). Four columns on iPhone, adaptive on iPad.
- **Add:** a **+** tile at the end of the grid (and the toolbar **+** while Overview shows). The form has Address and Name. Leaving Name empty fills it from the page's `<title>` when the icon is fetched, falling back to the host name.
- **Long-press:** Edit, Copy Link, Refresh Icon, Delete (delete asks to confirm).
- **Reorder:** drag a tile onto another place in the grid.
- **Open:** in Safari through `openURL`, as Open Web UI does, so the person's indexer logins apply. *(My call, stated to the person: an in-app Safari view keeps separate cookies.)*
- **Icons, fetched like Opera, directly from the site and never through a third-party icon service:** load the page, read `<link rel="apple-touch-icon">`, then `rel="icon"`/`"shortcut icon"` (largest `sizes` wins, SVG skipped), then try `/apple-touch-icon.png`, then `/favicon.ico`. The image is cached on the phone (images are the one thing the app caches). When all fail, for example behind a Cloudflare check, the tile shows the first letter of the name on a colour picked from the name. Refresh Icon fetches again.
- **Storage:** the links (id, name, URL, order) are kept in `UserDefaults` as JSON. Nothing is secret. Icons are files in the caches folder, keyed by link id.
- With no links, the section shows only the **+** tile and a line "Add sites you open often, like your indexers."

## Service status board

One row per enabled server in Settings, grouped as Settings groups them:

```
● Sonarr          v4.0.15   42 ms   Fallback
● Radarr          v5.22     38 ms   Update 5.23
○ Lidarr          Not reachable
```

- Dot: green when it answered, red when not.
- Response time of the reachability check (the kind's own probe rule, the same check fallback URLs use).
- "Fallback" when the fallback address is active.
- Version and "Update available" for kinds that can tell: Sonarr, Radarr and Lidarr (`system/status` and `update`). Other kinds show reachability and time only. A module opts in through a new optional status hook on `ServiceModule` (default: none).
- Tap a row: opens that server's web UI at the active address (the same as the Settings Safari button). Tapping an "Update available" row opens its System › Updates page.
- Loaded fresh when Overview appears and on pull to refresh, and every 30 seconds while on screen, like Machines.

## Health warnings

- From each Sonarr, Radarr and Lidarr server's `health` endpoint (`api/v3/health`, Lidarr `api/v1/health`). Each entry has `source` (the check's class name), `type` (notice, warning, error), `message` and `wikiUrl`.
- Shown as cards: icon coloured by type (error red, warning orange, notice blue, as the *arr web UI does), the message, and the server's name. Errors first, then warnings, then notices.
- **Tap: opens the web UI page where it is fixed**, at the server's active address:

| `source` | Page |
|---|---|
| `Indexer…` checks (`IndexerStatusCheck`, `IndexerLongTermStatusCheck`, `IndexerRssCheck`, `IndexerSearchCheck`, `IndexerJackettAllCheck`, `IndexerDownloadClientCheck`), `RedactedGazelleCheck`, `PTPOldSettingsCheck` | `settings/indexers` |
| `DownloadClient…` checks, `RemotePathMappingCheck`, `ImportMechanismCheck` | `settings/downloadclients` |
| `ImportList…` checks | `settings/importlists` |
| `RootFolderCheck`, `RecyclingBinCheck`, `MountCheck`, `NamingConfigCheck` | `settings/mediamanagement` |
| `NotificationStatusCheck`, `SlackUrlCheck` | `settings/connect` |
| `ProxyCheck`, `ApiKeyValidationCheck`, `AllowedHostsCheck`, `OidcConfigurationCheck`, `PasswordResetTokenCheck`, `ReleaseBranchCheck` | `settings/general` |
| `UpdateCheck`, `PackageGlobalMessageCheck` | `system/updates` |
| `MovieCollectionRootFolderCheck` | `collections` |
| `RemovedSeriesCheck`, `RemovedMovieCheck`, `RemovedArtistCheck` | the library home (`/`) |
| anything else (`AppDataLocationCheck`, `SystemTimeCheck`, `SqliteVersionCheck`, `FpcalcCheck`, `PluginCheck`, unknown) | `system/status` |

- Long-press: **Open Fix Page** (the same as tap), **Learn More** (the `wikiUrl`, Servarr's wiki entry for that warning), **Copy Message**.
- The section is hidden when there are no warnings. A server that can't be reached appears on the status board, not here.
- Bazarr is left out for now; its health API is shaped differently.

## The switch

- The Servers tab always shows the switch, also with no Beszel set up. Machines keeps its "No Servers" empty state.
- The tab remembers the last choice.
- Built so the Machines screen (being changed on `feat/servers`) needs the smallest change: the switch and Overview sit in a new wrapper view, and the Machines content keeps its file.

## Approaches considered

- **Where:** a switch in Servers (picked); its own sixth tab (pushes Settings into More on iPhone); the top of Settings (mixed in with setup).
- **Opening links:** Safari (picked: keeps logins); an in-app Safari view (separate cookies, sign in again).
- **Icons:** straight from the site (picked: private); a Google/DuckDuckGo favicon service (simpler but tells a third party every indexer the person uses).

## Left to the builder

- Tile size and spacing, and the card style for status rows and warnings, following the existing card styles.
- How long an icon fetch waits (a few seconds) and the icon size kept.

## Decisions made while building
- A wrong or missing API key shows "Not signed in" on the status board (the reachability check needs no key, so the version call decides).
- Dragging a tile onto a later tile puts it in that tile's place (after it); onto an earlier tile, before it.
- Icons served as SVG are skipped (iOS can't draw them as images here). A site that gives no icon is remembered as such until Refresh Icon; editing a link's address fetches the new site's icon.
- Pull to refresh and the 30-second refresh can overlap; only the newest answer is shown.
