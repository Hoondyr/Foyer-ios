# Management parity: design

**Status:** full design. Scope and approaches agreed in the thread on 2026-12-09. Updated 2026-12-10 with every decision made while building phases 1 to 2d. Where a section below and "Decisions made while building" differ, the decisions section wins.

## Why
The person wants Foyer to replace the Sonarr and Radarr web UIs for everyday management, not just browsing. Today they still open the web UI for:
- fixing files (delete, wrong quality or language)
- checking what happened to a download (history, blocklist)
- finding what's missing
- changing how files are named and imported

They also want the app to work at home and away without editing URLs. Anything beyond this scope should be one tap away in the web UI, not rebuilt.

## Goals
1. **Fallback URLs.** Each service gets a main URL and an optional fallback URL. The app switches between them on its own.
2. **Files and details.** For both services:
   - Every file the server knows about, with all the information the web UI shows (see "File cards").
   - Delete files (one or many).
   - Edit a file's quality, languages, release group and (Sonarr) release type.
   - Rename preview and rename.
   - Refresh & scan.
   - Edit a series or movie (monitoring, profile, type, path with move, tags).
   - A mass editor on the library tabs.
3. **History, Blocklist, Missing.**
   - History covers both servers and also each series or movie. Grabs can be marked as failed.
   - *(Blocklist dropped by the person on 2026-12-10: it's reached through the web UI.)*
   - Missing: per service, with search per item and for everything.
4. *(Dropped by the person: media management settings are reached through the web UI link.)*
5. **Open Web UI.**
   - One tap from each instance in Settings, with quick links to the web UI sections the app doesn't cover.
   - *(Changed by the person in 2c: no longer on the series and movie screens, see section 5.)*

## Non-goals
These are left to the web UI, reached through the "Open Web UI" links:
- Cutoff Unmet. The person doesn't use it.
- Profiles and custom formats: quality profiles, delay profiles, release profiles, custom formats, quality definitions.
- Indexers, download clients, import lists, notifications, metadata, remote path mappings, tags management.
- System: health, tasks, backups, updates, logs, general settings.
- Radarr collections, discover and credits.
- *(My call, flagged for the person)* Importing an existing library from disk. It's a one-time setup task with a folder browser and bulk lookups, so it gets a web UI link instead.

## Anti-goals
- Deleting anything without a confirmation that names what goes. That covers files, blocklist entries, a cleared blocklist, and series or movies from the mass editor.
- A slow app away from home. The fallback must not add a delay on every request.
- Losing server fields the app doesn't model. Every write sends the server's own JSON back with only the changed fields replaced, as the app already does.
- Swipe actions. The person's standing rule: buttons and long-press menus only.

## Approaches (chosen with the person)
- **Fallback URLs: A, probe and remember (chosen).**
  - Try the main URL with a short probe. Use the fallback if the probe gets no answer. Remember the working URL until the network changes.
  - B, falling back per request on failure, was rejected because every request would be slow away from home.
  - Switching by Wi-Fi network name was ruled out, because a sideloaded app can't read it.
- **Files: A, inside the series and movie screens (chosen).**
  - Movie screen: a Files section.
  - Series screen: a Files row that opens a Files screen grouped by season.
  - Cards with long-press actions.
  - B, a separate dense table like the web UI's Manage Episodes, was rejected because it doesn't fit a phone.
  - *(Builder's refinement)* A season can hold dozens of files, so the series screen links to a Files screen instead of listing every file inline. Episode rows also get "File Details" in their long-press menu.
- **History, Blocklist, Missing: A (chosen).**
  - Activity gets a segmented switch: Queue, History *(Blocklist dropped on 2026-12-10)*. Each covers every enabled instance.
  - Missing opens from a toolbar button on the Series and Movies tabs.
  - Per-item history shows on the detail screens.
  - B, a sixth "Wanted" tab, was rejected because the tab bar is full.

## 1. Fallback URLs

**Instance:** `ServiceInstance` gains `fallbackURL: URL?`. It decodes as absent for saved instances, so existing setups keep working.

**Instance editor:**
- A "Fallback URL (optional)" field under the URL, with the same normalisation as the main URL.
- "Test Connection" tests both URLs and reports each one.

**Choosing a URL** (a new `FailoverConnectionProvider` behind the existing `ConnectionProvider` protocol):
- No fallback → the main URL, exactly as today.
- Otherwise, probe with `GET /ping` (unauthenticated on both servers) and a 2-second timeout:
  - the remembered URL first, else the main URL
  - then the other URL
- The first URL that answers wins and is remembered per instance.
- If neither answers, use the main URL, so the normal error shows.
- The remembered choice lasts until either:
  - the network path changes (`NWPathMonitor`: Wi-Fi ↔ cellular, VPN on or off), or
  - the app returns to the foreground.
- Within that time, a choice older than 30 seconds is re-probed once (2-second limit) before it is used. A dead URL then costs at most one short probe.
- Probes for the same instance are shared, so screens loading together probe once.

**Settings list:** a server row shows the address in use. When the fallback is in use, it also shows an orange "Using fallback" under the name.

## 2. Files and details

### File cards
One card per file.
- **Shown:**
  - relative path
  - quality, plus "Proper" or "Repack" when the revision says so
  - custom formats as chips, and the custom format score (signed, like "+307")
  - (Sonarr) release type: "Single Episode", "Multi-Episode" or "Season Pack"
  - languages and release group
  - size and date added
  - a media info line: video codec, resolution, dynamic range (HDR10, DV…), audio codec and channels, audio languages, subtitle languages, runtime
  - (Sonarr) the episodes the file covers, such as "E5–E6"
- **Tap** opens File Details: every field above, plus full media info (bitrates, bit depth, fps, scan type, stream count) and the full path.
- **Long-press:** Edit, Copy Path, Delete.

### Where files appear
- **Movie screen:** a "Files" section with the card(s), plus extra files if the server lists any.
- **Series screen:** no Files row. The ••• menu has "Files", which opens the Files screen with every season. Each season's long-press menu has "Season Files", which opens it for that season only.
  - Sections per season, newest season first, specials last. Each section header has a file count and size.
- **Episode rows:** "File Details" in the long-press menu when the episode has a file. It opens as a sheet.

### Selecting and bulk actions
- Files screen and movie Files section have a "Select" toolbar mode with checkboxes.
- Bulk actions: "Edit N Files" and "Delete N Files", as floating buttons at the bottom with no bar or blur behind them.
- One edit form covers all four bulk "Set" actions: a field the files don't share starts as "Unchanged", and only changed fields are sent.

### Edit file
A form with quality, languages, release group and (Sonarr) release type.
- It reuses the manual import pickers (quality definitions, languages).
- Save sends `PUT api/v3/episodefile/bulk` (or `moviefile/bulk`) with the server's file JSON and only the changed fields replaced.

### Delete
- Confirmation: "Delete 3 files from disk?". The message gives the count and total size, then up to 3 file names and "and N more".
- One file: `DELETE episodefile/{id}`. Several: `DELETE episodefile/bulk` with `{"episodeFileIds": […]}`. Radarr uses `moviefile/{id}` and `moviefile/bulk` with `movieFileIds`.
- Episodes whose file is deleted then show as missing. The detail screen reloads.

### Rename
- The series or movie ••• menu gets "Rename Files".
- **Preview:** `GET api/v3/rename?seriesId=` (Radarr: `?movieId=`). It shows each existing path → new path with checkboxes, all checked.
- If nothing needs renaming, it says so ("Nothing to Rename"). When only the folder changes, the rows show whole paths instead of file names.
- "Rename N Files" sends the command `{"name":"RenameFiles","seriesId":…,"files":[ids]}` (Radarr: `movieId`). It is followed in the banner like searches.

### Refresh & scan
- In the ••• menu, replacing the plain Refresh. Pull to refresh stays a quick reload.
- Sends the command `RefreshSeries {seriesId}` (Radarr: `RefreshMovie {movieIds:[id]}`), tracked in the banner. The screen reloads when it ends.

### Edit series or movie
A form sheet from the ••• menu ("Edit"). Save is disabled until something changes, and also while the folder name is empty.
- **Sonarr:** monitored, monitor new seasons (all or none), quality profile, series type (standard, daily, anime), season folders, path (root folder picker plus folder name), tags.
- **Radarr:** monitored, minimum availability, quality profile, path, tags.
- **Tags:** pick from `GET api/v3/tag`. Type a new name to create it with `POST api/v3/tag`. Typed names are lowercased with spaces turned into dashes ("Kids TV" becomes "kids-tv"), and a name that matches an existing tag reuses it.
- **Path:** a root folder picker plus a folder name. Paths keep the server's own separator, so Windows servers get backslashes, drive roots such as `D:\` included.
- **Changing the path:** asks "Move files to the new folder?" with Move, Don't Move and Cancel. Save sends `PUT api/v3/series/{id}?moveFiles=true|false`, using the raw-JSON patch the app already uses (Radarr: `movie/{id}`).

### Mass editor
Series and Movies tabs get a "Select" button next to Sort and Filter, with checkboxes on the rows. Select All picks the rows shown; earlier picks hidden by search stay selected. Two floating buttons sit at the bottom, with no bar behind them:
- "Edit N", a menu with: Monitor, Unmonitor, Quality Profile, Root Folder (asks Move files?), Tags (add, remove or replace), (Sonarr) Series Type and Season Folders, (Radarr) Minimum Availability
- "Delete N" (red), which opens a sheet that lists every selected title, with "Delete Files" and "Add Import List Exclusion" toggles (both off to start). Its wording says whether files are deleted or stay on disk.

The calls are `PUT api/v3/series/editor` and `DELETE api/v3/series/editor` (Radarr: `movie/editor`), with `applyTags: add|remove|replace`. Only the field being changed is sent. Radarr's delete flag is `addImportExclusion`; Sonarr's is `addImportListExclusion`.

### Open in Web UI
*(Changed by the person on 2026-12-10.)* Not on the series or movie screens: it cluttered the ••• menu. The web UI opens from Settings instead (section 5).

## 3. History, Blocklist, Missing

### Activity switch
A segmented control under the title: **Queue | History**. It remembers the last choice. *(Blocklist was dropped by the person on 2026-12-10.)*

### History
- Covers every enabled instance, newest first.
- Loads 50 per instance per page, merges by date, and loads more when the end scrolls into view (like the calendar).
- Each row shows:
  - an event icon and label: Grabbed, Imported, Download Failed, File Deleted, File Renamed or Ignored
  - title (series and episode code, or movie and year)
  - quality, date and source (indexer for grabs, download client for imports)
- Tap opens a detail sheet with every field the event carries (the server's `data` object as label–value rows).
- Long-press on a Grabbed event: "Mark as Failed" (`POST api/v3/history/failed/{id}`), with a confirmation that says it will blocklist the release and search again.
- A filter menu by event type, matching the web UI's filters.
- Pull to refresh. No timer.

### Per-item history
- Series and movie screens get a "History" section with the latest 5 events and "Show All".
- Endpoints: `history/series?seriesId=&includeEpisode=true` and `history/movie?movieId=`.
- Episode rows get "History" in their long-press menu (`history?episodeId=`).

### Blocklist (dropped)
*Dropped by the person on 2026-12-10: they have never used it and use the web UI when needed. The text below is kept for reference only.*
- Covers every instance and is paged.
- Rows show the release title, series or movie, quality, date, indexer and message.
- Long-press: Remove (`DELETE blocklist/{id}`).
- Toolbar "Clear All" confirms first ("Clear 23 blocked releases from Sonarr and Radarr?"), then sends `DELETE blocklist/bulk` per instance with every id.

### Missing
- A toolbar button ("Missing") on the Series and Movies tabs opens the Missing screen for the instance selected there.
- **Sonarr:** `wanted/missing?includeSeries=true&monitored=true`, sorted by air date, newest first, paged. Rows show the series, episode code and title, and air date.
- **Radarr:** `wanted/missing?monitored=true`. Rows show the movie, year and release dates.
- Each row has a search button, and its long-press menu has: Search, Interactive Search, Unmonitor, Open Series or Movie.
- Toolbar "Search All" confirms first, then sends `MissingEpisodeSearch` (Radarr: `MissingMoviesSearch`), tracked in the banner.
- *(Added by the person on 2026-12-11)* Toolbar "Manual Import", as in the web UI: pick a folder on the server (typed path, browse, favourite and recent folders kept on the phone), then Interactive Import (the existing import editor, fed from that folder) or Move Automatically (`DownloadedEpisodesScan` / `DownloadedMoviesScan` with the path).

### Structure
- History and blocklist items are cross-service, like the queue. Their models and aggregation live in Core next to `ActivityItem`.
- Modules supply them through new `ServiceModule` hooks, which default to nil.

## 4. Media management settings — dropped
The person dropped this on 2026-12-09. Naming, media management and root folders are reached through the web UI links in section 5.

## 5. Open Web UI
- Each server row in Settings has a Safari button on its right that opens the web UI at the active URL (main or fallback).
- Tapping the server opens its editor, which has a "More in the Web UI" section linking to the main sections, opened in Safari at the active URL:
  - Media Management, Profiles, Custom Formats, Indexers, Download Clients, Import Lists, Connect, Tags and System
  - (Radarr) Collections and Discover
  - Library Import

## Versions
- Sonarr v4+ and Radarr v5+, the same as manual import.
- Fields that differ by version are read leniently, and absent ones are hidden.

## Delivery
Each phase gets its own plan and merges to main when its CI is green, so the person can test along the way. Status on 2026-12-11 (the module framework docs are done; next up is step 12, navigation for more services):
1. Phase 1: fallback URLs. **Done.**
2. Phase 2a: file cards, Files screen and section, file details, delete. **Done.**
3. Phase 2b: edit file, rename, refresh & scan. **Done.**
4. Phase 2c: edit series or movie, tags, web UI links on Settings. **Done.**
5. Phase 2d: mass editor. **Done** (plan `docs/superpowers/plans/2026-12-10-parity-2d-mass-editor.md`).
6. **Polish pass 1**, right after 2d: fix every item marked "Fix" in the deferred-issues list that exists at that point. **Done** (plan `docs/superpowers/plans/2026-12-10-polish-pass-1.md`).
7. Phase 3a: Activity switch and History, global and per item, plus mark as failed. **Done** (plan `docs/superpowers/plans/2026-12-10-parity-3a-history.md`).
8. ~~Phase 3b: Blocklist.~~ **Dropped by the person** on 2026-12-10; the web UI covers it.
9. Phase 3c: Missing, plus manual import from a folder. **Done 2026-12-11** (plan `docs/superpowers/plans/2026-12-11-parity-3c-missing.md`).
10. **Final polish pass**: fix the "Fix" items added since polish pass 1. **Done 2026-12-11** (plan `docs/superpowers/plans/2026-12-11-final-polish-pass.md`).
11. **Module framework docs** (asked for by the person, written once Sonarr and Radarr are fully featured). **Done 2026-12-11**: `docs/modules/adding-a-service.md` and `docs/modules/arr-shaped-services.md`, linked from CLAUDE.md (design `docs/superpowers/specs/2026-12-11-module-framework-docs-design.md`). No code, two documents that use Sonarr and Radarr as the worked example:
    - A general module framework: how a new service module is laid out (Core / UI targets, `ServiceKind`, instances and Keychain, the provider and fallback URLs, `HTTPClient` and typed errors, raw-JSON writes, `FeedbackCenter`, list/detail/edit patterns, web UI links, test fixtures and the RED-on-CI loop). General rules to follow, not an arr template, because many future services (qBittorrent, Overseerr, Autobrr…) don't work the arr way.
    - A separate, more detailed arr-adjacent doc for services that share the *arr API shape (for example Prowlarr): what can be reused directly from LibraryManagerCore and what differs.

12. **Navigation for more services** (asked for by the person). **Design approved 2026-12-11** (phases 12a: Library tab, switch and grid option, **built 2026-12-11** with plan `docs/superpowers/plans/2026-12-11-parity-12a-library-tab.md`; 12b: multi-server ticks, built on `feat/multi-server` with plan `docs/superpowers/plans/2026-12-11-parity-12b-multi-server.md`, plus the Manual Import, empty-filter and profile-chip changes on `fix/manual-import-mode`). **Done 2026-12-12: merged into main after the person approved the build**: `docs/superpowers/specs/2026-12-11-navigation-design.md` (one Library tab with a per-service switch and multi-server ticks; Bazarr inside shows and movies; a later Servers tab for Beszel, Portainer and SSH). Original ask:
    - A unified Library screen that shows Sonarr and Radarr (and later Lidarr and others) together, with a service toggle like the Calendar's filter, so the tab bar doesn't fill up with one tab per service.
    - How the app shows services that aren't libraries at all, such as qBittorrent, and maybe SSH later: where they live in the navigation and how they're reached.

12c. **Deferred-issues pass** (the person, 2026-12-12): after the person approves the final 12b test build, fix any items marked "Fix" in `deferred-issues.md` that are still open, before step 13. **Done 2026-12-12** (plan `docs/superpowers/plans/2026-12-12-parity-12c-deferred-pass.md`): #44 to #47 and #50 to #53 fixed. #48 and #49 (fix if seen) and #54 (tidy) stay open. Merged with 12b.
13. **Update the module docs** (the person, 2026-12-12): once 12b is merged, update `docs/modules/adding-a-service.md` and `arr-shaped-services.md` with what 12a/12b changed (Library switch sections, multi-server ticks, instance-keyed identity). **Done 2026-12-12**: navigation is now settled in both guides. They also cover server ticks, per-server identity, merged loads with each answer carrying its server, the Release-build test step, empty states, paired buttons, Manual Import modes and the profile chip. The merge rule now matches CLAUDE.md.
14. **Lidarr and Bazarr in parallel** (the person, 2026-12-12): after step 13, each in its own thread with its own spec and plan, since they touch different parts (Lidarr: a new Library section; Bazarr: a section inside series/movie detail screens). Bazarr spec: `docs/superpowers/specs/2026-12-12-bazarr-design.md` (**done**, merged into main 2026-12-12 after the person tested it: "works great"). Then the Servers tab (Beszel, Portainer, SSH): spec `docs/superpowers/specs/2026-12-12-servers-design.md`, approved 2026-12-12, built on `feat/servers` as S1 to S7. S1 (Beszel) **done**, merged into main 2026-12-13. S2 (Portainer containers) plan: `docs/superpowers/plans/2026-12-13-servers-s2-portainer-containers.md`, **done**, merged into main 2026-12-13. S3 (stacks and the tile grid, plan `docs/superpowers/plans/2026-12-13-servers-s3-portainer-stacks.md`) **done**, merged into main 2026-12-13. S4 (images, volumes, networks and Updates, plan `docs/superpowers/plans/2026-12-13-servers-s4-images-volumes-networks-updates.md`) **done**, merged into main 2026-12-14 after the person approved it ("server looks good"). S5 (SSH terminal, SSH Keys, container console, and the Updates tile always showing a count; plan `docs/superpowers/plans/2026-12-14-servers-s5-ssh-terminal.md`) **done**, merged into main 2026-12-18 after five test rounds (the person: "ssh looks great go ahead"). S6 is in three parts on `feat/servers-s6`: S6a (live CPU, RAM and temperature over SSH, plan `docs/superpowers/plans/2026-12-18-servers-s6a-live-numbers.md`) **done**, merged into main 2026-12-18 after the person approved it ("Looks great"); S6b (Processes, Power, System Updates; plan `docs/superpowers/plans/2026-12-18-servers-s6b-processes-power-updates.md`) **done**, merged into main 2026-12-18 ("Looks great and works nice"); then S6c (Systemd, System Logs, Cron Jobs, Authorized Keys, tmux, plus removing the machine screen's web link button): S6c1 (tmux, Authorized Keys, Cron Jobs; plan `docs/superpowers/plans/2026-12-18-servers-s6c1-tmux-keys-cron.md`) **done**, approved 2026-12-19 ("looks great") and merged into main; its round 2 added the terminal picker, per-terminal Close, tmux Rename in the 3-dot menu and pasting any public key; then S6c2 (Systemd, System Logs; plan `docs/superpowers/plans/2026-12-19-servers-s6c2-systemd-logs.md`) **done**, approved 2026-12-19 ("looks great") and merged into main. Next: the Home tab work, then S7 (Snippets), Tracearr.
    - **Lidarr:** design approved 2026-12-12 (`docs/superpowers/specs/2026-12-12-lidarr-design.md`), built on `feat/lidarr` as two test builds: 14a (Music section, artist and album screens, Add, Edit, Calendar and Activity rows) and 14b (files, rename, interactive search, manual import, mass editor, Missing). Add searches artists only (the person, 2026-12-12). 14a approved by the person 2026-12-12 ("Looks good"). Missing posters were fixed with a fallback to the public copy, and the app now uses the server's 500px copies. Add search speed comes from Lidarr's metadata service, the same as the web UI. 14b followed, with missing music art from Apple Music and Deezer, then the newest album's cover. **Done**: merged into main on 2026-12-12 after the person tested it ("look great"). Lidarr lessons are in `docs/modules/arr-shaped-services.md`.

15. **Undo** (the person, 2026-12-12, from the brainstorm): after Lidarr and Bazarr, a short Undo banner after reversible changes (monitor toggles, profile changes, mass edits) that restores the previous values. Deletes keep their confirmation and have no undo.
16. **Add from a link via share sheet** (the person, 2026-12-12): much later. A real share extension is fine even though it uses an extra App ID on AltStore.
17. **Overview in the Servers tab** (the person, 2026-12-13): a Machines | Overview switch; Overview has Quick Links (bookmark tiles with site icons, mainly for indexers), a service status board and *arr health warnings that open the page where each is fixed. Spec `docs/superpowers/specs/2026-12-13-overview-design.md`, plan `docs/superpowers/plans/2026-12-13-overview.md`, built on `feat/overview` in its own thread, alongside the Servers work. Design approved 2026-12-13. **Done**: merged into main on 2026-12-13 after the person tested it ("overview looks good").
18. **Downloads on detail screens** (the person, 2026-12-14): episode rows, the season header, the movie screen and album screens show live queue state (Downloading with progress, Queued, …) in Activity's colours instead of "Missing", polling that item's queue every 5 s while open. Spec `docs/superpowers/specs/2026-12-14-detail-downloads-design.md`, plan `docs/superpowers/plans/2026-12-14-detail-downloads.md`, built on `feat/detail-downloads` in its own thread. Design approved 2026-12-14. **Done**: merged into main on 2026-12-14 after the person tested it ("download status looks good").
19. **Pull to refresh asks the download client** (the person, 2026-12-14): pull to refresh on Activity and on series, movie, artist and album screens sends RefreshMonitoredDownloads first, like the web UI's Queue refresh, so the queue is current. Plan `docs/superpowers/plans/2026-12-14-queue-refresh.md`, built on `feat/queue-refresh`. **Done**: merged into main on 2026-12-14 after the person tested it ("looks good").
20. **Purple bar for downloads in the Library** (the person, 2026-12-14): a series' progress bar (list and grid) turns purple while any of its episodes is in the queue, and a movie's status turns purple "Downloading", like the Sonarr and Radarr web UIs. Plan `docs/superpowers/plans/2026-12-14-library-downloading.md`, built on `feat/library-downloading`. **Done**: merged into main on 2026-12-14 after the person tested it ("looks good").
21. **Manual Import matching and the Missing reload loop** (the person, 2026-12-14): Missing opened from the Lists menu kept reloading itself (now pushed onto the path); Unknown is exclusive in language pickers; Manual Import gets search, A to Z order, nothing selected at first, and Sonarr's filename match as soon as a series is picked; no season or episode monitor toggles under an unmonitored series. Plan `docs/superpowers/plans/2026-12-14-manual-import-matching.md`. **Done**: merged into main on 2026-12-14 after the person tested it.
22. **Confirmation popups point at what was tapped** (the person, 2026-12-14): every confirmation hung on a whole screen floated at the top pointing at the wrong thing; all now hang on the row, card or button that asked. Plan `docs/superpowers/plans/2026-12-14-dialog-anchors.md`, built on `fix/dialog-anchors`. **Done**: merged into main on 2026-12-14 after the person tested it ("looks good").
23. **Manual Import layout** (the person, 2026-12-18): the sheet's two big floating buttons and spare space go; Import moves to the top bar. Plan `docs/superpowers/plans/2026-12-18-manual-import-layout.md`, built on `fix/manual-import-layout`. **Done**: merged into main on 2026-12-18 after the person tested it.
24. **Home tab** (the person, 2026-12-19): Home replaces the Servers tab and is the first tab. It shows upcoming releases as a sideways poster strip, the live downloads, Storage (Beszel drives), machines, warnings, Quick Links and the status board as cards that services hand in, which can be reordered and hidden in an Edit Home sheet. Spec `docs/superpowers/specs/2026-12-19-home-design.md` (approved 2026-12-19; plan written once S6c2 merges). To be built on `feat/home` after Servers S6c2 merges and before S7.
Deferred review findings are tracked in `/mnt/project-files/foyer/deferred-issues.md`, each labelled "Fix" or "Not worth fixing". New minors from each phase's final review are added there.

## Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies, except one SSH library for the later Servers phase (the person, 2026-12-11) and SwiftTerm for the SSH terminal screen (the person, 2026-12-12). CI on GitHub Actions is the authority.
- TDD with a failing test on CI first.
- No swipe actions.
- Haptics and banners go through `FeedbackCenter`. A sheet needs its own `.feedbackBanner()`, because the root banner sits under sheets.
- Writes use the raw-JSON round trip.
- Core and SharedUI stay independent of LibraryManagerCore, using hooks as with manual import.

### Standing rules from the person
- Plain names. No trailing "…" on buttons or menu items.
- In-progress status text (toasts like "Searching X…") keeps its trailing "…", the Apple convention (the person, 2026-12-12).
- No cached data at launch: lists (library, queue, calendar) always load fresh so it is clear they are up to date; only images are cached (the person, 2026-12-12, declining brainstorm idea 8).
- Bottom action buttons float. No blur bar behind them.
- Status colours follow Sonarr and Radarr wherever that makes sense (see "Decisions made while building").
- Posters and backdrops come only from the server. No TMDB or other fallback.
  - One exception (the person, 2026-12-12): music art Lidarr has none for comes from Deezer, matched by MusicBrainz ID only, with a switch in the Lidarr server editor (on by default). Only the IDs are sent. See the Lidarr spec, "Missing art from Deezer".
- Each phase gets a plan before code. Replies name the skills used.
- Each phase is fast-forwarded to main once its CI is green and the person has said they're happy with the branch's test build (no pull request). Fixes found while testing stay on the same branch until then. The push itself builds the IPA, so no manual build is started (a manual run cancels the push run and starts over).
- Never cut a CI run short (the person, 2026-12-14: "we are wasting a lot of CI time by just cancelling things when they are almost done"). Don't push to a branch while its run is going; batch commits into one push after it finishes. Before fast-forwarding main, check main has no run in progress. Never cancel or restart a nearly done run.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. No session links.
- Branches get meaningful names (`feat/history`, `fix/polish-1`), never an auto-generated `claude/project-…` name (the person, 2026-12-10).
- Every important decision, preference or change of direction is written into this spec and the current phase plan as it is made, not left in chat.

## Left to the builder
- Exact layouts of cards, forms and sheets, following the existing card and form styles.
- How the tokens help sheet is laid out.
- The page sizes for history, blocklist and missing (around 50).

## Calls made after the builder check *(my calls)*
- **What counts as an answer:** a probe only counts when `/ping` returns a success status. So a captive portal, or another machine at the same LAN address, can't win.
- **Remembered URL:** when the network changes or the app returns to the foreground, the remembered URL isn't thrown away. It becomes the first one probed.
- **Screens already open:** today a screen resolves its connection once and keeps it. Screens and sources will instead ask the provider each time they load, so an open screen picks up a switch on its next refresh.
- **Testing the URLs:** the instance editor reports each URL's test result. It still saves when only one of them works.
- **Importing an existing library:** handled through the web UI link (see Non-goals). This needs the person's OK.

## Decisions made while building
These record what was actually built or agreed after the design above. Where they differ from a section above, they win.

**Fallback URLs (phase 1)**
- The probe asks main and fallback at once: main wins if it answers within 2 s, otherwise the fallback wins once it answers (it gets 8 s, since a VPN can be slow at first). A chosen URL is rechecked every 30 s by asking only that URL; when neither answered, the next recheck comes after 5 s.
- Probe `/ping` requests bypass the URL cache so a stale answer can't win.
- Settings shows "Using fallback" under an instance when the fallback is active. There are no "Home" and "Remote" labels.

**Posters and backdrops**
- Loaded through the server's `api/v3/mediacover` with the API key, at the active URL. Server only, never TMDB.
- The detail backdrop is darkened with a top-to-bottom gradient (black at 0.2, 0.35, 0.85) and the title has a shadow, so the title stays readable on bright art.

**Detail screens (2a to 2c)**
- The ••• menu order is: Refresh & Scan, Edit, Files (series only), Rename Files, Delete.
- Open Web UI is not on the detail screens.
- Series: "Files" in the ••• menu opens the Files screen grouped by season. Each season has "Season Files". Episode rows have "File Details" in their long-press menu.
- Movies: a Files section on the detail screen.
- File cards have long-press "Edit, Copy Path, Delete". Bulk file actions use one edit form and floating buttons.

**Web UI (2c, changed by the person)**
- Each server row in Settings has a borderless Safari button on its right that opens the web UI at the active URL.
- The instance editor keeps a "More in the Web UI" section with section links.

**Edit series or movie (2c)**
- Save is disabled until something changes and the folder name is not empty.
- Changing the root folder or folder asks "Move files to the new folder?".
- Tags: typing a new name creates the tag. Names are saved the way the servers accept them: trimmed, lowercase, spaces turned into dashes. A typed name that matches an existing tag after that uses the existing tag.
- Paths keep the server's separator. A Windows path (backslash or a drive like `D:`) is joined with a backslash.

**Status colours**
- Series progress bar: green when ended and complete, blue when continuing and complete, red when episodes are missing, orange when unmonitored.
- Activity: downloading is purple.
- Any new status colour copies Sonarr or Radarr where they have one.

**Mass editor (2d)**
- Library tabs get a Select button in the toolbar, shown as a checkmark-circle icon like + and Filter (the text button took too much room; chosen by the person). Then Select All / Deselect All and Done. Select All adds every visible item to the selection.
- Floating "Edit N" (a menu: Monitor, Unmonitor, Quality Profile, Root Folder, Tags, then Series Type and Season Folders On/Off for Sonarr or Minimum Availability for Radarr) and a red "Delete N", both disabled at 0.
- Each edit opens a small sheet. A root folder change then asks "Move files to the new folder?".
- Tags sheet has an Add / Remove / Replace switch.
- Delete opens a sheet listing every title, with "Delete Files" and "Add Import List Exclusion" toggles and a red Delete button.
- On success the selection ends and the list reloads with a banner ("Updated N series", "Deleted N movies"). On failure the selection is kept and the error shows.

**Select-mode buttons (after 2d testing)**
- Floating buttons show only the count: "Edit N" and "Delete N", on the library tabs and on the series Files screen alike.
- Edit uses the plain glass style, like Done and Select All. Delete stays red and prominent; red is the only accent.

**Adding series and movies**
- "Start Search Now" is off by default (changed by the person after 2d).

**Polish pass 1**
- File cards and File Details: a file of unknown quality reads just "Unknown". Custom formats and the score show only as chips, not again as rows. Long format chips truncate inside the card.
- Edit File: each changed field has a Reset button back to where it started ("Unchanged" when the files differ). The language list leaves out Radarr's "Any" and "Original". A swipe down can't throw away an edit.
- Edit Series and Edit Movie load profiles, root folders and tags each on their own, so one failing list doesn't empty the others.
- Save buttons and the mass editor ignore a second tap while a change is being sent.

**Process**
- CI skips pushes that change only `docs/`, Markdown files or `.superpowers/`. GitHub checks every file in the push, so a fast-forward that brings code to main still builds, even when its last commit is docs only.
- Deferred review findings live in `/mnt/project-files/foyer/deferred-issues.md`, labelled "Fix" or "Not worth fixing". A polish pass after 2d and a final polish pass at the end fix the "Fix" items.

**History (3a)**
- Blocklist is dropped entirely (the person, 2026-12-10). Activity's switch is just Queue | History, and there is no Phase 3b. Missing is next after 3a.
- History pages each server on its own, 50 at a time, and shows items only down to where every server with more pages has loaded, so a later page never slots in above rows already shown. A record that moves to the next page because a new event arrived isn't shown twice.
- A load cut short by leaving the screen isn't treated as a server failure: that server keeps paging. A server that really fails while paging stops paging until the next pull to refresh, and is named in the banner.
- Activity: a segmented Queue | History switch under the title, remembered. History has a filter menu (All, Grabbed, Imported, Failed, Deleted, Renamed, Ignored), remembered, with a filled icon when not All.
- Rows show the event, date, series or movie (Activity only), episode, release name, and quality · source (indexer for grabs, download client otherwise). Tapping opens every field the server keeps; long-press has Copy Release Name and, on grabs, Mark as Failed.
- Mark as Failed asks first: "The release is blocklisted so it won't be grabbed again. Sonarr then searches for another if Redownload Failed is on."
- *(After testing, 2026-12-11)* History rows are laid out like queue rows: the event icon in its own column, and the series or movie on the first line next to the date. The event (and episode) goes on the line under it, so the title no longer sits on a row of its own. On a series screen the first line is the episode; on a movie screen it is the event.
- *(After testing)* The details sheet's Event row is a plain icon and text (a Label there made the row very tall), and its Mark as Failed button has no icon, so it reads all red instead of a blue icon next to red text.
- *(Reported 2026-12-11, fixed in the 3c branch)* Pull to refresh on Activity made the screen jump: the Queue | History switch sat in a pinned top bar while the large title stretched down under it. The switch is now the first row of each list, so it moves with the title like the other screens.
- Series and movie screens end with a History section (latest 5, Show All). Episode rows have History in their long-press menu, opening a sheet.
- The plan's builder calls were approved with the plan: the switch and the event filter are remembered; the queue only refreshes while Queue is shown; colours copy the web UI (grey, red for Download Failed); "File Missing" for files deleted because they were missing from disk; Mark as Failed on Grabbed events wherever history shows.

**Missing (3c)**
- The plan's builder calls were approved with it (2026-12-11): a leading Missing button (`exclamationmark.magnifyingglass`) on the Series and Movies screens, hidden in Select mode; rows with a small poster that open the series or movie, a search button on each row, and a long-press menu with Search, Interactive Search, Unmonitor and Open; the count as the subtitle; Search All asks first and is off at 0.
- Missing pages 50 at a time like History. After Unmonitor removes a row, the next page is fetched one page back so a record that moved up isn't skipped; rows seen twice are dropped.
- Manual Import from any folder on the server (the person asked for it, 2026-12-11) is a toolbar button on both Missing screens. It opens a folder sheet: a path field (browsing follows it when you press Return), a Browse list with "..", and Favourites and Recent (10) kept on the phone for each server. Interactive Import opens the import editor as a sheet over it, and both close when the import starts; Move Automatically asks first, closes the sheet and follows the command in the banner.
- Activity's Queue | History switch is the first row of the list rather than a pinned bar, so pull to refresh no longer makes the screen jump (reported by the person, 2026-12-11).
- *(After testing, 2026-12-11)* A search that grabs nothing ("No suitable release found") shows the red X like other negative outcomes, not the green tick. Standing rule from the person: anything negative gets an X.
- *(After testing)* The folder sheet's Interactive Import and Move Automatically buttons are equal width with no icons, so each stays on one line.

**Final polish pass**
- Empty lists sit in a scroll view, so every screen that uses the shared loading view (and an item's History screen) can be pulled to refresh when empty.
- Switching the history filter clears the old rows and the old error banner and shows loading until the new rows arrive. Reloading with the same filter keeps the rows on screen.
- Mark as Failed is only ever sent for grabs, from Activity and from detail screens.
- A series or movie opened from Missing has its own route. A delete reloads Missing, and a change or delete also reaches the Series or Movies list behind it. Episodes whose series is gone have no link.
- The single-episode search banner from Missing names the series ("Severance S02E05").

**Module framework docs**
- The reader is mainly a future thread building a new service (the person, 2026-12-11), so the docs are numbered rules with pointers to real files, not a tutorial, and there's no template module.
- Where a non-library service shows up, and sign-in that isn't an API key, are left to step 12 and marked so in the docs. Today `ServiceModule` only offers library-style hooks, and `Connection`, `HTTPClient` (`X-Api-Key`), `URLProber` (`/ping`) and the server form assume an API key.
- Shared arr endpoints hard-code `api/v3`. Prowlarr, Lidarr and Readarr use v1, so the arr guide makes the version a parameter the first step before any reuse.

**Detail screen top bar**
- *(The person, 2026-12-11)* Series and movie detail screens show no name in the top bar, at the top or when scrolled. The header already shows the full name, and the bar's buttons left too little room, so names were cut off or missing. A mockup of a fading title (centred, or beside the back button on up to 2 lines with fewer buttons) was shown; the person chose no title at all. The title stays set (hidden by an empty `.principal` toolbar item) so the back button's long-press history still names the screen. Branch `fix/detail-title`.

**Library tab and grid (12a)**
- The plan's builder calls were approved with it (2026-12-11). Tabs are Library (`books.vertical`), Calendar, Activity, Settings.
- The Series | Movies switch is a segmented control, the first row of the list (or the top of the grid), like Activity's switch. It shows only services with an enabled server, in registration order, and is hidden with one. The last pick is remembered (`library.section`); a gone service falls back to the first.
- While a section is loading, can't reach its server, or is empty, the switch sits above the content so you can always switch away.
- Each section keeps its own navigation stack alive. *(Changed after testing)* Every section is built and loaded when the Library opens, so the first switch doesn't stutter. Switching away ends Select mode in the section you leave.
- With no services, the Library tab says "No Services. Add a server in Settings."
- Modules add a `LibrarySection` (`librarySection(for:context:)`) instead of a tab.
- List or Grid is a "Layout" picker at the top of Sort and Filter, default List. *(Changed after testing, 2026-12-11, the person)* It is **one setting for every section** (`library.layout`): changing it in Movies changes Series too.
- Grid: adaptive columns at least 105 points wide, three per row on iPhone. A card is the poster, the title on one line and one status line: a progress bar tinted like the list for series; Downloaded (green), Missing (red), Not downloaded or Not released (grey) for movies. Unmonitored items get a small `bookmark.slash` badge on the poster; Select puts a tick circle on the poster's top-right corner. Tap, long-press and Select work as in the list, with the same menus.
- *(Reported after testing, 2026-12-11, fixed)* Going back to the Library tab rebuilt the list from scratch (a spinner, then posters fading in). Tabs run their load task again each time they come back on screen; the Series and Movies roots now remember the server and settings they loaded for (`LoadGate`) and only reload when those change.
- *(Reported after testing, 2026-12-11, fixed)* Switching Series | Movies cross-faded the two lists, each with its own switch sliding, and Movies sometimes opened with its search bar tucked away, so the switch sat higher than in Series. Now the switch changes section at once with no animation, and the Series and Movies search bars are always shown, so both screens line up.
- *(Reported after testing, 2026-12-11, fixed)* Coming back to a section could show its switch's glass pill still stretched and torn: the tap that switched away hid that switch in the middle of its animation. Each section's switch is now made fresh when the section is shown or hidden. A single shared switch outside the lists was considered and not used: it would have to sit in a pinned bar above the list, which is what made Activity jump on pull to refresh.
- *(The person, 2026-12-11)* The switch's glass pill slide stays: the person liked it and missed it when switching became instant. The tapped switch slides its pill first, and the section changes 0.2 seconds later, at once. 0.35 s felt slow; 0.15 s changed the list before the pill arrived. Changing the list at once and sliding the new section's pill in code was tried: iOS only plays the glass slide when you tap, so it was lost. Every Library section is now built and loaded up front, so the first switch to one doesn't stutter. Each section's switch is still made fresh when shown, so it never comes back stretched.
- *(The person, 2026-12-11)* The switch stays the system glass switch with the 0.2 s wait; a custom-drawn switch was offered and declined.
- *(Reported after testing, 2026-12-11, fixed)* Switching Sonarr servers broke: the hidden Movies section sat on top of Series in the Library, and its navigation bar (with its own server button in the same spot) could still take taps. The shown section is now always on top.
- *(Reported after testing, 2026-12-11, fixed)* After switching Sonarr servers the screen could show a mix of the two servers' names and posters, open the wrong show, or never update. Cause: the "don't reload when you come back" check could skip a needed load, and a slow load for the server you left could land after the new one. `LoadGate` now forgets what was loaded as soon as a new load starts, and drops a result for a server that's no longer chosen.
- *(The person, 2026-12-11, change of direction)* The Series | Movies switch is instant, like Queue | History in Activity: no glass pill slide and no wait. This replaces the 0.2 s slide. Sections are still built up front and the shown one is on top.
- *(Reported after testing, 2026-12-11, fixed)* Changing servers blanked the whole screen (title, search and toolbar) while the new server connected. Now the current list stays until the new server answers, then only the list changes.
- *(Reported after testing, 2026-12-11, fixed)* Changing servers still made the Select button blink and the Series | Movies switch jump up for a moment while the new list loaded. The first load now shows the list itself (just the switch row) with a spinner over it, so the switch stays in place, and Select is only disabled once a load has finished with nothing to select.
- *(The person, 2026-12-11, workflow)* Stop merging every small fix into main. Each piece of work (a feature, or a round of fixes) stays on one branch; test builds come from that branch, and it's merged into main only when the person is happy with it. Starting with `fix/server-switch-steady`, which now holds the remaining Library flicker fixes.

**12b, several servers at once** (branch `feat/multi-server`, plan `docs/superpowers/plans/2026-12-11-parity-12b-multi-server.md`):
- *(The person, 2026-12-11)* Tapping the Library tab while it's already open goes back to the Series or Movies list, as other apps' tabs do.
- *(Reported after testing, 2026-12-18)* It didn't from Missing or Missing Subtitles opened from the toolbar (a series opened from them did go back). Those screens now close themselves on the tap as well (`popsOnLibraryReselect()`). Plan `docs/superpowers/plans/2026-12-18-library-tab-pop.md`, branch `fix/library-tab-pop`.
- The server button in Series and Movies is a menu of ticks: tick several servers to see them as one list. Its label is the server's name, or "2 Servers" with several. The last ticked server can't be unticked. The menu stays open while ticking. Ticks are saved per section (`sonarr.tickedInstances`, `radarr.tickedInstances`); the single server picked before ticks existed carries over.
- The same show or movie on two servers is two rows. Rows and cards show the server name only when several servers are ticked; equal sort values are ordered by server name.
- A ticked server that can't be reached doesn't block the others: the list shows what answered, with "Couldn't reach X: reason" and an X at the top. Only when every ticked server fails does the screen show the error.
- Every action (monitor, search, delete, open, edit) goes to the row's own server. "+" asks which server to add to when several are ticked.
- Mass edit sends one request per server. Quality Profile, Root Folder and Tags differ between servers, so they're disabled (with the reason as the menu section title) unless every pick is on one server. The banner says "Updated 12 series", or "Updated 10 series. Failed on Sonarr 4K: reason"; when a server fails the picks stay selected.
- Missing merges every ticked server in the service's own order (Sonarr newest air date first, Radarr A to Z). Each server pages on its own, and a row only shows once no server could still send a row above it, so new pages never push rows in above what's on screen. Search All confirms with the total across servers; with several servers it starts each server's search and says which started (it doesn't follow each one). Manual Import asks which server.
- Manual Import has no "Auto" mode (the person, 2026-12-12). The mode menu offers the same two choices as Radarr's and Sonarr's own Manual Import, "Hardlink/Copy Files" (`copy`, chosen at first) and "Move Files" (`move`). The folder sheet's second button is now "Import Automatically" and sends `importMode: copy` with the scan command, so it hardlinks or copies instead of moving. The "Unable to parse movie info from path" error is Radarr's own: our request carries the same fields as Radarr's web UI (movieId, path, folderName, quality, languages, releaseGroup, indexerFlags, downloadId), and Sonarr's carries seriesId, episodeIds and releaseType as Sonarr's UI does. Its error text is already shown as Radarr sends it, and stays that way.
- A filter that leaves a list empty says so (the person, 2026-12-12): Library shows "No Matches" / "No series match the Unmonitored filter." with a Show All button, and History says "No history events match the Failed filter." Search keeps its own empty view.
- Paired buttons keep the same text size (the person, 2026-12-12). The folder sheet's two import buttons sit one above the other at full width, with no shrink-to-fit. The other pairs (Edit and Delete, the mode menu and Import) already match.
- Series and movie details show the quality profile as a chip under the title and facts line in the header (the person picked this over the facts line or an Info row, 2026-12-12). Tapping it opens Edit. The profiles load with the screen; if they fail, the chip stays hidden. The chip uses a tight icon gap and may shrink its text slightly so names like "[SQP] SQP-1 WEB (1080p)" show in full.
- The Manual Import bottom bar matches the folder sheet (the person, 2026-12-12): floating glass buttons with no bar behind them. The mode button shows a short one-line label ("Hardlink/Copy" with a link icon, or "Move"), and its menu shows the full names. Import is a prominent glass button.
- These changes are on `fix/manual-import-mode`, branched from `feat/multi-server`, and merge together with it once the person has tested them.
- A ticked server that couldn't be reached is tried again on pull to refresh. If a server also fails the reload after a mass edit, its picks are dropped with its rows, so hidden picks can't be changed by mistake.
- *(Reported after testing, 2026-12-12, fixed)* With two servers ticked, every item showed as the first server's: its name, a wrong or missing poster, and "Not found" on opening. Cause: when several servers are asked at once, the answers were matched back to their server by position, and the optimised build the app ships with got that pairing wrong (the Debug tests passed). Every answer now carries its own server. The same pattern was in History across several servers (already on main) and is fixed with this branch. CI now also runs the multi-server tests in Release, which is how the fault was confirmed.

**Bazarr (step 14, the person, 2026-12-12)**
- Movies: a Subtitles card directly below the Files card, same card style.
- Series: subtitle tags on episode rows (red X for a missing wanted language) with a long-press Subtitles sheet, plus a Subtitles screen from the ⋯ menu (whole series) and a season's long-press menu (that season).
- The series Subtitles screen starts with the series' on/off switch (Bazarr's language profile; None = off, since Bazarr has no monitor flag of its own) and Search All Missing (the person, 2026-12-12).
- Spec: `docs/superpowers/specs/2026-12-12-bazarr-design.md`. Branch `feat/bazarr`.

**Servers tab (step 14 tail, the person, 2026-12-12)**
- Beszel, Portainer and SSH are built in one thread on one branch (`feat/servers`), because they share the Servers tab, its machine cards and the server form. Three test builds in a row: Beszel, then Portainer, then SSH.
- *(The person, 2026-12-12)* **SwiftTerm is allowed** as a second library, for the SSH terminal screen (colours, cursor, full-screen tools such as htop and nano). The SSH connection library stays the one other exception. Rejected: writing our own terminal screen (weeks of work, fewer programs handled well) and fixed commands only.
- Found while checking sign-in (2026-12-12): Beszel's API keys exist only in its unreleased main code; the latest release (v0.21.2) signs in with email and password (PocketBase). Portainer's access tokens are sent as `X-API-Key`, like the arr keys. How Foyer signs in to Beszel is settled in the Servers spec.
- **Servers spec approved** (the person, 2026-12-12): `docs/superpowers/specs/2026-12-12-servers-design.md`. Portainer is a full Docker manager (stacks with compose editing and redeploys, recreate one container, images, volumes, networks). Beszel has per-device detail screens. SSH follows YOMO: a terminal with several sessions, an install command for the key, server tools (Systemd, System Logs, Cron Jobs, Authorized Keys, tmux, Processes, Updates, Power) and Snippets. No SFTP file browser. Seven builds, S1 to S7, each merged into main once the person approves it.
- Portainer Updates view (containers with a newer image, a link to see what changed, Recreate with Pull Latest) is added to Servers S4 (the person, 2026-12-13).
- Tracearr in the Servers tab (live streams, today's stats, history, violations for the Jellyfin server) is a later phase after Servers S7 (the person asked, 2026-12-13). Feasible through Tracearr's public API; see the Servers spec's Delivery for what it exposes.
- With one machine, the Servers tab is one screen: the machine and its tiles, then Overview (Quick Links, Services, Warnings), with no switch (the person, 2026-12-13).
- The Servers machine screen becomes a tile grid (Charts, Containers, Stacks, Images, Updates, Terminal, Tools, Snippets, Media), each tile its own screen, shown only when the machine has it (the person picked it, 2026-12-13). Built from S3 on; see the Servers spec's "Decisions made while building".

- **Overview** (the person, 2026-12-13): Quick Links live in the Servers tab behind a Machines | Overview switch, with the service status board and health warnings ("yea add 1 and 2 aswell"). Health warnings open the exact *arr web UI page where they are fixed. Links open in Safari; icons come straight from each site, never a third-party icon service. Up/down dots on links and disk space are not now; Wake-on-LAN is dropped (needs an entitlement sideloaded apps can't get). See `docs/superpowers/specs/2026-12-13-overview-design.md`.
- **Downloads on detail screens** (the person, 2026-12-14, "Yea sounds good"): detail screens show queue state like Activity instead of "Missing", live every 5 s while open, via each server's `queue/details` for that one item; no new buttons, managing downloads stays in Activity. See `docs/superpowers/specs/2026-12-14-detail-downloads-design.md`.
- **Pull to refresh asks the download client** (the person, 2026-12-14): a pull on Activity or a detail screen first runs RefreshMonitoredDownloads (waits up to 10 s), then reloads. The 5-second background poll doesn't send it.
- **Library shows downloads in purple** (the person, 2026-12-14): "can we also have the bar be purple like the webui has". Series bars and movie status go purple while the item is in the queue; the library reads the queue once per load, alongside the list.
- **Manual Import matching** (the person, 2026-12-14): Sonarr skips parsing folders of over 100 files, so those files arrive unmatched. The person chose not to auto-match them; picking a series, for one file or many, re-checks and fills episodes, quality and language from the filename at once. Nothing starts selected, as in Sonarr's web UI. Ticking a language unticks Unknown. The list is A to Z with a search bar.
- **Library menus push onto the path** (2026-12-14): Library roots hand down `libraryPush`; menu buttons push routes with it instead of `navigationDestination(item:)`, which made Missing rebuild itself in a loop once a row pushed onto the path. Use it for any new menu-driven push inside a Library stack.
- **No season or episode monitor toggles under an unmonitored series** (the person, 2026-12-14): Sonarr's web UI allows unmonitoring there; Foyer disables both.
- **Confirmations hang on what was tapped** (the person, 2026-12-14): never attach a confirmation dialog to a whole screen. Use `.confirmation(_:for:pending:)` on the row or card, or attach it to the toolbar button, menu or bottom button that asks.
- **UI guidelines** (the person, 2026-12-18): every UI addition or change follows one written guide, checked by a runnable skill. Draft guide `docs/ui/guidelines.md` and audit `docs/ui/2026-12-18-ui-audit.md` on branch `docs/ui-guidelines`; rules marked *(proposed)* wait for the person's OK, and no screens change until then. The `foyer-ui-check` skill (script plus checklist) lands in `.claude/skills/` with the first code fix, so its script doesn't start a CI run on its own; until then it lives in the project files under `foyer/ui/`. The SSH screen's buttons stay with the SSH thread.
- **Sheet Cancel is an X** (the person, 2026-12-18): every sheet's Cancel becomes an X icon (`Button("Cancel", systemImage: "xmark", role: .cancel)`); Save, Add and the other confirm buttons stay as words because they say what will happen. Done on read-only sheets stays a word. Recorded in `docs/ui/guidelines.md` section 2.
- **UI guidelines approved** (the person, 2026-12-18): the other proposed rules are in: More menus use `ellipsis`, every floating button is glass (Delete is red `.glassProminent`), and only tab roots have large titles. Fixing the audit follows on its own branch, `fix/ui-consistency`, with the `foyer-ui-check` skill going into the repo in that branch's first push.
- **Faster CI** (the person, 2026-12-18): CI runs reached about 45 minutes on the Servers branch. The tests themselves take about 4 minutes; the time went on compiling the SSH libraries four times over. The person approved three workflow cuts, made on branch `ci/faster-tests`: one Release pass runs every package test (the separate Debug package pass is gone; the app tests still build in Debug), the IPA job builds alongside the Test job instead of after it (a red Test job still marks the run failed; a tagged release needs both jobs), and Swift package checkouts are cached in `.spm`. No tests were removed.
- **Manual Import layout** (the person, 2026-12-18): the person found the two big bottom buttons ugly and the screen wasteful, and approved this layout. An X on the left closes it; on the right, a More menu holds the import mode picker (Hardlink/Copy Files or Move Files), Select All / None and Set for Selected, then an "Import" word button. A subtitle under the title reads "3 of 136 selected · Hardlink/Copy", so the mode is always visible. Files sit in a plain list with no header or chevrons, two-line file names truncated in the middle, and the reason Import is disabled is an orange first row. This replaces the 2026-12-12 floating glass bar. The person then asked for the folder sheet's two bottom buttons to go as well: it gets the X on the left and an "Import" menu top right with Interactive Import and Import Automatically (which still asks first). Asked to look for other screens with the same problem, Rename Files was the closest match and gets the same layout: its big bottom button becomes "Rename" top right, with "2 of 5 selected" as the subtitle. The person then chose (from three options) to move Select mode's big Edit and Delete buttons into the top bar too: Select All on the left (in place of the back button on Files screens), Edit, a red Delete and Done on the right, and "N selected" as the subtitle, on Series, Movies, Music and both Files screens. The bulk delete sheet's big red button becomes a red Delete top right. No screen has floating bottom buttons any more. *(After testing, 2026-12-18)* With Edit and Delete in the top bar the title was squeezed out, so the person chose (from three options) a slim bottom toolbar like Photos: while selecting, the tab bar hides and the bottom bar shows Edit on the left and a red Delete on the right; the top bar keeps Select All and Done, which the person then asked to sit side by side on the right on every screen (the back button stays). Also from testing: Interactive Import from the folder sheet opened a second sheet on top, so leaving took three steps. It is now pushed inside the folder sheet: Back returns to the folders, the X on the folder list closes everything, and starting an import closes the sheet. The UI guide's sheet table gains an "Action sheet" row.
- **Home tab** (the person, 2026-12-19): Home replaces the Servers tab (picked over merging Calendar and Activity). Its sections are `HomeCard`s that shared code and modules hand in, with the person choosing this over one fixed screen. Drives come from Beszel. A Now Playing card is planned for Tracearr. With one machine, its tiles show inline. Every card can be moved and hidden in Edit Home, as machine tiles are in Edit Tiles. Built after S6c2, before S7. See `docs/superpowers/specs/2026-12-19-home-design.md`.
