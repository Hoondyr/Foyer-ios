# Servers S6b: Processes, Power and System Updates — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Tools tile on SSH machines opening Processes (top-style, Kill) and System Updates (apt, dnf or pacman, Upgrade All), plus Reboot and Shut Down in the machine screen's More menu; anything that needs root runs `sudo` in a temporary terminal.

**Architecture:** Pure command strings and parsers in `SSHCore` (tested). One reusable quiet SSH command client in `SSHUI`, which shares the S6a connection settings and never prompts about host keys. A `command` on `SSHTransport` that the shell runs once it's ready, so "temporary terminal" means the existing terminal with a command typed in. A new `machineActions` hook in SharedUI gives every machine screen a More menu for Power.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, Citadel 0.12.1 (`executeCommand`, `withPTY`).

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md`: "Additions" (Processes, Updates, Power) and "S6b design, 2026-12-18".

**Status:** built 2026-12-18, test build sent from run 50387056055, approved by the person ("Looks great and works nice") and merged into main 2026-12-18; the review's fixes are recorded in the spec ("S6b decisions while building"): commands are root-aware (`Power.command(asRoot:)`, `SystemUpdates.upgradeCommand(_:asRoot:)`, `reboot`/`poweroff`), CPU comes from `/proc` ticks, BusyBox `ps` is read, failed checks set `UpdateCheck.failure`, New Session in a command terminal is a plain shell, and Back there asks first. Originally planned 2026-12-18 after the person approved the design ("Looks good"). Branch `feat/servers-s6`, after S6a's merge into main.

## Global Constraints
- No new third-party dependencies (Citadel and SwiftTerm only).
- UI follows `docs/ui/guidelines.md`: icons-only toolbar buttons; More is `Menu("More", systemImage: "ellipsis")`; destructive actions ask first with a `confirmationDialog`; Title Case; no "…" on buttons; errors say "Couldn't Load"; no swipe actions. Run `python3 scripts/ui_check.py` before the test build.
- Root actions run `sudo` in a terminal so the password is typed there and never stored.
- The tools never ask about a host key: an untrusted host shows "Open the Terminal once to trust this server's key".
- Processes refreshes every 3 s while on screen, over one kept connection, and closes it when the screen goes away.
- Package updates are called **System Updates** (the Updates tile stays for container images).
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Review Focus
1. A host whose `ps` is BusyBox (no `-o times`): Processes must still list something (fall back to `pcpu`) rather than show an empty list.
2. A kill of another user's process, or of a process that has already gone, must say why and not pretend it worked.
3. A host with none of apt, dnf or pacman shows "No supported package manager" and no Upgrade button, rather than "Up to date".
4. `dnf check-update` exits 100 when updates exist: that must not read as a failure.
5. Leaving Processes (back, tab switch, background) must close its SSH connection.
6. A command terminal that reconnects (coming back from the background, Reconnect) must never type its command again: a reboot must not reboot twice (`SSHTransport.commandSent`, a one-shot flag shared by the session's reconnects).

---

### Task 1: Commands and parsers (SSHCore)

**Files:**
- Create: `Packages/Modules/Sources/SSHCore/ServerTools.swift`
- Test: `Packages/Modules/Tests/SSHCoreTests/ServerToolsTests.swift`

**Interfaces (produces):**
- `public struct ProcessRow: Hashable, Sendable, Identifiable { pid: Int; user: String; cpuSeconds: Double?; cpuPercent: Double; memoryPercent: Double; residentKB: Int; command: String; id: Int { pid } }`
- `public enum Processes`:
  - `static let command = "ps -eo pid=,user:32=,times=,pcpu=,pmem=,rss=,args= 2>/dev/null || ps -eo pid=,user=,pcpu=,pmem=,rss=,args="`. The fallback has no `times`: rows get `cpuSeconds = nil`.
  - `static func parse(_ output: String) -> [ProcessRow]`. It splits on whitespace: 6 leading fields (5 in the fallback form, told apart by whether field 3 parses as an integer and field 4 as a decimal), and the rest of the line is the command. Lines that don't parse are skipped.
  - `static func withLiveCPU(previous: [ProcessRow], current: [ProcessRow], elapsed: Double) -> [ProcessRow]`. When both have `cpuSeconds`, `cpuPercent = 100 × Δseconds / elapsed`, which is top-style (100 = one core). Otherwise it keeps `ps`'s own `cpuPercent`.
  - `enum Sort { case cpu, memory }`, plus `static func sorted(_:by:)` (descending, ties by pid) and `static func filtered(_:search:)` (case-insensitive match on command or user; empty search keeps all).
- `public enum KillSignal: String { case term = "TERM", kill = "KILL" }`, plus `public enum KillOutcome: Equatable { case done, notPermitted, gone, failed(String) }`, and in `Processes`:
  - `static func killCommand(pid: Int, signal: KillSignal) -> String` returns `"kill -\(signal) \(pid) 2>&1; echo \"@@exit $?\""`.
  - `static func sudoKillCommand(pid:signal:) -> String` returns `"sudo kill -\(signal) \(pid)"`, for the terminal.
  - `static func killOutcome(_ output: String) -> KillOutcome`. `@@exit 0` gives `.done`. Otherwise, "Operation not permitted" gives `.notPermitted` and "No such process" gives `.gone`; anything else gives `.failed(first line)`.
- `public enum PackageManager: String { case apt, dnf, pacman }`, plus `public struct PackageUpdate: Hashable, Sendable, Identifiable { name, current: String?, available: String; id: name }` and `public struct UpdateCheck: Equatable, Sendable { manager: PackageManager?; updates: [PackageUpdate]; restartRequired: Bool }`. In `SystemUpdates`:
  - `static let command`. It is a shell script that prints `@@manager apt|dnf|pacman` for the first of `apt-get`, `dnf`, `pacman` found by `command -v`. Then it prints that manager's list: `apt list --upgradable 2>/dev/null`, `dnf -q check-update 2>/dev/null` or `(checkupdates 2>/dev/null || pacman -Qu 2>/dev/null)`. It prints `@@reboot` if `/var/run/reboot-required` exists, or if dnf's `needs-restarting -r` exits 1. It ends with `; true`.
  - `static func parse(_ output: String) -> UpdateCheck`. apt: `name/suite version arch [upgradable from: old]` gives name, available and current. dnf: `name.arch version repo` gives the name without `.arch` and the available version, skipping blank lines and lines starting with "Obsoleting". pacman: `name old -> new`.
  - `static func upgradeCommand(_ manager: PackageManager) -> String`: apt gives `sudo apt-get update && sudo apt-get upgrade`, dnf gives `sudo dnf upgrade`, pacman gives `sudo pacman -Syu`.
- `public enum Power { case reboot, shutDown }`, with `var command: String`: `sudo systemctl reboot` and `sudo systemctl poweroff`.

- [ ] **Step 1: Write the failing tests** in `ServerToolsTests.swift`, as `@Suite struct ServerToolsTests`:
  - `parsesProcesses`: two procps lines (`"  1 root 12 0.0 0.1 11000 /sbin/init splash"`, `"4242 winoox 3 5.5 2.0 80000 /usr/bin/python3 app.py --port 8080"`). Expect 2 rows; row 2 has user `winoox`, `cpuSeconds == 3`, `memoryPercent == 2.0`, `residentKB == 80000`, and command `/usr/bin/python3 app.py --port 8080`.
  - `parsesBusyBoxFallback`: `"  7 root 1.5 0.3 900 sh"`. Expect 1 row with `cpuSeconds == nil` and `cpuPercent == 1.5`.
  - `liveCPUIsTopStyle`: previous pid 5 at 10 s, current at 13 s, elapsed 3. Expect `cpuPercent == 100`. A pid that is new in current keeps ps's value.
  - `sortsAndSearches`: sorting by memory puts the highest first, and searching "PYTHON" finds the python row.
  - `killOutcomes`: `"@@exit 0"` gives `.done`; `"bash: kill: (99) - Operation not permitted\n@@exit 1"` gives `.notPermitted`; `"bash: kill: (99) - No such process\n@@exit 1"` gives `.gone`; and `killCommand(pid: 99, signal: .kill)` contains `kill -KILL 99`.
  - `parsesAptUpdates`: `"@@manager apt\nListing...\nopenssl/jammy-updates 3.0.2-0ubuntu1.18 amd64 [upgradable from: 3.0.2-0ubuntu1.17]\n@@reboot"`. Expect manager `.apt`, 1 update (`openssl`, available `3.0.2-0ubuntu1.18`, current `3.0.2-0ubuntu1.17`), and `restartRequired`.
  - `parsesDnfUpdates`: `"@@manager dnf\n\nkernel.x86_64  6.8.9-300.fc40  updates\nObsoleting Packages\n"`. Expect 1 update named `kernel` with no restart.
  - `parsesPacmanUpdates`: `"@@manager pacman\nlinux 6.8.1 -> 6.8.2"`. Expect current `6.8.1` and available `6.8.2`.
  - `noManager`: `""` gives `manager == nil` and no updates.
  - `upgradeAndPowerCommands`: `upgradeCommand(.dnf) == "sudo dnf upgrade"` and `Power.reboot.command == "sudo systemctl reboot"`.
- [ ] **Step 2: RED stubs** in `ServerTools.swift`, with every function marked `// RED stub`: parsers return empty or `.failed("")`, and commands return `""`. Keep the real version in `.superpowers/sdd/2026-12-18-servers-s6b/real/ServerTools.swift`.
- [ ] **Step 3: Push. On CI, expect exactly the ServerToolsTests to fail.** Then copy the real file in, check that `grep -rn "RED stub" Packages App` is empty, and commit GREEN.

### Task 2: Quiet command client and command terminals (SSHUI, TerminalUI)

**Files:** Create `Sources/SSHUI/SSHCommandClient.swift`; modify `SSHTransport.swift` and `TerminalUI/TerminalLauncher.swift`.

**Interfaces (produces):**
- `actor SSHCommandClient`:
  - `init(instance: ServiceInstance, address: @escaping @Sendable @MainActor () -> URL)`
  - `func run(_ command: String) async throws -> String`. It connects on first use with the S6a settings: `HostKeyValidator(ask: { _ in false })`, a 10 s connect timeout, and each run inside `LiveLoop.withTimeout(.seconds(8))`. It drops the client on any error, so the next run reconnects.
  - `func close() async`
  - `static func message(for error: any Error) -> String`. For `hostKeyRefused`, the message is "Open the Terminal once to trust this server's key"; authentication failures and the rest go through `SSHTransport.message(for:)`.
- `SSHTransport.command: String?` (default nil). When set, the shell is sent `command + "\n"` right after `events.ready()`.
- `TerminalLauncher(transport:fresh:)`, where `fresh` defaults to false. When it's true, the launcher always opens a new session (`sessions.open`) instead of `reopen`.
- `SSHScreens.commandTerminal(instance:command:) -> some View` gives a `TerminalLauncher(fresh: true)` with that command.
- Verification is the device test, since nothing here can be unit tested without a server.

### Task 3: Tools, Processes, System Updates and Power (SSHUI, SharedUI, machine screens)

**Files:**
- Create `Sources/SSHUI/ToolsScreen.swift`, `ProcessesScreen.swift` and `SystemUpdatesScreen.swift`.
- Modify `SharedUI/ServiceModule.swift` (the hook), `SharedUI/ServersScreen.swift` (the injection), `SSHModule.swift`, `BeszelUI/MachineScreen.swift`, the Portainer machine screen (`PortainerTiles.swift`) and `SSHMachineScreen`.

**Interfaces:**
- `public struct MachineAction: Identifiable { id: String; title: String; systemImage: String; confirmMessage: String; destination: AnyView }` (the dialog title is "<title>?"), all destructive.
- `ServiceModule.machineActions(for:instance:context:) -> [MachineAction]` (default `[]`).
- `@Entry var machineActions: [MachineAction]`, injected by ServersScreen next to `machineTiles`.
- `MachineActionsMenu` (SharedUI) is a `MoreMenu`, shown only when the list isn't empty. Each item opens a `confirmationDialog` (the button "Reboot" or "Shut Down", with `role: .destructive`), then pushes the destination through `navigationDestination(item:)`. The machine screens add it after their own toolbar item, so Beszel's toolbar reads Open, then More.
- SSH provides:
  - A **Tools** tile (`key: "tools"`, `order: .tools`, `wrench.and.screwdriver`, no badge).
  - Actions **Reboot** (`restart`) and **Shut Down** (`power`). Their messages are "Foyer opens a terminal on <name> to run `sudo systemctl reboot`. Type your password there." and the same for poweroff.
- **ToolsScreen:** an inline-titled `List` of NavigationLinks: Processes (`cpu`) and System Updates (`arrow.down.circle`).
- **ProcessesScreen:**
  - A `.searchable` list. Each row shows the command (one line), user and PID, with CPU and memory on the right (`monospacedDigit`).
  - The toolbar has a Sort `Picker` inside a `Menu` (`line.3.horizontal.decrease.circle`, per the UI guide): CPU or Memory, saved in `ssh.processes.sort`.
  - A `.task` loop runs every 3 s through one `SSHCommandClient`, closed when the task is cancelled. `withLiveCPU` uses the time between samples.
  - Long-pressing a row gives Kill (`xmark.circle`) and Force Kill (`bolt.circle`), both destructive and asking first. The result goes through FeedbackCenter: `.done` says "Killed <name>" and `.gone` says "Already ended". `.notPermitted` gives a dialog: "<name> belongs to <user>. Kill it with sudo in a terminal?", which pushes `commandTerminal` with `sudoKillCommand`.
  - It shows a loading state first. Errors use ContentUnavailableView "Couldn't Load Processes" with the message and Try Again.
- **SystemUpdatesScreen:**
  - It checks once on appear, and again on pull to refresh.
  - States:
    - "Up to date" (`checkmark.circle`).
    - "No Supported Package Manager", with the description "Foyer knows apt, dnf and pacman."
    - Otherwise, a list of the updates (name, then current → available).
  - A "Restart required" row at the top (`exclamationmark.triangle`) offers Reboot, using the same confirm-then-terminal path as Power.
  - **Upgrade All** (`arrow.down.circle`) is the toolbar's main action. It pushes `commandTerminal` with `upgradeCommand`.
  - For apt, a footer reads "From the server's last package list refresh; Upgrade All refreshes it first."
- The new icons go into `docs/ui/guidelines.md` §6 in the same commit.

### Task 4: Docs, review, test build
- Update the spec's "Decisions made while building", the roadmap and this plan's status, then copy them to `/mnt/project-files/foyer/`.
- Run `python3 scripts/ui_check.py` and fix any errors.
- Run one whole-branch review (opus) with the Review Focus above, and fix Critical and Important findings test-first. Deferred minors go in `deferred-issues.md`.
- Send the test build with a list of things to try: Tools on an SSH machine, Processes sorting and Kill, a kill of another user's process (the sudo terminal), System Updates on the person's server, Upgrade All, and Reboot from More.
