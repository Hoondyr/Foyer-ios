# Parity Phase 3c: Missing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Find and fill gaps without the web UI. A **Missing** button on the Series and Movies tabs opens the monitored episodes or movies that have no file, for the server chosen on that tab. Each row can be searched, interactively searched, unmonitored or opened, and **Search All** searches for everything missing.

**Architecture:**
- Missing is per service, not cross-service, so it lives in the modules (no Core hook).
- One generic paged-list model, `MissingList<Item>`, in LibraryManagerCore. It loads pages of 50, drops duplicates, guards against stale pages, and removes a row locally after it's unmonitored. Each module gives it a page loader.
- Sonarr and Radarr each add client calls for `wanted/missing` and the "search all" command, plus a screen in their UI target.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md`, section "Missing", plus "Decisions made while building".

## Global Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority (no Mac, no local Swift).
- TDD: push a failing test to CI first, then the code. Purely visual work is checked by the CI build.
- No swipe actions: buttons and long-press menus only.
- Plain names. No trailing "…" on buttons or menu items.
- Haptics and banners go through `FeedbackCenter`. Searches are followed in the banner with `FeedbackCenter.search`.
- Status colours follow Sonarr and Radarr.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. No session links.
- Branch: `feat/missing`. Record decisions in the spec's "Decisions made while building" and in this plan as they are made.

## Server facts (checked against Sonarr develop and Radarr develop sources, 2026-12-11)
- Sonarr `GET api/v3/wanted/missing?page=&pageSize=&sortKey=episodes.airDateUtc&sortDirection=descending&includeSeries=true&monitored=true` returns `{page, pageSize, totalRecords, records: [episode]}`. `monitored=true` means the episode and its series are both monitored. The records are episode resources with `series` included.
- Radarr `GET api/v3/wanted/missing?page=&pageSize=&sortKey=movieMetadata.sortTitle&sortDirection=ascending&monitored=true` returns the same shape with movie resources. Sort title A to Z is the web UI's default. It includes movies that aren't released yet; `isAvailable` says which.
- Search all: Sonarr `POST api/v3/command {"name": "MissingEpisodeSearch", "monitored": true}`. Radarr `POST api/v3/command {"name": "MissingMoviesSearch", "filterKey": "monitored", "filterValue": "true"}` (the web UI's body; the server searches every monitored movie without a file that isn't already in the queue).

## Decisions taken in this plan (builder's calls, flagged to the person)
- **Where the button goes.** The trailing toolbar already holds +, Select and Sort and Filter, so **Missing** goes on the leading side, next to the server picker when there is one. Icon `exclamationmark.magnifyingglass`. It opens Missing for the server selected on that tab.
- **Tapping a row opens the series or movie.** The row also has a search button on its right. Long-press: Search, Interactive Search, Unmonitor, Open Series (or Open Movie).
- **Rows have a small poster** from the server, like the calendar rows.
  - Sonarr: series title, "S01E05 · Title", and "Aired 3 Dec 2026".
  - Radarr: "Dune (2021)", then the release dates the server has ("In Cinemas 12 Mar · Digital 3 Apr"). Movies that aren't available yet also say "Not available yet" in grey.
- **The title shows the count:** "Missing" with "24 episodes" (or "12 movies") as the subtitle, from the server's total.
- **Unmonitor removes the row** at once and lowers the count. If the server refuses, the row stays and the error shows.
- **Search All** asks first: "Search for all missing episodes?" with "Sonarr searches your indexers for every monitored episode without a file (24). This can take a while." It's off when nothing is missing. It's followed in the banner like other searches.
- **Pull to refresh**, and more rows load as the end scrolls into view, as in History.

## Review Focus
1. **Pages shifting while you scroll.** A file arriving between page 1 and page 2 moves records up a page. Rows must not show twice. Pinned in Task 1 (`loadMoreSkipsDuplicates`).
2. **Pull to refresh while a page is loading.** The late page must not land in the fresh list, and no load-more may start during a reload. Pinned in Task 1 (`staleLoadMoreIsDropped`, `noLoadMoreDuringReload`).
3. **Unmonitor that fails.** The row stays and the count is unchanged. Pinned in Task 1 (`removeOnlyAfterSuccess`), with the Sonarr and Radarr screens calling `unmonitor` through the model.
4. **A record whose series is gone** (Sonarr) or a movie without a year (Radarr) still decodes and shows. Pinned in Task 2 (`decodesEpisodeWithoutSeries`) and Task 3 (`movieWithoutYearTitle`).
5. **Leaving the screen mid-load.** A cancelled load isn't shown as an error, and a later visit loads again. Pinned in Task 1 (`cancelledReloadRestores`).

---

### Task 1: The paged Missing list model

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/MissingList.swift`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/MissingListTests.swift`

**Interfaces:**
- Consumes: `PagedRecords<Record>` (Phase 3a, `LibraryManagerCore/History.swift`), `Loadable`.
- Produces:
  - `@MainActor @Observable public final class MissingList<Item: Identifiable & Sendable> where Item.ID: Sendable`
    - `public init(pageSize: Int = 50, load: @escaping @Sendable (_ page: Int, _ pageSize: Int) async throws(APIError) -> PagedRecords<Item>)`
    - `private(set) var state: Loadable<[Item]>`: the rows (first load uses LoadableView, as other lists do).
    - `private(set) var totalRecords: Int`, `var hasMore: Bool` (rows loaded < `totalRecords` and the last page wasn't empty), `private(set) var isLoadingMore: Bool`, `var loadMoreError: APIError?`, `private(set) var pageLoads: Int` (counts finished load-mores, for the spinner row's task id).
    - `func reload() async`: page 1. Keeps the previous rows while loading and on failure; a cancelled load restores the previous state (`.restoring`) without an error. Bumps a generation so older pages are dropped.
    - `func loadMore() async`: the next page. Nothing while a reload or another load-more runs, or when `!hasMore`. Skips rows whose `id` is already there. A failure sets `loadMoreError` and keeps the rows. A cancelled load changes nothing.
    - `func unmonitor(_ id: Item.ID, using call: () async throws(APIError) -> Void) async throws(APIError)`: runs `call`; only on success removes the row and lowers `totalRecords` by one.

- [ ] **Step 1: Write the failing tests** with a scripted loader actor (pages by number, a failure switch, a hold switch, recorded page numbers), using a small `struct Row: Identifiable, Sendable { let id: Int }`:
  - `reloadLoadsFirstPage`: rows of page 1, `totalRecords` from the reply, `hasMore` true when 2 of 5 are loaded.
  - `loadMoreAppendsNextPage`: page 2 is asked for and appended; `pageLoads == 1`.
  - `loadMoreSkipsDuplicates`: page 2 repeats the last row of page 1; it shows once.
  - `emptyPageEndsPaging`: an empty page 2 sets `hasMore` false although `totalRecords` is larger.
  - `failedLoadMoreKeepsRows`: rows unchanged, `loadMoreError == .unauthorized`, `hasMore` still true.
  - `failedReloadKeepsPrevious`: `.failed(error, previous:)` holds the earlier rows.
  - `cancelledReloadRestores`: a loader throwing `.cancelled` on the first load leaves `.idle`, no error.
  - `staleLoadMoreIsDropped`: hold page 2, reload with new pages, release: rows are only the reload's.
  - `noLoadMoreDuringReload`: hold page 1 of a second reload; `loadMore()` asks for nothing.
  - `removeOnlyAfterSuccess`: a throwing call keeps the row and the count; a succeeding one removes it and lowers `totalRecords`.
- [ ] **Step 2: Push and confirm the tests fail on CI** (type missing). Commit `test: paged Missing list model (RED)`.
- [ ] **Step 3: Implement `MissingList`.**
- [ ] **Step 4: Push and confirm CI passes.** Commit `feat: paged Missing list model`.

### Task 2: Sonarr missing episodes

**Files:**
- Modify: `Packages/Modules/Sources/SonarrCore/SonarrClient.swift` (protocol and client)
- Create fixture: `Packages/Modules/Tests/SonarrCoreTests/Fixtures/wanted-missing.json` (two episodes with `series`, one without)
- Modify: `Packages/Modules/Tests/SonarrCoreTests/FakeSonarr.swift`
- Test: `Packages/Modules/Tests/SonarrCoreTests/SonarrMissingTests.swift`

**Interfaces:**
- Produces on `SonarrServicing` and `SonarrClient`:
  - `func missing(page: Int, pageSize: Int) async throws(APIError) -> PagedRecords<Episode>` (query in "Server facts").
  - `@discardableResult func searchAllMissing() async throws(APIError) -> Int?`: the `MissingEpisodeSearch` command; returns its id.

- [ ] **Step 1: Failing tests:** `missingQuery` (exact query items for page 2, size 50), `decodesMissingPage` (total, series title on the first record, `S01E05` code via `episodeLabel`), `decodesEpisodeWithoutSeries` (`series == nil`), `searchAllMissingBody` (`{"name": "MissingEpisodeSearch", "monitored": true}`, returns the reply's id).
- [ ] **Step 2: Push, RED.** Commit `test: Sonarr missing episodes (RED)`.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Push, green.** Commit `feat: Sonarr missing episodes and search all`.

### Task 3: Radarr missing movies

Same shape as Task 2, in RadarrCore (`RadarrClient.swift`, `FakeRadarr.swift`, fixture `wanted-missing.json` with a released movie, one with `isAvailable: false`, one with year 0; test `RadarrMissingTests.swift`).

**Interfaces:**
- `RadarrServicing.missing(page: Int, pageSize: Int) -> PagedRecords<Movie>`, `RadarrServicing.searchAllMissing() -> Int?` (`MissingMoviesSearch` body from "Server facts").
- `public enum MissingText` in RadarrCore with `static func title(_ movie: Movie) -> String` ("Dune (2021)", the title alone for no year or 0) and `static func releases(_ movie: Movie) -> String?` ("In Cinemas 12 Mar 2026 · Digital 3 Apr 2026", only the dates that are set, in the order In Cinemas, Digital, Physical; nil for none). Dates use `.formatted(date: .abbreviated, time: .omitted)`.

- [ ] **Step 1: Failing tests:** `missingQuery`, `decodesMissingPage` (`isAvailable` false on the second), `movieWithoutYearTitle`, `releasesListsOnlySetDates` (exact string with `.formatted(date: .abbreviated, time: .omitted)` values), `noReleasesIsNil`, `searchAllMissingBody`.
- [ ] **Step 2: Push, RED.** Commit `test: Radarr missing movies (RED)`.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Push, green.** Commit `feat: Radarr missing movies and search all`.

### Task 4: Missing screens and the toolbar button

**Files:**
- Create: `Packages/Modules/Sources/SonarrUI/MissingEpisodesScreen.swift`, `Packages/Modules/Sources/RadarrUI/MissingMoviesScreen.swift`
- Modify: `SonarrUI/SeriesListScreen.swift`, `RadarrUI/MovieListScreen.swift` (leading toolbar button and a `navigationDestination` for a `MissingRoute`)

**Interfaces:**
- Consumes: `MissingList` (Task 1), the client calls (Tasks 2 and 3), `MissingText` (Task 3), `episodeLabel`, `CoverImages.source`, `PosterView`, `FeedbackCenter.search`, `EpisodeReleaseSearch`, `MovieReleaseSearch`, `InteractiveSearchScreen`, `SeriesRoute`, `MovieRoute`.

**Behaviour (both screens):**
- Title "Missing", inline, with the count as subtitle ("24 episodes", "1 movie"). `LoadableView` for the first load; empty: `ContentUnavailableView("Nothing Missing", systemImage: "checkmark.circle")`.
- Rows are `NavigationLink(value: SeriesRoute(id:))` (or `MovieRoute`), with a borderless magnifying-glass button on the right that starts a search for that row.
- Long-press: Search, Interactive Search, Unmonitor, Open Series (or Open Movie).
- Unmonitor calls `list.unmonitor(id) { try await client.setEpisodesMonitored(ids: [id], false) }` (Radarr: `setMovieMonitored(id:, false)`) inside `feedback.run("Unmonitoring", success: "Unmonitored <code or title>")`.
- Toolbar: "Search All" (`magnifyingglass`), disabled while `totalRecords == 0`, with the confirmation from "Decisions". Then `feedback.search("missing episodes")` (or "missing movies") with `searchAllMissing()`.
- Spinner row at the end while `hasMore`, `.task(id: "\(pageLoads)-\(rows.count)")` calling `loadMore()`. A `loadMoreError` shows a small "Couldn't load more" row with Retry.
- Pull to refresh calls `reload()`.
- In the library screens, a leading `ToolbarItem` "Missing" with `exclamationmark.magnifyingglass` pushes `MissingRoute()`. It isn't shown in Select mode.

- [ ] **Step 1: Implement both screens and the buttons.**
- [ ] **Step 2: Push and confirm the CI build and tests pass.** Commit `feat: Missing screens for series and movies`.

### Task 5: Review, docs and handoff
- [ ] **Step 1:** Final whole-branch review (superpowers:requesting-code-review). Fix what matters with tests. Add the rest to `/mnt/project-files/foyer/deferred-issues.md` under "Phase 3c: missing".
- [ ] **Step 2:** Spec: Delivery step 9 **Done**, and a "Missing (3c)" block in "Decisions made while building". Tick this plan. Copy both to `/mnt/project-files/foyer/`.
- [ ] **Step 3:** Fast-forward `main` once CI is green (no manual run) and report the build to test.
