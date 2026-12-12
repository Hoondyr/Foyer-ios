# Parity Phase 12b: Several Servers at Once — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Inside Series or Movies, the single-server picker becomes a **tick list**. Tick several Sonarr (or Radarr) servers to see all their shows (or movies) in one list, act on any row, mass edit across servers, and see Missing from all of them.

**Architecture:**
- Every library item is wrapped with the server it came from: `Served<Item>` with id `ServedID(server, item)`. The same show on two servers is two rows (decision 3).
- `SeriesLibraryModel` and `MovieLibraryModel` take several `ServerClient`s instead of one client. They load all servers at once, merge, and keep a list of servers that failed. Search, sort and filter work on the merged list.
- Selection holds `ServedID`s. A mass change is split by server: one request per server, and one banner for the total (`BulkOutcome`).
- The roots (`SonarrLibraryRoot`, `RadarrLibraryRoot`) keep the ticked servers (`ServerTicks`) and open a session for each. Routes carry the server, so detail, edit, files and history act on the row's own server.
- Missing merges each server's pages with a cutoff, so rows never jump when the next page loads (`MissingMerge`, the same idea as `HistoryMerge`).

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-11-navigation-design.md` (decisions 2 and 3, Goals, Builder's calls 1 to 3), plus the parity spec `docs/superpowers/specs/2026-12-09-management-parity-design.md` "Decisions made while building".

## Global Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority (no Mac).
- TDD: push a failing test to CI first, then the code. Purely visual work is checked by the CI build.
- No swipe actions. Plain names, no trailing "…". Negative outcomes show an X. Status colours follow Sonarr and Radarr. Banners and haptics go through `FeedbackCenter`.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. No session links.
- **One branch, `feat/multi-server`**, for the whole phase. Test builds come from it; it's merged into main only when the person is happy (CLAUDE.md).
- `Core` and `SharedUI` stay free of `LibraryManagerCore`.
- Saved data keeps working: `sonarr.selectedInstance` / `radarr.selectedInstance` become the first ticked server.

## Decisions taken in this plan (builder's calls, flagged to the person)
- **Two parts, one branch.** Part 1 (Tasks 1 to 5): ticks, merged Series and Movies lists, per-row actions, Add, mass edit. Part 2 (Tasks 6 to 7): Missing across servers. A test build goes out after each part.
- **Tick menu:** the server button (top left, `server.rack`) opens a menu of Toggles, one per server, like Calendar's filter. Its label is the server name with one ticked, "2 Servers" with more. The last ticked server can't be unticked. Remembered as `sonarr.tickedInstances` / `radarr.tickedInstances`.
- **Server name on rows and cards:** only when more than one server is ticked. Rows: a third line under "year · network", secondary style. Cards: a caption under the title.
- **Sort ties:** the same show on two servers sorts by server name next, so the order never flickers.
- **A server that fails** while others load: its rows are missing and a red banner at the top says "Couldn't reach Sonarr 4K: <reason>" (several servers are listed on separate lines). Pull to refresh retries all. If every ticked server fails, the usual "Couldn't Load" screen shows.
- **+ Add with several servers ticked:** the + button becomes a menu of server names. Choosing one opens Add for that server. With one, + opens Add straight away.
- **Mass edit:** Monitor, Unmonitor, Series Type, Season Folders, Minimum Availability and Delete work across servers. Quality Profile, Root Folder and Tags are only offered when every selected item is on one server. Otherwise they show greyed out with the footnote "Pick items from one server to change profile, folder or tags".
- **Banner after a mass change:** "Updated 12 series" (tick) when every server succeeded. "Updated 10 series. Failed on Sonarr 4K: <reason>" (X) when any failed. Delete reads the same with "Deleted".
- **Missing:** uses the Library's ticks. Rows show the server name when several are ticked. Search All asks first with the total ("Search for 37 missing episodes on 2 servers?") and sends the command to each server; the banner reports per server like a mass change. Manual Import becomes a menu of server names when several are ticked.

## Review Focus
1. The same series on two ticked servers: two rows, and toggling Monitor on one must not change the other. (Task 2 tests.)
2. One server slow or failing: the others show, the banner names the failing one, and a late answer from a server you've since unticked must not reappear. (Task 2, Task 4 tests via `LoadGate`.)
3. Mass edit where one server fails: the other server's change still applies, the list reloads, and the banner is an X naming the server. (Task 3 tests.)
4. Upgrading from 12a: the old single selection becomes the ticked set; an id that no longer exists falls back to the first server. (Task 1 tests.)
5. Missing paging across servers: loading the next page never inserts a row above what is shown, and one server running out of pages doesn't stop the others. (Task 6 tests.)

---

### Task 0: Tapping Library pops to the list (asked for by the person at approval)
Tapping the Library tab while on a detail screen inside the Library should go back to the Series or Movies list; today it stays put, because the Library tab holds a stack per section and the system's pop-to-root doesn't reach them.
- `RootView` gets a tab selection; re-selecting Library (the binding's setter called with the same value) bumps a counter passed down as `EnvironmentValues.libraryPopToRoot`.
- Each library root owns its `NavigationPath` (`NavigationStack(path:)`) and clears it when the counter changes while its section is shown.
- Visual; checked by the CI build and the person.

### Task 1: Ticks and served items

**Files:**
- Create: `Sources/SharedUI/ServerTicks.swift`, `Sources/LibraryManagerCore/Served.swift`
- Modify: `Sources/LibraryManagerCore/FileSelection.swift` (generic `ItemSelection<ID>`, `typealias FileSelection = ItemSelection<Int>`)
- Test: `Tests/SharedUITests/ServerTicksTests.swift`, `Tests/LibraryManagerCoreTests/ServedTests.swift`

**Interfaces (produces):**
- `public enum ServerTicks { static func resolve(saved: String, legacy: String, available: [UUID]) -> [UUID]; static func toggle(_ id: UUID, in ticked: [UUID], available: [UUID]) -> [UUID]; static func encode(_ ids: [UUID]) -> String }` — `resolve` keeps saved ids that still exist, in `available` order; with none, the legacy id if it exists; otherwise the first. Never empty when `available` isn't. `toggle` won't untick the last one.
- `public struct ServerTag: Hashable, Sendable { id: UUID; name: String }`
- `public struct ServedID: Hashable, Sendable { server: UUID; item: Int }`
- `public struct Served<Item: Identifiable & Sendable>: Identifiable, Sendable where Item.ID == Int { server: ServerTag; item: Item; var id: ServedID }`
- `public struct ServerClient<Client: Sendable>: Sendable { tag: ServerTag; client: Client }`
- `public struct ServerFailure: Sendable, Equatable { server: ServerTag; error: APIError }`

- [ ] **Step 1: Failing tests.** `ServerTicksTests`: `keepsSavedTicksInServerOrder`, `dropsGoneServers`, `upgradesFromSingleSelection` (saved "" and legacy = second id → [second]), `fallsBackToFirst`, `cannotUntickTheLast`, `encodeRoundTrips`. `ServedTests`: `sameItemOnTwoServersHasTwoIDs`. Stub `resolve` to return `[]` and `toggle` to return `ticked`.
- [ ] **Step 2: Push, CI fails** on those tests only.
- [ ] **Step 3: Implement**, rename `FileSelection` to the generic type with the typealias (no behaviour change to file lists).
- [ ] **Step 4: Push, CI green.** Commit `feat: server ticks and served items`.

### Task 2: Merged library models

**Files:**
- Modify: `Sources/SonarrCore/SeriesLibraryModel.swift`, `Sources/RadarrCore/MovieLibraryModel.swift`, `SeriesFilter` / `MovieFilter` (work on `[Served<…>]`, ties by server name)
- Create: `Sources/LibraryManagerCore/MultiServerLoad.swift`
- Test: `Tests/SonarrCoreTests/SeriesLibraryMultiServerTests.swift`, `Tests/RadarrCoreTests/MovieLibraryMultiServerTests.swift`; existing library tests move to the one-server form of the new init.

**Interfaces:**
- Consumes: Task 1 types.
- Produces:
  - `MultiServerLoad.all<Client, Item>(_ servers: [ServerClient<Client>], _ call: @Sendable (Client) async throws(APIError) -> [Item]) async -> (items: [Served<Item>], failures: [ServerFailure])` — concurrent, results in server order; `.cancelled` from any server makes the whole load `.cancelled`.
  - `SeriesLibraryModel(servers: [ServerClient<any SonarrServicing>])`; `state: Loadable<[Served<Series>]>`; `failures: [ServerFailure]`; `visible: [Served<Series>]`; `selection: ItemSelection<ServedID>`; `toggleMonitored(_ id: ServedID)`, `delete(_ id: ServedID, deleteFiles:)`, `replace(_ series: Series, on server: UUID)`, `selectedSeries: [Served<Series>]`, `selectedServers: Set<UUID>`, `client(for server: UUID) -> (any SonarrServicing)?`. Same for `MovieLibraryModel` with `Movie`.
- [ ] **Step 1: Failing tests** (Sonarr; Radarr mirrors with `FakeRadarr`):
  - `mergesBothServers`: two fakes with series 1 and 2 → visible has 4 rows, sorted by title, ties by server name.
  - `sameSeriesOnTwoServersIsTwoRows`: both fakes return id 7 → two rows with different `ServedID`s.
  - `toggleMonitoredOnlyTouchesItsServer`: toggling (A, 7) calls fake A only and leaves (B, 7) as it was.
  - `oneServerFailingShowsTheOthers`: fake B throws → state loaded with A's rows, `failures == [B]`.
  - `allServersFailingIsFailed`: both throw → `.failed`.
  - `replaceTargetsTheRightServer`.
  Stub: the new init and properties compile, `load()` uses only the first server.
- [ ] **Step 2: Push, CI fails** on the multi-server expectations.
- [ ] **Step 3: Implement** with `MultiServerLoad.all`. `selection.prune` keeps only ids still loaded.
- [ ] **Step 4: Push, CI green.** Commit `feat: library models load several servers`.

### Task 3: Mass edit across servers

**Files:**
- Create: `Sources/LibraryManagerCore/BulkOutcome.swift`
- Modify: both library models' `bulkEdit` / `bulkDelete`
- Test: `Tests/LibraryManagerCoreTests/BulkOutcomeTests.swift`, cases in the Task 2 test files

**Interfaces (produces):**
- `public struct BulkOutcome: Sendable, Equatable { succeeded: Int; failures: [ServerFailure]; func message(verb: String, singular: String, plural: String) -> String; var isFailure: Bool }`
- `bulkEdit(_:) async -> BulkOutcome`, `bulkDelete(…) async -> BulkOutcome` (one request per server, in parallel; success ends Select mode only when nothing failed; the list always reloads).
- [ ] **Step 1: Failing tests.** `BulkOutcomeTests`: "Updated 12 series"; "Updated 10 series. Failed on Sonarr 4K: <message>"; two failures list both names; `isFailure`. Model tests: `bulkEditSplitsByServer` (fake A gets A's ids only, fake B B's), `bulkEditPartialFailureKeepsSelection`.
- [ ] **Step 2: Push, CI fails.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Push, CI green.** Commit `feat: mass edit across servers`.

### Task 4: Tick menu and merged screens

**Files:**
- Modify: `Sources/SonarrUI/SonarrModule.swift` (root), `Sources/RadarrUI/RadarrModule.swift`, `SeriesListScreen.swift`, `MovieListScreen.swift`, `SeriesDetailScreen` / `MovieDetailScreen` callers, `Sources/SharedUI/LoadableView.swift` (optional failures banner) or a `ServerFailuresBanner` view in LibraryManagerUI
- Routes: `SeriesRoute(server: UUID, id: Int)`, `MovieRoute(server: UUID, id: Int)`

Steps (visual; CI build is the check):
- [ ] **Step 1: Root.** `@AppStorage("sonarr.tickedInstances")`; ticked = `ServerTicks.resolve(saved:legacy: selectedID, available:)`. Open a connection for each ticked server (in parallel); ones that fail go into the failures banner. `LoadGate` key becomes `[InstanceLoadKey]` for the ticked servers; the list keeps the old sessions on screen until the new set answers (as 12a). Tick menu as in the decisions.
- [ ] **Step 2: Lists.** `SeriesListScreen(sessions: [SonarrSession])` builds the model from them. Rows, cards, context menus, search, destinations and onChange use `Served<Series>` and the route's server. Server name line when `sessions.count > 1`. Failures banner at the top.
- [ ] **Step 3: Add and mass edit UI.** + becomes a server menu with several servers. Profile, Root Folder and Tags are disabled with the footnote unless `selectedServers.count == 1`, and use that server's client. Banners come from `BulkOutcome`.
- [ ] **Step 4: Push, CI green.** Commit `feat: tick several servers in the Library`.

### Task 5: Part 1 test build
- [ ] Update the parity spec decisions and this plan with anything ruled while building. Copy docs to project files.
- [ ] Send the person the branch build. Fix what they find on the same branch.

### Task 6: Missing across servers

**Files:**
- Create: `Sources/LibraryManagerCore/MissingMerge.swift`
- Modify: `MissingEpisodesScreen.swift`, `MissingMoviesScreen.swift`, the Sonarr and Radarr Missing models or `MissingList` callers
- Test: `Tests/LibraryManagerCoreTests/MissingMergeTests.swift`

**Interfaces (produces):**
- `public struct MissingMerge<Item: Identifiable & Sendable> where Item.ID == Int { init(order: @escaping @Sendable (Item, Item) -> Bool); mutating func append(_ page: PagedRecords<Item>, from server: ServerTag, pageSize: Int); mutating func stopPaging(_ server: UUID); mutating func remove(_ id: ServedID); var visible: [Served<Item>]; var hasMore: Bool; var lanesToLoad: [UUID]; var totalRecords: Int }` — `order` is the service's own order (Sonarr: air date newest first; Radarr: sort title A to Z). Items past the cutoff (the "last loaded" item of any server that still has pages) are held back.
- [ ] **Step 1: Failing tests:** `nextPageNeverInsertsAboveShown`, `finishedServerDoesNotHoldOthersBack`, `lanesToLoadIsTheOneHoldingTheCutoff`, `duplicatesAcrossServersAreTwoRows`, `removeAfterUnmonitorShiftsOnlyThatServer` (keeps 3c's step-back-a-page behaviour per server), `totalAddsServers`.
- [ ] **Step 2: Push, CI fails.**
- [ ] **Step 3: Implement**, then the screens: merged rows with server names, per-row actions on the row's server, Search All confirmation with the total and per-server banner (`BulkOutcome`, verb "Searched"), Manual Import as a server menu with several ticked.
- [ ] **Step 4: Push, CI green.** Commit `feat: Missing across ticked servers`.

### Task 7: Review, docs and finish
- [ ] Final whole-branch review (opus), one fix pass, deferred minors into `deferred-issues.md`.
- [ ] Parity spec: step 12 marked done; decisions recorded. Navigation design: 12b shipped. `docs/modules/arr-shaped-services.md`: how a new library service takes `ServerClient`s and `Served` items.
- [ ] Test build to the person; merge `feat/multi-server` into main only when they're happy.

## Rulings while building

- Tasks 2, 3, 4 and 6 landed as one failing-tests commit and one passing commit: the screens had to compile against the new model API before any test could run on CI.
- `MissingList` itself became multi-server (one lane per server through `MissingMerge`) rather than adding a second list type. Its existing tests run against one server; `MissingPagingRow` now needs `Item.ID == Int`.
- `MissingMerge` merges the servers' lanes in turn, keeping each server's own order, instead of re-sorting; with one server the list is exactly what the server sent. It also owns each server's next page (`nextPage(_:)`), stepping back a page after unmonitors.
- Search All with several servers starts every server's search and reports "Started search on 2 servers" (or which failed); one server still follows its search in the banner.
- The tick menu stays open while ticking (`menuActionDismissBehavior(.disabled)`); the last ticked server's toggle is disabled.
- Profile, Root Folder and Tags sit under a disabled menu section titled "Pick items from one server to change profile, folder or tags" (menus show no footers).
- If every ticked server fails to connect, the load isn't marked done, so coming back to the Library tries again.
- Final review fixes: `MissingMerge` keeps each server's boundary (the last record of its last page) so unmonitoring never moves the cutoff, and uses one complete order (service order, then server name, then id) so ties across servers never slot in above shown rows. Missing keeps paging even when every loaded row was unmonitored. A ticked server that couldn't be reached is tried again on pull to refresh or when coming back (the load isn't marked done), and a newly reachable server rebuilds the list. Tapping Library again also closes a screen opened right after adding.
- Bug from the person's testing: items from the second ticked server took the first server's identity. Release-only: answers from a task group were matched to servers by index. Fixed with `MultiServerLoad.perServer` (each answer carries its server), the same in `TickedConnections`, `MissingList` and `HistoryFeed`. CI runs the multi-server suites in Release as a step before the Debug tests.
