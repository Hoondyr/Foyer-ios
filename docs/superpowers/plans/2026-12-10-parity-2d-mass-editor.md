# Parity Phase 2d: Mass Editor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Series and Movies tabs get a Select mode. From there, change many items at once:
- Monitor or Unmonitor
- Quality Profile
- Root Folder, with a "Move files?" question
- Tags: add, remove or replace
- Series Type and Season Folders (Sonarr), Minimum Availability (Radarr)
- Delete, with "Delete files" and "Add import list exclusion"

**Architecture:**
- The selection reuses `FileSelection` from Phase 2a. Its type name stays as it is; a rename isn't worth the churn.
- Each change is a small "bulk edit" value. It turns into the server's editor body (`PUT api/v3/series/editor` or `movie/editor`) and contains only the fields being changed.
- Delete is `DELETE …/editor`.
- The library models own selection, edit and delete. Each one reloads afterwards and ends Select mode on success.
- Delete confirmation words are pure helpers, so they can be tested.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md`, section "Mass editor", plus the Anti-goals on deleting.

## Global Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority.
- TDD: push a failing test to CI first, then the code.
- No swipe actions.
- No trailing "…" on buttons. This overrides the spec's "Quality Profile…" style labels.
- No blur bar behind the bottom buttons. Use plain floating buttons, as on the Files screen.
- Deleting needs a confirmation that names what will be deleted.
- Haptics and banners go through `FeedbackCenter`.
- Status colours follow Sonarr and Radarr.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Review Focus
1. **A bulk edit sends only the field being changed.** For example, Monitor must not also reset quality profiles or tags. Pinned in Task 1 and Task 2 (`bodyHasOnlyChangedFields`).
2. **Deleting with "Delete files" off.** The body says `deleteFiles: false`, and the confirmation says files stay on disk. Pinned in Task 1 (`deletePromptSaysFilesStay`) and Task 2 (`deleteBodyFlags`).
3. **Radarr's import exclusion key is different.** Sonarr uses `addImportListExclusion`, Radarr uses `addImportExclusion`. Pinned in Task 3 (`radarrDeleteUsesImportExclusionKey`).
4. **Selection across search and filter.** Select All picks only the items you can see. Items selected earlier and now hidden by search stay selected and are counted. Items that are gone after a reload are dropped. Pinned in Task 2 (`selectAllUsesVisible`, `reloadPrunesSelection`).
5. **A failed bulk call.** The error shows and the selection is kept so the person can retry. The list still reloads, because the server may have applied part of it. Pinned in Task 2 (`editFailureKeepsSelection`).

---

### Task 1: Shared editor pieces

**Files:**
- Create: `Sources/LibraryManagerCore/BulkEdit.swift`
- Test: `Tests/LibraryManagerCoreTests/BulkEditTests.swift`

**Interfaces:**
- Produces:
  - `public enum TagMode: String, CaseIterable, Sendable { case add, remove, replace; var title: String }`. Titles are "Add", "Remove", "Replace".
  - `public struct MediaDeletePrompt: Hashable, Sendable { init?(titles: [String], noun: String, nounPlural: String, deleteFiles: Bool); title: String; message: String }`:
    - Title: "Delete Dune?" for one item, "Delete 3 movies?" for several.
    - Message: up to 3 titles joined with ", ", then " and N more" when there are more. Then a blank line, then one of:
      - "Their files will be deleted from disk." (or "Its files…" for one item), when `deleteFiles` is on.
      - "Files stay on disk.", when it is off.
    - Returns nil when there are no titles.
  - `ManagerAPI.editor(_ kind: String, _ body: JSONValue) -> Endpoint<JSONValue>`: `PUT api/v3/\(kind)/editor`.
  - `ManagerAPI.deleteEditor(_ kind: String, _ body: JSONValue) -> Endpoint<EmptyResponse>`: `DELETE api/v3/\(kind)/editor`.

- [ ] **Step 1: Write the failing tests.**
  - `promptForOne`: one title "Dune" with deleteFiles off gives "Delete Dune?" and the message "Dune\n\nFiles stay on disk."
  - `promptListsThreeAndMore`: five titles give "Delete 5 movies?" and a message starting "A, B, C and 2 more".
  - `deletePromptSaysFilesStay`: the files sentence follows the flag.
  - `noTitlesNoPrompt`.
  - `editorEndpoints`: the method and path for both endpoints.
- [ ] **Step 2:** Push the tests on their own (RED). **Step 3:** Implement, then push (GREEN).
- [ ] **Step 4: Commit:** `feat: tag modes, bulk delete wording, editor endpoints`

### Task 2: Sonarr mass editor model

**Files:**
- Create: `Sources/SonarrCore/SeriesBulkEdit.swift`
- Modify: `Sources/SonarrCore/SonarrClient.swift`, `SeriesLibraryModel.swift`, `Tests/SonarrCoreTests/FakeSonarr.swift`
- Test: `Tests/SonarrCoreTests/SeriesBulkEditTests.swift`

**Interfaces:**
- Consumes: `TagMode` and the editor endpoints (Task 1), and `FileSelection`.
- Produces:
  - `public struct SeriesBulkEdit: Equatable, Sendable`. Its fields are all optional: `monitored: Bool?`, `qualityProfileID: Int?`, `seriesType: SeriesType?`, `seasonFolder: Bool?`, `rootFolderPath: String?`, `moveFiles: Bool?`, `tags: [Int]?`, `applyTags: TagMode?`.
  - `func body(ids: [Int]) -> JSONValue`. It always includes `seriesIds`, and includes each other key only when that field is non-nil. When `tags` is set, `applyTags` defaults to `add`.
  - `SonarrServicing.editSeries(ids: [Int], _ edit: SeriesBulkEdit)` sends `PUT series/editor`.
  - `SonarrServicing.deleteSeries(ids: [Int], deleteFiles: Bool, addImportListExclusion: Bool)` sends `DELETE series/editor` with body `{seriesIds, deleteFiles, addImportListExclusion}`.
  - `SeriesLibraryModel` additions:
    - `var selection: FileSelection`, pruned on load.
    - `func bulkEdit(_ edit: SeriesBulkEdit) async -> Bool`.
    - `func bulkDelete(deleteFiles: Bool, addImportListExclusion: Bool) async -> Bool`.
    - `var selectedSeries: [Series]`, in the visible order, then hidden ones.
    - Both actions send nothing when no ids are selected. On success they end the selection and reload. On failure they set `lastActionError`, keep the selection, and reload.

- [ ] **Step 1: Write the failing tests.**
  - `bodyHasOnlyChangedFields`: Monitor gives exactly `{"seriesIds":[1,2],"monitored":true}`.
  - `rootFolderBodyCarriesMove`: gives `rootFolderPath` and `moveFiles`.
  - `tagsDefaultToAdd`.
  - `editSendsPut`: StubURLProtocol shows the path `/api/v3/series/editor` and the body.
  - `deleteBodyFlags`: the DELETE body carries both flags, each as true and as false.
  - `selectAllUsesVisible`: with a query of "a", selecting all picks only the matching ids.
  - `reloadPrunesSelection`.
  - `editSuccessEndsSelectionAndReloads`: the fake records `"edit-series/[1, 2]"`, followed by `"series"`.
  - `editFailureKeepsSelection`.
  - `emptySelectionSendsNothing`.
- [ ] **Step 2:** RED. **Step 3:** GREEN.
- [ ] **Step 4: Commit:** `feat: series mass editor model (editor PUT and DELETE)`

### Task 3: Radarr mass editor model

**Files:**
- Create: `Sources/RadarrCore/MovieBulkEdit.swift`
- Modify: `RadarrClient.swift`, `MovieLibraryModel.swift` (the `MovieLibraryModel` class), `FakeRadarr.swift`
- Test: `Tests/RadarrCoreTests/MovieBulkEditTests.swift`

**Interfaces:**
- `MovieBulkEdit` has these fields: `monitored`, `qualityProfileID`, `minimumAvailability: MinimumAvailability?`, `rootFolderPath`, `moveFiles`, `tags`, `applyTags`. Its `body(ids:)` uses the `movieIds` key.
- `RadarrServicing.editMovies(ids:_:)` sends `PUT movie/editor`.
- `RadarrServicing.deleteMovies(ids:deleteFiles:addImportExclusion:)` sends `DELETE movie/editor` with body `{movieIds, deleteFiles, addImportExclusion}`.
- `MovieLibraryModel` gets the same additions as Task 2: `selection`, `bulkEdit`, `bulkDelete`, `selectedMovies`.

- [ ] **Step 1: Write the failing tests.**
  - `bodyHasOnlyChangedFields`, using minimumAvailability.
  - `radarrDeleteUsesImportExclusionKey`.
  - `editSendsPut`.
  - `editSuccessEndsSelectionAndReloads`.
  - `editFailureKeepsSelection`.
- [ ] **Step 2:** RED. **Step 3:** GREEN.
- [ ] **Step 4: Commit:** `feat: movie mass editor model`

### Task 4: Select mode UI on both tabs

**Files:**
- Create: `Sources/LibraryManagerUI/BulkEditViews.swift` (`SelectableRow`, `BulkActionButtons`, `BulkChoiceSheet`, `BulkTagsSheet`, `BulkDeleteSheet`)
- Modify: `Sources/SonarrUI/SeriesListScreen.swift`, `Sources/RadarrUI/MovieListScreen.swift`

**Interfaces:**
- Consumes everything from Tasks 1–3, plus `TagPicker` and `MediaTag` from Phase 2c.

**Toolbar.** "Select" sits next to Sort and Filter. In Select mode, the toolbar shows "Select All" (or "Deselect All") and "Done", and Add is hidden.

**Rows in Select mode.**
- Tapping a row toggles a leading checkmark circle instead of opening the item.
- The row's monitor button and long-press menu are hidden.
- Leaving the tab ends Select mode.

**Bottom bar.** These are floating buttons with no bar behind them, as on the Files screen:
- "Edit N" is a prominent Menu. Its items are:
  - Monitor and Unmonitor
  - Quality Profile
  - Root Folder
  - Tags
  - Series Type and Season Folders (On or Off), for Sonarr
  - Minimum Availability, for Radarr
- "Delete N" is red.
- Both are disabled at 0 selected.

**Pickers.** `BulkChoiceSheet<Option>(title:options:label:apply:)` is a sheet listing the choices. Tapping one applies it and dismisses. Quality Profile, Root Folder, Series Type and Minimum Availability use it, loading their lists from the client.

**Root Folder.** After a folder is picked, a confirmationDialog asks "Move files to the new folder?" with Move, Don't Move and Cancel.

**Tags.** `BulkTagsSheet(source:apply:)` has a segmented Add / Remove / Replace control above a `TagPicker`. "Apply" is disabled while no tags are picked, except in Replace mode, where an empty pick clears every tag.

**Delete.** `BulkDeleteSheet(prompt…)` shows the prompt title, the selected titles (all of them, scrolling), and toggles for "Delete Files" (off by default) and "Add Import List Exclusion" (off by default). The prompt text updates as the toggles change. The red button reads "Delete N Series" or "Delete N Movies".

**Feedback.**
- On success: a banner "Updated N series" / "Updated N movies" or "Deleted N series" / "Deleted N movies", and a success haptic.
- On failure: `feedback.fail(error)`.

- [ ] **Step 1:** Build the UI and wire both tabs. Push, and expect CI to be green (build plus full suite).
- [ ] **Step 2: Commit:** `feat: Select mode with mass edit and delete on the Series and Movies tabs`

### Decisions made while building
- No separate `SeriesBulkBar` / `MovieBulkBar` files. The floating buttons are one shared `BulkActionButtons` view in LibraryManagerUI, placed with `safeAreaInset(edge: .bottom)`; each tab passes its own menu items.
- Each screen keeps one `.sheet(item:)` driven by a small enum (`SeriesBulkSheet`: profile, rootFolder, seriesType, tags, delete; `MovieBulkSheet`: profile, rootFolder, availability, tags, delete).
- Root Folder: the folder is picked in the sheet, and the "Move files to the new folder?" dialog shows after the sheet closes (a dialog can't sit on a closing sheet).
- Delete uses a sheet, not a confirmationDialog, so the two toggles and the full title list fit. The sheet has its own banner for errors.
- Select All adds every visible item to the selection (a union), so items picked earlier and now hidden by search stay picked.
- Monitor, Unmonitor and Season Folders On/Off apply straight from the menu with no sheet.

### Finish
- [ ] Final whole-branch review: an opus reviewer with code-reviewer.md and this Review Focus. Re-grade the findings, fix Important ones RED→GREEN, and defer the minors.
- [ ] Tick this plan, fast-forward main, dispatch a build, and copy the plan to `/mnt/project-files/foyer/`.
- [ ] Add any new deferred minors to `/mnt/project-files/foyer/deferred-issues.md`, labelled "Fix" or "Not worth fixing".

### Next
Polish pass 1 (its own short plan) fixes every "Fix" item in the deferred-issues list. Then Phase 3a. See the spec's Delivery section for the full order, ending with the module framework docs.
