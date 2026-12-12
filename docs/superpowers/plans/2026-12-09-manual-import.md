# Manual Import Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Fix a stuck download from the phone: list its files, edit each file's match, quality, languages and release group, re-check with the server, and import the selected files.

**Architecture:** One shared, service-agnostic core in LibraryManagerCore (file model, pure `ManualImportModel`, `ManagerManualImporter` that speaks the identical Sonarr/Radarr v3 endpoints, switched by `ImportKind`). One shared UI in LibraryManagerUI (file list, editor). Sonarr and Radarr only supply their library list and episode list and expose the screen through a new `ServiceModule.manualImportView` hook that Activity calls.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, typed throws `throws(APIError)`, XcodeGen, GitHub Actions (`.github/workflows/build.yml`).

**Spec:** `docs/superpowers/specs/2026-12-09-manual-import-design.md`

## Global Constraints

- No third-party dependencies. Swift 6, iOS 27, typed throws. CI is the authority (no Mac; every RED and GREEN is a push to the branch and a CI run).
- No swipe actions anywhere. Use buttons and long-press menus.
- Haptics and banner feedback go through the existing `FeedbackCenter`.
- Supported servers: Sonarr v4+ and Radarr v5+. On an older server, show the server's error with "Use the web UI for this server". Nothing is imported.
- A file is imported only when its checkbox is on. Files with no rejections start checked; files with rejections start unchecked.
- `quality` (with `revision`) and `languages` are kept as raw JSON and sent back unchanged unless the person picks new ones. A new quality is sent as `{"quality": <definition's quality object>, "revision": {"version": 1, "real": 0, "isRepack": false}}`.
- Import modes: Hardlink/Copy Files (`"copy"`, the default), Move Files (`"move"`). No Auto (changed 2026-12-12, see the end of this plan).
- Success banner text: "Imported N files" ("Imported 1 file" for one).
- Push RED commits with tests only, confirm CI fails for the expected reason, then push GREEN. Merge by pushing `main` only.

## Rulings made while planning (deviations from the spec)

- **Entry point:** the spec says the ••• menu; the person removed that button today and chose long-press only. "Manual Import…" goes in the row's long-press menu (first item when `needsImportAction`), and rows that need an import action also get a small bordered "Manual Import" button, since that is the case the person asked for ("a manual import one when an action is required").
- **One editor, not per-service editors:** both services differ only in series/season/episodes vs movie. A single `ImportFileEditor` driven by `ImportKind` lives in LibraryManagerUI; SonarrUI/RadarrUI only build the importer and return the screen from the hook. Cost if wrong: a later service with a different match shape needs its own section; the editor takes a `kind` switch, so it is a local change.
- **List query:** `downloadId` plus `filterExistingFiles=false` only; the queue item doesn't carry `seriesId`/`seasonNumber` and the server resolves the tracked download from `downloadId`. Cost if wrong: files of an untracked download don't match; the person edits them.
- **Merge after re-check:** the person's choices stay authoritative. From the server's reply the model takes `rejections` always, and season/episodes/quality/languages/release group only where the local file has none. `path`, `relativePath`, `size` never change.

## Review Focus

1. A download whose folder has no importable files (server returns `[]`) → "No Files Found" view, Import disabled.
2. Older server or download no longer tracked: list call fails (400/404/500) → error view with the server message and "Use the web UI for this server"; nothing else happens.
3. Re-check call fails after an edit → the edit is kept, the banner shows the error, the file's rejections are unchanged and its checkbox is not touched.
4. Activity's 5-second refresh removes or changes the item while the sheet is open → the sheet stays open on its own copy of the item.
5. Bulk "Set series" across files that were matched to other series → their season and episodes are cleared, so they come back with rejections and stay as the person left them.

Each line has a test in the owning task (1, 3, 5 in Task 3; 2 in Task 4; 4 is structural in Task 5: the sheet is presented with `item:` from a copied `ActivityItem`, never an index).

---

### Task 1: Activity items carry the download id and the "needs import" flag

**Files:**
- Modify: `Packages/Modules/Sources/Core/Aggregation/ActivityItem.swift`
- Modify: `Packages/Modules/Sources/LibraryManagerCore/ActivityStatusMapping.swift`
- Modify: `Packages/Modules/Sources/SonarrCore/SonarrModels.swift`, `SonarrSources.swift`
- Modify: `Packages/Modules/Sources/RadarrCore/RadarrModels.swift`, `RadarrSources.swift`
- Modify fixtures: `Tests/SonarrCoreTests/Fixtures/queue.json`, `Tests/RadarrCoreTests/Fixtures/queue.json` (add `"downloadId"` to records; make one Sonarr record `"trackedDownloadState": "importBlocked", "status": "completed"`)
- Test: `Tests/LibraryManagerCoreTests/ActivityStatusTests.swift`, `Tests/SonarrCoreTests/SonarrSourcesTests.swift`, `Tests/RadarrCoreTests/RadarrSourcesTests.swift`

**Interfaces:**
- Produces: `ActivityItem.downloadID: String?`, `ActivityItem.needsImportAction: Bool` (init params `downloadID: String? = nil, needsImportAction: Bool = false` appended at the end). `public func needsImportAction(status: String?, trackedDownloadState: String?) -> Bool` in LibraryManagerCore. `SonarrQueueRecord.downloadId: String?`, `RadarrQueueRecord.downloadId: String?`.

- [x] **Step 1: Write the failing tests**

```swift
@Test func needsImportActionStates() {
    #expect(needsImportAction(status: "completed", trackedDownloadState: "importPending"))
    #expect(needsImportAction(status: "completed", trackedDownloadState: "importBlocked"))
    #expect(needsImportAction(status: "completed", trackedDownloadState: "failedPending"))
    #expect(needsImportAction(status: "warning", trackedDownloadState: "downloading"))
    #expect(!needsImportAction(status: "downloading", trackedDownloadState: "downloading"))
    #expect(!needsImportAction(status: nil, trackedDownloadState: nil))
}
```
In SonarrSourcesTests and RadarrSourcesTests: the queue item from the fixture has `downloadID == "<fixture value>"`; the importBlocked record has `needsImportAction == true`, the downloading one `false`.

- [x] **Step 2: Push RED; CI fails on the missing members.**
- [x] **Step 3: Implement.** Case-insensitive compare, like `activityStatus`. Decode `downloadId` with `decodeIfPresent`. Sources pass both new fields.
- [x] **Step 4: Push GREEN; CI passes all suites.**

### Task 2: Manual import file model and request bodies

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/ManualImportFile.swift`
- Modify: `Packages/Modules/Sources/LibraryManagerCore/Release.swift` (move the private `Rejection` decoder to an internal `RejectionText` type so both models use it)
- Create fixtures: `Tests/LibraryManagerCoreTests/Fixtures/manualimport-sonarr.json` (2 files: one clean with series, season 1, episodes 5–6, quality, languages, releaseGroup, releaseType `"multiEpisode"`; one sample with rejections as `{"reason": "Sample", "type": "permanent"}` and no episodes), `manualimport-radarr.json` (1 file with `movie {id, title, year}`, one string rejection), `qualitydefinition.json`, `language.json`, `manualimport-reprocess-sonarr.json` (reprocess reply: `seriesId`, no `series`, no `size`/`relativePath`)
- Test: `Tests/LibraryManagerCoreTests/ManualImportFileTests.swift`

**Interfaces:**
- Produces:
  - `public enum ImportKind: Sendable { case series, movie }` with `mediaKey` (`"seriesId"`/`"movieId"`).
  - `public enum ImportMode: String, CaseIterable, Sendable { case auto, move, copy }` with `title` ("Auto", "Move", "Copy").
  - `public struct ImportEpisode: Decodable, Identifiable, Hashable, Sendable { id, seasonNumber, episodeNumber: Int; title: String?; hasFile: Bool }`
  - `public struct QualityOption: Identifiable, Hashable, Sendable { id: Int; name: String; raw: JSONValue }` decoded from one qualitydefinition entry's `quality`.
  - `public struct LanguageOption: Decodable, Identifiable, Hashable, Sendable { id: Int; name: String }`
  - `public struct ManualImportFile: Decodable, Identifiable, Hashable, Sendable` with `id` (= `path`), `path`, `relativePath`, `folderName: String?`, `size: Int64`, `downloadID: String?`, `var mediaID: Int?` (from `series.id`, `seriesId`, `movie.id` or `movieId`), `var mediaTitle: String?`, `var mediaYear: Int?`, `var seasonNumber: Int?`, `var episodes: [ImportEpisode]`, `var quality: JSONValue?`, `var languages: JSONValue` (array, `[]` when missing), `var releaseGroup: String?`, `indexerFlags: Int`, `releaseType: JSONValue?`, `var rejections: [String]`; computed `qualityName: String` ("Unknown" when missing), `languageNames: [String]`, `func matchLine(_ kind: ImportKind) -> String`.
  - `extension ManualImportFile { func reprocessItem(_ kind: ImportKind) -> JSONValue; func importItem(_ kind: ImportKind) -> JSONValue }`
  - `QualityOption.modelJSON: JSONValue` (the `{"quality":…, "revision":…}` wrapper from Global Constraints).

- [x] **Step 1: Write the failing tests** (`ManualImportFileTests`):
  - `decodesSonarrFiles`: first file `mediaID == 1`, `mediaTitle == "The Expanse"`, `seasonNumber == 1`, episode numbers `[5, 6]`, `qualityName == "WEBDL-1080p"`, `languageNames == ["English"]`, `rejections == []`; second file `rejections == ["Sample"]`, `episodes == []`.
  - `decodesRadarrFile`: `mediaTitle == "Dune"`, `mediaYear == 2021`, `rejections == ["Not an upgrade"]`.
  - `decodesReprocessReplyWithoutSeries`: `mediaID == 1` from `seriesId`, `mediaTitle == nil`.
  - `matchLines`: series → `"The Expanse · S1 · E5–E6"`; non-contiguous episodes 1,3 → `"The Expanse · S1 · E1, E3"`; no series → `"No series chosen"`; series without episodes → `"The Expanse · S1 · No episodes"`; movie → `"Dune (2021)"`; no movie → `"No movie chosen"`.
  - `sonarrReprocessItem`: keys exactly `path, seriesId, seasonNumber, episodeIds, quality, languages, releaseGroup, downloadId, indexerFlags, releaseType`; `episodeIds == [ids]`; `quality` equals the fixture's raw quality.
  - `radarrImportItem`: keys exactly `path, folderName, movieId, quality, languages, releaseGroup, indexerFlags, downloadId`.
  - `nilQualityIsOmitted`: a file with `quality == nil` → `importItem` has no `quality` key.
  - `qualityOptionModelJSON`: `.modelJSON["revision"] == {"version":1,"real":0,"isRepack":false}` and `["quality"]` equals the definition's quality object.
  - `decodesQualitiesAndLanguages`: names from the two fixtures, in server order.
- [x] **Step 2: Push RED; CI fails on missing types.**
- [x] **Step 3: Implement** in `ManualImportFile.swift`. Episode ranges: consecutive numbers join as `E5–E6` (en dash), otherwise comma-separated.
- [x] **Step 4: Push GREEN; all suites pass (Release decoding tests still green after moving the rejection decoder).**

### Task 3: ManualImportModel (selection, edits, merge) and import feedback text

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/ManualImportModel.swift`
- Modify: `Packages/Modules/Sources/LibraryManagerCore/SearchFeedback.swift` (add `ImportFeedback`)
- Test: `Tests/LibraryManagerCoreTests/ManualImportModelTests.swift`, `SearchFeedbackTests.swift`

**Interfaces:**
- Consumes: Task 2 types.
- Produces:
  - `public enum ImportEdit: Sendable { case media(id: Int, title: String, year: Int?), season(Int), episodes([ImportEpisode]), quality(QualityOption), languages([LanguageOption]), releaseGroup(String) }`
  - `public struct ManualImportModel: Sendable` with `init(kind: ImportKind, files: [ManualImportFile])`, `private(set) var files`, `var selection: Set<String>`, `var mode: ImportMode = .auto`, `selectedFiles: [ManualImportFile]` (list order), `selectedWithProblems: [ManualImportFile]`, `canImport: Bool`, `importTitle: String`, `mutating func toggle(_ id: String)`, `selectAll()`, `selectNone()`, `mutating func apply(_ edit: ImportEdit, to ids: Set<String>) -> [ManualImportFile]` (returns the changed files to re-check), `mutating func merge(rechecked: [ManualImportFile])`.
  - `public enum ImportFeedback { static func working(count: Int) -> String; static func result(_ outcome: CommandOutcome?, count: Int) -> SearchFeedback.Result }`

- [x] **Step 1: Write the failing tests:**
  - `cleanFilesStartSelected`: fixture-shaped files, one clean and one rejected → `selection == [clean.id]`.
  - `importTitleCounts`: 0 → "Import Files" and `canImport == false`; 1 → "Import 1 File"; 3 → "Import 3 Files".
  - `selectAllAndNone`, `toggle`.
  - `changingSeriesClearsSeasonAndEpisodes` (Review Focus 5): `.media(id: 9, …)` on two files matched to series 1 → both `mediaID == 9`, `seasonNumber == nil`, `episodes == []`; return value has both.
  - `changingSeasonClearsEpisodes`.
  - `newQualityUsesModelJSON`: after `.quality(option)`, `file.quality == option.modelJSON`.
  - `languagesBecomeIdNameArray`: `.languages([LanguageOption(id: 1, name: "English")])` → `languages == [{"id":1,"name":"English"}]`.
  - `cleanRecheckSelectsFile`: unselected rejected file, merge reply with `rejections == []` → selected.
  - `problemRecheckKeepsSelection`: selected file, reply still has rejections → still selected; unselected stays unselected.
  - `mergeKeepsPersonChoices`: local `mediaTitle "X"`, `episodes [e5]`; reply `mediaTitle nil`, `episodes [e7]` → title "X", episodes `[e5]`, rejections from reply; local episodes empty → reply's episodes taken.
  - `mergeIgnoresUnknownPaths`.
  - `failedRecheckChangesNothing` (Review Focus 3): `apply` an edit, do not merge → edit kept, rejections and selection unchanged.
  - `selectedWithProblemsListsOnlySelected`.
  - `ImportFeedback`: `result(.finished(message: nil), count: 1).text == "Imported 1 file"`, count 3 → "Imported 3 files"; `.failed("Disk full")` → "Import failed: Disk full", isFailure; `.stillRunning` → "Still importing on the server"; `nil` → "Import started"; `working(count: 2) == "Importing 2 files…"`.
  - Empty model (Review Focus 1): `ManualImportModel(kind: .series, files: []).canImport == false`.
- [x] **Step 2: Push RED; CI fails on missing types.**
- [x] **Step 3: Implement.** `apply` changes only files whose ids are in the set; `.releaseGroup("")` stores nil.
- [x] **Step 4: Push GREEN.**

### Task 4: Talking to the server (ManagerManualImporter)

**Files:**
- Modify: `Packages/Modules/Sources/LibraryManagerCore/ManagerAPI.swift` (endpoints)
- Create: `Packages/Modules/Sources/LibraryManagerCore/ManualImporter.swift`
- Modify: `Packages/Modules/Sources/SonarrCore/SonarrClient.swift`, `Packages/Modules/Sources/RadarrCore/RadarrClient.swift` (factory)
- Test: `Tests/LibraryManagerCoreTests/ManualImporterTests.swift`, one factory test each in `SonarrClientTests` / `RadarrClientTests`

**Interfaces:**
- Consumes: Task 2 types, `CommandStatus`, `ManagerAPI.commandID(from:)`.
- Produces:
  - `public struct ImportMediaChoice: Identifiable, Hashable, Sendable { id: Int; title: String; year: Int? }`
  - `public protocol ManualImporting: Sendable { var kind: ImportKind { get }; files(downloadID:) -> [ManualImportFile]; reprocess(_:) -> [ManualImportFile]; startImport(_:mode:) -> Int?; commandStatus(id:) -> CommandStatus; qualities() -> [QualityOption]; languages() -> [LanguageOption]; mediaChoices() -> [ImportMediaChoice]; episodes(seriesID:) -> [ImportEpisode] }`, every method `async throws(APIError)`.
  - `public struct ManagerManualImporter: ManualImporting` with `init(kind:, http:, connection:, mediaChoices: @Sendable () async throws(APIError) -> [ImportMediaChoice], episodes: @Sendable (Int) async throws(APIError) -> [ImportEpisode])`.
  - `SonarrClient.manualImporter() -> ManagerManualImporter` (series from `series()` sorted by `sortTitle ?? title`, episodes from `episodes(seriesID:)`); `RadarrClient.manualImporter()` (movies from `movies()`, episodes returns `[]`).
  - Languages keep the server order and every entry.

- [x] **Step 1: Write the failing tests** with `StubURLProtocol`:
  - `listsFilesForDownload`: request is `GET /api/v3/manualimport` with query `downloadId=abc` and `filterExistingFiles=false`; returns 2 files.
  - `listFailureSurfaces` (Review Focus 2): route returns 500 → throws `APIError` (not an empty list).
  - `reprocessPostsItems`: `POST /api/v3/manualimport`, body is an array of `reprocessItem(.series)` values; reply decoded.
  - `importPostsCommand`: `POST /api/v3/command`, body `{"name":"ManualImport","importMode":"copy","files":[importItem…]}`; reply `{"id": 55}` → returns 55.
  - `qualitiesAndLanguages`: `GET /api/v3/qualitydefinition`, `GET /api/v3/language`.
  - Sonarr/Radarr factory: `mediaChoices()` maps the existing series/movie fixtures to choices with titles and years.
- [x] **Step 2: Push RED.**
- [x] **Step 3: Implement.** Endpoints in `ManagerAPI`: `manualImportFiles(downloadID:)`, `reprocess(_ items: [JSONValue])`, `qualityDefinitions()`, `languages()`; import goes through the existing `command(_:)`.
- [x] **Step 4: Push GREEN.**

### Task 5: Screens, Activity entry point and module hooks

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerUI/ManualImportScreen.swift` (list, toolbar, bottom bar, confirmation)
- Create: `Packages/Modules/Sources/LibraryManagerUI/ImportFileCard.swift`
- Create: `Packages/Modules/Sources/LibraryManagerUI/ImportFileEditor.swift` (single-file editor and bulk "Set for Selected" sheet; the bulk sheet reuses the editor's pickers)
- Create: `Packages/Modules/Sources/LibraryManagerUI/ImportFeedback+Run.swift` (`FeedbackCenter.importFiles(count:start:status:) async -> Bool`, mirroring `search`)
- Modify: `Packages/Modules/Sources/SharedUI/ServiceModule.swift` (hook + default nil), `Packages/Modules/Sources/SharedUI/ActivityScreen.swift`
- Modify: `Packages/Modules/Sources/SonarrUI/SonarrModule.swift`, `Packages/Modules/Sources/RadarrUI/RadarrModule.swift`

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces: `ServiceModule.manualImportView(for item: ActivityItem, instance: ServiceInstance, context: ServiceContext, onImported: @escaping @MainActor () -> Void) -> AnyView?` (default nil). `ManualImportScreen(title: String, downloadID: String, importer: any ManualImporting, onImported: @escaping @MainActor () -> Void)`.

- [x] **Step 1: Implement the screens.**
  - File list: `NavigationStack` in a sheet, title = item title (inline). Loading → `ProgressView`; error → `ContentUnavailableView("Can't Load Files", systemImage: "exclamationmark.triangle", description: "<server message>\n\nUse the web UI for this server.")`; empty → `ContentUnavailableView("No Files Found", systemImage: "doc")`.
  - Card: checkbox button (`checkmark.circle.fill` / `circle`, `feedback.selection()`), relative path, size, `matchLine`, quality · languages · release group, rejections in red with `HStack(spacing: 4)` icon rows. Tap card body → editor; long-press menu: Edit…, Select/Deselect.
  - Toolbar: Close (cancellation), a "Select" menu (Select All, Select None), a "Set for Selected" menu (Series/Movie…, Season… (series only), Quality…, Languages…) disabled when nothing is selected.
  - Bottom bar (`safeAreaInset(edge: .bottom)`): mode `Menu` showing the current mode title, and a `.borderedProminent` button with `importTitle`, disabled when `!canImport`.
  - Confirmation when `selectedWithProblems` is non-empty: title "Import \(n) files with problems?", message lists each relative path and its first rejection, destructive "Import Anyway".
  - Editor (`Form`): media picker (searchable list of `mediaChoices()`), season picker from the chosen series' seasons (derived from `episodes(seriesID:)`), episode multi-select (number, title, "Has file" note), quality picker, language multi-select, release group `TextField`. Save → `model.apply`, then `importer.reprocess(changed)` through `feedback.run("Checking…", success: "Checked")`; on success `model.merge`. Pickers load lazily and cache in the screen.
  - Import: `feedback.importFiles` begins the banner, sends `startImport`, dismisses the sheet once the command id returns, then follows it with `CommandTracker`; on finish calls `onImported`.
- [x] **Step 2: Activity.** Long-press menu gets "Manual Import…" (`tray.and.arrow.down`) when `item.downloadID != nil` and the module returns a view, first when `needsImportAction`. Rows with `needsImportAction` show a small `.bordered` "Manual Import" button under the status line. Present with `.sheet(item: $importing)` where `importing: ActivityItem?` is a copy (Review Focus 4); `onImported` reloads the queue.
- [x] **Step 3: Modules.** SonarrModule/RadarrModule build the client from `context.connections.connection(for:)` inside a small loader view (same pattern as `SonarrDetailLoader`) and show `ManualImportScreen` with `client.manualImporter()`.
- [x] **Step 4: Push; CI builds the app and all suites pass.**

### Task 6: Final review and merge

- [x] Run `review-package` from merge-base to HEAD; dispatch an opus reviewer with code-reviewer.md, this plan, the spec and the Review Focus list.
- [x] Fix Critical/Important findings with RED→GREEN on CI; ledger the minors.
- [x] Fast-forward `main`, push `main` only, confirm the main build is green, and report to the person with the device-test checklist.

## Change 2026-12-12: no Auto, Hardlink/Copy by default
The person asked to remove Auto, then to make Hardlink/Copy the default. Done on `fix/manual-import-mode` with TDD on CI:
- `ImportMode` is `move`, `copy`, titled "Move Files" and "Hardlink/Copy Files". `ManualImportModel.mode` starts at `.copy`.
- `importAutomatically(folder:)` sends `importMode: "copy"` with DownloadedMoviesScan / DownloadedEpisodesScan; the button is "Import Automatically".
- The folder sheet's two buttons are stacked, full width, with no minimum scale factor, so their text matches.
- Empty filters: `Core.FilterEmptyText` ("No Matches", "No series match the Unmonitored filter.") on the Series and Movies lists (with Show All) and History.
- Tests: `importModes`, `cleanFilesStartSelected`, `automaticImportHardlinksOrCopies`, `FilterEmptyTextTests.namesTheFilter`.
