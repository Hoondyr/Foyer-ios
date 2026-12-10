# Polish Pass 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Fix every item marked "Fix" in `/mnt/project-files/foyer/deferred-issues.md` (phases 2a to 2d) before History, Blocklist and Missing start.

**Architecture:** No new screens. Each fix lands where the issue lives, with any logic kept in the Core targets so it can be tested:
- File text and file details: `FileText`.
- Select mode on the file screens: the detail models.
- The file edit form: `FileEditDraft` and a language filter.
- Edit Series and Edit Movie: a small `MediaEditLists` model replaces the forms' private list loading.
- Mass editor: the library models.
Purely visual fixes are SwiftUI changes, checked by the CI build.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md` (Delivery step 6, "Decisions made while building"). The issue list is `/mnt/project-files/foyer/deferred-issues.md`; issue numbers below are its numbers.

## Global Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority.
- TDD: push a failing test to CI first, then the code. A purely visual fix with no logic has no test; it gets a ledger `Ruling:` line and is checked by the CI build.
- No swipe actions. No trailing "…" on buttons. Floating buttons with no blur bar. Status colours follow Sonarr and Radarr.
- Haptics and banners go through `FeedbackCenter`; a sheet needs its own `.feedbackBanner()`.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.
- Record any new decision in the spec's "Decisions made while building" and in this plan as it is made.

## Scope
**Fixed here:** 1, 2, 3, 4, 5, 8, 9, 14, 16, 17, 18, 19, 22, 23, 24, 25.

**Re-labelled (update deferred-issues.md in Task 6):**
- #10 "A code comment sits above the wrong function" (2b): Not worth fixing. The review didn't record where it was, a search didn't find it, and it has no visible effect.
- #11 "Files screen buttons may get cramped": Resolved. The buttons now read "Edit N" and "Delete N" (decided after 2d testing).

## Review Focus
1. **Unknown quality with a revision.** A file whose quality is "Unknown" and revision version 2 shows "Unknown", not "Unknown · Proper". Pinned in Task 1 (`unknownQualityHasNoRevision`).
2. **A field reset in a multi-file edit.** After touching Release Group and pressing Reset, saving sends nothing for that field. Pinned in Task 3 (`resetReturnsFieldToUnchanged`).
3. **One list failing in Edit Series or Edit Movie.** The tags list failing still loads profiles and root folders, and the error is reported once. Pinned in Task 4 (`oneFailingListKeepsTheOthers`).
4. **A tag created while the tag list is loading.** It appears once. Pinned in Task 4 (`createdTagIsNotListedTwice`).
5. **A second mass edit while one runs.** It sends nothing and returns false. Pinned in Task 5 (`secondBulkWhileRunningSendsNothing`, both apps).

---

### Task 1: File text and file details (#3, #4, #5)

**Files:**
- Modify: `Sources/LibraryManagerCore/FileText.swift`, `Sources/LibraryManagerUI/FileCard.swift`
- Test: `Tests/LibraryManagerCoreTests/FileTextTests.swift`

**Interfaces:**
- Produces: `FileText.quality(_:)` returns `qualityName` alone when it is "Unknown". `FileText.detailRows(_:)` no longer has "Custom Formats" or "Score" rows; the details screen's chips section already shows both.

- [x] **Step 1: Write the failing tests**
  - `unknownQualityHasNoRevision`: a file with `qualityName: "Unknown"` and `FileRevision(version: 2)` → `FileText.quality(file) == "Unknown"`. Same for `isRepack: true`.
  - Change the existing row-order test (line 74): with formats `["x265", "NTb"]` and score 307, the first rows are `["Path", "Relative Path", "Size", "Added", "Quality", "Release Type"]`, and no label is "Custom Formats" or "Score". Delete the two `rows.first { … }` value checks for those labels.
- [x] **Step 2:** Push. Expect CI to fail on these tests only.
- [x] **Step 3: Implement.** In `quality`, return `file.qualityName` early when it equals "Unknown". Remove the two rows from `detailRows`.
- [x] **Step 4: #3, visual.** In `FileFormatChips`, give each chip `Text` `.lineLimit(1)` and `.truncationMode(.tail)`. In `ChipFlow`, measure each subview with `sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))` and place it at that width, so a chip never passes the card edge. Ledger a `Ruling:` that #3 is checked by the build only.
- [x] **Step 5:** Push. Expect CI to be green. Commit: `fix: unknown quality without revision, no duplicate custom formats, chips stay inside the card`.

### Task 2: Select mode and errors on the file screens (#1, #2)

**Files:**
- Modify: `Sources/RadarrCore/MovieLibraryModel.swift` (`MovieDetailModel.load`), `Sources/SonarrCore/SeriesDetailModel.swift` (`load`), `Sources/SonarrUI/SeriesFilesScreen.swift`
- Test: `Tests/RadarrCoreTests/MovieFilesTests.swift`, `Tests/SonarrCoreTests/SeriesFilesTests.swift`

**Interfaces:**
- Produces: after `load()`, `MovieDetailModel` ends Select mode when fewer than 2 files remain (the screen only offers Select for 2 or more). `SeriesDetailModel` ends it when no files remain.

- [x] **Step 1: Write the failing tests**
  - `selectModeEndsWhenOneFileLeft` (Radarr): start Select mode with 2 files and select one. Reload with the fake returning 1 file. Expect `selection.isSelecting == false` and `selection.ids.isEmpty`.
  - `selectModeEndsWhenNoFilesLeft` (Sonarr): same, with 0 files after the reload.
- [x] **Step 2:** Push. Expect CI to fail on these tests only.
- [x] **Step 3: Implement.** After `selection.prune(…)` in each `load()`, call `selection.end()` under the condition above.
- [x] **Step 4: #2, visual.** In `SeriesFilesScreen`, `.refreshable` shows a failed load: after `await model.load()`, if `model.series` is `.failed(error, _)` and the error isn't `.cancelled`, call `feedback.fail(error)`. Ledger a `Ruling:` that #2 is checked by the build only.
- [x] **Step 5:** Push. Expect CI to be green. Commit: `fix: file Select mode ends when too few files remain; Files screen shows refresh errors`.

### Task 3: File edit form (#8, #9, #14, #18 for this form)

**Files:**
- Modify: `Sources/LibraryManagerCore/FileEdit.swift`, `Sources/LibraryManagerCore/ManualImportFile.swift` (`LanguageOption`), `Sources/LibraryManagerUI/FileEditForm.swift`, `Sources/LibraryManagerUI/ImportPickers.swift` (`LanguagePickerList`)
- Test: `Tests/LibraryManagerCoreTests/FileEditTests.swift`

**Interfaces:**
- Produces:
  - `FileEditDraft.Field` with cases `quality`, `languages`, `releaseGroup`, `releaseType`.
  - `FileEditDraft.isChanged(_ field: Field) -> Bool`: whether the field differs from where it started.
  - `FileEditDraft.reset(_ field: Field)`: puts the field back where it started, which is `nil` ("Unchanged") when the files differ.
  - `LanguageOption.forFiles(_ all: [LanguageOption]) -> [LanguageOption]`: drops Radarr's special ids `-1` (Any) and `-2` (Original).

- [x] **Step 1: Write the failing tests**
  - `resetReturnsFieldToUnchanged`: two files with different release groups. Set `releaseGroup = ""`, so `isChanged(.releaseGroup)` is true and `edit(…).releaseGroup == ""`. Call `reset(.releaseGroup)`. Expect `releaseGroup == nil`, `isChanged(.releaseGroup) == false`, and `edit(…).isEmpty`.
  - `resetQualityRestoresSharedValue`: two files that share quality 7. Set it to 9, reset it, and expect `qualityID == 7` and an empty edit.
  - `fileLanguagesDropAnyAndOriginal`: given ids `[-2, -1, 1, 2]`, `forFiles` returns ids `[1, 2]`.
- [x] **Step 2:** Push. Expect CI to fail on these tests only.
- [x] **Step 3: Implement** the three members above.
- [x] **Step 4: Wire the form (visual).**
  - Each section whose field `isChanged` shows a plain "Reset" button that calls `reset`. This applies whether one file or many are open.
  - The language picker in this form lists `LanguageOption.forFiles(...)`. Manual import keeps the full list.
  - `.interactiveDismissDisabled(!edit.isEmpty || isSaving)` (#9), as Edit Series already does.
  - The Save button sets `isSaving = true` in its action, before starting the `Task` (#18), so a second tap finds it disabled.
  - Ledger a `Ruling:` that the wiring is checked by the build only.
- [x] **Step 5:** Push. Expect CI to be green. Commit: `fix: file edit fields can reset to Unchanged, no Any/Original languages, no lost edits on swipe, no double save`.

### Task 4: Edit Series and Edit Movie lists (#16, #17, #18, #19)

**Files:**
- Create: `Sources/LibraryManagerCore/MediaEditLists.swift`
- Modify: `Sources/SonarrUI/SeriesEditForm.swift`, `Sources/RadarrUI/MovieEditForm.swift`, `Sources/LibraryManagerUI/MediaEditSheet.swift` (`TagPicker.add`, the Save action)
- Test: `Tests/LibraryManagerCoreTests/MediaEditListsTests.swift`

**Interfaces:**
- Produces:
  ```swift
  @MainActor @Observable public final class MediaEditLists {
      public private(set) var profiles: [QualityProfile]
      public private(set) var roots: [RootFolder]
      public var tags: [MediaTag]          // TagPicker binds to it
      public private(set) var error: APIError?   // first non-cancelled failure
      public init(profiles: @escaping @Sendable () async throws(APIError) -> [QualityProfile],
                  roots: @escaping @Sendable () async throws(APIError) -> [RootFolder],
                  tags: @escaping @Sendable () async throws(APIError) -> [MediaTag])
      public func load() async             // all three at once, each on its own
      public func added(_ tag: MediaTag)   // appends unless that id is already listed
  }
  ```
  When `load()` gets the tag list, it keeps any tag already in `tags` that the list lacks. Each tag id appears once.

- [x] **Step 1: Write the failing tests**
  - `oneFailingListKeepsTheOthers`: the tags loader throws `.server(status: 500, message: nil)`. After `load()`, `profiles` and `roots` are filled, `tags` is empty, and `error == .server(status: 500, message: nil)`.
  - `createdTagIsNotListedTwice`: call `added(MediaTag(id: 9, label: "new"))`, then `load()` with a tags loader that returns ids `[1, 9]`. Expect `tags.map(\.id).sorted() == [1, 9]`. Calling `added` again for id 9 leaves the count at 2.
  - `cancelledLoadIsNotAnError`: one loader throws `.cancelled`, and `error` stays nil.
- [x] **Step 2:** Push. Expect CI to fail on these tests only.
- [x] **Step 3: Implement** `MediaEditLists`.
- [x] **Step 4: Wire the forms (visual).**
  - Both forms hold `@State var lists: MediaEditLists` in place of their three arrays and `loadLists()`. They load in `.task`, and if `lists.error` is set they call `feedback.fail` once.
  - `TagPicker` keeps its `Binding<[MediaTag]>` and appends only an id that isn't listed yet.
  - Save in `MediaEditSheet` sets `isSaving = true` in the button action before the `Task`, and before showing the move dialog (#18).
  - Move the stray comment "The loaded profiles, or the series' own until they arrive…" in `SeriesEditForm.swift` down onto `profileOptions` (#19).
  - Ledger a `Ruling:` for the visual parts.
- [x] **Step 5:** Push. Expect CI to be green. Commit: `fix: edit forms load each list on its own, list a new tag once, and save once`.

### Task 5: Mass editor follow-ups (#22, #23, #24, #25)

**Files:**
- Modify: `Sources/SonarrCore/SeriesLibraryModel.swift`, `Sources/RadarrCore/MovieLibraryModel.swift`, `Sources/LibraryManagerCore/BulkEdit.swift`, `Sources/LibraryManagerUI/BulkEditViews.swift`, `Sources/SonarrUI/SeriesListScreen.swift`, `Sources/RadarrUI/MovieListScreen.swift`
- Test: `Tests/SonarrCoreTests/SeriesBulkEditTests.swift`, `Tests/RadarrCoreTests/MovieBulkEditTests.swift`, `Tests/LibraryManagerCoreTests/BulkEditTests.swift`, `FakeSonarr.swift`, `FakeRadarr.swift`

**Interfaces:**
- Produces:
  - `isBulkRunning: Bool` (public, read-only) on both library models. It is true from the start of `bulkEdit` or `bulkDelete` until the reload ends. A call made while it is true returns false and sends nothing.
  - `MediaDeletePrompt(titles:nounPlural:deleteFiles:)` keeps only `title`, which is what `BulkDeleteSheet` uses. Drop `noun` and `message`.
  - The fakes gain an optional `editGate` hook (an async closure awaited inside `editSeries` / `editMovies`), so a test can hold a call open.

- [x] **Step 1: Write the failing tests**
  - `secondBulkWhileRunningSendsNothing` (both apps): hold the first `bulkEdit(monitored: true)` open with the gate. While it is held, expect `isBulkRunning == true`. A second `bulkEdit(monitored: false)` returns false, and the fake records only one edit. Release the gate, and expect `isBulkRunning == false`.
  - `editFailureReloads` (both apps), for #25: the edit throws. Expect the fake to record a reload (a second library fetch in `calls`) and the selection to stay.
  - `selectAllKeepsHiddenPick` (both apps), for #25: pick an item, then search so it is hidden, then `selectAllVisible()`. Expect the hidden id to still be in `selection.ids`, along with every visible id.
  - Update the `MediaDeletePrompt` tests to the new initializer. Keep the existing title assertions.
- [x] **Step 2:** Push. Expect CI to fail on the new tests (and to fail compiling on the prompt change).
- [x] **Step 3: Implement** `isBulkRunning`, the gate hook and the prompt change.
- [x] **Step 4: Wire (visual).**
  - `BulkActionButtons` takes `isRunning` and disables both buttons while it is true.
  - The delete paths in both list screens skip `.cancelled` before calling `feedback.fail`, as `applyEdit` already does (#23).
  - Ledger a `Ruling:` for the visual parts.
- [x] **Step 5:** Push. Expect CI to be green. Commit: `fix: one mass edit at a time, no failure banner for a cancelled delete, tidy delete prompt, more mass editor tests`.

### Task 6: Records and finish
- [x] In `deferred-issues.md`:
  - Mark every fixed item "Fixed in polish pass 1".
  - Re-label #10 and #11 as in Scope.
  - Update the totals.
- [x] In the spec, mark Delivery step 6 done and add any new decision to "Decisions made while building".
- [x] Final whole-branch review: an opus reviewer with code-reviewer.md and this Review Focus. Re-grade the findings, fix Important ones RED→GREEN, and add the minors to `deferred-issues.md`.
- [x] Tick this plan, fast-forward main, dispatch a build, and copy the plan to `/mnt/project-files/foyer/`.

### Decisions made while building
- GREEN and the next task's RED were first pushed together to save CI time. That stopped after RED tests for new types failed at compile and hid the GREEN result.
- `MediaDeletePrompt` keeps a tested `filesNote`, which the delete sheet's footer uses, instead of losing its file wording.
- The Edit File form's first section holds two fields, so its buttons read "Reset Quality" and "Reset Languages".
- Five review minors went to deferred-issues.md (#26 to #30) for the final polish pass.

### Next
Phase 3a (Activity switch and History) in a fresh thread, working from the spec's Delivery section and this repo's CLAUDE.md.
