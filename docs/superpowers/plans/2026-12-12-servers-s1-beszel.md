# Servers S1: Servers tab and Beszel — Implementation Plan

**Status:** plan written 2026-12-12; **done**: approved by the person 2026-12-13 ("Looks good go ahead") after the feedback fixes (disks on cards, no Details card, S.M.A.R.T. lines) and merged into main. Branch `feat/servers`.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A fifth tab, Servers, with a card per machine from Beszel (status, CPU, memory, disk, temperature, uptime), a machine screen with charts over four ranges, and detail screens for every per-device stat Beszel reports.

**Architecture:**
- `Core` learns two things every later Servers service needs: **sign-in kinds** (`ServiceKind.signIn`: API key, or email and password with an API key alternative) and **probe rules** (`ServiceKind.probe`: which path answers and what counts as an answer). `Endpoint` can carry extra headers, and `HTTPClient` leaves out `X-Api-Key` when the connection's key is empty.
- A neutral **machines hook** on `ServiceModule` (`machineSource`, `machineScreen`). `SharedUI` owns `ServersScreen` and the card; a tested `MachinesModel` in `Core` loads every source at once, each child returning its own server.
- New `BeszelCore` (Foundation only: models, PocketBase client with its sign-in session, tested view models and chart extraction) and `BeszelUI` (module, machine screen with Swift Charts, detail screens).

**Tech Stack:** Swift 6, SwiftUI, Swift Charts, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party code in S1.

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md` (plus `docs/modules/adding-a-service.md` and the navigation design).

## Global Constraints
- Swift 6, iOS 27, typed throws (`throws(APIError)` only). CI on GitHub Actions is the authority (no Mac, no local Swift).
- TDD: push failing tests to CI first, with stubs so the target compiles; read the failure in the job log; then the code. UI has no unit tests; the CI build checks it.
- No swipe actions. Plain names, no trailing "…" on buttons or menu items. Anything negative shows an X. Banners and haptics through `FeedbackCenter`; sheets get their own `.feedbackBanner()`. A cancelled request is not a failure.
- `Core` and `SharedUI` never import a service target.
- Saved servers keep decoding and keep working unchanged: every new field has a default, and arr and Bazarr probing behaves exactly as today.
- Beszel is read only in Foyer.
- The Beszel password never leaves the phone except in the sign-in request; it is never sent as a header.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. No session links.
- Record decisions in the spec and here. Deferred review findings go in `/mnt/project-files/foyer/deferred-issues.md`.
- When the person approves the S1 build, fast-forward main (the person, 2026-12-12: merge each approved Servers build).

## Server facts (Beszel v0.21.2, checked against its source at tag `v0.21.2`, 2026-12-12)
- Beszel is a PocketBase app. Records: `GET api/collections/<name>/records?page=1&perPage=500&filter=<f>&sort=<s>&fields=<f>` → `{"page","perPage","totalItems","totalPages","items":[…]}`. Filter dates are `'YYYY-MM-DD HH:MM:SS.sssZ'` in UTC.
- Sign-in: `POST api/collections/users/auth-with-password` with JSON `{"identity": email, "password": password}` → `{"token": "…", "record": {…}}`. A wrong password, an OAuth-only account and an account with a one-time-code step all answer 400 or 401. Requests send the token as `Authorization: <token>`. Tokens expire (default 7 days for users here; treat any 401 as expired).
- API keys (unreleased main only, `POST api/beszel/api-keys`) are static user tokens sent the same way, so "API key" mode is the same header with the pasted key and no sign-in.
- `GET api/health` (no sign-in) → 200 `{"code":200,"message":"API is healthy.","data":{}}`.
- `GET api/beszel/info` (signed in) → `{"key": "…", "v": "0.21.2"}`.
- `systems`: `id, name, status ("up"|"down"|"paused"|"pending"), host, port, info, updated`. `info` keys: `u` uptime seconds, `cpu`, `mp` memory %, `dp` disk %, `dt` dashboard temperature, `la` [1,5,15], `bb` bandwidth bytes/s, `efs` {name: %}, `sv` [services, failed], `pu` [updates, security], `v` agent version, `t` threads, `g` GPU %, `bat` [percent, state].
- `system_details`: `system, hostname, os, os_name, kernel, cpu, arch, cores, threads, memory`.
- `system_stats`: `system, type ("1m"|"10m"|"20m"|"120m"|"480m"), created, stats`. `stats` keys (all optional except cpu): `cpu, cpub [user,system,iowait,steal,idle,irq,softirq,nice], cpus [per core %], la, mem [total,used,buffcache,zfsarc] bytes, mp, m, mu, mb, mz, swap [total,used] bytes, s, su, d, du, dp, dio [read,write] bytes/s, dios [readTime%,writeTime%,util%,rAwait,wAwait,weighted%], diot [totalRead,totalWrite], b [sent,recv] bytes/s, ni {iface: [up,down,totalUp,totalDown]}, t {sensor: °C}, efs {name: {n, d, du, rb, wb, tr, tw, dios}}, g {id: {n, mu, mt, u, p, e{}, pp}}, f {fan: rpm}, bats {name: %}, z {pool: {n, d, du, rb, wb, h}}, wf {iface: dBm}`.
- `container_stats`: `system, type, created, stats: [{n, c, m, b [sent,recv]}]`. `containers`: `system, name, status, health (0 none,1 starting,2 healthy,3 unhealthy), cpu, memory, net, image, ports, updated`.
- `alerts`: `system, name, value, min, triggered`. `smart_devices`: `system, name, model, state, capacity, temp, hours, cycles, type`. `zfs_pools`: `system, name, health, size, alloc, free`.
- Web UI chart ranges: 1 hour → `1m`, 12 hours → `10m`, 24 hours → `20m`, 1 week → `120m` (30 days → `480m`, not used).
- Web routes: `/`, `/system/<id>`, `/containers`, `/smart`, `/settings/general`, `/settings/notifications`.
- The executor re-reads each collection and route in Beszel's source at `v0.21.2` (`git clone https://github.com/henrygd/beszel`, `git show v0.21.2:<path>`) before writing its client call, and corrects this section if anything differs. Fixtures are trimmed real shapes from that version, each with an odd record (a missing optional, an unknown status).

## Decisions taken in this plan (builder's calls)
- **Kind:** id `beszel`, name "Beszel", symbol `gauge.with.dots.needle.67percent`, default port 8090, `signIn: .emailPassword`, probe `api/health` expecting any 2xx JSON with `"code": 200`. Web links: Containers (`containers`), S.M.A.R.T. (`smart`), Notifications (`settings/notifications`), Settings (`settings/general`).
- **Server form for `.emailPassword`:** a segmented "Sign In With" picker, **Password** (Email and Password fields) or **API Key** (today's key field). The secret is saved as `LoginSecret.encoded()`. Editing shows the saved email; the password field is empty and keeps the saved password unless typed into (as the key field does today).
- **Sign-in failure message:** "Email or password rejected. Accounts that sign in with OAuth or a one-time code need a Beszel API key." (`APIError.server(status: 401, message:)`).
- **Machine identity:** `MachineID(server: instanceID, key: systemID)`, so two Beszel hubs watching the same machine show two cards (S2 adds matching across kinds, not across hubs).
- **Cards:** down machines first, then paused, pending, up; then by name, case-insensitive. Temperature is `info.dt` when present. A down machine shows "Last seen <relative>" from `updated` and no bars.
- **Refresh:** pull to refresh, plus every 30 seconds while `ServersScreen` is on screen (a `.task` loop that ends when the view goes away). A refresh keeps the cards on screen.
- **Machine screen charts:** CPU %, memory % (used of total), disk %, disk I/O (read and write), network (sent and received), temperatures (one line per sensor, top 6 by latest value), GPU use when any GPU. Range picker 1 hour / 12 hours / 24 hours / 1 week, remembered in `@AppStorage("beszel.chartRange")`, default 1 hour.
- **Detail screens** (spec "Details"): CPU, Memory, Disks (root plus each `efs` entry, plus S.M.A.R.T. devices and ZFS pools), Network (each `ni` interface, Wi-Fi), Temperatures, GPUs, Fans and Batteries, Containers. Each detail opens from its chart (tap) or a row in a "Details" section. A row appears only when the latest record reports it.
- **Bytes and speeds:** `ByteCountFormatter` (`.file` for sizes, `/s` suffix for speeds).

## Review Focus
1. **Saved arr and Bazarr servers after upgrade:** fallback probing still asks `<base>/ping` (Bazarr `<base>/api/system/ping`) and only accepts `{"status":"OK"}`; the API key header is still sent. Tests in Task 1 pin both.
2. **Beszel token expiry mid-use:** a 401 on a data call signs in once more and retries once; a second 401 surfaces "Email or password rejected…", never a loop. API-key mode does not retry.
3. **A Beszel hub down or the password changed:** the Servers tab shows the other sources' cards plus `ServerFailuresBanner` naming that hub; no blank screen.
4. **A machine missing optional stats** (no temperatures, no GPU, no extra disks, an old agent without `mem` bytes): cards and charts show what exists, rows for missing parts don't appear, and decoding never fails the whole list (fixture with an unknown `status` and missing keys).
5. **Leaving the tab or machine screen mid-load:** no failure banner, the 30-second loop stops, and changing range quickly shows only the last range's data.

---

### Task 1: Core sign-in kinds, probe rules and endpoint headers

**Files:**
- Create: `Sources/Core/Instances/SignIn.swift` (`SignIn`, `LoginSecret`)
- Create: `Sources/Core/Networking/ProbeRule.swift`
- Modify: `Sources/Core/Instances/ServiceKind.swift` (add `signIn: SignIn = .apiKey` and `probe: ProbeRule`; the existing `probePrefix:` init parameter stays and sets `probe = .arrPing(prefix: probePrefix)`; a new init parameter `probe: ProbeRule? = nil` wins when given)
- Modify: `Sources/Core/Networking/URLProber.swift` (`answers` and `check` take a `ProbeRule`; `HTTPProber` applies it)
- Modify: `Sources/Core/Networking/ConnectionProvider.swift` (`FailoverConnectionProvider` takes `probeRule: @Sendable (String) -> ProbeRule` instead of `probePrefix`; drop `PrefixedProber`)
- Modify: `Sources/Core/Networking/Endpoint.swift` (`public var headers: [String: String] = [:]`, settable on any endpoint)
- Modify: `Sources/Core/Networking/HTTPClient.swift` (send `X-Api-Key` only when `connection.apiKey` is not empty; then apply `endpoint.headers`)
- Modify: `Sources/SharedUI/AppEnvironment.swift` and wherever Test Connection calls `HTTPProber.check` (pass the kind's rule)
- Test: `Tests/CoreTests/ProbeRuleTests.swift`, `Tests/CoreTests/LoginSecretTests.swift`, existing `HTTPClientTests` and `FailoverConnectionProviderTests` (update the prefix tests to rules)

**Interfaces:**
- Produces:
  - `public enum SignIn: Sendable, Hashable { case apiKey, emailPassword }`
  - `public enum LoginSecret: Codable, Sendable, Hashable { case password(email: String, password: String); case token(String) }` with `func encoded() -> String` (JSON) and `static func decode(_ secret: String) -> LoginSecret` (valid JSON of this shape → that case; anything else → `.token(secret)`).
  - `public struct ProbeRule: Sendable, Hashable { public let path: String; public let expect: Expect; public enum Expect: Sendable, Hashable { case statusOK, healthCode200 } }` with `static func arrPing(prefix: String = "") -> ProbeRule` (path `prefix.isEmpty ? "ping" : prefix + "/ping"`, `.statusOK`).
  - `URLProber.answers(_ baseURL: URL, rule: ProbeRule, timeout: Duration) async -> Bool`; `HTTPProber.check(_:rule:timeout:) -> ProbeResult`.
  - `Endpoint.headers`.

- [ ] **Step 1: Write the failing tests**
  - `arrPingAcceptsStatusOK` / `arrPingRejectsOtherBody`: stub `<host>/ping` with `{"status":"OK"}` → true; with `<html>` → false.
  - `bazarrPrefixProbesUnderApiSystem`: `.arrPing(prefix: "api/system")` probes `<host>/api/system/ping`.
  - `healthRuleAcceptsPocketBaseHealth`: rule `ProbeRule(path: "api/health", expect: .healthCode200)`, stub `{"code":200,"message":"API is healthy.","data":{}}` → true; stub `{"status":"OK"}` → false.
  - `failoverUsesKindRule`: the existing prefix test, rewritten with `probeRule:`; returned `baseURL` stays the base URL.
  - `loginSecretRoundTrip`: `.password(email: "a@b.c", password: "p\"w")` encodes and decodes equal. `plainKeyDecodesAsToken`: `LoginSecret.decode("abc123") == .token("abc123")`.
  - `emptyKeySendsNoApiKeyHeader`: `Connection(baseURL:, apiKey: "")` → the stubbed request has no `X-Api-Key`. `endpointHeadersAreSent`: an endpoint with `headers: ["Authorization": "tok"]` → the request carries it. `apiKeyStillSent`: today's behaviour with a key.
- [ ] **Step 2:** Push; confirm on CI the new tests fail for the right reason (stubs compile).
- [ ] **Step 3:** Implement the types and wiring above. Every existing kind gets today's behaviour through the defaults (Sonarr, Radarr, Lidarr `.arrPing()`, Bazarr `.arrPing(prefix: "api/system")`).
- [ ] **Step 4:** Push; CI green, including every existing test.
- [ ] **Step 5:** Commit `feat(core): sign-in kinds, probe rules and endpoint headers`.

### Task 2: The machines hook and `MachinesModel`

**Files:**
- Create: `Sources/Core/Machines/Machine.swift` (`MachineID`, `MachineStatus`, `MachineSummary`, `MachineSource`)
- Create: `Sources/Core/Machines/MachinesModel.swift`
- Move: `ServerTag` and `ServerFailure` from `Sources/LibraryManagerCore/Served.swift` to `Sources/Core/Instances/ServerTag.swift`, and `ServerFailuresBanner` from `Sources/LibraryManagerUI` to `Sources/SharedUI` (no behaviour change; add `import Core` / `import SharedUI` where the compiler asks)
- Modify: `Sources/SharedUI/ServiceModule.swift` (two optional hooks, default `nil`)
- Modify: `Sources/SharedUI/AppEnvironment.swift` (`func machineSources() -> [(ServiceInstance, any MachineSource)]` over enabled instances)
- Test: `Tests/CoreTests/MachinesModelTests.swift`; add the suite to the Release-build `-only-testing` list in `.github/workflows/build.yml`

**Interfaces:**
- Produces:
  - `public struct MachineID: Hashable, Sendable { public let server: UUID; public let key: String }`
  - `public enum MachineStatus: String, Sendable, Hashable, LenientEnum { case up, down, paused, pending, unknown }` (sort rank: down 0, paused 1, pending 2, unknown 3, up 4)
  - `public struct MachineSummary: Identifiable, Hashable, Sendable { id: MachineID; name: String; host: String?; status: MachineStatus; cpu: Double?; memory: Double?; disk: Double?; temperature: Double?; uptime: TimeInterval?; lastSeen: Date?; kindID: String; serverName: String }`
  - `public protocol MachineSource: Sendable { func machines() async throws(APIError) -> [MachineSummary] }`
  - `@MainActor @Observable public final class MachinesModel { public private(set) var machines: Loadable<[MachineSummary]>; public private(set) var failures: [ServerFailure]; public init(sources: [(server: ServerTag, source: any MachineSource)]); public func load() async }` (`ServerTag` and `ServerFailure` as moved above)
  - `ServiceModule.machineSource(for: ServiceInstance, context: ServiceContext) -> (any MachineSource)?` and `@MainActor ServiceModule.machineScreen(for: MachineSummary, instance: ServiceInstance, context: ServiceContext) -> AnyView?`
- [ ] **Step 1: Write the failing tests** (fake sources: an actor that returns a list, throws, or holds until released)
  - `mergesAndSortsDownFirst`: two sources; result order down → paused → up, ties by name case-insensitively.
  - `failingSourceDoesNotHideOthers`: one throws `.unreachable` → machines from the other, `failures` names the failing server.
  - `answersCarryTheirServer`: sources answer in reverse order (the first held open); each machine's `serverName` matches its own source (the 12b Release-build lesson).
  - `cancelledLoadIsNotAFailure`: cancel during load → no failure recorded, previous machines kept.
  - `refreshKeepsCardsUntilAnswer`: second `load()` keeps `.loaded` value visible while running (`Loadable` refresh semantics).
- [ ] **Step 2:** Push; RED on CI.
- [ ] **Step 3:** Implement with a task group whose children return `(ServerTag, Result<[MachineSummary], APIError>)`.
- [ ] **Step 4:** Push; CI green in Debug and the Release step.
- [ ] **Step 5:** Commit `feat(core): machines hook and merged machine list`.

### Task 3: BeszelCore models and client

**Files:**
- Modify: `Package.swift` (`BeszelCore` depends on `Core`; `BeszelCoreTests` with `Fixtures`; `BeszelUI` in the Apple block depends on `BeszelCore`, `SharedUI`; products)
- Create: `Sources/BeszelCore/BeszelModels.swift`, `Sources/BeszelCore/BeszelClient.swift`, `Sources/BeszelCore/BeszelSession.swift`
- Test: `Tests/BeszelCoreTests/BeszelClientTests.swift`, fixtures `systems.json`, `system_stats_1m.json`, `system_details.json`, `container_stats.json`, `containers.json`, `alerts.json`, `smart_devices.json`, `zfs_pools.json`, `auth.json`, `info.json`

**Interfaces:**
- Produces:
  - `BeszelSystem` (`id, name, status: MachineStatus, host, port, info: SystemInfo, updated: Date?`), `SystemInfo`, `SystemDetails`, `StatsRecord` (`created: Date, stats: SystemStats`), `SystemStats` (every key in Server facts, optional, readable names: `cpu, cpuBreakdown, cpuCores, loadAverage, memoryBytes, memoryPercent, swapBytes, diskTotalGB, diskUsedGB, diskPercent, diskIO, diskIOStats, diskIOTotal, bandwidth, interfaces, temperatures, extraDisks, gpus, fans, batteries, zfsPools, wifi`), `ContainerStatsRecord`, `BeszelContainer`, `BeszelAlert`, `SmartDevice`, `ZfsPool`. All `Sendable`, `Hashable`; maps decode missing as empty.
  - `public enum ChartRange: String, CaseIterable, Sendable { case hour = "1m", halfDay = "10m", day = "20m", week = "120m" }` with `var span: TimeInterval` and `var title: String` ("1 Hour", "12 Hours", "24 Hours", "1 Week").
  - `public protocol BeszelServicing: Sendable` with `systems()`, `details(system:)`, `stats(system:range:now:)`, `containerStats(system:range:now:)`, `containers(system:)`, `alerts(system:)`, `smartDevices(system:)`, `zfsPools(system:)`, `version()`; all `async throws(APIError)`.
  - `public struct BeszelClient: BeszelServicing` — `init(http: HTTPClient, connection: Connection, session: BeszelSession)`. Requests go out with `Connection(baseURL: connection.baseURL, apiKey: "")` and `headers["Authorization"] = token`.
  - `public actor BeszelSession` — `func token(http:connection:) async throws(APIError) -> String` (`.token` → the key; `.password` → cached token or sign-in), `func invalidate()`. One shared instance per server id, held by the module.
- [ ] **Step 1: Write the failing tests** (`StubURLProtocol`, `uniqueHost()`)
  - `signsInWithPasswordThenSendsToken`: the auth body is `{"identity":"a@b.c","password":"pw"}`; the next request's `Authorization` is the fixture token; no `X-Api-Key` header anywhere.
  - `apiKeyModeSkipsSignIn`: secret `"key123"` → no auth request; `Authorization: key123`.
  - `expiredTokenSignsInOnceAndRetries`: first data call 401, second sign-in, retry 200 → success with two auth calls. `secondUnauthorizedStops`: 401 after re-sign-in → `.server(status: 401, message: "Email or password rejected. Accounts that sign in with OAuth or a one-time code need a Beszel API key.")`, exactly two auth calls.
  - `statsQueryForRange`: `stats(system: "abc", range: .day, now: fixedDate)` sends filter `system='abc' && type='20m' && created > '<now − 24 h, PocketBase format>'`, `sort=created`, `perPage=500`.
  - `decodesSystemsLeniently`: fixture with one system with `status: "rebooting"` (→ `.unknown`) and an `info` missing `dt` and `efs` → no throw.
  - `decodesFullStats`: the 1m fixture yields per-core, interfaces, extra disks with read/write, temperatures, GPU, fans, ZFS.
  - `versionFromInfo`: `version()` → `"0.21.2"`.
- [ ] **Step 2:** Push; RED on CI.
- [ ] **Step 3:** Implement. Date decoding: PocketBase sends `"2026-12-12 21:00:00.123Z"`; add a Beszel-only strategy in `BeszelCore`, don't touch `JSONDecoder.server`.
- [ ] **Step 4:** Push; green.
- [ ] **Step 5:** Commit `feat(beszel): client, sign-in session and models`.

### Task 4: BeszelCore view models and chart data

**Files:**
- Create: `Sources/BeszelCore/BeszelMachines.swift` (the `MachineSource`), `Sources/BeszelCore/MachineDetailModel.swift`, `Sources/BeszelCore/ChartSeries.swift`, `Sources/BeszelCore/DeviceDetails.swift`
- Test: `Tests/BeszelCoreTests/BeszelMachinesTests.swift`, `MachineDetailModelTests.swift`, `ChartSeriesTests.swift`, `DeviceDetailsTests.swift`, `FakeBeszel.swift`

**Interfaces:**
- Consumes: Task 2's `MachineSource`, `MachineSummary`; Task 3's client and models.
- Produces:
  - `public struct BeszelMachines: MachineSource` — `init(server: ServerTag, client: any BeszelServicing)`; maps `BeszelSystem` → `MachineSummary` (`cpu = info.cpu`, `memory = info.mp`, `disk = info.dp`, `temperature = info.dt`, `uptime = info.u`, `lastSeen = updated`, `key = system.id`, `kindID = "beszel"`).
  - `@MainActor @Observable public final class MachineDetailModel` — `init(systemID: String, client: any BeszelServicing, now: @escaping @Sendable () -> Date = Date.init)`; `var range: ChartRange`; `private(set) var details: Loadable<SystemDetails>`, `stats: Loadable<[StatsRecord]>`, `containers: Loadable<[ContainerStatsRecord]>`, `alerts`, `smart`, `zfs`; `func load() async` (all at once), `func setRange(_:) async` (reloads stats and container stats only).
  - `public struct ChartPoint: Hashable, Sendable { date: Date; series: String; value: Double }` and `public enum ChartSeries { static func cpu(_:) , memoryPercent(_:), diskPercent(_:), diskIO(_:), network(_:), temperatures(_:, limit: Int = 6), gpu(_:), cores(_:), interface(_:, name:), extraDisk(_:, name:), sensor(_:, name:) -> [ChartPoint] }`. Memory % uses `mem[1]/mem[0]` when `mem` is present, else `mp`. Bandwidth is bytes/s from `b`.
  - `public struct DeviceDetails: Sendable { cpu, memory, disks: [DiskRow], interfaces: [InterfaceRow], sensors: [SensorRow], gpus: [GPURow], fans: [FanRow], batteries: [BatteryRow], zfs: [ZfsRow], smart: [SmartRow], containers: [ContainerRow] }` with `static func from(latest: StatsRecord?, details:, smart:, zfs:, containers:) -> DeviceDetails`. Empty arrays when not reported.
- [ ] **Step 1: Write the failing tests**
  - `mapsSystemToSummary` (values above), `downSystemKeepsLastSeen`.
  - `rangeChangeDropsStaleAnswer`: set `.day` then `.week` while `.day` is held open; release `.day` last → `stats` holds the week records only.
  - `cancelledLoadKeepsState`, `failedStatsKeepsDetails` (stats throw → details still loaded, stats `.failed`).
  - `memoryPercentPrefersBytes`: `mem [100, 25, …]` and `mp 90` → 25. `temperaturesTopSixByLatest`: 8 sensors → the 6 hottest by the last record. `missingKeysGiveEmptySeries`.
  - `deviceDetailsListsEachDiskAndInterface`: from the 1m fixture: root disk plus each `efs` name with read and write; each `ni` interface; sensors sorted by name. `deviceDetailsEmptyWhenNotReported`: a record with only `cpu` → all arrays empty, no crash.
- [ ] **Step 2:** Push; RED on CI.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Push; green.
- [ ] **Step 5:** Commit `feat(beszel): machine detail model, chart series and device details`.

### Task 5: Server form sign-in and the Servers tab (SharedUI)

**Files:**
- Modify: `Sources/SharedUI/InstanceEditor.swift` (for `kind.signIn == .emailPassword`: "Sign In With" Password | API Key, Email, Password; saves `LoginSecret.encoded()`; Test Connection passes the encoded secret as `apiKey`)
- Create: `Sources/SharedUI/ServersScreen.swift`, `Sources/SharedUI/MachineCard.swift`
- Modify: `App/RootView.swift` (Servers tab, `systemImage: "server.rack"`, value `"servers"`, between Activity and Settings; reselect pops to the list like Library)
- UI only: no unit tests; the CI build checks it.

**Interfaces:**
- Consumes: `MachinesModel`, `AppEnvironment.machineSources()`, `ServiceModule.machineScreen`.
- [ ] **Step 1:** Editor: picker and fields; existing kinds unchanged (`signIn == .apiKey`).
- [ ] **Step 2:** `ServersScreen`: `NavigationStack`, a `ScrollView` of `MachineCard`s, `.refreshable`, `.task { loop: load, sleep 30 s, until cancelled }`, `ServerFailuresBanner`, empty state "No Servers" / "Add Beszel, Portainer or an SSH host in Settings.", navigation to `machineScreen`. Rebuild the model when the set of enabled machine sources changes.
- [ ] **Step 3:** `MachineCard` per the spec sketch: status dot (up green, down red, paused grey, pending orange, unknown grey), name, uptime ("up 12 days") or "Last seen 14 min ago", CPU/Mem/Disk bars with percentages (bar tint: green under 65 %, orange under 85 %, red above), temperature when present. Long-press: Open in Beszel (`system/<id>` on the active URL).
- [ ] **Step 4:** Push; CI build green.
- [ ] **Step 5:** Commit `feat(servers): Servers tab, machine cards and email sign-in in the server form`.

### Task 6: BeszelUI, charts and detail screens, registration

**Files:**
- Create: `Sources/BeszelUI/BeszelModule.swift` (kind per "Decisions", `machineSource`, `machineScreen`, `testConnection` → "Beszel <version>", one `BeszelSession` per server id), `Sources/BeszelUI/MachineScreen.swift`, `Sources/BeszelUI/MetricChart.swift`, `Sources/BeszelUI/DetailScreens.swift`
- Modify: `App/FoyerApp.swift` (add `BeszelModule()`), `project.yml` (`BeszelUI` product)
- UI only: no unit tests.

**Interfaces:**
- Consumes: Task 4's `MachineDetailModel`, `ChartSeries`, `DeviceDetails`, `ChartRange`.
- [ ] **Step 1:** `MachineScreen`: header (status, uptime, OS and kernel, CPU model, cores and threads), range picker (segmented, remembered), the charts listed in "Decisions" (Swift Charts `LineMark`/`AreaMark`, `LoadableView` each), a Details section with a row per non-empty `DeviceDetails` group, Containers (Beszel's list), Alerts (read only: name, threshold, triggered state with an X when triggered), Open in Beszel in the toolbar menu. Pull to refresh.
- [ ] **Step 2:** Detail screens: CPU (per-core bars, breakdown, load average, cores chart), Memory, Disks (each disk: size, used bar, read and write speed, totals, utilisation and waits; tap for its charts; S.M.A.R.T. rows with state, temperature, hours; ZFS pools with health), Network (each interface: speeds, totals, tap for its chart; Wi-Fi dBm), Temperatures (each sensor and its chart), GPUs, Fans and Batteries, Containers (CPU, memory, network per container). A row only when reported.
- [ ] **Step 3:** Register the module; push; CI build green, IPA produced.
- [ ] **Step 4:** Commit `feat(beszel): machine screen, charts and detail screens`.

### Task 7: Docs, review and test build

**Files:**
- Modify: `docs/modules/adding-a-service.md` (sign-in kinds and `LoginSecret`; probe rules replace "probe prefix"; the machines hook under "What a service shows"; the Servers tab is no longer "later")
- Modify: spec "Decisions made while building" (S1 calls above, anything changed in testing), this plan's status, roadmap entry; copy spec, roadmap and plan to `/mnt/project-files/foyer/`.
- [ ] **Step 1:** Update the docs.
- [ ] **Step 2:** Whole-branch review (superpowers:requesting-code-review); fix findings or record them in `deferred-issues.md`.
- [ ] **Step 3:** Push; CI green; send the person the run's IPA link and what to try (add Beszel with email and password, cards, a machine's charts and each detail screen, a wrong password, airplane mode).
- [ ] **Step 4:** After the person approves: fast-forward main to `feat/servers`, mark S1 done in the spec and roadmap.
