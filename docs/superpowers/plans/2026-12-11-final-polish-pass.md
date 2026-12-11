# Final Polish Pass Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the 14 items marked "Fix" in `/mnt/project-files/foyer/deferred-issues.md` that were added after polish pass 1 (#26–#33, #37–#42).

**Architecture:** No new screens. Each fix lands where the issue lives. Logic stays in the Core targets so it can be tested; purely visual fixes are SwiftUI changes checked by the CI build.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md` (Delivery step 10, "Decisions made while building"). Issue numbers below are the deferred-issues numbers.

## Global Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority.
- TDD: push a failing test to CI first, then the code. A purely visual fix gets a ledger `Ruling:` line and is checked by the CI build.
- No swipe actions. No trailing "…" on buttons or menu items. Floating buttons with no blur bar. Anything negative gets an X in the banner.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. Branch: `fix/final-polish`.
- Record any new decision in the spec's "Decisions made while building" and in this plan as it is made.

## Scope
**Fixed here:** 26, 27, 28, 29, 30, 31, 32, 33, 37, 38, 39, 40, 41, 42. Nothing is re-labelled.

## Review Focus
1. **Release Group with only spaces added.** "NTb " on a file whose group is "NTb" shows no Reset and saves nothing. Pinned in Task 1 (`trailingSpaceIsNotAChange`).
2. **Switching the history filter.** The old filter's rows disappear at once and a spinner shows until the new rows arrive. Pinned in Task 2 (`filterChangeClearsOldRows`).
3. **Mark as Failed on something that isn't a grab.** Nothing is sent to the server, from Activity or from a detail screen. Pinned in Task 2 (`markFailedSkipsNonGrabs`, both models).
4. **A favourite typed with a trailing slash.** "/data/x/" counts as recent when "/data/x" is in Recent. Pinned in Task 3 (`isRecentTreatsTrailingSlashAsSame`).
5. **An empty list after a refresh.** Pulling down on "Nothing Missing" (or any other empty list) still refreshes. Visual, checked on the phone.

---

### Task 1: Small tidies and the edit forms (#26, #27, #28, #29, #30)

**Files:** `Sources/RadarrCore/MovieLibraryModel.swift`, `Sources/LibraryManagerCore/MediaEditLists.swift`, `Sources/LibraryManagerCore/FileEdit.swift`; tests `MediaEditListsTests.swift`, `FileEditTests.swift` (or wherever `FileEditDraft` is tested), `BulkEditTests.swift`.

- [x] **Step 1: Failing tests**
  - `reloadClearsOldError` (#27): a model whose tags fail on the first load and succeed on the second; after the second `load()`, `error == nil`.
  - `trailingSpaceIsNotAChange` (#29): a draft from one file with group "NTb"; set `releaseGroup = "NTb "`; `isChanged(.releaseGroup) == false` and `edit(...).releaseGroup == nil`.
- [x] **Step 2:** Push. Expect CI to fail on these two only.
- [x] **Step 3: Implement.**
  - `MediaEditLists.load()` sets `error = nil` before loading.
  - `FileEditDraft.isChanged(.releaseGroup)` compares the value trimmed of whitespace with the start.
  - #28: remove `MediaEditLists.added(_:)` (the tag picker appends through the bound `tags` and does its own check). The two tests that called it append to `model.tags` the way the picker does; their assertions stay, minus the repeat-add line.
  - #26: in `MovieLibraryModel`, move the "Deletes files from disk" doc comment from `save` to `deleteFiles`, and change the retry comment to say the selection is pruned to the files still there and ends when fewer than two are left.
  - #30: rename `promptListsThreeAndMore` to `promptCountsManyTitles`.
- [x] **Step 4:** Push, green. Commit `fix: edit form clears old errors, trailing space isn't a change, tidy comments and helpers`.

### Task 2: History (#31, #32, #33)

**Files:** `Sources/Core/Aggregation/HistoryFeed.swift`, `Sources/Core/Aggregation/ItemHistoryModel.swift`, `Sources/SonarrUI/SeriesDetailScreen.swift`; tests `HistoryFeedTests.swift`, `ItemHistoryModelTests.swift`.

- [x] **Step 1: Failing tests**
  - `filterChangeClearsOldRows` (#31): load with `.all`, set `filter = .failed`, start `reload()` with the fake source held; while held, `items.isEmpty` and `hasLoaded == false`. A reload with the same filter keeps its rows while loading (existing behaviour, assert it in the same test).
  - `markFailedSkipsNonGrabs` (#32), for `HistoryFeed` and `ItemHistoryModel`: an `.imported` item; `markFailed` sends nothing to the source (the fake records no call) and doesn't reload.
- [x] **Step 2:** Push, RED.
- [x] **Step 3: Implement.**
  - `HistoryFeed` remembers the filter of its last finished load. When `reload()` starts with a different filter, it clears `items`, `hasMore` and `hasLoaded` first.
  - Both `markFailed` methods return early unless `item.event.canMarkFailed`.
  - #33, visual: the episode History sheet on the series screen reloads the series `history` model when it closes (`sheet(item:onDismiss:)`). Ledger a `Ruling:`.
- [x] **Step 4:** Push, green. Commit `fix: history filter switch clears old rows, mark as failed only on grabs, series history refreshes after the episode sheet`.

### Task 3: Missing and the folder sheet (#37, #38, #39, #41, #42)

**Files:** `Sources/LibraryManagerCore/ImportFolders.swift`, `Sources/LibraryManagerUI/ImportFolderSheet.swift`, `Sources/SonarrUI/MissingEpisodesScreen.swift`, `Sources/RadarrUI/MissingMoviesScreen.swift`; test `ImportFolderTests.swift`.

- [x] **Step 1: Failing test** `isRecentTreatsTrailingSlashAsSame` (#42): after `used("/data/x", …)`, `isRecent("/data/x/")` and `isRecent("/data/x")` are true and `isRecent("/data/y")` is false.
- [x] **Step 2:** Push, RED.
- [x] **Step 3: Implement** `ImportFolders.isRecent(_:)` using `key`, and use it for "Remove from Recent" in the folder sheet.
- [x] **Step 4: Visual (one `Ruling:` line for all).**
  - #37: Missing rows push a Missing-only route (`MissingSeriesRoute` / `MissingMovieRoute`) with its own `navigationDestination(for:)`, whose `onDelete` reloads Missing. The long-press Open sets an `opened` item with a `navigationDestination(item:)` to the same screen, because a menu button can't push by value. *(Changed while building.)* After review, the Missing screens also take `onChange` and `onDelete` from the library list, so a change or delete made from Missing shows in Series or Movies too.
  - #39: a Missing episode with no series has no link and no Open Series item. It keeps Search and Unmonitor.
  - #41: the single-episode search banner reads "Series Title S01E05" when the series is known.
  - #38: Try Again in the folder browser bumps a retry counter that is part of the browse `.task(id:)`, instead of starting its own Task.
- [x] **Step 5:** Push, green. Commit `fix: Missing rows refresh after delete, no dead links, series name in search banner, folder browser retry and recent check`.

### Task 4: Pull to refresh on empty lists (#40)

**Files:** `Sources/SharedUI/LoadableView.swift`.

- [x] **Step 1: Visual.** The empty state sits in a `ScrollView`, with the `ContentUnavailableView` filling the visible area (`containerRelativeFrame([.horizontal, .vertical])`), so a `.refreshable` on the screen still works when the list is empty. This applies to every screen that uses `LoadableView`. Ledger a `Ruling:`.
- [x] **Step 2:** Push, green. Commit `fix: empty lists can be pulled to refresh`.

### Task 5: Records and finish
- [x] Final whole-branch review: an opus reviewer with code-reviewer.md and this Review Focus. Re-grade, fix Important findings RED→GREEN, add the minors to `deferred-issues.md`.
- [x] In `deferred-issues.md`, mark the 14 items "Fixed in the final polish pass" and update the totals.
- [x] In the spec, mark Delivery step 10 done and record any new decision. Tick this plan and copy both to `/mnt/project-files/foyer/`.
- [x] Fast-forward main once CI is green and report the build to test.

### Built (2026-12-11)
- RED for Tasks 1–3 went to CI in one batch; all six new tests failed, then passed. `ImportFolders.isRecent` was added as a stub in the RED commit so the test target compiled.
- #28: `MediaEditLists.added(_:)` was removed; its tests append through `tags` as the tag picker does.
- #33: the series History section reloads whenever the episode History sheet closes.
- Final review: no critical issues. Fixed: the Series or Movies list went stale after a change or delete made from Missing (UI wiring); the empty item History screen couldn't refresh; the old filter's error banner stayed after a switch (`filterChangeClearsOldFailures`, seen failing first). One minor went to deferred-issues as #44.

### Next
Delivery step 11: the module framework docs (no code).
