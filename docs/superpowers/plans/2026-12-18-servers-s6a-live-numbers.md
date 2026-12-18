# Servers S6a: live numbers over SSH — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** When a machine has an SSH host, its Servers card and its screen's header show CPU, RAM and temperature read over SSH every 3 seconds while the Servers tab is on screen.

**Architecture:** `SSHCore` parses one command's output (`/proc/stat`, `/proc/meminfo`, thermal zones) into a sample and turns two samples into a `LiveReading` (`Core`). `SSHUI` keeps one quiet SSH connection per host and yields readings through a new `ServiceModule.liveMetrics` hook. `SharedUI` keeps the latest readings in `LiveMetricsCenter.shared`, started and stopped by the Servers tab, and the card and header lay them over Beszel's numbers with `MachineSummary.applyingLive`.

**Tech Stack:** Swift 6.4, SwiftUI, Citadel `executeCommand`, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md` (S6, and "S5 test feedback": live CPU, RAM and temperature over SSH).

**Status:** planned 2026-12-18; the person chose a 3-second refresh ("3 is fine") and S6 in three parts (S6a live numbers; S6b Processes, Power, Updates; S6c Systemd, System Logs, Cron Jobs, Authorized Keys, tmux). Branch `feat/servers-s6` from main after S5's merge. **Built 2026-12-18**: RED→GREEN on CI, one opus review (2 Important fixed test-first: an 8 s limit per read, no retry after a refused login; minors deferred as #118–#122). Test build sent from run 50360265892; Approved by the person 2026-12-18 ("Looks great") and merged into main.

## Global Constraints
- Refresh every **3 seconds** (the person, 2026-12-18), only while the Servers tab is on screen and the app is active; the connection closes otherwise.
- No prompts from the background reader: an unknown or changed host key means no live numbers (Beszel's stay); the terminal is where a host key is accepted.
- Live values replace Beszel's CPU, RAM and temperature on the card and header; Beszel's charts, disks and uptime are unchanged. Machines without SSH keep Beszel's numbers.
- A failed read falls back to Beszel at once; each read has an 8 s limit; a dropped connection reconnects after 15 s, a refused login, missing key or untrusted host key waits for the next visit to the tab (ruling and review, 2026-12-18).
- All UI follows `docs/ui/guidelines.md`; `python3 scripts/ui_check.py` before the build.

## Review Focus
1. A server without `/sys/class/thermal` (VMs): no temperature, CPU and RAM still shown.
2. The first sample has no CPU (needs two); the card must not show 0%.
3. Leaving the Servers tab or backgrounding the app must close the SSH connection.
4. A host whose key isn't trusted yet must never prompt from the Servers tab.
5. A card joined to both Beszel and SSH must show SSH's numbers, not flicker between the two every 30 s.

### Task 1: Parsing and the reading (SSHCore, Core)
**Files:** Create `Sources/SSHCore/LiveStats.swift`, `Sources/Core/Machines/LiveReading.swift`; tests in `Tests/SSHCoreTests/SSHCoreTests.swift`, `Tests/CoreTests/LiveReadingTests.swift`.
**Interfaces (produces):**
- `public struct LiveReading: Hashable, Sendable { cpu: Double?; memory: Double?; temperature: Double? }` (Core)
- `MachineSummary.applyingLive(_ readings: [MachineID: LiveReading]) -> MachineSummary` (Core): the card's own id, else a joined `.ssh` machine's id; replaces cpu and memory when the reading has them, temperature when it has one.
- `LiveStats.command: String`, `LiveStats.parse(_ output: String) -> LiveSample?`, `LiveStats.reading(previous: LiveSample?, current: LiveSample) -> LiveReading` (SSHCore). CPU = 100 × (1 − Δ(idle+iowait) / Δtotal), nil without a previous sample or when Δtotal is 0. Memory = 100 × (1 − MemAvailable / MemTotal). Temperature = the highest thermal zone in °C (millidegrees / 1000), ignoring values outside 1…150 °C.
**Tests:** `LiveStatsTests.parsesAllThree`, `cpuNeedsTwoSamples`, `noThermalZonesMeansNoTemperature`, `ignoresBogusZones`; `LiveReadingTests.sshReadingReplacesBeszelNumbers`, `noReadingKeepsBeszel`, `temperatureKeptWhenSSHHasNone`.

### Task 2: The SSH reader and the hook (SSHUI, SharedUI)
**Files:** Create `Sources/SSHUI/SSHLiveMetrics.swift`, `Sources/SharedUI/LiveMetricsCenter.swift`; modify `ServiceModule.swift`, `SSHModule.swift`, `SSHTransport.swift` (shared connect), `ServersScreen.swift`, `MachineCard.swift`, `MachineTileGrid.swift` (`MachineHeader`).
- `ServiceModule.liveMetrics(for: ServiceInstance, address: @escaping @Sendable @MainActor () -> URL) -> AsyncStream<LiveReading>?` (default nil).
- `LiveMetricsCenter.shared` (`@MainActor @Observable`): `readings: [MachineID: LiveReading]`, `run(_ streams: [(MachineID, AsyncStream<LiveReading>)]) async` (clears on end).
- ServersScreen: `.task(id:)` over the SSH machines' ids, tab visibility and scene phase; MachineCard and MachineHeader apply `LiveMetricsCenter.shared.readings`.
- Verification is on a device (no unit test can open SSH): the person's test build.

### Task 3: Docs, review, test build
Spec decisions and roadmap; one opus review of the branch; fixes test-first; test build.
