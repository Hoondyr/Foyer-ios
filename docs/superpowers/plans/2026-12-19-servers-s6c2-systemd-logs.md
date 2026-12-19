# Servers S6c2: Systemd and System Logs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** built 2026-12-19, review fixes done (Follow is one live stream), test build sent; waiting for the person's test. Count chips became a Filter menu (see the spec's S6c2 decisions). Branch `feat/servers-s6`, after S6c1's merge. The S6c1 change "no Leave Without Closing in tmux terminals" (commit cd3b2b9) ships in this build (the person: "then fold that change into it").

**Goal:** Two more Tools on SSH hosts: Systemd (units, their state, actions, journal, unit file) and System Logs (the journal by source and level, searchable, live).

**Architecture:** Pure command builders and parsers in `SSHCore` (`Systemd.swift`, `Journal.swift`), tested with Swift Testing. Screens in `SSHUI` run them through `SSHCommandClient`, like Processes and System Updates. Root actions try `sudo -n` first; when the server wants a password they open a terminal running the same command with `sudo`, like Upgrade All.

**Tech Stack:** Swift 6, SwiftUI, Citadel through `SSHCommandClient`. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md` ("Server tools over SSH": Systemd, System Logs; "S6c design, 2026-12-18").

## Global Constraints
- No third-party dependencies beyond Citadel and SwiftTerm.
- Every command ends in `; true` or prints `@@exit $?`, because Citadel throws on a non-zero exit.
- Unit names and search text go into commands only through `InstallCommand.quoted`.
- A host that signs in as root (`SSHScreens.isRoot`) never uses `sudo`. User units (`--user`) never use `sudo`.
- UI follows `docs/ui/guidelines.md`: Title Case, "Couldn't Load …" with Try Again, destructive actions ask first, no swipe actions, results through FeedbackCenter. `python3 scripts/ui_check.py` has no errors.
- Test-first: RED on CI (stubs marked `// RED stub`), then GREEN.

## Review Focus
1. A server without systemd (Alpine, BusyBox) or without journal access must say so, not show an empty list as if there were no units.
2. A unit name with `@`, `\x2d` escapes or spaces in its description must parse and be quoted.
3. `journalctl -o json` MESSAGE can be a byte array (non-UTF-8 output) or missing; entries must not be dropped or crash.
4. Following live must not repeat or skip lines (`--after-cursor`), and must stop off screen and in the background.
5. `sudo -n` refusing ("a password is required") must open the terminal, while a real failure (unit not found) must show the error.

---

### Task 1: SSHCore Systemd, tested (`SystemdTests`)

**Files:** Create `Packages/Modules/Sources/SSHCore/Systemd.swift`; Test `Packages/Modules/Tests/SSHCoreTests/SystemdTests.swift`.

**Produces:**
- `enum UnitKind: String, CaseIterable { case service, timer, socket }` (`all` is a filter, not a kind).
- `struct SystemdUnit: Identifiable, Hashable { name, kind: UnitKind?, load, active, sub, description, fileState: String? }`, `id = name`. `isFailed` (active == "failed"), `isMasked` (load == "masked" or fileState == "masked"), `isActive` (active == "active"), `isInactive` (not active, failed or masked).
- `Systemd.listCommand(user: Bool) -> String`: `command -v systemctl >/dev/null 2>&1 || echo @@none;` then `@@units` + `systemctl [--user] list-units --all --plain --no-legend --no-pager --type=service,timer,socket`, then `@@files` + `systemctl [--user] list-unit-files --plain --no-legend --no-pager --type=service,timer,socket`, `; true`.
- `Systemd.parse(_ output: String) -> SystemdList?` (nil for `@@none`); `SystemdList { units: [SystemdUnit] }`: units from `@@units` (fields: name load active sub, rest description; a leading `●` is dropped), plus masked/disabled unit files that list-units omits (from `@@files`, as load "masked"/"not-loaded", active "inactive"), with `fileState` filled from `@@files`.
- `SystemdCounts(units)`: `active`, `failed`, `inactive`, `masked`.
- `Systemd.filtered(_ units:, kind: UnitKind?, state: UnitStateFilter?, search: String)`; `UnitStateFilter { active, failed, inactive, masked }`. Search matches name or description, case-insensitive.
- `UnitDetails` from `Systemd.showCommand(unit:user:)` (`systemctl [--user] show 'u' --no-pager -p Id,Description,LoadState,ActiveState,SubState,UnitFileState,MainPID,MemoryCurrent,ActiveEnterTimestamp,FragmentPath,DropInPaths; true`) and `Systemd.parseShow`: `memory: Int64?` (nil for `[not set]` or huge sentinel 18446744073709551615), `pid: Int?` (nil for 0), `started: String?` (nil when empty).
- `Systemd.catCommand(unit:user:)`: `systemctl [--user] cat 'u' --no-pager 2>&1; true`.
- `enum UnitAction { start, stop, restart, reload, enable, disable, mask, unmask }` with `title` ("Start" …), `isDestructive` (stop, disable, mask), `Systemd.actions(for: UnitDetails) -> [UnitAction]`: active → restart, reload (service only), stop; else start. fileState enabled → disable; disabled → enable; masked → unmask only (no start); otherwise mask.
- `Systemd.actionCommand(_:unit:user:asRoot:) -> String`: user or root: `systemctl [--user] <verb> 'u' 2>&1; echo "@@exit $?"`; else `sudo -n systemctl <verb> 'u' 2>&1; echo "@@exit $?"`. `Systemd.terminalCommand(_:unit:)`: `sudo systemctl <verb> 'u'`.
- `Systemd.outcome(_ output:) -> ActionOutcome { done, needsPassword, failed(String) }`: `@@exit 0` → done; text contains "a password is required" or "a terminal is required" or "no tty present" → needsPassword; else failed(text without the marker).

Tests: `listParsesUnitsAndFiles` (a failed unit with `●`, an `@` template instance, a masked unit only in files), `noSystemd`, `countsAndFilters`, `showParses` (not set memory, pid 0), `actionsForStates`, `actionCommands` (root, user, sudo -n, quoting `it's.service`), `outcomes`.

### Task 2: SSHCore Journal, tested (`JournalTests`)

**Files:** Create `Packages/Modules/Sources/SSHCore/Journal.swift`; Test `Packages/Modules/Tests/SSHCoreTests/JournalTests.swift`.

**Produces:**
- `enum JournalSource: Hashable { system, auth, kernel, unit(String, user: Bool) }`; titles "System", "SSH and Auth", "Kernel".
- `enum JournalLevel: CaseIterable { all, warnings, errors }`, titles "All", "Warnings and Up", "Errors"; `maxPriority` nil / 4 / 3.
- `enum JournalRange: CaseIterable { hour, today, boot, recent }`, titles "Last Hour", "Today", "This Boot", "Latest"; args `--since=-1h`, `--since=today`, `-b`, none.
- `struct JournalEntry: Identifiable, Hashable { cursor, date: Date, priority: Int, identifier: String, pid: Int?, message: String }`, `id = cursor`.
- `Journal.command(source:range:after cursor: String?, limit: Int = 500, asRoot: Bool) -> String`: `command -v journalctl >/dev/null 2>&1 || echo @@none;` then the journalctl call with `-o json --no-pager -n <limit>` (or `--after-cursor='c'` and no `-n` when following), the source's filters (`SYSLOG_FACILITY=4 SYSLOG_FACILITY=10` for auth, `-k` for kernel, `-u 'unit'` or `--user-unit 'unit'`), the range. Not root: `sudo -n journalctl … 2>/dev/null || journalctl …` so a server that allows it shows every log without asking; `; true` at the end. Level is filtered on the phone (counts need all levels).
- `Journal.parse(_ output:) -> JournalRead`: `JournalRead { entries: [JournalEntry], unavailable: Bool }`. Lines that aren't JSON are skipped. MESSAGE as a string, or a byte array (decoded as UTF-8, lossy). `__REALTIME_TIMESTAMP` is microseconds as a string. PRIORITY string, default 6. Identifier from `SYSLOG_IDENTIFIER`, else `_COMM`, else "kernel" for transport kernel.
- `Journal.counts(_ entries:) -> (warnings: Int, errors: Int)` (priority ≤ 4 not ≤ 3, and ≤ 3), `Journal.filtered(_:level:search:)` (message or identifier, case-insensitive).

Tests: `journalCommands` (each source and range, after-cursor, quoting a unit, root vs sudo -n), `parsesJSONLines` (string message, byte-array message, missing message, a non-JSON line), `countsAndFilters`, `noJournalctl`.

### Task 3: Screens (SSHUI)

- **ToolsScreen** rows: Systemd (`gearshape.2`), System Logs (`doc.text.magnifyingglass`).
- **SystemdScreen:** a segmented picker Services / Timers / Sockets / All; a row of four count chips (Active, Failed, Inactive, Masked) that filter when tapped (tap again to clear); search; toolbar menu System / User units (`person`/`gearshape.2`). Rows: name (without the `.service` suffix when the kind is shown by the picker), description, a StatusDot (green active, red failed, gray inactive, orange masked). Empty: "Systemd Isn't Available" when `@@none`. Tap pushes UnitScreen.
- **UnitScreen:** a header with the state badges (active/sub, enabled/disabled/masked), then Details (PID, Memory, Started, Path, Drop-ins), then rows Journal Logs and Unit File. Toolbar: the main action (Restart when active, Start otherwise) and More (…) with the rest; destructive ones ask first. An action runs `actionCommand`; `needsPassword` asks "Run With Sudo?" and opens the terminal with `terminalCommand`; then reloads details.
- **JournalScreen** (used by UnitScreen and System Logs): level picker with counts ("Warnings and Up (12)"), range menu, Follow toggle (`play.circle`/`pause.circle`) that polls every 3 s with `--after-cursor` while on screen and the app is active, search. Rows: time, identifier[pid], message (monospaced footnote, up to 6 lines), colored by level (red errors, orange warnings). Newest at the bottom, scrolled to the end. When the read comes back empty and the user isn't root, a footer: "You may only see your own logs. Add your user to the systemd-journal group to see all."
- **UnitFileScreen:** `systemctl cat` text, monospaced, selectable, read-only.
- **SystemLogsScreen:** source picker (System, SSH and Auth, Kernel) above a JournalScreen.
- UI guide §6 icons: Systemd `gearshape.2`, System Logs `doc.text.magnifyingglass`, Journal Logs `list.bullet.rectangle`, Unit File `doc.plaintext`, Follow `play.circle`/`pause.circle`, Start/Stop/Restart/Reload `play.fill`/`stop.fill`/`arrow.clockwise`/`arrow.triangle.2.circlepath`, Enable/Disable `checkmark.circle`/`circle.slash`, Mask/Unmask `eye.slash`/`eye`.

### Task 4: Docs, review, test build
- RED (stubs) on CI: only SystemdTests and JournalTests fail, the IPA compiles. Then GREEN.
- Opus review with this plan's Review Focus; fix Critical and Important test-first.
- Update spec decisions, roadmap, this status; copy to project files. Send the IPA with a test list (and the tmux Leave Without Closing change).
