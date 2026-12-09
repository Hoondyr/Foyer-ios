# Fallback URLs Implementation Plan (Parity Phase 1)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Each service can have a fallback URL, and the app picks whichever URL answers, without slowing every request.

**Architecture:**
- `ServiceInstance` gains an optional `fallbackURL`.
- A new `FailoverConnectionProvider` (a Core actor) replaces `StaticConnectionProvider` in the live app. It probes `/ping` through an injectable `URLProber` and remembers the winner.
- SharedUI watches network changes and foregrounding. It tells the provider and bumps a route revision, so open tabs reload when the URL in use changes.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, Network framework (`NWPathMonitor`), GitHub Actions CI.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md` (section 1 and "Calls made after the builder check")

## Global Constraints
- No third-party dependencies. Typed throws `throws(APIError)`. CI is the authority; RED commits are pushed and seen failing before GREEN.
- Probe: `GET <baseURL>/ping`, 2-second timeout, and only a 2xx status counts as an answer.
- The remembered choice is re-probed once when it is older than 30 seconds.
- Network change or foreground marks every choice stale but keeps it as the first URL to try.
- If neither URL answers, use the main URL.
- Without a fallback, nothing changes: no probe, the main URL every time.
- Saved instances without `fallbackURL` must still decode.
- No swipe actions.

## Review Focus
1. Leaving home with the app open, so it moves from Wi-Fi to cellular: the next poll (Activity runs every 5 seconds) must switch to the fallback, and the open tabs reload.
2. A captive portal or a router page answering at the LAN address: a non-2xx or redirect must not count.
3. Editing an instance's URLs while a choice is remembered: the old choice must not be reused for new URLs.
4. Several screens asking at once after a network change: one probe per URL, not one per screen.
5. A fallback that is set but blank or invalid in the editor: Save stays disabled while it is invalid, and an empty field means no fallback.

Tests: 2 in Task 1, 3 and 4 in Task 2, 1 in Task 3 (`routeChangeBumpsRevision`), 5 in Task 3 (`fallbackValidation`).

---

### Task 1: Instance field and the /ping prober

**Files:**
- Modify: `Packages/Modules/Sources/Core/Instances/ServiceInstance.swift`
- Create: `Packages/Modules/Sources/Core/Networking/URLProber.swift`
- Test: `Packages/Modules/Tests/CoreTests/InstanceStoreTests.swift` (decoding), `Packages/Modules/Tests/CoreTests/URLProberTests.swift`

**Interfaces:**
- Produces:
  - `ServiceInstance.fallbackURL: URL?`. The init gains `fallbackURL: URL? = nil` as its last parameter.
  - `public protocol URLProber: Sendable { func answers(_ baseURL: URL) async -> Bool }`
  - `public struct HTTPProber: URLProber { init(session: URLSession = .shared, timeout: TimeInterval = 2) }`

- [ ] **Step 1: Failing tests:**
  - `decodesInstanceSavedBeforeFallback`: JSON `{"id":…,"kindID":"sonarr","name":"S","baseURL":"http://a","isEnabled":true}` decodes with `fallbackURL == nil`.
  - `fallbackRoundTrips`.
  - `proberAcceptsSuccess`: stub `GET /sonarr/ping` → 200, `answers(URL("https://h/sonarr/"))` is true, and the request's `timeoutInterval == 2`.
  - `proberRejectsErrorAndRedirectPages`: 500 → false; 302 → false (use a stub reply with status 302 and no Location header).
  - `proberRejectsUnreachable`: no route (404 from the stub) → false.
- [ ] **Step 2: Push RED; CI fails on the missing members.**
- [ ] **Step 3: Implement.** The prober builds the path like `HTTPClient` does (`appendingPathComponent("ping")`), sends no API key, and treats any thrown error as false.
- [ ] **Step 4: Push GREEN.**

### Task 2: FailoverConnectionProvider

**Files:**
- Modify: `Packages/Modules/Sources/Core/Networking/ConnectionProvider.swift`
- Test: `Packages/Modules/Tests/CoreTests/FailoverConnectionProviderTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - `public actor FailoverConnectionProvider: ConnectionProvider`
  - `init(secrets: any SecretStore, prober: any URLProber, recheckAfter: Duration = .seconds(30), now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }, onRouteChange: @escaping @Sendable (UUID, URL) -> Void = { _, _ in })`
  - `func markStale()`: after a network change or foregrounding.
  - `func activeURL(for id: UUID) -> URL?`
  - `onRouteChange` fires when the chosen URL for an instance differs from the previous choice. It does not fire for the first choice.

- [ ] **Step 1: Failing tests** with a `FakeProber` actor (a set of answering URLs, a call log, and an optional delay) and a mutable test clock:
  - `noFallbackNeverProbes`
  - `mainAnswersUsesMain`
  - `mainSilentUsesFallback`
  - `neitherAnswersUsesMain`
  - `missingKeyThrows`
  - `remembersFor30Seconds`: the second call 10 s later makes no new probes.
  - `rechecksRememberedFirstAfter30Seconds`: with the fallback remembered, 31 s later only the fallback is probed when it still answers.
  - `staleRechecksEvenWithin30Seconds`: after `markStale()`, the next call probes again, starting with the remembered URL.
  - `changedURLsForgetOldChoice` (Review Focus 3): the same id with a new fallback URL does not reuse the old remembered URL.
  - `concurrentCallsShareOneProbe` (Review Focus 4): 5 parallel calls with a 50 ms prober delay → each URL probed at most once.
  - `routeChangeCallbackFiresOnSwitch`: main, then the main goes silent + `markStale()` → the callback gets `(id, fallbackURL)` once.
- [ ] **Step 2: Push RED.**
- [ ] **Step 3: Implement.** Keep a dictionary of `(main, fallback, chosen, checkedAt, stale)` per id, plus in-flight `Task<URL, Never>` per id. The API key is read as `StaticConnectionProvider` does (extract a shared helper).
- [ ] **Step 4: Push GREEN.**

### Task 3: Wiring, editor and Settings

**Files:**
- Modify: `Packages/Modules/Sources/SharedUI/AppEnvironment.swift` (live provider, `routeRevision`, `activeRoutes: [UUID: URL]`, `func routeChanged(_ id: UUID, to url: URL)`, `func networkMayHaveChanged()`)
- Create: `Packages/Modules/Sources/SharedUI/NetworkWatcher.swift` (`NWPathMonitor` wrapper that calls back on path changes after the first)
- Modify: `Packages/Modules/Sources/SharedUI/ServiceModule.swift` (`InstanceLoadKey` gains `route: Int`)
- Modify: `Packages/Modules/Sources/SharedUI/CalendarScreen.swift`, `Packages/Modules/Sources/SonarrUI/SonarrModule.swift`, `Packages/Modules/Sources/RadarrUI/RadarrModule.swift`, `Packages/Modules/Sources/SharedUI/ActivityScreen.swift` (pass the route revision)
- Modify: `Packages/Modules/Sources/SharedUI/InstanceEditor.swift`, `Packages/Modules/Sources/SharedUI/SettingsScreen.swift`, `App/RootView.swift` (scene phase)
- Test: `Packages/Modules/Tests/SharedUITests/AppEnvironmentRouteTests.swift`, `Packages/Modules/Tests/SharedUITests/InstanceEditorValidationTests.swift`

**Interfaces:**
- Consumes: Task 2.
- Produces:
  - `AppEnvironment.routeRevision: Int`, `activeRoutes`, `routeChanged(_:to:)`, `networkMayHaveChanged() async`. The last one calls `markStale()`, then resolves every enabled instance that has a fallback.
  - `InstanceLoadKey(instance:revision:route:)`.
  - `InstanceAddressValidation` (a pure struct used by the editor) with `static func fallback(_ text: String) -> Result` (`.none`, `.valid(URL)`, `.invalid`).

- [ ] **Step 1: Failing tests:**
  - `routeChangeBumpsRevision` (Review Focus 1): `routeChanged(id, to: url)` increments `routeRevision` and sets `activeRoutes[id] == url`.
  - `fallbackValidation` (Review Focus 5): `""` and `"  "` → `.none`; `"vpn.example.com"` → `.valid(https?…)` via `ServerURL.normalize`; `"http://"` → `.invalid`.
- [ ] **Step 2: Push RED.**
- [ ] **Step 3: Implement.**
  - Editor: a "Fallback Address (optional)" field with a footer ("Used when the address above doesn't answer, for example a VPN or reverse-proxy address."). Test Connection tests each address and shows one status line per address. Save sets or clears `fallbackURL`, and stays disabled while the fallback is invalid.
  - Settings: an instance with a fallback shows "Using fallback" in secondary text when `activeRoutes[id]` is its fallback URL.
  - Root: `.onChange(of: scenePhase)` to `.active` → `networkMayHaveChanged()`. `NetworkWatcher` → the same.
  - Load keys include `environment.routeRevision`.
- [ ] **Step 4: Push GREEN; the app builds; the IPA is built on main after merge.**

### Task 3b: Default addresses for new services (added by the person on 2026-12-09)

**Files:**
- Create: `Packages/Modules/Sources/Core/Instances/DefaultAddresses.swift`
- Modify: `Packages/Modules/Sources/SharedUI/SettingsScreen.swift` (a "Default Addresses" section: Main Address, Fallback Address, each with a footer example), `Packages/Modules/Sources/SharedUI/InstanceEditor.swift` (prefill on Add)
- Test: `Packages/Modules/Tests/CoreTests/DefaultAddressesTests.swift`

**Interfaces:**
- Produces:
  - `public struct DefaultAddresses: Codable, Equatable, Sendable { var main: String; var fallback: String }`, stored in UserDefaults under `"defaultAddresses.v1"` with `load(from:)` and `save(to:)`.
  - `public static func prefill(_ host: String, port: Int?) -> String`
- The rule: trim the host; empty → `""`; drop a trailing `/`. If the host has no explicit port and `port` is non-nil, append `:<port>`. A host with a path (`https://example.com/sonarr`) is used as is, with no port added.

- [ ] **Step 1: Failing tests:**
  - `prefillAddsDefaultPort`: `("http://192.168.1.5", 8989) → "http://192.168.1.5:8989"`
  - `prefillKeepsExplicitPort`: `("http://nas:9000/", 8989) → "http://nas:9000"`
  - `prefillLeavesPathsAlone`: `("https://example.com/sonarr", 8989)` stays the same
  - `prefillWithoutPort`: `("https://example.com", nil) → "https://example.com"`
  - `prefillEmpty`
  - `defaultsRoundTrip`
- [ ] **Step 2: Push RED.**
- [ ] **Step 3: Implement.** The Add editor starts with the main and fallback addresses prefilled from the defaults and the kind's `defaultPort`. Editing an existing instance never prefills.
- [ ] **Step 4: Push GREEN.**

### Task 4: Final review and merge
- [ ] Review package, an opus reviewer with this plan, the spec and the Review Focus.
- [ ] Fix Critical/Important findings with RED→GREEN, then merge `main` (push main only) and confirm the main build.
