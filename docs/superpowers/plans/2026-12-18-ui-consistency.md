# UI Consistency Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** built and tested on CI 2026-12-18 (run 50286781579, commit e39e388); test build sent to the person. Merge into main when the person is happy with it.

**Goal:** Make every screen except the SSH terminal follow `docs/ui/guidelines.md`, and fix the items in `docs/ui/2026-12-18-ui-audit.md`.

**Architecture:** A few shared pieces in `SharedUI/Design/` (floating buttons, sheet Cancel, More menu, status dot, card) carry the rules, and screens switch to them. Words and icons are changed in place. `scripts/ui_check.py` is the test: it lists every rule violation with file and line, and the goal is zero errors.

**Tech Stack:** SwiftUI, iOS 27, Swift 6. No new dependencies.

**Spec:** `docs/ui/guidelines.md` (approved by the person 2026-12-18), audit `docs/ui/2026-12-18-ui-audit.md`.

## Global Constraints

- Sheet Cancel is `Button("Cancel", systemImage: "xmark", role: .cancel)` in `.cancellationAction`; confirm buttons stay words (Save, Add, Apply, Deploy). Done on read-only sheets is the word "Done", trailing.
- More menus: `Menu("More", systemImage: "ellipsis")`.
- Floating buttons: secondary `.glass`, primary `.glassProminent`, destructive `.glassProminent` + `.tint(.red)`, `.controlSize(.large)`, `HStack/VStack(spacing: 12)`, `.padding(.horizontal)`, `.padding(.bottom, 8)`, no bar behind.
- Large titles only on tab roots; pushed screens and sheets inline.
- SSHUI and TerminalUI are out of scope (the SSH thread owns them).
- Don't change behaviour: only looks, words and icons. Confirmation dialogs stay attached where they are.
- Commit messages end with the Co-Authored-By line only. One push per batch, not while a CI run is going on this branch.

## Review Focus

- A Cancel turned into an X still asks first where it asked before (stack editor, edit forms with changes): the action closure must not change.
- `.glassProminent` with `.tint(.red)` must still read as red and destructive; the confirmation dialog still hangs on the Delete button.
- Moving a sheet's Done from leading to trailing must not leave two trailing items fighting for room (Interactive Search has a filter button).
- Inline titles on Portainer and Beszel screens: screens with a `.searchable` keep their search field.
- Status dot change to 8 points must keep the dot's colour logic.

---

### Task 1: Checker in the repo

**Files:** Create `scripts/ui_check.py` (from the project files' copy); modify `docs/ui/guidelines.md` §12, `CLAUDE.md`, `.github/workflows/build.yml` (no change: the script ships with code anyway).

- [x] Point guidelines §12 at `python3 scripts/ui_check.py` and the general `ui-consistency` skill.
- [x] Add a CLAUDE.md line: UI changes follow `docs/ui/guidelines.md`; run `python3 scripts/ui_check.py` before a UI test build.
- [x] Run `python3 scripts/ui_check.py --all`. Expected now (RED): 61 errors.

### Task 2: Shared design pieces

**Files:** Create `Packages/Modules/Sources/SharedUI/Design/FoyerDesign.swift`.

**Produces:**
- `public struct SheetCancelButton: View { public init(action: @escaping () -> Void) }` — the X Cancel.
- `public struct MoreMenu<Content: View>: View { public init(@ViewBuilder content: () -> Content) }`
- `public struct StatusDot: View { public init(_ color: Color) }` — 8×8 circle.
- `public struct FloatingButtons<Content: View>: View { public init(axis: Axis = .horizontal, @ViewBuilder content: () -> Content) }` — spacing 12, large, horizontal and bottom padding.
- `extension View { public func floatingDestructive() -> some View }` — `.buttonStyle(.glassProminent).tint(.red)`.
- `extension View { public func foyerCard() -> some View }` — `.padding(16)` and `.background(.background.secondary, in: .rect(cornerRadius: 16, style: .continuous))`.

- [x] Write the file; build on CI with Task 3.

### Task 3: Toolbars and titles

- [x] More menus → `MoreMenu`: `SonarrUI/SeriesDetailScreen.swift`, `RadarrUI/MovieDetailScreen.swift`, `LidarrUI/ArtistDetailScreen.swift`, `PortainerUI/StackScreen.swift`, `PortainerUI/ImagesScreen.swift`, `PortainerUI/ContainerScreen.swift`, `PortainerUI/VolumesScreen.swift`.
- [x] Manual Import Select icon → `checkmark.circle`.
- [x] Activity filter placement → `.primaryAction`.
- [x] Stack editor Variables: from `.bottomBar` to a `.primaryAction` toolbar button (same label and action).
- [x] Inline titles on pushed Portainer and Beszel screens.

### Task 4: Sheets

- [x] Every toolbar `Button("Cancel")` in `.cancellationAction` → `SheetCancelButton(action:)` with the same action (18 places the checker lists).
- [x] `ManualImportScreen` and `ImportFolderSheet`: "Close" → "Done" in `.confirmationAction`.
- [x] `InteractiveSearchScreen`: Done → `.confirmationAction`.

### Task 5: Floating and in-sheet buttons

- [x] `BulkActionButtons`, series and artist Files screens, the delete sheet, Rename Files: red Delete/Rename → `.glassProminent` (+ `.tint(.red)` where destructive); Edit N icon `pencil`.
- [x] Manual Import and folder sheet: use `FloatingButtons`; stacked spacing 12.

### Task 6: Words, icons, dots, cards

- [x] "Retry" → "Try Again" (6). Drop "…" (6). "Search Season", "Interactive Search". "Can't Load Files" → "Couldn't Load Files". Stack "Couldn't Load" icon → `exclamationmark.triangle`.
- [x] Files / Season Files → `folder`. Restart, Redeploy → `arrow.triangle.2.circlepath`. Stack variable Remove → `minus.circle.fill`.
- [x] Status dots → `StatusDot` (Machine card, tile grid, containers, stacks).
- [x] The five hand-made cards → `.foyerCard()`.
- [x] Missing rows' Search buttons and Settings' Safari: `.labelStyle(.iconOnly)`, `.buttonStyle(.borderless)`, `.font(.title3)`.

### Task 7: Verify

- [x] `python3 scripts/ui_check.py --all`: 0 errors (GREEN).
- [x] Push once; CI Build and Test green; send the IPA to the person.
- [x] Record what changed in the parity spec's decisions and mark the audit items done.
