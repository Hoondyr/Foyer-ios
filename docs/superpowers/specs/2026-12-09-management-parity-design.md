# Management parity: design

**Status:** full design. Scope and approaches agreed in the thread on 2026-12-09.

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
   - Blocklist: view, remove, clear.
   - Missing: per service, with search per item and for everything.
4. **Media management settings** per instance:
   - naming (with live examples)
   - folders, importing, file management and permissions
   - root folders
5. **Open Web UI.**
   - One tap from each instance in Settings, with quick links to the web UI sections the app doesn't cover.
   - From each series or movie screen.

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
  - *(Builder's refinement)* A season can hold dozens of files, so the series screen links to a Files screen instead of listing every file inline. Episode rows also get "File Details…" in their long-press menu.
- **History, Blocklist, Missing: A (chosen).**
  - Activity gets a segmented switch: Queue, History, Blocklist. Each covers every enabled instance.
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

**Settings list:** an instance with a fallback shows which URL is in use ("Home" or "Remote" under its name). The labels are the builder's call.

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
- **Long-press:** Edit…, Delete…, Copy Path.

### Where files appear
- **Movie screen:** a "Files" section with the card(s), plus extra files if the server lists any.
- **Series screen:** a "Files" row ("42 files · 63.2 GB") that opens the Files screen.
  - Sections per season, newest first. Each section header has a file count and size.
- **Episode rows:** "File Details…" in the long-press menu when the episode has a file.

### Selecting and bulk actions
- Files screen and movie Files section have a "Select" toolbar mode with checkboxes.
- Bulk actions: Delete…, Set Quality…, Set Languages…, Set Release Group… and (Sonarr) Set Release Type….

### Edit file
A form with quality, languages, release group and (Sonarr) release type.
- It reuses the manual import pickers (quality definitions, languages).
- Save sends `PUT api/v3/episodefile/bulk` (or `moviefile/bulk`) with the server's file JSON and only the changed fields replaced.

### Delete
- Confirmation: "Delete 3 files from disk?", listing the paths.
- One file: `DELETE episodefile/{id}`. Several: `DELETE episodefile/bulk` with `{"episodeFileIds": […]}`. Radarr uses `moviefile/{id}` and `moviefile/bulk` with `movieFileIds`.
- Episodes whose file is deleted then show as missing. The detail screen reloads.

### Rename
- The series or movie toolbar menu gets "Rename Files…".
- **Preview:** `GET api/v3/rename?seriesId=` (Radarr: `?movieId=`). It shows each existing path → new path with checkboxes, all checked.
- If nothing needs renaming, it says so.
- "Rename N Files" sends the command `{"name":"RenameFiles","seriesId":…,"files":[ids]}` (Radarr: `movieId`). It is followed in the banner like searches.

### Refresh & scan
- In the toolbar menu.
- Sends the command `RefreshSeries {seriesId}` (Radarr: `RefreshMovie {movieIds:[id]}`), tracked in the banner. The screen reloads when it ends.

### Edit series or movie
A form sheet from the toolbar menu ("Edit…").
- **Sonarr:** monitored, monitor new seasons (all or none), quality profile, series type (standard, daily, anime), season folders, path (root folder picker plus folder name), tags.
- **Radarr:** monitored, minimum availability, quality profile, path, tags.
- **Tags:** pick from `GET api/v3/tag`. Type a new name to create it with `POST api/v3/tag`.
- **Changing the path:** asks "Move files to the new folder?" with Move, Don't Move and Cancel. Save sends `PUT api/v3/series/{id}?moveFiles=true|false`, using the raw-JSON patch the app already uses (Radarr: `movie/{id}`).

### Mass editor
Series and Movies tabs get a "Select" mode with checkboxes on the posters or rows. A bottom bar offers:
- Monitor, Unmonitor
- Quality Profile…, Root Folder… (asks Move files?), Tags… (add, remove or replace)
- (Sonarr) Series Type… and Season Folders…
- (Radarr) Minimum Availability…
- Delete…, with "Delete files" and "Add import list exclusion" toggles

The calls are `PUT api/v3/series/editor` and `DELETE api/v3/series/editor` (Radarr: `movie/editor`), with `applyTags: add|remove|replace`.

### Open in Web UI
The series or movie toolbar menu opens `<active URL>/series/<titleSlug>` (Radarr: `/movie/<titleSlug>`) in Safari.

## 3. History, Blocklist, Missing

### Activity switch
A segmented control under the title: **Queue | History | Blocklist**. It remembers the last choice.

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
- Episode rows get "History…" in their long-press menu (`history?episodeId=`).

### Blocklist
- Covers every instance and is paged.
- Rows show the release title, series or movie, quality, date, indexer and message.
- Long-press: Remove (`DELETE blocklist/{id}`).
- Toolbar "Clear All…" confirms first ("Clear 23 blocked releases from Sonarr and Radarr?"), then sends `DELETE blocklist/bulk` per instance with every id.

### Missing
- A toolbar button ("Missing") on the Series and Movies tabs opens the Missing screen for the instance selected there.
- **Sonarr:** `wanted/missing?includeSeries=true&monitored=true`, sorted by air date, newest first, paged. Rows show the series, episode code and title, and air date.
- **Radarr:** `wanted/missing?monitored=true`. Rows show the movie, year and release dates.
- Each row has a search button, and its long-press menu has: Search, Interactive Search, Unmonitor, Open Series or Movie.
- Toolbar "Search All…" confirms first, then sends `MissingEpisodeSearch` (Radarr: `MissingMoviesSearch`), tracked in the banner.

### Structure
- History and blocklist items are cross-service, like the queue. Their models and aggregation live in Core next to `ActivityItem`.
- Modules supply them through new `ServiceModule` hooks, which default to nil.

## 4. Media management settings
Settings → instance → a "Media Management" screen, using the server's JSON with typed controls for known fields. Unknown fields are sent back untouched.

**Naming** (`config/naming`):
- rename on/off and replace illegal characters
- colon replacement
- Sonarr formats: standard, daily and anime episode formats; series, season and specials folder formats; multi-episode style
- Radarr formats: movie file and folder formats
- Each format shows a live example from `config/naming/examples` as you type, debounced.
- A "Tokens" help sheet lists the common tokens and inserts one at the cursor.

**Folders:** create empty series or movie folders, delete empty folders.

**Importing:**
- skip free space check, minimum free space
- use hardlinks
- import extra files and their extensions
- (Sonarr) episode title required

**File management:**
- unmonitor deleted episodes or movies
- propers and repacks
- analyse video files
- rescan after refresh
- change file date
- recycle bin path and cleanup days

**Permissions:** set permissions, chmod folder, chown group.

**Saving:** Save sends `PUT config/mediamanagement` and `PUT config/naming`, only for sections that changed. Errors show in the banner and the form stays as edited.

**Root folders:** a list with path and free space. Add by typing a path (`POST rootfolder`). Delete with long-press and confirmation (`DELETE rootfolder/{id}`).

**Choices:** picker values come from the server's own enum strings. Labels are the web UI's wording.

## 5. Open Web UI
Settings → instance shows:
- An "Open Web UI" button.
- A "More in the Web UI" section linking to the main sections, opened in Safari at the active URL:
  - Profiles, Custom Formats, Indexers, Download Clients, Import Lists, Connect, Tags and System
  - (Radarr) Collections and Discover
  - Library Import

## Versions
- Sonarr v4+ and Radarr v5+, the same as manual import.
- Fields that differ by version are read leniently, and absent ones are hidden.

## Delivery
Each phase gets its own plan and merges to main when its CI is green, so the person can test along the way:
1. Phase 1: fallback URLs.
2. Phase 2a: file cards, Files screen and section, file details, delete.
3. Phase 2b: edit file, rename, refresh & scan.
4. Phase 2c: edit series or movie, tags, Open in Web UI.
5. Phase 2d: mass editor.
6. Phase 3a: Activity switch and History, global and per item, plus mark as failed.
7. Phase 3b: Blocklist.
8. Phase 3c: Missing.
9. Phase 4: media management, naming and root folders, plus the Settings web UI links.

## Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority.
- TDD with a failing test on CI first.
- No swipe actions.
- Haptics and banners go through `FeedbackCenter`.
- Writes use the raw-JSON round trip.
- Core and SharedUI stay independent of LibraryManagerCore, using hooks as with manual import.

## Left to the builder
- Exact layouts of cards, forms and sheets, following the existing card and form styles.
- The names of the "Home" and "Remote" labels.
- How the tokens help sheet is laid out.
- The page sizes for history, blocklist and missing (around 50).

## Calls made after the builder check *(my calls)*
- **What counts as an answer:** a probe only counts when `/ping` returns a success status. So a captive portal, or another machine at the same LAN address, can't win.
- **Remembered URL:** when the network changes or the app returns to the foreground, the remembered URL isn't thrown away. It becomes the first one probed.
- **Screens already open:** today a screen resolves its connection once and keeps it. Screens and sources will instead ask the provider each time they load, so an open screen picks up a switch on its next refresh.
- **Testing the URLs:** the instance editor reports each URL's test result. It still saves when only one of them works.
- **Importing an existing library:** handled through the web UI link (see Non-goals). This needs the person's OK.
