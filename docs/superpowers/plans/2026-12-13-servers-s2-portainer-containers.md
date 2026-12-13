# Servers S2: Portainer containers — Implementation Plan

**Status:** **done**, merged into main 2026-12-13 after two rounds of the person's feedback ("looks great, go ahead"). Branch `feat/servers` (S1 merged into main 2026-12-13).

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Portainer joins the Servers tab: each Docker environment joins its Beszel machine's card (or gets its own) with a Docker line, and a Containers screen lists, inspects and controls containers (Start, Stop, Restart, Kill, Pause or Resume, Recreate, Rename, Remove), with live stats and logs.

**Architecture:**
- New `PortainerCore` (Foundation only: models, client, log decoding, stats maths, tested view models) and `PortainerUI` (module, containers list, container screen, logs).
- `Core` learns to **merge machines**: a Portainer environment joins a Beszel machine by hand link, then name, then URL host, then Docker host name. `MachineSummary` gains `docker`, `dockerName`, `role` and `joined`. Merging is a pure, tested function the Servers tab runs on the loaded list with the person's hand links.
- `SharedUI` gets two neutral hooks: `machineSection` (a module adds a section to another module's machine screen, read through an environment value) and `machineShortcuts` (long-press entries such as **Containers**).

**Tech Stack:** Swift 6, SwiftUI (iOS 27), Swift Testing, `URLSession` through `HTTPClient`. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md` (Portainer → Containers; Machines: what a card is; The Servers tab). Its "Decisions made while building" wins over older text.

## Global Constraints
- No third-party Swift dependencies (the SSH library and SwiftTerm come in S5).
- No swipe actions. Plain button names with no trailing "…". Anything negative shows an X. Use `FeedbackCenter` for action feedback.
- Destructive actions ask first (Remove, Kill).
- Signs in with a Portainer access token sent as `X-API-Key` (HTTPClient's `X-Api-Key`; header names are case-insensitive).
- Scope: Docker standalone environments (types 1 and 2: Docker API and agent). Swarm, Kubernetes and Edge stay in the web UI.
- TDD: each task's tests fail on CI first (shared RED run allowed, as in S1), then pass.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Server facts (Portainer CE, checked against `portainer/portainer` develop, 2026-12-13)
- Reachability: `GET api/system/status` (public) → `{"Version":"2.x.y","InstanceID":"…"}`.
- Environments: `GET api/endpoints?types=1&types=2` → `[{Id, Name, Type, URL, Status (1 up, 2 down), Snapshots:[{DockerVersion, RunningContainerCount, StoppedContainerCount, HealthyContainerCount, UnhealthyContainerCount, …}]}]`. The list omits the raw snapshot, so the Docker host name comes from `GET api/endpoints/{id}/docker/info` → `{Name, …}`.
- Docker API through Portainer: `api/endpoints/{id}/docker/<docker path>`:
  - `containers/json?all=1` → `[{Id, Names:["/x"], Image, State, Status, Created, Labels, Ports:[{PrivatePort, PublicPort, Type, IP}]}]`. Stack: label `com.docker.compose.project`.
  - `containers/{cid}/json` (inspect), `containers/{cid}/start|stop|restart|kill|pause|unpause` (POST, 204), `containers/{cid}/rename?name=` (POST), `DELETE containers/{cid}?v=<0|1>&force=1`.
  - `containers/{cid}/logs?stdout=1&stderr=1&tail=<n|all>&timestamps=1[&since=<unix.nanos>]`: without a TTY the body is multiplexed (8-byte frames: stream byte, three zero bytes, 4-byte big-endian length); with a TTY it is raw text.
  - `containers/{cid}/stats?stream=false` → `cpu_stats`, `precpu_stats`, `memory_stats {usage, limit, stats{inactive_file|cache}}`, `networks {eth0:{rx_bytes,tx_bytes}}`.
- Recreate (Portainer's own route): `POST api/docker/{envId}/containers/{cid}/recreate` body `{"PullImage": bool}` → the new container (`Id`).

## Decisions taken in this plan (builder's calls)
- **Docker line counts come from the live container list** (one `containers/json?all=1` per up environment on each refresh), not Portainer's snapshot, which can be minutes old after an action.
- **Unhealthy or failed** = `Status` contains "(unhealthy)", or `State` is "exited" with a non-zero code in `Status` ("Exited (1) …"). The Docker line is red when either count is above zero.
- **Merge rule** (Core, pure): a hand link wins (including "none"); otherwise a Docker machine joins the first metrics machine whose name equals its name (case-insensitive), then whose host equals its URL host, then whose name or host equals its Docker host name. Each metrics machine takes at most one Docker machine; the rest get their own cards. Hand links are saved on the phone (`@AppStorage`, keyed by the Beszel machine).
- **Follow logs by polling**: every 2 seconds ask for lines `since` the last timestamp (always fetched with timestamps, hidden when the switch is off) and drop lines at or before it. No streaming connection.
- **Live stats** on the container screen refresh every 5 seconds while it's open; network use is the change since the last reading.
- **Default port 9443** (Portainer's HTTPS port). The person uses it with Portainer's own self-signed certificate (2026-12-13), so this build adds **trusting a certificate** (Task 0).
- **Open in Portainer** links are `#!/{env}/docker/containers/{id}` style; the builder appends fragment links as text, since `appending(path:)` would escape `#`.

## Review Focus
0. **A pinned certificate that changes** (Portainer regenerated it): refused, and the form shows the change in red; never silently trusted.
1. **A stopped Portainer or one environment down:** Beszel cards still show; the banner names Portainer; a down environment's own card shows as down with no Docker line, never a blank tab.
2. **Two environments that both match one Beszel machine** (for example "local" plus an agent with the same host): one joins, the other keeps its own card; nothing disappears.
3. **Logs from a container with a TTY vs without:** both read as text; a frame split across reads or a non-UTF-8 byte never drops the rest of the log.
4. **An action on a container that changed meanwhile** (removed or recreated elsewhere, so 404): the list reloads and the error shows with an X, not a stale row that can't be acted on.
5. **Leaving the container screen or logs:** the 5-second stats and 2-second follow loops stop.

---

### Task 0: Trust a self-signed certificate (the person, 2026-12-13)

**Files:**
- Create: `Sources/Core/Networking/CertificateTrust.swift` (`CertificatePins`, `TrustDecision`, `CertificateFingerprint`, `CertificateTrustStore`), `Sources/Core/Networking/PinningSession.swift` (`URLSession.foyer` with a delegate, Apple only)
- Modify: `APIError` (`.untrustedCertificate(host:)`), `HTTPClient.map` (certificate URL errors), `HTTPClient` and `HTTPProber` default to `URLSession.foyer`, `InstanceEditor` (Certificate section)
- Test: `Tests/CoreTests/CertificateTrustTests.swift`

**Interfaces:**
- `TrustDecision.decide(systemTrusts:fingerprint:pinned:) -> .useDefault | .trust`: a pin only adds trust for the identical certificate.
- `CertificatePins.hostKey(for: URL) -> "host:port"` (scheme default port when none).
- The delegate records the fingerprint an untrusted server showed (`CertificateTrustStore.noteSeen`), so the form can show it after a failed test.

- [ ] Tests: `formatsFingerprint`, `realCertificateUsesTheSystemCheck`, `pinnedCertificateIsTrusted`, `changedOrUnpinnedCertificateIsNotTrusted`, `hostKeysIncludeThePort`, `pinsArePerHostAndSurviveBeingSaved`, `storeKeepsPinsInDefaults`, `untrustedCertificateErrorNamesTheHost`.
- [ ] Stubs, shared RED run with Tasks 1–2; implement; green; commit.

### Task 1: Probe rule and machine merging in Core

**Files:**
- Modify: `Sources/Core/Networking/ProbeRule.swift` (new `Expect.version`), `Sources/Core/Networking/URLProber.swift` (`accepts`)
- Modify: `Sources/Core/Machines/Machine.swift`
- Create: `Sources/Core/Machines/MachineMerge.swift`
- Test: `Tests/CoreTests/ProbeRuleTests.swift`, `Tests/CoreTests/MachineMergeTests.swift`

**Interfaces:**
- Produces: `ProbeRule.Expect.version` (accepts JSON with a non-empty string `Version`).
- Produces: `MachineSummary` gains `role: MachineRole` (`.metrics` default, `.docker`), `docker: DockerSummary?`, `dockerName: String?`, `joined: [MachineSummary]` (machines merged into this card), all with init defaults.
- Produces: `public struct DockerSummary: Hashable, Sendable { running, stopped, unhealthy, failed: Int; var isTroubled: Bool }`.
- Produces: `public struct MachineLinks: RawRepresentable (String JSON), Hashable, Sendable` with `link(_ docker: MachineID?, to metrics: MachineID)` (nil = "none") and `linked(for metrics: MachineID) -> Link` where `enum Link { case automatic, none, docker(MachineID) }`.
- Produces: `public enum MachineMerge { static func merge(_ machines: [MachineSummary], links: MachineLinks) -> [MachineSummary] }` returning `MachinesModel.sorted` order. A joined metrics card takes the Docker machine's `docker` and lists it in `joined`.

- [ ] **Step 1: Write the failing tests**
  - `ProbeRuleTests.versionAcceptsPortainerStatus`: `{"Version":"2.27.0","InstanceID":"x"}` → true; `{"Version":""}` and `{"status":"OK"}` → false.
  - `MachineMergeTests`:
    - `joinsByName`: Beszel "nas" + docker "NAS" → one card "nas", `docker` copied, `joined.map(\.id) == [docker id]`.
    - `joinsByHostThenDockerName`: docker "local" with host "10.0.0.2" joins Beszel host "10.0.0.2"; docker "local" with no host and `dockerName` "mediaserver" joins Beszel "mediaserver".
    - `nameBeatsHost`: docker matching one machine by name and another by host joins the name match.
    - `oneDockerPerMachine`: two docker machines matching "nas" → first (by name order) joins, the other stays its own card.
    - `handLinkWins`: link docker B to "pi" although A's name matches "pi" → "pi" joins B, A stays alone.
    - `handLinkNoneKeepsApart`: `link(nil, to: nas)` → "nas" has no docker; docker "nas" has its own card.
    - `linkToMissingDockerFallsBackToNone`: linked id not loaded → no docker, no crash.
    - `linksSurviveBeingSaved`: rawValue round trip.
    - `dockerOnlyMachineKeepsItsCard`: no Beszel at all → docker card unchanged.
- [ ] **Step 2:** Stub `merge` (returns input) and `accepts(.version)` (false); push with Task 2's tests for one RED run. Expected: these tests fail for behaviour, the rest pass.
- [ ] **Step 3:** Implement. **Step 4:** CI green. **Step 5:** Commit.

### Task 2: PortainerCore client, models, logs and stats

**Files:**
- Create: `Sources/PortainerCore/PortainerModels.swift`, `PortainerClient.swift`, `DockerLogs.swift`, `ContainerStats.swift`, `PortainerMachines.swift`
- Modify: `Package.swift` (PortainerCore, PortainerCoreTests with Fixtures, PortainerUI)
- Test: `Tests/PortainerCoreTests/PortainerClientTests.swift`, `DockerLogsTests.swift`, `PortainerMachinesTests.swift`; fixtures `endpoints.json`, `containers.json`, `inspect.json`, `info.json`, `stats.json`, `status.json`, `recreate.json`

**Interfaces:**
- Produces: `PortainerEnvironment {id: Int, name, type, url: String?, status: MachineStatus}`; `DockerContainer {id, name (no leading /), image, state: ContainerState (LenientEnum: running, exited, paused, restarting, created, dead, removing, unknown), status, created: Date, stack: String?, ports: [PortMapping], health: ContainerHealth? (healthy, unhealthy, starting), exitCode: Int?}`; `ContainerDetails` (inspect: restart policy, started/finished, env as `[(name, value)]` kept in order, labels sorted, mounts, networks with IPs, ports, image, command).
- Produces: `protocol PortainerServicing: Sendable` with `environments()`, `dockerInfoName(env:)`, `containers(env:)`, `inspect(env:id:)`, `perform(_ action: ContainerAction, env:id:)` where `enum ContainerAction { start, stop, restart, kill, pause, resume }`, `recreate(env:id:pullImage:) -> String`, `rename(env:id:to:)`, `remove(env:id:volumes:)`, `logs(env:id:tail: LogTail, since: String?) -> [LogLine]`, `stats(env:id:) -> StatsSample`, `version()`.
- Produces: `enum DockerLogs { static func lines(from: Data) -> [LogLine] }` — demultiplexes framed bodies, passes raw ones through, splits on newlines, decodes UTF-8 lossily, splits the leading timestamp into `LogLine.time` (String, as sent) and `LogLine.text`, with `stream: .stdout/.stderr`.
- Produces: `StatsSample {cpuPercent: Double?, memoryUsed, memoryLimit: Double?, networkRx, networkTx: Double (totals), read: Date}` and `static func rates(from: StatsSample, to: StatsSample) -> (rx: Double, tx: Double)` per second.
- Produces: `PortainerMachines: MachineSource` — one `MachineSummary` per Docker environment: `role .docker`, `kindID "portainer"`, key = env id as string, host from URL, status from env, `docker` counts and `dockerName` from live calls (down environments: no calls, no counts).

- [ ] **Step 1: Write the failing tests**
  - Client: `sendsApiKeyHeader`, `listsOnlyDockerEnvironments` (query has `types=1&types=2`), `containersAllWithStackAndPorts`, `actionsPostToDockerPaths` (one test per action path, incl. `unpause` for resume), `recreateSendsPullImage` (body `{"PullImage":true}`, path `api/docker/3/containers/abc/recreate`), `renameAndRemoveQueries` (`name=new`, `v=1&force=1`), `logsQuery` (tail, timestamps, since), `inspectDecodesEnvInOrder`.
  - DockerLogs: `demultiplexesStdoutAndStderr`, `rawTTYBodyIsText`, `splitsTimestamp`, `invalidUTF8KeepsLaterLines`, `truncatedFrameKeepsWhatArrived`.
  - Stats: `cpuPercentFromDeltas` (Docker's formula: cpu delta / system delta × online CPUs × 100), `memoryExcludesInactiveFile` (cgroup v2) and `…Cache` (v1), `networkRatesPerSecond`.
  - Machines: `environmentsBecomeDockerMachines` (counts: running, stopped, unhealthy from "(unhealthy)", failed from "Exited (1)"; "Exited (0)" is not failed), `downEnvironmentHasNoCounts`, `oneEnvironmentFailingStillListsOthers` (its card shows without counts).
- [ ] **Step 2:** Stubs; shared RED run with Task 1. **Step 3:** Implement. **Step 4:** green. **Step 5:** Commit.

### Task 3: Container list, actions and logs view models

**Files:**
- Create: `Sources/PortainerCore/ContainersModel.swift`, `ContainerModel.swift`, `LogsModel.swift`
- Test: `Tests/PortainerCoreTests/ContainersModelTests.swift`, `ContainerModelTests.swift`, `LogsModelTests.swift`, `FakePortainer.swift`

**Interfaces:**
- Produces: `@MainActor @Observable ContainersModel(env:client:)`: `containers: Loadable<[DockerContainer]>`, `filter: ContainerFilter (.all, .running, .stopped)`, `search: String`, `groups: [ContainerGroup]` (stack name or nil for "Other", stacks sorted, "Other" last, containers by name), `load()`, `perform(_:on:) async throws(APIError)`, `recreate(_:pullImage:)`, `rename(_:to:)`, `remove(_:volumes:)` — every action reloads the list afterwards, even when it failed.
- Produces: `@MainActor @Observable ContainerModel(env:id:client:)`: `details: Loadable<ContainerDetails>`, `stats: StatsSample?`, `rates`, `refreshStats()`, and after Recreate, `id` follows the new container.
- Produces: `@MainActor @Observable LogsModel(env:id:client:)`: `lines`, `tail: LogTail (.last(100), .last(500), .last(1000), .all)`, `showTimestamps`, `search` (`visibleLines` filters case-insensitively), `load()`, `poll()` appends only lines newer than the last time, `shareText`.

- [ ] **Step 1: Write the failing tests**: `groupsByStackOtherLast`, `filterRunningAndStopped`, `searchMatchesNameImageAndStack`, `actionReloadsEvenWhenItFails`, `recreateFollowsNewId`, `pollAppendsOnlyNewerLines`, `changingTailReloads`, `searchFiltersVisibleLines`, `shareTextHonoursTimestampSwitch`.
- [ ] **Step 2:** Stubs, RED with Tasks 1–2 if not yet run; otherwise its own RED run. **Steps 3–5** as above.

### Task 4: Portainer module and screens

**Files:**
- Create: `Sources/PortainerUI/PortainerModule.swift`, `ContainersScreen.swift`, `ContainerScreen.swift`, `LogsScreen.swift`, `ContainerActionsMenu.swift`, `DockerSection.swift`
- Modify: `App/FoyerApp.swift` (add `PortainerModule()`), `project.yml` (PortainerUI)

**Interfaces:**
- Consumes: Task 2–3 types; hooks from Task 5.
- Kind: id "portainer", display "Portainer", symbol "shippingbox", default port 9443, `signIn: .apiKey`, probe `ProbeRule(path: "api/system/status", expect: .version)`, `machineLink: "#!/{id}/docker/containers"`. Web links: Stacks, Images, Volumes, Networks, Settings.
- Screens (spec "Containers"): list grouped by stack with Running/Stopped/All filter and search; state dot and health; long-press actions menu; container screen with status and health, image, created and started, restart policy, ports (tap opens `http://<machine host>:<public port>` in Safari), environment variables, labels, mounts, networks and IPs, live CPU, memory and network; **Logs** screen (tail picker 100/500/1000/All, Follow and Timestamps switches, search, Share); **Recreate** sheet with a "Pull latest image" switch; **Rename** alert; **Remove** confirmation with a "Remove volumes" switch; **Kill** asks first. Every action goes through `FeedbackCenter.run`.
- `DockerSection`: the machine screen's Docker card with a Containers row (count, red when troubled). Images, Volumes, Networks and Stacks rows come in S3–S4.

- [ ] **Step 1:** Build the screens (compile-checked by CI; behaviour lives in Task 3's tested models).
- [ ] **Step 2:** CI green. **Step 3:** Commit.

### Task 5: Servers tab: merged cards, Docker line, shortcuts, hand links

**Files:**
- Modify: `Sources/SharedUI/ServiceModule.swift` (hooks), `ServersScreen.swift`, `MachineCard.swift`
- Modify: `Sources/BeszelUI/MachineScreen.swift` (shows `machineSections` after the charts)

**Interfaces:**
- Produces: `ServiceModule.machineSection(for: MachineSummary, instance:, context:) -> AnyView?` (`@MainActor`, default nil) and `machineShortcuts(for:instance:context:) -> [MachineShortcut]` (`MachineShortcut {title, systemImage, destination: AnyView}`, default []).
- Produces: `EnvironmentValues.machineSections: [AnyView]`, set by `ServersScreen` around a machine screen from the `joined` machines' modules.
- Card: Docker line "🐳 N running · M stopped" (system image `shippingbox`), red with an X symbol when troubled. Long-press: each joined or own machine's shortcuts (**Containers**), Open in Beszel, **Open in Portainer**, **Link Portainer Environment** (a menu of every Docker machine plus **None** and **Automatic**), Disks on Card.
- A Portainer-only card opens Portainer's machine screen: header (environment, Docker version, status) plus `DockerSection`.

- [ ] **Step 1:** Build. **Step 2:** CI green. **Step 3:** Commit.

### Task 6: Docs, review and test build
- [ ] Update `docs/modules/adding-a-service.md` (machine roles, merging, `machineSection`, `machineShortcuts`), the spec's "Decisions made while building" (S2 calls), this plan's status, the roadmap; copy them to `/mnt/project-files/foyer/`.
- [ ] Whole-branch review (superpowers:requesting-code-review) with this Review Focus; fix Critical and Important test-first; minors to `deferred-issues.md`.
- [ ] Send the test build: add Portainer with an access token; Docker line on the nas card; Containers list, filter and search; each action incl. Recreate with pull; Rename; Remove; logs with follow; a stopped Portainer. Ask how they reach Portainer (HTTPS with a real certificate, or plain HTTP on 9000).
- [x] After approval: fast-forward main, mark S2 done.

## Feedback rounds
- Round 1 (2026-12-13): container rows push once, log lines not red, no duplicate Containers row.
- Round 2 (2026-12-13): Health row gap and short separator fixed; Logs remember Lines, Follow and Timestamps; Timestamps on by default (tests `timestampsAreOnByDefault`, `logOptionsAreRememberedForNextTime`). The person's Updates request goes to S4.
