# Servers S6c1: tmux, Authorized Keys and Cron Jobs — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** tmux sessions handled like terminals (counted on the Terminal tile, opened and closed from the terminal's More menu, never killed by leaving), plus the Authorized Keys and Cron Jobs tools. The machine screen's web link button is removed, and that change ships in this build.

**Architecture:** Pure parsers, command builders, a cron schedule evaluator and fingerprints live in `SSHCore` and are tested. The screens live in `SSHUI` and reuse S6b's `SSHCommandClient` and command terminals. `TerminalUI` gains a generic hook through which a transport offers related sessions and a remote close, so the launcher stays SSH-agnostic.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, CryptoKit (SHA256 fingerprints), Citadel.

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md`: "Server tools over SSH", the "tmux direction for S6c" and "S6c design, 2026-12-18".

**Status:** done. Round 2 approved 2026-12-19 ("looks great"); the tested build (aac9ec7) merged into main 2026-12-19. Removing Leave Without Closing from tmux terminals ships with S6c2 (the person: "then fold that change into it").

## Global Constraints
- No new dependencies.
- UI follows `docs/ui/guidelines.md`, and `python3 scripts/ui_check.py` must report no errors. New icons go into §6 in the same commit.
- Destructive actions ask first. Shell values are single-quoted with `InstallCommand.quoted`.
- The tools never ask about host keys (`SSHCommandClient`).
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Review Focus
1. A crontab with comments, `MAILTO=` lines, blank lines and `@reboot` must round-trip unchanged except for the edited job.
2. A cron schedule where both day-of-month and day-of-week are restricted runs when either matches (Vixie cron's OR rule). Both `0` and `7` mean Sunday.
3. Removing an authorized key must not touch other lines, must keep the file's permissions, and must refuse the key the host signs in with.
4. A tmux name with spaces or quotes must be quoted, and tmux's own forbidden characters (`.` and `:`) must be refused on Rename.
5. A tmux terminal that reconnects attaches again rather than leaving a plain shell, while a sudo command terminal still never re-types its command.
6. The Terminal badge must not count a tmux session twice: once as a local terminal attached to it and once as a server session.

---

### Task 1: SSHCore — tmux, authorized keys, cron (tested)

**Files:** Create `Sources/SSHCore/Tmux.swift`, `AuthorizedKeys.swift` and `Cron.swift`. Tests go in `Tests/SSHCoreTests/ServerTools2Tests.swift`.

**Interfaces (produces):**

**tmux**
- `public struct TmuxSession: Hashable, Sendable, Identifiable { name: String; windows: Int; attached: Int; id: name }`.
- `public enum Tmux`, with these members:
  - `listCommand`: `"tmux list-sessions -F '#{session_name}\t#{session_windows}\t#{session_attached}' 2>/dev/null; true"`
  - `parse(_:) -> [TmuxSession]`: tab-separated; lines that don't parse are skipped.
  - `attachCommand(_ name:)`: `"tmux new-session -A -s " + quoted(name)`
  - `killCommand(_:)` and `renameCommand(_:to:)`
  - `isValidName(_:) -> Bool`: not empty, and no `.` or `:`.
  - `nextName(existing: [String]) -> String`: `foyer-1`, `foyer-2`, … picking the smallest number not in use.

**Authorized keys**
- `public struct AuthorizedKey: Hashable, Sendable, Identifiable { line: Int; options: String?; type: String; blob: String; comment: String; fingerprint: String; id: line }`. The fingerprint is `"SHA256:" + base64(SHA256(decoded blob))` without `=` padding, the same as `ssh-keygen -l`.
- `public enum AuthorizedKeys`, with these members:
  - `listCommand`: `"cat ~/.ssh/authorized_keys 2>/dev/null; true"`
  - `parse(_:) -> [AuthorizedKey]`. Blank lines and `#` comments are skipped but still counted, so `line` is the file's own 1-based line number. A leading options field is recognised because its first token isn't a known key type.
  - `blob(ofPublicKey:) -> String?`, to match Foyer's keys.
  - `removeCommand(blob:) -> String`: `grep -vF -- <quoted blob> ~/.ssh/authorized_keys > ~/.ssh/.authorized_keys.foyer; cat ~/.ssh/.authorized_keys.foyer > ~/.ssh/authorized_keys && rm -f ~/.ssh/.authorized_keys.foyer`. Writing back with `cat >` keeps the file and its permissions.

**Cron**
- `public struct CronSchedule: Hashable, Sendable`, with these members:
  - `init?(_ text: String)`. It accepts five fields, or `@reboot`, `@yearly`/`@annually`, `@monthly`, `@weekly`, `@daily`/`@midnight` and `@hourly`. Fields allow `*`, `n`, `a-b`, `*/s`, `a-b/s`, lists, and month and day names (`jan`, `mon`). Day of week takes 0–7, where both 0 and 7 are Sunday.
  - `description: String` gives words for:
    - `@reboot`: "At startup"
    - `* * * * *`: "Every minute"
    - `*/N * * * *`: "Every N minutes"
    - `M * * * *`: "Every hour at :MM"
    - `M H * * *`: "Every day at HH:MM"
    - `M H * * D` with a single D: "Every Monday at HH:MM"
    - `M H D * *` with a single D: "Monthly on day D at HH:MM"
    - anything else: the five fields as written.
  - `nextRun(after: Date, calendar: Calendar) -> Date?`. It walks forward day by day for up to 366 days, with the OR rule when both day fields are restricted. `@reboot` gives nil.
- `public enum CrontabLine: Hashable, Sendable { case job(schedule: String, command: String), other(String) }`, plus `public struct Crontab: Hashable, Sendable { var lines: [CrontabLine] }` with:
  - `init(parsing:)`
  - `text: String`, which round-trips
  - `jobs: [(index: Int, schedule: CronSchedule, command: String)]`
  - `replacing(index:schedule:command:)`, `appending(schedule:command:)` and `removing(index:)`
- `public enum CronCommands`, with these members:
  - `userList`: `"crontab -l 2>/dev/null; true"`
  - `write(_ crontab: Crontab) -> String`: `"crontab - <<'FOYER_CRONTAB'\n" + text + "FOYER_CRONTAB\n"`
  - `systemList`: `/etc/crontab` and `/etc/cron.d/*`, each file preceded by `@@file <path>`
  - `parseSystem(_:) -> [SystemCronJob { file, schedule, user, command }]`

- [ ] **Step 1: write the failing tests in `ServerTools2Tests`.**
  - `tmuxParsesAndQuotes`: `"main\t2\t1\nfoyer 1\t1\t0"` gives 2 sessions. `attachCommand("foyer 1") == "tmux new-session -A -s 'foyer 1'"`. `nextName(existing: ["foyer-1"]) == "foyer-2"`. `isValidName("a.b") == false`.
  - `authorizedKeysParse`: a file with a comment line, an options line (`no-pty ssh-ed25519 AAAA… laptop`) and a plain line. Expect 2 keys, with the options key on line 2 and its comment "laptop". The fingerprint of a known ed25519 test key equals its `ssh-keygen -l` value (computed and pasted into the test).
  - `removeKeyCommandQuotesBlob`: `removeCommand(blob: "AAAA'x")` contains `'AAAA'\''x'`.
  - `cronDescriptions`, each mapping a schedule to its words:
    - `"0 3 * * *"`: "Every day at 03:00"
    - `"*/15 * * * *"`: "Every 15 minutes"
    - `"30 * * * *"`: "Every hour at :30"
    - `"0 9 * * 1"`: "Every Monday at 09:00"
    - `"@reboot"`: "At startup"
    - `"0 0 1 * *"`: "Monthly on day 1 at 00:00"
  - `cronNextRun` (UTC calendar, after 2026-12-18 22:30):
    - `"0 3 * * *"` → 2026-12-19 03:00
    - `"0 9 * * 1"` → Monday 2026-12-21 09:00
    - `"0 0 13 * 5"` → the first day that is the 13th or a Friday after the 18th, which is Friday 2026-12-25 00:00
    - `"0 0 * * 7"` → Sunday 2026-12-20
  - `cronRejectsBad`: `CronSchedule("61 * * * *") == nil` and `CronSchedule("* * *") == nil`.
  - `crontabRoundTrips`: `"MAILTO=me\n# backup\n0 3 * * * /backup.sh\n\n@reboot /start.sh\n"` gives back the same `text`. Two jobs. `replacing(index: 0, …)` changes only that line.
  - `cronWriteUsesHeredoc`: `write` starts with `crontab - <<'FOYER_CRONTAB'`.
  - `systemCronParses`: `"@@file /etc/crontab\n17 * * * * root cd / && run-parts --report /etc/cron.hourly"` gives user `root` and the command `cd / && run-parts --report /etc/cron.hourly`.
- [ ] **Step 2: write RED stubs** (`// RED stub`); the real files go in `.superpowers/sdd/2026-12-18-servers-s6c1/real/`.
- [ ] **Step 3: on CI, only the new tests fail.** Then copy the real files in, check `grep -rn "RED stub" Packages App` is empty, and commit GREEN.

### Task 2: tmux in the terminal (TerminalUI, SSHUI)

**Interfaces:**
- `TerminalTransport` gains these members (with default extension implementations):
  - `var relatedTitle: String?`: nil by default, "tmux" for SSH.
  - `func related() async -> [TerminalChoice]`: `[]` by default.
  - `var remoteCloseTitle: String?` and `func closeRemote() async throws`: nil and a no-op by default.
  - `var asksBeforeClosing: Bool`: false by default. It replaces the launcher's `fresh &&` check, and only sudo command terminals set it.
- `public struct TerminalChoice: Identifiable { id: String; title: String; systemImage: String; transport: any TerminalTransport }`.
- The launcher, on appear and on each session switch, loads `related()` into `@State`. The More menu gets a `Section(relatedTitle)`: each choice is a Button that runs `show(sessions.reopen(choice.transport, shown: true))`. When `remoteCloseTitle` is set there is also a destructive button that asks first ("Close tmux Session?"), then awaits `closeRemote()`, closes the local session and dismisses.
- `SSHTransport` gains `tmux: String?`. When it is set, the key is `"ssh.<id>.tmux.<name>"`, so it is not counted as a plain terminal, and the command is `Tmux.attachCommand(name)`, typed **on every connect**, so a reconnect attaches again. `run` types it whenever `tmux` is set; `commandSent` still guards sudo commands. `related()` lists the server's sessions through an `SSHCommandClient`, then adds "New tmux Session" (`plus.rectangle.on.rectangle`) with `nextName`. `closeRemote()` runs `Tmux.closeCommand` (an ended session is not an error).
- `TmuxStore` (`@MainActor @Observable`, shared) holds `counts: [UUID: Int]`. It is refreshed when the machine screen appears (a `.task` on the Terminal tile's accessory) and after any tmux action. `SSHTerminalBadge(instance:)` shows plain sessions plus tmux sessions on the server, so one tmux session counts once even when a local terminal is attached.
- Verification is on a device: there is no TerminalUI test target.

### Task 3: Tools screens (SSHUI)

- **ToolsScreen** adds three rows:
  - tmux (`rectangle.split.3x1`)
  - Authorized Keys (`key`)
  - Cron Jobs (`clock.badge`)
- **TmuxScreen** lists each session's name, windows and attached count.
  - A tap pushes a tmux terminal.
  - A long-press offers Rename (an alert with a TextField; `isValidName` decides whether Save is enabled) and Close tmux Session (destructive, asks first).
  - The toolbar has `plus` for New tmux Session.
  - The empty state is "No tmux Sessions", or "tmux Isn't Installed" when `command -v tmux` fails.
- **AuthorizedKeysScreen** lists each key's comment (or "No name"), type and fingerprint.
  - Foyer's own keys get a "Foyer: <name>" badge, and the key this host signs in with also says "Signed in with".
  - The toolbar has `plus`: a menu of Foyer's keys that aren't installed yet, which runs `InstallCommand.make`.
  - A long-press offers Copy Fingerprint and Remove (destructive, asks first; not offered for the key the host signs in with).
- **CronJobsScreen** has two sections.
  - **Your Jobs** shows each job's description, command (one line, monospaced) and "Next: <relative date>".
  - **System** is read-only, and each row also shows the user.
  - The toolbar has `plus`. A tap or long-press on a job offers Edit, and Delete (asks first).
  - Every save rewrites the crontab, reading it again first so that a change made elsewhere since isn't lost: the edit is applied to the fresh copy by index, and only if that index still holds the same job. Otherwise it shows "The crontab changed on the server. Try again."
- **CronJobEditor** is a sheet: Cancel on the left, Save on the right.
  - Schedule picker: Every N Minutes, Hourly, Daily, Weekly, Monthly or Custom, with steppers and pickers for N, minute, hour, weekday and day. Custom is a five-field TextField.
  - Below the picker, a live description and the next run.
  - A command TextField (monospaced, no autocorrection, no autocapitalisation).
  - Save stays disabled until `CronSchedule` parses and the command isn't empty.

### Task 4: Docs, review, test build
- Update the spec, the roadmap and this plan's status, then copy them to the project files. The UI guide gets the new icons.
- Run `ui_check`, then one opus review using the Review Focus above. Fix Critical and Important findings test-first; minors go to `deferred-issues.md`.
- Send the test build with this list: tmux from the terminal menu and from Tools; leave a tmux session and come back to it; Close tmux Session; Authorized Keys add and remove; add, edit and delete a cron job; the system cron list; the machine screen without its web button.

---

## Round 2 (2026-12-19): terminal picker, per-terminal Close, tmux Rename, paste any key

The person tested S6c1 ("looks good but…") and chose "Picker when there's a choice". Decisions are in the spec's "S6c1 round 2" section. Same branch, `feat/servers-s6`.

### Task 5: SSHCore pieces, tested (`ServerTools2Tests`)
- `TerminalPicker.terminals(in list: [SessionInfo], key: String) -> [(id: UUID, title: String)]`: the plain terminals for that key, in order, titled "Terminal 1", "Terminal 2" …
- `TerminalPicker.isNeeded(openTerminals: Int, tmuxSessions: Int) -> Bool`: true when either is more than 0.
- `AuthorizedKeys.line(fromPasted text: String, name: String) -> String?`: the first line's `type blob`, then the name if not empty, else the pasted comment; nil when the type is unknown or the blob isn't base64 (`fingerprint(ofBlob:)` is nil).
- Tests: `terminalPickerNumbersTerminals`, `terminalPickerNeeded`, `pastedKeyLine` (with name, without name keeps comment, options prefix refused as unknown type, garbage refused).

### Task 6: the picker and the tile
- `MachineTile` gains `chooser: (@MainActor (_ open: @escaping @MainActor (AnyView) -> Void) -> AnyView?)?`. When set, the grid's tile is a Button: the chooser's view (if non-nil) shows as a sheet (medium and large detents); nil pushes `destination`. `open` dismisses the sheet and pushes the view in the sheet's `onDismiss` (a second tap meanwhile is ignored).
- `TmuxStore` keeps each host's sessions (not only the count) and whether tmux is installed.
- `SSHTerminalPicker` (SSHUI) is the sheet. Rows open `SSHScreens.terminal(instance:session:)` for a chosen open terminal (`TerminalLauncher` gains `initial: UUID?`), `tmuxTerminal` for tmux, a fresh terminal for New Terminal, and `nextName` for New tmux Session. Long-press a tmux row: Close tmux Session (asks first).
- `SessionMenuItems` becomes: one terminal, "Close Session"; more, a `Menu("Close Sessions", systemImage: "xmark.circle")` with each terminal, a Divider and "Close All". SSH adds a tmux section (`SSHTerminalMenu`) whose items set `TmuxStore.pendingClose`; the confirmation hangs on `SSHTerminalBadge` (inside the tile).

### Task 7: Rename in the tmux terminal, Paste a Public Key
- `TerminalTransport` gains `renameTitle: String?` (default nil; SSH: "Rename tmux Session" when tmux is set) and `renamed(to:) async throws -> any TerminalTransport` (default throws). The launcher shows an alert with a text field (`Tmux.isValidName`), then closes the local session and opens the renamed one.
- `AuthorizedKeysScreen`'s `+` menu gains "Paste a Public Key" (`doc.on.clipboard`), opening `PasteKeySheet` (Cancel / Add). Add is disabled until `AuthorizedKeys.line(fromPasted:name:)` is non-nil; a blob already listed shows "This key is already on the server" instead.

### Task 8: ui_check, docs, review, test build.
