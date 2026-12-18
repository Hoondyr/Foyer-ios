# Manual Import Layout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Make the Manual Import sheet compact and native: Import in the top bar, no floating bottom buttons, tighter rows.

**Architecture:** The sheet becomes an action sheet: an X (Cancel) on the left, a More menu and an "Import" word button on the right. The import mode moves into the More menu as a picker. A subtitle under the title carries the selection count and the mode. Rows sit in a plain list without chevrons. The block reason becomes the first row of the list.

**Tech Stack:** SwiftUI (iOS 27), Swift Testing.

**Spec:** the parity spec's "Decisions made while building" entry **Manual Import layout** (2026-12-18), and `docs/ui/guidelines.md` sections 2 and 3.

## Global Constraints

- Follow `docs/ui/guidelines.md`; run `python3 scripts/ui_check.py` before the test build.
- Mode names stay "Hardlink/Copy Files" and "Move Files" in the menu; the short names in the subtitle are "Hardlink/Copy" and "Move".
- Hardlink/Copy stays chosen at first. Nothing starts selected.
- The problem confirmation stays anchored on the Import button.
- The folder sheet gets the same treatment (the person asked after approving): X on the left, an "Import" menu top right with Interactive Import (`tray.and.arrow.down`) and Import Automatically (`wand.and.sparkles`, still confirmed first), disabled while the path is empty.

## Review Focus

- Searching: the subtitle counts the whole list, not just the shown files; Select All still becomes "Select Shown" while searching.
- Import tapped twice: the button shows a spinner and is disabled while the import starts.
- Long Dynamic Type sizes: the subtitle truncates on one line instead of pushing the bar taller.
- A block reason and an empty search at once: the reason row stays and the search overlay still shows.
- The X closes even while files are being re-checked (nothing is lost; no import has started).

---

### Task 1: Model text for the subtitle

**Files:**
- Modify: `Packages/Modules/Sources/LibraryManagerCore/ManualImportFile.swift` (`ImportMode`)
- Modify: `Packages/Modules/Sources/LibraryManagerCore/ManualImportModel.swift`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/ManualImportModelTests.swift`

**Interfaces:**
- Produces: `ImportMode.shortTitle: String`; `ManualImportModel.statusLine: String`.

- [x] Test `statusLineCountsAndMode`: with the fixture and one file ticked, `statusLine == "1 of 2 selected · Hardlink/Copy"`; after `mode = .move`, `"1 of 2 selected · Move"`; after `selectNone()`, `"0 of 2 selected · Move"`. One file total reads `"1 of 1 selected"` (same format).
- [x] Run it and see it fail on CI (no Mac).
- [x] Add `shortTitle` (`.copy` → "Hardlink/Copy", `.move` → "Move") and `statusLine` ("\(selection.count) of \(files.count) selected · \(mode.shortTitle)").
- [x] Commit.

### Task 2: The sheet

**Files:**
- Modify: `Packages/Modules/Sources/LibraryManagerUI/ManualImportScreen.swift`
- Modify: `Packages/Modules/Sources/LibraryManagerUI/ImportFileCard.swift`

- [x] Toolbar: `.cancellationAction` `SheetCancelButton { dismiss() }`; `.primaryAction` `Menu("More", systemImage: "ellipsis")` holding, in order, a Section with the `Picker("Import Mode", …)` (`.pickerStyle(.inline)` not needed: a Picker inside a Menu shows ticks), then Select All/Select Shown and Select None, then the "Set for Selected" section as today; `.confirmationAction` `Button("Import")` showing a `ProgressView` while importing, disabled when `!canImport || isImporting`, carrying the problem `confirmationDialog`.
- [x] `.navigationSubtitle(model.statusLine)` once files are loaded.
- [x] List: `.listStyle(.plain)`; drop the section header, `listSectionSpacing` and `contentMargins`; drop `safeAreaInset` and the bottom bar; `.feedbackBanner()` with no extra bottom padding.
- [x] Block reason: first row, `Label(reason, systemImage: "exclamationmark.triangle.fill")`, `.footnote`, orange.
- [x] `ImportFileCard`: no chevron; `VStack(spacing: 2)`; file name `.subheadline.weight(.semibold)` with `lineLimit(2)`, `.truncationMode(.middle)`; checkbox `.title3` in a 44-point tap area; no extra vertical padding.
- [x] Commit.

### Task 3: Folder sheet

**Files:** Modify `Packages/Modules/Sources/LibraryManagerUI/ImportFolderSheet.swift`

- [x] Replace Done and the bottom buttons with `SheetCancelButton` and the Import menu; the automatic-import confirmation hangs on the menu.
- [x] Commit.

### Task 4: Rename Files sheet

- [x] `RenameFilesSheet.swift`: bottom button becomes `Button("Rename")` in `.confirmationAction` (accessibility label `buttonTitle`, disabled when nothing is ticked, shown once previews load); subtitle "N of M selected".

### Task 5: Select mode and the delete sheet

- [x] `BulkEditViews.swift`: `BulkActionButtons` becomes `BulkEditMenu(count:isRunning:content:)` and `BulkDeleteButton(count:isRunning:action:)`, both toolbar views; the delete sheet's bottom button becomes a red `Button("Delete", role: .destructive)` in `.confirmationAction`.
- [x] Series, Movies and Music lists, Series and Artist Files: Select All in `.topBarLeading`, then Edit, Delete, Done in `.primaryAction`; the move-files and delete confirmations hang on Edit and Delete; subtitle "N selected"; Files screens hide the back button while selecting.
- [x] `FloatingButtons` and `floatingDestructive()` are removed (no users left).

### Task 6: Test feedback

- [x] Select mode: Edit and Delete move to `.bottomBar` items with a `ToolbarSpacer(.flexible, placement: .bottomBar)` between them; Done alone in `.primaryAction`; `.toolbar(.hidden, for: .tabBar)` while selecting. `ui_check.py` allows `.bottomBar` only near `isSelecting`.
- [x] `ManualImportScreen(isPushed:)` drops its own stack and X; the folder sheet pushes it with `navigationDestination(item:)` and closes itself from `onStarted`.

### Task 7: Select All beside Done

- [x] Select All moves from `.topBarLeading` to `.primaryAction`, before Done, on the three library lists and both Files screens; the Files screens keep their back button.

### Task 8: Guide, check, build

- [x] `docs/ui/guidelines.md`: section 2 gets an "Action sheet" row (X leading; More and the action's verb trailing, Manual Import); section 3's floating-buttons row drops Import.
- [x] `python3 scripts/ui_check.py` with no errors.
- [x] Push `fix/manual-import-layout` once; CI green gives the test IPA.
