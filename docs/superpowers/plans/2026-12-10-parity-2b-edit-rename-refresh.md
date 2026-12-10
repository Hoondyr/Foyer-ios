# Parity Phase 2b: Edit Files, Rename, Refresh & Scan Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Edit a file's quality, languages, release group and (Sonarr) release type, one file or many at once; preview and rename files; and run Refresh & Scan from the series and movie screens.

**Architecture:** File edits are a pure `FileEditDraft` → `FileEdit` in LibraryManagerCore, applied to the server's own file JSON (GET by ids, replace only changed fields, `PUT <resource>/bulk`). Rename and refresh are server commands followed in the banner through a generalised `FeedbackCenter.command`, with their words in a pure `CommandFeedback`. The quality and language pickers from manual import move onto a small `QualityLanguageSource` protocol so the edit form can reuse them.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md` (sections "Edit file", "Rename", "Refresh & scan").

## Global Constraints

- Swift 6, iOS 27, typed throws (`throws(APIError)`), no third-party dependencies. CI on GitHub Actions is the authority.
- TDD with a failing test on CI first (push the tests-only RED commit, confirm the expected failure, then GREEN).
- No swipe actions: buttons and long-press menus only.
- Haptics and banners go through `FeedbackCenter`.
- Writes use the raw-JSON round trip: the server's own JSON goes back with only the changed fields replaced.
- Core and SharedUI stay independent of LibraryManagerCore.
- Button and menu labels carry no trailing "…" (the person's standing preference; it overrides the spec's "Rename Files…").
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only (no session trailer).

## Review Focus

1. **Bulk edit of files with different values** — a field the person didn't touch must go back exactly as each file had it (no file gets another file's quality or languages). Pinned in Task 1 (`untouchedFieldsKeepEachFilesValue`).
2. **Quality change keeps the revision** — editing quality must not drop a Proper/Repack: `quality.revision` stays as the server sent it. Pinned in Task 1 (`qualityKeepsRevision`).
3. **A file deleted on the server between opening the form and saving** — the GET returns fewer files than asked for; save sends only what came back, and the screen reloads. Pinned in Task 2 (`updateSendsOnlyFilesTheServerReturned`).
4. **Rename preview with nothing to rename** — the sheet says so and offers no button that sends an empty command. Pinned in Task 3 (`emptyPreviewHasNothingToRename`, `renameWithNoneSelectedSendsNothing`).
5. **Refresh whose command never reports back** (no id, or still running at the time limit) — the screen still reloads and the banner says it started rather than claiming success. Pinned in Task 3 (`refreshWordsForEachOutcome`).

---

### Task 1: File edit model

**Files:**
- Modify: `Packages/Modules/Sources/LibraryManagerCore/MediaFile.swift`
- Create: `Packages/Modules/Sources/LibraryManagerCore/FileEdit.swift`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/FileEditTests.swift`, `MediaFileTests.swift`

**Interfaces:**
- Produces:
  - `MediaFile.qualityID: Int?` (from `quality.quality.id`), `MediaFile.languageIDs: [Int]` (same filter as `languages`: id 0 / "Unknown" dropped). Both added to the memberwise init with defaults `nil` / `[]`.
  - `public struct FileEdit: Equatable, Sendable { var quality: QualityOption?; var languages: [LanguageOption]?; var releaseGroup: String?; var releaseType: FileReleaseType?; var isEmpty: Bool; func apply(to file: JSONValue) -> JSONValue }`
  - `public struct FileEditDraft: Equatable, Sendable { init(files: [MediaFile]); var qualityID: Int?; var languageIDs: Set<Int>?; var releaseGroup: String?; var releaseType: FileReleaseType?; func edit(qualities: [QualityOption], languages: [LanguageOption]) -> FileEdit }`

Rules: a draft field starts at the value every file shares, else `nil` (shown as "Unchanged"). `edit(...)` includes a field only when it differs from its starting value and is non-nil. `releaseGroup` is trimmed; an empty string is a real change (clears the group). `apply` sets `file["quality"]["quality"] = option.raw` (revision untouched), `file["languages"] = [{id,name}]`, `file["releaseGroup"]`, `file["releaseType"] = rawValue`, and nothing else.

- [ ] **Step 1: Write the failing tests**

```swift
// MediaFileTests
@Test func decodesQualityAndLanguageIDs() throws {
    let file = try JSONDecoder().decode(MediaFile.self, from: fixture("episodefile-full", in: .module))
    #expect(file.qualityID != nil)
    #expect(file.languageIDs == [1])          // use the fixture's real ids
}

// FileEditTests
@Test func singleFileDraftStartsAtItsValues()          // draft.qualityID == file.qualityID, releaseGroup == "GRP", releaseType == .singleEpisode
@Test func bulkDraftUnchangedWhereFilesDiffer()        // two files, qualities 1 and 3 → qualityID == nil; same group "GRP" → "GRP"
@Test func untouchedDraftMakesEmptyEdit()              // FileEditDraft(files:).edit(...).isEmpty
@Test func editHoldsOnlyChangedFields()                // change qualityID only → edit.quality?.id == 7, languages/releaseGroup/releaseType nil
@Test func clearingReleaseGroupIsAChange()             // "GRP" → "  " → edit.releaseGroup == ""
@Test func qualityKeepsRevision()                      // apply quality to JSON with revision {version:2,isRepack:true} → revision unchanged, quality.quality == option.raw
@Test func applyReplacesOnlyEditedKeys()               // JSON with "sceneName","customFormats","mediaInfo" → equal after apply except edited keys
@Test func untouchedFieldsKeepEachFilesValue()         // two JSON files with different languages, edit only releaseGroup → each keeps its own languages
@Test func languagesWrittenAsIdAndName()               // apply languages [LanguageOption(1,"English")] → [{"id":1,"name":"English"}]
```

- [ ] **Step 2: Push the tests-only commit; CI fails on missing `qualityID`, `FileEdit`, `FileEditDraft`.**
- [ ] **Step 3: Implement `MediaFile.qualityID`/`languageIDs`, `FileEdit`, `FileEditDraft` in the files above.**
- [ ] **Step 4: Push; CI green.**
- [ ] **Step 5: Commit** — `feat: file edit model (draft, changed fields only, applied to the server's JSON)`

### Task 2: Saving edits through the clients, and the shared picker source

**Files:**
- Modify: `Sources/LibraryManagerCore/ManagerAPI.swift`, `ManualImporter.swift`
- Modify: `Sources/SonarrCore/SonarrClient.swift`, `SeriesDetailModel.swift`; `Sources/RadarrCore/RadarrClient.swift`, `MovieLibraryModel.swift` (holds `MovieDetailModel`)
- Modify: `Tests/SonarrCoreTests/FakeSonarr.swift`, `Tests/RadarrCoreTests/FakeRadarr.swift`
- Test: `Tests/LibraryManagerCoreTests/FileUpdateTests.swift`, `Tests/SonarrCoreTests/SeriesFilesTests.swift`, `Tests/RadarrCoreTests/MovieFilesTests.swift`

**Interfaces:**
- Consumes: `FileEdit` (Task 1).
- Produces:
  - `public protocol QualityLanguageSource: Sendable { func qualities() async throws(APIError) -> [QualityOption]; func languages() async throws(APIError) -> [LanguageOption] }`; `ManualImporting: QualityLanguageSource`.
  - `ManagerAPI.files(_ resource: FileResource, ids: [Int]) -> Endpoint<JSONValue>` — `GET <path>?<idsKey>=1&<idsKey>=2` where idsKey is `episodeFileIds` / `movieFileIds` (= `bulkKey`).
  - `ManagerAPI.updateFiles(_ resource: FileResource, _ files: [JSONValue]) -> Endpoint<JSONValue>` — `PUT <path>/bulk` with the array.
  - `HTTPClient.updateFiles(_ resource: FileResource, ids: [Int], with edit: FileEdit, on: Connection) async throws(APIError)` — no request for no ids or an empty edit; otherwise GET, apply to each returned item, PUT only what came back.
  - `SonarrServicing` and `RadarrServicing` refine `QualityLanguageSource`; add `updateEpisodeFiles(ids: [Int], with: FileEdit)` / `updateMovieFiles(ids: [Int], with: FileEdit)`.
  - `SeriesDetailModel.updateFiles(ids: [Int], with: FileEdit) async -> Bool` and `MovieDetailModel.updateFiles(ids:with:) async -> Bool`: same shape as `deleteFiles` — on failure set `lastActionError`, reload, return false; on success end selection, reload, return true.

- [ ] **Step 1: Write the failing tests**

```swift
// FileUpdateTests (StubURLProtocol)
@Test func updateGetsByIdsThenPutsBulk()            // GET query has episodeFileIds=4&episodeFileIds=5; PUT /api/v3/episodefile/bulk body is a 2-item array with releaseGroup "NEW"
@Test func movieFilesUseMovieFileIds()               // .movieFile → GET /api/v3/moviefile?movieFileIds=9, PUT /api/v3/moviefile/bulk
@Test func updateSendsOnlyFilesTheServerReturned()   // ask for [4,5], GET returns only 4 → PUT array has one item, id 4
@Test func emptyEditOrNoIdsSendsNothing()           // requests(for: host).isEmpty
@Test func putFailureSurfaces()                      // PUT 500 → throws APIError

// SeriesFilesTests / MovieFilesTests (fakes)
@Test func updateFilesReloadsAndEndsSelection()      // calls contain "update-files/[1, 2]" then "files"; selection ended
@Test func updateFailureKeepsSelectionAndReloads()   // returns false, lastActionError set, files reloaded
```

- [ ] **Step 2: Push the tests-only commit; CI fails on the missing API.**
- [ ] **Step 3: Implement as in Interfaces.** Fakes record `"update-files/\(ids)"`, return `[]` for `qualities()`/`languages()`.
- [ ] **Step 4: Push; CI green.**
- [ ] **Step 5: Commit** — `feat: save file edits with the server's own JSON (GET by ids, PUT bulk)`

### Task 3: Rename and refresh in the clients, models and banner words

**Files:**
- Create: `Sources/LibraryManagerCore/RenamePreview.swift`, `Sources/LibraryManagerCore/CommandFeedback.swift`
- Modify: `SonarrClient.swift`, `RadarrClient.swift`, both fakes, `Sources/LibraryManagerUI/SearchFeedback+Run.swift`
- Test: `Tests/LibraryManagerCoreTests/RenameTests.swift`, `CommandFeedbackTests.swift`; `SonarrClientTests.swift`, `RadarrClientTests.swift`

**Interfaces:**
- Produces:
  - `public struct RenamePreview: Decodable, Identifiable, Hashable, Sendable { id: Int (the file id); existingPath: String; newPath: String }` — decodes `episodeFileId` or `movieFileId` as `id`.
  - `@MainActor @Observable public final class RenameModel { init(load: @escaping @Sendable () async throws(APIError) -> [RenamePreview]); var previews: Loadable<[RenamePreview]>; var selected: Set<Int>; func load() async; func toggle(_ id: Int); var selectedIDs: [Int] (sorted); var buttonTitle: String ("Rename 1 File" / "Rename N Files") }` — every preview is selected after a load.
  - `SonarrServicing.renamePreview(seriesID:) -> [RenamePreview]` (`GET api/v3/rename?seriesId=`), `renameFiles(seriesID:fileIDs:) -> Int?` (command `{"name":"RenameFiles","seriesId":…,"files":[…]}`; returns nil and sends nothing for no ids), `refreshSeries(id:) -> Int?` (command `{"name":"RefreshSeries","seriesId":…}`).
  - `RadarrServicing.renamePreview(movieID:)` (`?movieId=`), `renameFiles(movieID:fileIDs:)` (`"movieId"`), `refreshMovie(id:)` (`{"name":"RefreshMovie","movieIds":[id]}`).
  - `public struct CommandFeedback: Sendable { working: String; func result(_ outcome: CommandOutcome?) -> SearchFeedback.Result; static func rename(_ label: String) -> Self; static func refresh(_ label: String) -> Self }`
  - `FeedbackCenter.command(_ words: CommandFeedback, start: () async throws(APIError) -> Int?, status: @escaping @Sendable (Int) async throws(APIError) -> CommandStatus) async -> Bool` — same flow as `search`; returns whether a command was started (false when `start` threw), so callers reload after it.

Exact words (label = series or movie title):

| | Rename | Refresh |
|---|---|---|
| working | `Renaming files for X…` | `Refreshing X…` |
| no id | `Rename started for X` | `Refresh started for X` |
| finished | `Renamed files for X` | `Refreshed X` |
| failed(m) | `Rename failed: m` (failure) | `Refresh failed: m` (failure) |
| stillRunning | `Still renaming files for X on the server` | `Still refreshing X on the server` |

- [ ] **Step 1: Write the failing tests**

```swift
@Test func decodesSonarrAndRadarrPreviews()          // {"episodeFileId":4,...} and {"movieFileId":9,...} → ids 4 and 9
@Test func loadSelectsEveryPreview()                  // RenameModel with 2 previews → selected == [4,5], buttonTitle == "Rename 2 Files"
@Test func toggleChangesCountAndTitle()               // toggle(4) → "Rename 1 File"
@Test func emptyPreviewHasNothingToRename()           // load [] → previews.value == [], selectedIDs == []
@Test func renameWordsForEachOutcome()                // all five rename rows of the table
@Test func refreshWordsForEachOutcome()               // all five refresh rows; failed isFailure == true, others false
// SonarrClientTests / RadarrClientTests (StubURLProtocol)
@Test func renamePreviewQueriesSeries()               // GET /api/v3/rename?seriesId=1 (Radarr movieId=7)
@Test func renameSendsCommandWithFiles()              // body name RenameFiles, seriesId 1, files [4,5]; returns command id
@Test func renameWithNoneSelectedSendsNothing()       // fileIDs [] → nil, no requests
@Test func refreshSendsCommand()                      // RefreshSeries seriesId 1 / RefreshMovie movieIds [7]
```

- [ ] **Step 2: Push the tests-only commit; CI fails on missing types.**
- [ ] **Step 3: Implement.** Make `search` call `command` with words built from `SearchFeedback` so there is one runner (search behaviour and texts unchanged; its existing tests must stay green).
- [ ] **Step 4: Push; CI green.**
- [ ] **Step 5: Commit** — `feat: rename preview and rename/refresh commands with banner words`

### Task 4: Edit File form

**Files:**
- Modify: `Sources/LibraryManagerUI/ImportPickers.swift` (picker data on `QualityLanguageSource`)
- Create: `Sources/LibraryManagerUI/FileEditForm.swift`
- Modify: `FileCard.swift`/`FileContextMenu` (in LibraryManagerUI), `Sources/SonarrUI/SeriesFilesScreen.swift`, `Sources/RadarrUI/MovieDetailScreen.swift`

**Interfaces:**
- Consumes: `FileEditDraft`, `FileEdit` (Task 1); `QualityLanguageSource`, `updateFiles` on both models (Task 2).
- Produces:
  - `@MainActor @Observable final class QualityLanguageData { init(source: any QualityLanguageSource); qualities; languages; error; loadQualities(); loadLanguages() }`. `ImportPickerData` keeps one as `let lists: QualityLanguageData`; `QualityPickerList` and `LanguagePickerList` take `QualityLanguageData`.
  - `public struct FileEditForm: View { init(files: [MediaFile], source: any QualityLanguageSource, showsReleaseType: Bool, save: @escaping (FileEdit) async -> Bool) }` — a sheet with its own NavigationStack. Title "Edit File" or "Edit N Files". Rows: Quality, Languages, Release Group (text field, placeholder "Unchanged" when nil), Release Type (Sonarr only: Single Episode, Multi-Episode, Season Pack). A nil field reads "Unchanged". Save is disabled while the edit is empty; it dismisses when `save` returns true.

Wiring (no new tests; the behaviour under it is tested in Tasks 1–2, and CI must build):
- `FileContextMenu` gains "Edit" (pencil) above "Copy Path".
- `SeriesFilesScreen` Select mode: the floating bar shows two buttons side by side, "Edit N Files" (bordered) and "Delete N Files" (red, as now). Sonarr passes `showsReleaseType: true`, Radarr `false`.
- Movie Files section: the same "Edit" in each file's context menu; in Select mode an "Edit N Files" button next to the existing delete action.
- Success haptic and banner: `feedback.succeed("Saved N files")` / `"Saved file"`; failure: `feedback.fail(error)` from the model's `lastActionError`.

- [ ] **Step 1: Move the pickers onto `QualityLanguageData`; manual import still builds and its tests pass.**
- [ ] **Step 2: Build `FileEditForm` and wire it; push; CI green (build + full suite).**
- [ ] **Step 3: Commit** — `feat: Edit File form for one or many files, reusing the import pickers`

### Task 5: Rename and Refresh & Scan screens

**Files:**
- Create: `Sources/LibraryManagerUI/RenameFilesSheet.swift`
- Modify: `Sources/SonarrUI/SeriesDetailScreen.swift`, `Sources/RadarrUI/MovieDetailScreen.swift`

**Interfaces:**
- Consumes: `RenameModel`, client rename/refresh calls, `CommandFeedback`, `FeedbackCenter.command` (Task 3).
- Produces: `public struct RenameFilesSheet: View { init(model: RenameModel, rename: @escaping ([Int]) -> Void) }` — NavigationStack titled "Rename Files"; each row is a checkbox button with the existing path (secondary) and the new path (primary), file names only with full paths in a long-press "Copy New Path"; bottom button `model.buttonTitle`, disabled when nothing is selected; `ContentUnavailableView("Nothing to Rename", systemImage: "checkmark.circle", description: "Every file already matches the naming format.")` for an empty preview; Cancel in the toolbar.

Wiring:
- Both ••• menus: replace "Refresh" with "Refresh & Scan" (arrow.clockwise), and add "Rename Files" (pencil.and.list.clipboard) when the item has files.
- Refresh & Scan: `feedback.command(.refresh(title), start: refreshSeries/refreshMovie, status: commandStatus)`, then `await model.load()` whatever the outcome. Pull-to-refresh stays a plain reload.
- Rename: the sheet's button dismisses the sheet, runs `feedback.command(.rename(title), start: renameFiles(...fileIDs:), status:)`, then reloads the screen.

- [ ] **Step 1: Build the sheet and the menu items; push; CI green.**
- [ ] **Step 2: Commit** — `feat: Rename Files preview and Refresh & Scan on series and movies`

### Finish

- [ ] Final whole-branch review (opus, code-reviewer.md, review package, this Review Focus). Re-grade; Critical/Important fixed RED→GREEN; minors deferred.
- [ ] Tick this plan, fast-forward `main`, dispatch a build, copy the plan to `/mnt/project-files/foyer/`.
