# Parity Phase 3a: History Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** See what happened to downloads without the web UI:
- Activity gets a **Queue | History** switch. History covers every enabled server, newest first, pages in as you scroll, and has an event filter.
- Series and movie screens get a **History** section (latest 5, then Show All). Episode rows get **History** in their long-press menu.
- Tapping an event opens its details. A **Grabbed** event can be **marked as failed**.

**Architecture:**
- History items are cross-service, like the queue. `HistoryItem`, `HistorySource` and the merging feed live in Core next to `ActivityItem`. Modules supply sources through a new `ServiceModule.historySource` hook that defaults to nil.
- The global feed pages each server separately (50 a page) and merges by date. It only shows items down to the point every server has loaded, so a later page can never insert an older-looking item above what is already shown.
- Sonarr and Radarr share the record decoding, the details rows and the paged response in LibraryManagerCore. Each module maps its own record (series and episode, or movie) to `HistoryItem`.
- History rows, the details sheet, the mark-as-failed confirmation and the "all history" screen live in SharedUI, so the Activity screen and both detail screens use the same views.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md`, sections "Activity switch", "History", "Per-item history" and "Structure", plus "Decisions made while building".

## Global Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority (there is no Mac and no local Swift).
- TDD: push a failing test to CI first, then the code. Purely visual work with no logic has no test and is checked by the CI build.
- No swipe actions: buttons and long-press menus only.
- Plain names. No trailing "…" on buttons or menu items (the existing "Manual Import…" item in Activity loses its "…" while that file is open).
- Haptics and banners go through `FeedbackCenter`. A sheet needs its own `.feedbackBanner()`.
- Status colours follow Sonarr and Radarr.
- Core and SharedUI stay independent of LibraryManagerCore.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. No session links.
- Branch: `feat/history` (meaningful branch names are a standing rule; the work started on a generated name and was moved).
- Record any new decision in the spec's "Decisions made while building" and in this plan as it is made.

## Server facts (checked against Sonarr v5-develop and Radarr develop sources, 2026-12-10)
- `GET api/v3/history?page=&pageSize=&sortKey=date&sortDirection=descending` returns `{page, pageSize, totalRecords, records: [...]}`. Sonarr adds `includeSeries=true&includeEpisode=true`; Radarr adds `includeMovie=true`. Event filter: repeated `eventType=<int>`.
- Sonarr also takes `episodeId=` on that endpoint. `GET api/v3/history/series?seriesId=&includeSeries=true&includeEpisode=true` and Radarr's `GET api/v3/history/movie?movieId=&includeMovie=true` return plain arrays.
- `POST api/v3/history/failed/{id}` marks a grab as failed (both servers). It blocklists the release; the server searches again only when its "Redownload Failed" setting is on.
- Records carry `id, eventType (string), sourceTitle, quality, date, downloadId, data: {string: string}`, plus `seriesId, episodeId, series, episode` (Sonarr) or `movieId, movie` (Radarr).
- `eventType` strings. Sonarr: `grabbed, seriesFolderImported, downloadFolderImported, downloadFailed, episodeFileDeleted, episodeFileRenamed, downloadIgnored, unknown`. Radarr: `grabbed, downloadFolderImported, downloadFailed, movieFileDeleted, movieFolderImported, movieFileRenamed, downloadIgnored, unknown`.
- Filter ints, matching the web UI's filter menu (All, Grabbed, Imported, Failed, Deleted, Renamed, Ignored). Sonarr: 1, 3, 4, 5, 6, 7. Radarr: 1, 3, 4, 6, 8, 9.
- The web UI draws every event icon in the default grey except Download Failed, which is red. Deleted with `data.reason == "MissingFromDisk"` is shown as a missing file.

## Decisions taken in this plan (approved by the person with the plan on 2026-12-10)
- **The switch is Queue | History, for good.** The person dropped Blocklist entirely on 2026-12-10 (never used, the web UI covers it), so there is no third segment and no Phase 3b. The choice is remembered (`@AppStorage("activity.segment")`).
- **The queue only refreshes while Queue is shown.** On History, the 5-second queue timer stops, and the tab badge keeps its last count until Queue is shown again.
- **The event filter is remembered** (`@AppStorage("history.filter")`) and its toolbar icon fills when it isn't All.
- **Colours copy the web UI:** grey icons, red for Download Failed.
- **Deleted because missing from disk** reads "File Missing", as in the web UI.
- **Details sheet rows:** every non-empty `data` value, with known keys given friendly labels and order. `ageHours` and `ageMinutes` are left out (Age shows days), and `downloadClient` is left out when `downloadClientName` is there (one is the client type, the other its name).
- **A server that fails while paging** is listed in the failure banner and stops paging until the next pull to refresh, so it can't stop the others from loading more.
- **Mark as Failed** is offered on Grabbed events wherever history shows: Activity, series and movie History, episode History.

## Review Focus
1. **A later page must not reorder what's shown.** Server A's newest 50 reach back one day; server B's reach back a month. Only the items newer than A's oldest are shown until A loads its next page. Pinned in Task 1 (`visibleStopsAtSlowestSource`) and Task 2 (`loadMoreFetchesOnlyTheLimitingSource`).
2. **A filter change or pull to refresh while a page is loading.** The late page must not land in the new list. Pinned in Task 2 (`staleLoadMoreIsDropped`).
3. **One server down.** The others still load and page; the failing one is named in the banner. Pinned in Task 2 (`failingSourceStopsPagingOthersContinue`).
4. **Records with missing parts:** no series or episode (deleted series), null `data` values, no quality, an event type the app doesn't know. They still decode and show. Pinned in Task 3 (`decodesSparseRecord`) and Task 4 (`unknownEventStillShows`).
5. **Mark as Failed on anything but a grab.** It's never offered, and the source refuses it without a request. Pinned in Task 1 (`onlyGrabsCanBeMarkedFailed`) and Task 4 (`markFailedRefusesNonGrab`).

---

### Task 1: Core history types and merging

**Files:**
- Create: `Packages/Modules/Sources/Core/Aggregation/HistoryItem.swift`
- Create: `Packages/Modules/Sources/Core/Aggregation/HistoryMerge.swift`
- Test: `Packages/Modules/Tests/CoreTests/HistoryMergeTests.swift`, `Packages/Modules/Tests/CoreTests/HistoryEventTests.swift`

**Interfaces:**
- Produces (all `public`, `Sendable`):
  - `enum HistoryEvent: Hashable, CaseIterable { case grabbed, imported, downloadFailed, fileDeleted, fileMissing, fileRenamed, ignored, unknown }`
    - `init(serverValue: String, reason: String?)`: `grabbed`; `seriesFolderImported`, `downloadFolderImported`, `movieFolderImported` → `.imported`; `downloadFailed`; `episodeFileDeleted`, `movieFileDeleted` → `.fileDeleted`, or `.fileMissing` when `reason == "MissingFromDisk"`; `episodeFileRenamed`, `movieFileRenamed` → `.fileRenamed`; `downloadIgnored` → `.ignored`; anything else → `.unknown`. Case-insensitive.
    - `var label: String`: "Grabbed", "Imported", "Download Failed", "File Deleted", "File Missing", "File Renamed", "Ignored", "Unknown".
    - `var canMarkFailed: Bool`: true only for `.grabbed`.
  - `enum HistoryFilter: String, CaseIterable { case all, grabbed, imported, failed, deleted, renamed, ignored }` with `title`: "All", "Grabbed", "Imported", "Failed", "Deleted", "Renamed", "Ignored".
  - `struct HistoryDetail: Hashable { let label: String; let value: String }`
  - `struct HistoryItem: Identifiable, Hashable` with `id: String` (`"<kindID>-<instance uuid lowercased>-h-<serverID>"`), `serverID: Int`, `event: HistoryEvent`, `date: Date`, `mediaTitle: String` (series title, or "Dune (2021)"), `episode: String?` ("S01E05 · Title"), `sourceTitle: String`, `quality: String?`, `source: String?` (indexer for grabs, download client otherwise), `details: [HistoryDetail]`, `instanceID: UUID`, `kindID: String`, `mediaID: Int?`. Memberwise public init.
  - `struct HistoryPage { let items: [HistoryItem]; let totalRecords: Int }`
  - `protocol HistorySource: Sendable { var instance: ServiceInstance { get }; func history(page: Int, pageSize: Int, filter: HistoryFilter) async throws(APIError) -> HistoryPage; func markFailed(_ item: HistoryItem) async throws(APIError) }`
  - `struct HistoryMerge` (pure value):
    - `struct Lane { var items: [HistoryItem]; var nextPage: Int; var hasMore: Bool }`, keyed by instance id: `var lanes: [UUID: Lane]`.
    - `mutating func append(_ page: HistoryPage, to instanceID: UUID, pageSize: Int)`: adds the items, bumps `nextPage`, sets `hasMore` to: the page had items, and (pages loaded so far × `pageSize`) < `totalRecords`.
    - `mutating func stopPaging(_ instanceID: UUID)`.
    - `var cutoff: Date?`: the latest "oldest loaded date" among lanes with `hasMore`; nil when none has more.
    - `var visible: [HistoryItem]`: every lane's items with `date >= cutoff` (all when `cutoff` is nil), newest first, ties by `id` ascending.
    - `var hasMore: Bool`: any lane has more.
    - `var lanesToLoad: [UUID]`: lanes with `hasMore` whose oldest date equals `cutoff`.

- [x] **Step 1: Write the failing tests**
  - `HistoryEventTests`: `mapsEveryServerValue` (each string above → its case, both apps' names), `missingFromDiskIsFileMissing`, `unknownValueIsUnknown` (`"somethingNew"` → `.unknown`), `onlyGrabsCanBeMarkedFailed` (over `HistoryEvent.allCases`, only `.grabbed` can), `labels` (exact strings above).
  - `HistoryMergeTests` with a helper `item(_ instance: UUID, _ id: Int, daysAgo: Int)`:
    - `visibleStopsAtSlowestSource`: A gets items 0…1 days ago with `totalRecords` 100, B gets items 0…30 days ago with total 2. `visible` holds every A item and only B items newer than A's oldest; `cutoff` is A's oldest.
    - `noCutoffWhenAllLoaded`: both lanes complete → `visible` has everything, `hasMore` false.
    - `lanesToLoadIsTheLimitingLane`: in the setup above, `lanesToLoad == [A]`.
    - `emptyPageEndsLane`: appending an empty page sets that lane's `hasMore` false even when `totalRecords` is larger.
    - `stopPagingDropsCutoff`: `stopPaging(A)` → `cutoff` nil, all B items visible.
    - `tiesOrderById`: two items with the same date sort by `id`.

- [x] **Step 2: Push and confirm the tests fail on CI** (missing types). Commit `test: history event mapping and multi-server merge (RED)`.
- [x] **Step 3: Implement the types in the two files above.**
- [x] **Step 4: Push and confirm CI passes the new tests.** Commit `feat: history items and merging across servers`.

### Task 2: History feed and per-item history models

**Files:**
- Create: `Packages/Modules/Sources/Core/Aggregation/HistoryFeed.swift`
- Create: `Packages/Modules/Sources/Core/Aggregation/ItemHistoryModel.swift`
- Test: `Packages/Modules/Tests/CoreTests/HistoryFeedTests.swift`, `Packages/Modules/Tests/CoreTests/ItemHistoryModelTests.swift`, fake in `Packages/Modules/Tests/CoreTests/AggregationFixtures.swift` (`FakeHistorySource` actor: scripted pages per page number, a failure switch, a hold switch to keep a page waiting, recorded calls).

**Interfaces:**
- Consumes: Task 1 types; `SourceFailure` (existing).
- Produces:
  - `@MainActor @Observable public final class HistoryFeed`
    - `public static let pageSize = 50`
    - `init(sources: [any HistorySource])`, `var filter: HistoryFilter` (setting it does not load; the screen calls `reload()`).
    - `private(set) var items: [HistoryItem]` (= `merge.visible`), `failures: [SourceFailure]`, `hasLoaded: Bool`, `hasMore: Bool`, `isLoadingMore: Bool`.
    - `func reload() async`: page 1 from every source at once, a fresh `HistoryMerge`, fresh failures. A failing source goes in `failures` and gets `stopPaging`.
    - `func loadMore() async`: nothing when already loading or `!hasMore`; else the next page for each of `merge.lanesToLoad` at once. Failures as in `reload`.
    - A generation counter bumped by `reload()`: results from an older generation are dropped.
    - `func markFailed(_ item: HistoryItem) async throws(APIError)`: calls the item's source (matched by `instanceID`), then `reload()`. Throws `.notFound` when no source matches.
  - `@MainActor @Observable public final class ItemHistoryModel`
    - `init(load: @escaping @Sendable () async throws(APIError) -> [HistoryItem], markFailed: @escaping @Sendable (HistoryItem) async throws(APIError) -> Void)`
    - `private(set) var state: Loadable<[HistoryItem]>` (sorted newest first), `var preview: [HistoryItem]` (first 5), `var hasMoreThanPreview: Bool` (count > 5).
    - `func load() async` (keeps the previous value while loading and on failure, `.restoring` when cancelled, like `SeriesDetailModel.load`), `func markFailed(_ item:) async throws(APIError)` then `load()`.

- [x] **Step 1: Write the failing tests**
  - `HistoryFeedTests`: `reloadMergesNewestFirst`; `loadMoreFetchesOnlyTheLimitingSource` (recorded calls show page 2 asked only of the limiting source); `failingSourceStopsPagingOthersContinue` (B fails on page 1: `failures` names B, A still pages); `staleLoadMoreIsDropped` (hold A's page 2, call `reload()` with a new filter, release: `items` hold only the reload's items); `filterIsPassedToSources`; `secondLoadMoreWhileLoadingSendsNothing`; `markFailedCallsItsSourceThenReloads`; `markFailedUnknownInstanceThrowsNotFound`.
  - `ItemHistoryModelTests`: `sortsNewestFirstAndPreviewsFive` (7 items → `preview.count == 5`, `hasMoreThanPreview`); `failedLoadKeepsPrevious`; `markFailedReloads`.
- [x] **Step 2: Push and confirm RED.** Commit `test: history feed paging, stale pages, failures, item history (RED)`.
- [x] **Step 3: Implement both models.**
- [x] **Step 4: Push and confirm green.** Commit `feat: history feed and per-item history model`.

### Task 3: Shared arr history decoding and details

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/History.swift`
- Modify: `Packages/Modules/Sources/LibraryManagerCore/ManagerAPI.swift` (one endpoint)
- Create fixture: `Packages/Modules/Tests/LibraryManagerCoreTests/Fixtures/history-record.json` (a grab with a full `data` object) and `history-sparse.json` (no quality, `data` with nulls, unknown `eventType`)
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/HistoryTests.swift`

**Interfaces:**
- Produces:
  - `public struct PagedRecords<Record: Decodable & Sendable>: Decodable, Sendable { page: Int; pageSize: Int; totalRecords: Int; records: [Record] }` (missing `records` → empty). Blocklist and Missing reuse it later.
  - `public struct HistoryFields: Decodable, Sendable { id: Int; eventType: String; sourceTitle: String; date: Date; qualityName: String?; downloadID: String?; data: [String: String] }`. Decoded from the same record object the modules decode (`init(from:)` reads it from the record's own decoder). Null `data` values are dropped. `qualityName` is nil when absent; "Unknown" stays "Unknown". Missing `sourceTitle` → "".
  - `public enum HistoryDetails { static func rows(_ data: [String: String]) -> [HistoryDetail]; static func source(event: HistoryEvent, data: [String: String]) -> String? }`
    - Known keys in this order with these labels: `indexer` Indexer, `releaseGroup` Release Group, `downloadClientName` Download Client, `downloadClient` Download Client (only when there is no `downloadClientName`), `protocol` Protocol ("1"/"usenet" → "Usenet", "2"/"torrent" → "Torrent"), `size` Size (bytes formatted `.byteCount(style: .file)`), `age` Age ("12 days"), `publishedDate` Published, `customFormatScore` Custom Format Score (signed, "+307"), `releaseType` Release Type, `message` Message, `reason` Reason, `droppedPath` Source Path, `importedPath` Imported Path, `sourcePath` Old Path, `path` New Path, `downloadUrl` Download URL, `nzbInfoUrl` Info URL, `guid` GUID.
    - Then every other non-empty key, label made from the camelCase key ("seriesMatchType" → "Series Match Type"), sorted by label.
    - Always left out: `ageHours`, `ageMinutes`.
    - `source`: grabs use `indexer`; everything else uses `downloadClientName`, then `downloadClient`. Empty → nil.
  - `public func historyItem(_ fields: HistoryFields, instance: ServiceInstance, mediaTitle: String, episode: String?, mediaID: Int?) -> HistoryItem` (builds the id, event from `eventType` + `data["reason"]`, details and source).
  - `ManagerAPI.markHistoryFailed(id: Int) -> Endpoint<EmptyResponse>`: `POST api/v3/history/failed/{id}`.

- [x] **Step 1: Write the failing tests:** `decodesPagedRecords`, `decodesGrabFields`, `decodesSparseRecord` (no quality → nil, null data dropped, unknown event decodes), `rowsOrderAndLabels` (exact label list for the grab fixture; no `ageHours`), `clientTypeHiddenWhenNameKnown`, `unknownKeysHumanised`, `sizeIsFormatted` (value equals `Int64(…).formatted(.byteCount(style: .file))`), `sourceIsIndexerForGrabsClientOtherwise`, `markFailedEndpoint` (method and path).
- [x] **Step 2: Push, RED.** Commit `test: shared history decoding and details rows (RED)`.
- [x] **Step 3: Implement.**
- [x] **Step 4: Push, green.** Commit `feat: shared history decoding, details rows, mark-failed endpoint`.

### Task 4: Sonarr history

**Files:**
- Modify: `Packages/Modules/Sources/SonarrCore/SonarrModels.swift` (record type), `SonarrClient.swift`, `SonarrSources.swift`
- Create fixture: `Packages/Modules/Tests/SonarrCoreTests/Fixtures/history.json` (a paged reply with a grab, an import, a failed and a deleted-missing record, one record without `series`/`episode`)
- Modify: `Packages/Modules/Tests/SonarrCoreTests/FakeSonarr.swift` (new protocol methods)
- Test: `Packages/Modules/Tests/SonarrCoreTests/SonarrHistoryTests.swift`

**Interfaces:**
- Consumes: Task 1 and 3 types.
- Produces:
  - `public struct SonarrHistoryRecord: Decodable, Sendable { fields: HistoryFields; seriesID: Int?; seriesTitle: String?; episode: SonarrHistoryEpisode? }` with `SonarrHistoryEpisode { seasonNumber: Int; episodeNumber: Int; title: String? }`. Decodes only `series.title` and the episode's `seasonNumber`, `episodeNumber`, `title`.
  - `SonarrServicing` gains: `history(page: Int, pageSize: Int, eventTypes: [Int]) -> PagedRecords<SonarrHistoryRecord>`, `history(seriesID: Int) -> [SonarrHistoryRecord]`, `history(episodeID: Int) -> [SonarrHistoryRecord]` (first page of 100 from the paged endpoint), `markHistoryFailed(id: Int)`. Query details are in "Server facts".
  - `public enum SonarrHistory { static func eventTypes(_ filter: HistoryFilter) -> [Int]; static func items(_ records: [SonarrHistoryRecord], instance: ServiceInstance) -> [HistoryItem] }`. `mediaTitle` is the series title or "Unknown Series"; `episode` uses the existing `episodeLabel`.
  - `public struct SonarrHistorySource: HistorySource` (same init shape as `SonarrActivitySource`). `markFailed` throws `.notFound` without a request when the item isn't from this instance or `!item.event.canMarkFailed`.

- [x] **Step 1: Write the failing tests:** `historyQuery` (exact query items for page 2, filter Failed → `eventType=4`, include flags, sort), `allFilterSendsNoEventType`, `filterInts` (every filter → 1,3,4,5,6,7), `seriesHistoryQuery`, `episodeHistoryQuery`, `mapsFixture` (titles, episode label, quality, source, `.fileMissing`), `recordWithoutSeriesShowsUnknownSeries`, `unknownEventStillShows`, `markFailedPosts` (path `api/v3/history/failed/12`), `markFailedRefusesNonGrab` (no request recorded).
- [x] **Step 2: Push, RED.** Commit `test: Sonarr history (RED)`.
- [x] **Step 3: Implement.**
- [x] **Step 4: Push, green.** Commit `feat: Sonarr history source and client calls`.

### Task 5: Radarr history

Same shape as Task 4, in `RadarrCore` (`RadarrModels.swift`, `RadarrClient.swift`, `RadarrSources.swift`, `FakeRadarr.swift`, fixture `history.json`, test `RadarrHistoryTests.swift`).

**Interfaces:**
- `RadarrHistoryRecord { fields; movieID: Int?; movieTitle: String?; year: Int? }`.
- `RadarrServicing` gains `history(page:pageSize:eventTypes:) -> PagedRecords<RadarrHistoryRecord>`, `history(movieID: Int) -> [RadarrHistoryRecord]`, `markHistoryFailed(id:)`.
- `RadarrHistory.eventTypes` → 1, 3, 4, 6, 8, 9. `mediaTitle` "Dune (2021)", or the title alone without a year, or "Unknown Movie". `episode` is nil.
- `RadarrHistorySource: HistorySource`.

- [x] **Step 1: Failing tests:** `historyQuery` (`includeMovie=true`), `filterInts`, `movieHistoryQuery`, `mapsFixture`, `movieWithoutYear`, `markFailedPosts`, `markFailedRefusesNonGrab`.
- [x] **Step 2: Push, RED.** Commit `test: Radarr history (RED)`.
- [x] **Step 3: Implement.**
- [x] **Step 4: Push, green.** Commit `feat: Radarr history source and client calls`.

### Task 6: Activity switch and the History list

**Files:**
- Modify: `Packages/Modules/Sources/SharedUI/ServiceModule.swift` (hook), `SharedUI/ActivityScreen.swift` (switch; queue content moves into a private `QueueList` unchanged apart from the "…")
- Create: `Packages/Modules/Sources/SharedUI/HistoryViews.swift`: `HistoryRow`, `HistoryDetailSheet`, `.markFailedConfirmation(...)` modifier, `HistoryEvent.symbol` / `.color`
- Create: `Packages/Modules/Sources/SharedUI/HistoryList.swift`: the global list
- Create: `Packages/Modules/Sources/SharedUI/ItemHistoryScreen.swift`: the "all history" screen for one series, movie or episode
- Modify: `SonarrUI/SonarrModule.swift`, `RadarrUI/RadarrModule.swift` (register sources)

**Interfaces:**
- Consumes: Tasks 1–5.
- Produces:
  - `ServiceModule.historySource(for: ServiceInstance, context: ServiceContext) -> (any HistorySource)?`, default nil.
  - `HistoryRow(item: HistoryItem, scope: HistoryRowScope)` with `public enum HistoryRowScope { case all, series, movie }`. Row: event symbol and label in the event colour with the date on the right; then the media title (`.all` only), the episode (`.all` and `.series`), the release name (secondary, 2 lines), and "quality · source".
  - `HistoryDetailSheet(item:)`: a form in its own `NavigationStack` with the event, date, release name, quality, then every `details` row (values selectable for copying); a red "Mark as Failed" button for grabs; its own `.feedbackBanner()`.
  - `View.markFailedConfirmation(item: Binding<HistoryItem?>, serviceName: String, perform: @escaping (HistoryItem) async -> Void)`: title "Mark as failed?", message "<release name>\n\nThe release is blocklisted so it won't be grabbed again. <Sonarr> then searches for another if Redownload Failed is on.", destructive button "Mark as Failed".
  - `ItemHistoryScreen(title: String, scope: HistoryRowScope, model: ItemHistoryModel, serviceName: String)`: the whole list, with pull to refresh and the same tap and long-press behaviour.

**Behaviour:**
- Segmented `Picker` (Queue, History) under the large title, kept on screen while scrolling. Remembered in `@AppStorage("activity.segment")`.
- History list: `HistoryFeed` built from the enabled instances' `historySource`s and rebuilt when the instance reload key changes (same key as the Calendar). Loads on appear, pull to refresh, loads more when the last row appears (a small spinner row while loading more). Failure banner on top as in the queue. Empty: `ContentUnavailableView("No History", systemImage: "clock.arrow.circlepath")`.
- Toolbar Filter menu (only on History): a `Picker` over `HistoryFilter`, icon `line.3.horizontal.decrease.circle`, filled when not All. Remembered in `@AppStorage("history.filter")`. Changing it reloads.
- Tap a row → `HistoryDetailSheet`. Long-press on a grab → "Mark as Failed" (and "Copy Release Name" on every row). Mark as Failed goes through `feedback.run("Marking as failed", success: "Marked as failed")`, then the feed reloads.
- Event symbols: grabbed `arrow.down.circle`, imported `tray.and.arrow.down`, downloadFailed `exclamationmark.circle`, fileDeleted `trash`, fileMissing `questionmark.folder`, fileRenamed `pencil`, ignored `nosign`, unknown `questionmark.circle`. Colour `.secondary` for all, `.red` for Download Failed.

- [x] **Step 1: Implement the views and hook.** No logic beyond Tasks 1–5, so no new test.
- [x] **Step 2: Push and confirm the CI build and tests pass.** Commit `feat: Activity Queue | History switch with filter and event details`.

### Task 7: History on the series, episode and movie screens

**Files:**
- Modify: `SonarrUI/SonarrModule.swift` and `RadarrUI/RadarrModule.swift` (`SonarrSession` / `RadarrSession` gain `instance: ServiceInstance`; every place that builds a session passes it)
- Modify: `SonarrUI/SeriesDetailScreen.swift` (History section after the seasons; "History" in the episode long-press menu)
- Modify: `RadarrUI/MovieDetailScreen.swift` (History section after Files and Extra Files)

**Interfaces:**
- Consumes: `ItemHistoryModel`, `HistoryRow`, `HistoryDetailSheet`, `markFailedConfirmation`, `ItemHistoryScreen` (Task 2, 6); `SonarrHistory.items`, `RadarrHistory.items`, the client calls (Tasks 4, 5).

**Behaviour:**
- Section "History": `ItemHistoryModel.preview` rows with `scope: .series` (or `.movie`); "Show All" (a `NavigationLink` to `ItemHistoryScreen`) only when `hasMoreThanPreview`; "No history yet" when empty; a short inline error with Retry when it failed and nothing loaded. It loads with the screen and on pull to refresh, separately from the main load, so a history failure never blocks the screen.
- Tap and long-press work as in Activity. After Mark as Failed the section reloads.
- Episode long-press "History" (icon `clock.arrow.circlepath`) opens a sheet with `ItemHistoryScreen` for that episode (`scope: .series`), titled with the episode code.

- [x] **Step 1: Implement.**
- [x] **Step 2: Push and confirm CI green.** Commit `feat: History on series, episode and movie screens`.

### Task 8: Review, docs and handoff
- [x] **Step 1:** Final whole-branch review (superpowers:requesting-code-review). Fix what matters; add the rest to `/mnt/project-files/foyer/deferred-issues.md` under "Phase 3a: history", each labelled "Fix" or "Not worth fixing".
- [x] **Step 2:** Update the spec: Delivery step 7 **Done**, and a "History (3a)" block in "Decisions made while building" with every decision from this plan's "Decisions taken" plus any made while building. Tick this plan. Copy the spec and this plan to `/mnt/project-files/foyer/`.
- [x] **Step 3:** Fast-forward `main` to the branch once its CI is green (no manual run), and report the build to test.

## Built
Done on 2026-12-10 on `feat/history`. The final review found four issues, all fixed with tests: a cancelled load counted as a server failure, duplicate rows when pages overlap, a History section stuck loading after the screen was left mid-load, and a load-more starting during a reload. Its minor findings are deferred issues 31 to 36.

## Fixes after testing (2026-12-11, branch `fix/history-ui`)
The person tested the build. Three UI fixes, all in `SharedUI/HistoryViews.swift` and checked by the CI build (no logic, so no new tests):
1. History rows wasted a line on the title. Rows now follow the queue row: the icon in its own column, then the series or movie with the date on the first line, then the event (and episode) on the next.
2. The details sheet's Event row had a big empty gap. It's now a plain icon and text instead of a Label.
3. Mark as Failed in the details sheet showed a blue icon next to red text. The button has no icon now.
