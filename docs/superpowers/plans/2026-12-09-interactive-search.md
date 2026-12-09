# Interactive Search and Action Feedback Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the person pick a release by hand: open interactive search from an episode, a season or a movie, then filter, sort and grab. Every search, grab and monitor action gives clear feedback through a banner and haptics.

**Architecture:** Everything Sonarr and Radarr share goes in `LibraryManagerCore`: release decoding, the release list (filter, sort, bitrate estimate) and command tracking. A shared screen in `LibraryManagerUI` takes a `ReleaseSearching` value, so each service only supplies its search and grab calls. A `FeedbackCenter` in `SharedUI` drives the banner and haptics app-wide.

**Tech Stack:** Swift 6, SwiftUI (iOS 27), Swift Testing, XcodeGen, GitHub Actions `xcode-27`. No third-party packages.

**Spec:** `docs/superpowers/specs/2026-12-09-interactive-search-design.md`

## Global Constraints

- No third-party Swift dependencies. CI on GitHub Actions is the authority for builds and tests.
- Swift 6 language mode with strict concurrency. Network calls use typed throws `throws(APIError)`.
- Release search calls get a 120-second timeout. Every other call keeps the 15-second default.
- Command polling runs every 2 s and gives up after 5 minutes. The banner fades 3 s after the result.
- Bitrate is an estimate: `size × 8 / (runtime minutes × 60 × episodes)`, labeled "≈ X Mbps". It's hidden when the runtime is unknown or 0.
- Default order: approved releases first, then by custom-format score (descending), then by quality weight (descending).
- Sort fields are Default, Score, Quality, Size, Bitrate, Seeders, Age and Indexer, each with an ascending/descending toggle. Score, Size, Bitrate and Seeders start descending. Age starts newest first. Quality starts with the highest weight first.
- Filters: indexers, qualities and languages (pick several of each), source (Torrent or Usenet), Hide Rejected, and minimum seeders (torrents only). Each option is built from the current results and shows its count. Filters reset when the sheet closes.
- Haptics:
  - A light impact when Search, Grab or a monitor toggle is tapped.
  - Success when a search finishes or a grab is accepted, and error on any failure.
  - A selection tick when interactive search opens and when a filter or the sort changes.
- Names are plain and descriptive. Don't use the reference app's names or styling.

## Review Focus

1. **Rejections in a newer format.** Sonarr v5 may send rejections as objects (`{"reason": "...", "type": "..."}`) instead of strings. The card should still show the reason text, and decoding must not fail. This is pinned by `decodesObjectRejections` in Task 1.
2. **Unknown values.** A release with no seeders, no languages, no custom formats or no `infoUrl` decodes fine. It shows "—" or hides that field, and never crashes. This is pinned by `decodesSparseUsenetRelease` in Task 1.
3. **A season pack's bitrate.** It divides by the season's episode count, not by 1. Otherwise a 40 GB pack reads as 500 Mbps. This is pinned by `seasonPackBitrateUsesEpisodeCount` in Task 2.
4. **A filter that matches nothing** shows "No releases match these filters" with a Clear Filters button, not the "No Results" view. This is pinned by `filteredEmptyIsDistinguishable` in Task 2.
5. **A command that never finishes, or a status check that fails partway.**
   - After 5 minutes the banner says "Search is still running on the server" instead of spinning forever.
   - A failed status check ends with the error.
   - This is pinned by `trackerTimesOut` and `trackerReportsPollFailure` in Task 3.

---

### Task 1: Release model, release API, and per-call timeout

**Files:**
- Modify: `Packages/Modules/Sources/Core/Networking/Endpoint.swift` (add `timeout: TimeInterval?`)
- Modify: `Packages/Modules/Sources/Core/Networking/HTTPClient.swift` (use `endpoint.timeout ?? self.timeout`)
- Create: `Packages/Modules/Sources/LibraryManagerCore/Release.swift`
- Modify: `Packages/Modules/Sources/LibraryManagerCore/ManagerAPI.swift`
- Modify: `Packages/Modules/Package.swift` (LibraryManagerCoreTests gets `TestSupport` and `resources: [.copy("Fixtures")]`)
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/ReleaseDecodingTests.swift`, `Fixtures/releases.json`
- Test: `Packages/Modules/Tests/CoreTests/HTTPClientTests.swift` (timeout)

**Interfaces:**
- Produces:
  - `Release: Decodable, Identifiable, Hashable, Sendable`
    - Fields: `id: String` (the guid), `guid`, `indexerId: Int`, `indexer: String`, `title`, `qualityName: String`, `qualityWeight: Int`, `customFormatScore: Int`, `customFormats: [String]`, `size: Int64`, `languages: [String]`, `seeders: Int?`, `leechers: Int?`, `protocol: ReleaseProtocol`, `publishDate: Date?`, `ageHours: Double`, `approved: Bool`, `rejected: Bool`, `rejections: [String]`, `infoUrl: URL?`, `fullSeason: Bool`, `episodeCount: Int` (from the length of `mappedEpisodeInfo`, else the length of `episodeNumbers`, else 1; Radarr gives 1).
  - `enum ReleaseProtocol: String { case torrent, usenet, unknown }`. It uses LenientEnum.
  - `ManagerAPI.releases(_ query: [URLQueryItem]) -> Endpoint<[Release]>`: `GET api/v3/release`, with a 120 s timeout.
  - `ManagerAPI.grab(_ release: Release) -> Endpoint<JSONValue>`: `POST api/v3/release` with `{"guid","indexerId"}`.
  - `ManagerAPI.commandStatus(id: Int) -> Endpoint<CommandStatus>`: `GET api/v3/command/{id}`.
  - `CommandStatus { id: Int, state: CommandState, message: String? }`, where `CommandState` is `queued, started, completed, failed, aborted, cancelled, unknown` (LenientEnum, decoded from `status`).
  - `ManagerAPI.commandID(from: JSONValue) -> Int?`: reads `id` from a command POST reply.

- [ ] **Step 1: Write the failing tests**
  - `releases.json` holds three releases:
    1. An approved torrent with 2 custom formats and an `infoUrl`.
    2. A rejected torrent with 2 string rejections.
    3. A usenet release with no seeders, no languages, no custom formats and no infoUrl, whose rejections are objects `[{"reason":"Not wanted","type":"permanent"}]`.

```swift
@Test func decodesApprovedTorrent() throws {
    let r = try releases()[0]
    #expect(r.qualityName == "WEBDL-1080p"); #expect(r.customFormatScore == 1810)
    #expect(r.customFormats == ["1080p", "DD+ ATMOS"]); #expect(r.protocol == .torrent)
    #expect(r.seeders == 41); #expect(r.leechers == 0); #expect(r.languages == ["English"])
    #expect(r.approved && !r.rejected); #expect(r.infoUrl != nil); #expect(r.id == r.guid)
}
@Test func decodesStringRejections() throws { #expect(try releases()[1].rejections.count == 2) }
@Test func decodesObjectRejections() throws { #expect(try releases()[2].rejections == ["Not wanted"]) }
@Test func decodesSparseUsenetRelease() throws {
    let r = try releases()[2]
    #expect(r.protocol == .usenet); #expect(r.seeders == nil); #expect(r.languages.isEmpty)
    #expect(r.customFormats.isEmpty); #expect(r.infoUrl == nil)
}
@Test func grabSendsGuidAndIndexer() // POST body == {"guid": r.guid, "indexerId": r.indexerId}
@Test func commandIDFromReply() { #expect(ManagerAPI.commandID(from: .object(["id": .number(77)])) == 77) }
@Test func decodesCommandStatus() // {"id":77,"status":"completed","message":"Completed"} → .completed
```

  - In HTTPClientTests: `@Test func endpointTimeoutOverridesDefault()` checks that `makeRequest` for an endpoint with `timeout: 120` gives `request.timeoutInterval == 120`, and that the default stays 15.

- [ ] **Step 2: Push the tests-only commit and confirm CI fails** because `Release` and `ManagerAPI.releases` aren't defined.
- [ ] **Step 3: Implement** the Produces list. `Release.init(from:)` decodes by hand:
  - Quality via `decodeQualityName`.
  - Rejections from either `[String]` or `[{reason}]`.
  - `qualityWeight` defaults to 0.
- [ ] **Step 4: Push and confirm CI is green.**
- [ ] **Step 5: Commit** `feat: release model, release and command endpoints`.

### Task 2: Release list: filter, sort and bitrate

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/ReleaseList.swift`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/ReleaseListTests.swift`

**Interfaces:**
- Consumes: `Release` (Task 1).
- Produces:
  - `enum ReleaseSortField: CaseIterable { case standard, score, quality, size, bitrate, seeders, age, indexer, title }` with `title: String` and `defaultDescending: Bool`.
  - `struct ReleaseFilter: Equatable`
    - Fields: `indexers: Set<String>`, `qualities: Set<String>`, `languages: Set<String>`, `protocols: Set<ReleaseProtocol>`, `hideRejected: Bool`, `minimumSeeders: Int`.
    - Empty sets mean "all".
    - `var activeCount: Int`, `static let none`.
  - `struct FilterOption: Identifiable, Hashable { value: String, count: Int }`
  - `struct ReleaseList`
    - `init(releases: [Release], runtimeMinutes: Int?)`
    - `func visible(filter:sortField:descending:) -> [Release]`
    - `func options(for: KeyPath<…>)` exposed as `indexerOptions`, `qualityOptions` and `languageOptions`, each `[FilterOption]` ordered by count, then name.
    - `func bitrateMbps(_ release: Release) -> Double?`
    - `var totalCount: Int`, `var rejectedCount: Int`
    - `static func emptyReason(filtered: [Release], all: [Release]) -> EmptyReason?`, where `EmptyReason` is `.noResults` or `.noMatches`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func defaultOrderApprovedThenScoreThenWeight()   // rejected high score sorts after an approved low score
@Test func sortBySizeDescendingAndAscending()
@Test func ageSortNewestFirstByDefault()               // .age defaultDescending == false, smallest ageHours first
@Test func filterByIndexerAndQualityCombine()          // Set semantics: in either selected indexer AND in the selected quality
@Test func minimumSeedersIgnoresUsenet()               // usenet release survives minimumSeeders: 10
@Test func hideRejected()
@Test func optionsCarryCounts()                        // indexerOptions == [("LST", 2), ("NZBgeek", 1)]
@Test func bitrateForMovie() { /* 5.8 GB, 90 min → ≈ 8.59 Mbps (accuracy 0.01) */ }
@Test func seasonPackBitrateUsesEpisodeCount()         // 40 GB, 10 episodes × 60 min → ≈ 8.89, not 88.9
@Test func bitrateNilWithoutRuntime()                   // runtimeMinutes nil or 0 → nil
@Test func filteredEmptyIsDistinguishable()            // all non-empty, filtered empty → .noMatches; all empty → .noResults
@Test func activeCountCountsEachFilterOnce()           // two indexers + hideRejected → 2
```

  - Byte units are decimal: 1 GB = 1,000,000,000 bytes, which matches `ByteCountFormatter.file`.

- [ ] **Step 2: Push the tests and confirm CI fails.** This may share a red push with Task 1, if that's recorded as a ruling.
- [ ] **Step 3: Implement.** Sorting is stable. Ties fall back to the default order, then the title.
- [ ] **Step 4: Confirm CI is green.**
- [ ] **Step 5: Commit** `feat: release list filtering, sorting and bitrate estimate`.

### Task 3: Command tracker

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/CommandTracker.swift`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/CommandTrackerTests.swift`

**Interfaces:**
- Consumes: `CommandStatus` and `CommandState` (Task 1).
- Produces:
  - `enum CommandOutcome: Equatable { case finished, failed(String), stillRunning }`
  - `struct CommandTracker`
    - `init(interval: Duration = .seconds(2), limit: Duration = .seconds(300), sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) })`
    - `func wait(for id: Int, status: @Sendable (Int) async throws(APIError) -> CommandStatus) async -> CommandOutcome`
  - Mapping:
    - `completed` gives `.finished`.
    - `failed`, `aborted` and `cancelled` give `.failed(message ?? "Search failed")`.
    - A thrown error gives `.failed(error.userMessage)`.
    - Reaching the limit gives `.stillRunning`.

- [ ] **Step 1: Write the failing tests** (the injected `sleep` records the calls and returns immediately)

```swift
@Test func trackerFinishesWhenCompleted()       // queued, started, completed → .finished after 2 sleeps
@Test func trackerReportsFailureMessage()       // failed + "Indexer down" → .failed("Indexer down")
@Test func trackerReportsPollFailure()          // status throws .timedOut → .failed(APIError.timedOut.userMessage)
@Test func trackerTimesOut()                    // interval 2 s, limit 6 s, always "started" → .stillRunning after 3 sleeps
```

- [ ] **Step 2: Confirm CI fails.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Confirm CI is green.**
- [ ] **Step 5: Commit** `feat: command tracker`.

### Task 4: Service calls (Sonarr and Radarr)

**Files:**
- Modify: `Sources/SonarrCore/SonarrClient.swift` and `Sources/SonarrCore/SonarrModels.swift` (`Series.runtime: Int?`)
- Modify: `Sources/RadarrCore/RadarrClient.swift`
- Create: `Sources/LibraryManagerCore/ReleaseSearching.swift`
- Modify: the fakes `Tests/SonarrCoreTests/FakeSonarr.swift` and `Tests/RadarrCoreTests/FakeRadarr.swift`
- Test: `Tests/SonarrCoreTests/SonarrReleaseTests.swift`, `Tests/RadarrCoreTests/RadarrReleaseTests.swift`

**Interfaces:**
- Consumes: Task 1 endpoints.
- Produces:
  - `protocol ReleaseSearching: Sendable`
    - `var title: String { get }`
    - `var runtimeMinutes: Int? { get }`
    - `func search() async throws(APIError) -> [Release]`
    - `func grab(_ release: Release) async throws(APIError)`
  - Search commands now return the command ID:
    - `SonarrServicing`: `searchSeries(id:)`, `searchSeason(seriesID:season:)` and `searchEpisodes(ids:)` return `Int?`.
    - `RadarrServicing`: `searchMovie(id:)` returns `Int?`.
    - All of them are `@discardableResult`.
  - Both services gain `commandStatus(id: Int) async throws(APIError) -> CommandStatus`.
  - Sonarr releases:
    - `releases(episodeID:) -> [Release]` sends `?episodeId=`.
    - `releases(seriesID:season:) -> [Release]` sends `?seriesId=&seasonNumber=`.
    - `grab(_:)` grabs a release.
  - Radarr releases: `releases(movieID:) -> [Release]` sends `?movieId=`, plus `grab(_:)`.
  - `struct EpisodeReleaseSearch`, `SeasonReleaseSearch` (SonarrCore) and `MovieReleaseSearch` (RadarrCore) conform to `ReleaseSearching`.
    - Titles: `"S02E05 · Title"`, `"Season 2"` and the movie title.
    - Runtime: `Series.runtime` for Sonarr, `Movie.runtime` for Radarr.

- [ ] **Step 1: Write the failing tests** (StubURLProtocol)
  - `episodeReleasesQuery`: the request has `episodeId=10`.
  - `seasonReleasesQuery`: the request has `seriesId=1` and `seasonNumber=2`.
  - `movieReleasesQuery`: the request has `movieId=9`.
  - `searchReturnsCommandID`: the POST command reply `{"id":77}` gives 77.
  - `commandStatusPath`: `GET /api/v3/command/77`.
  - `episodeSearchTitle`: `EpisodeReleaseSearch(series: "Show", episode: S2E5 "Pilot")`, so `title == "S02E05 · Pilot"`.
- [ ] **Step 2: Confirm CI fails.**
- [ ] **Step 3: Implement.** Update the fakes so they return `nil` command IDs and record the calls.
- [ ] **Step 4: Confirm CI is green.** The existing model tests should still pass unchanged.
- [ ] **Step 5: Commit** `feat: release search and command status for Sonarr and Radarr`.

### Task 5: Feedback center, the interactive search screen, and wiring

**Files:**
- Create: `Sources/SharedUI/FeedbackCenter.swift` (an `@Observable` banner state with haptic triggers) and `Sources/SharedUI/FeedbackBanner.swift`
- Create: `Sources/LibraryManagerUI/InteractiveSearchScreen.swift`, `ReleaseCard.swift` and `ReleaseFilterSheet.swift`
- Modify:
  - `App/RootView.swift`: inject one `FeedbackCenter`, and overlay the banner at the bottom, above the tab bar.
  - `Sources/SonarrUI/SeriesDetailScreen.swift`:
    - "Interactive Search" on the episode swipe/long-press and on the season long-press.
    - Search buttons go through feedback.
  - `Sources/RadarrUI/MovieDetailScreen.swift`: an Interactive Search toolbar button, and Search through feedback.
  - `Sources/SonarrCore/SeriesDetailModel.swift` and `Sources/RadarrCore/MovieLibraryModel.swift`: the search methods return `Int?` command IDs.
- Test: `Tests/SharedUITests/FeedbackCenterTests.swift`

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces:
  - `@MainActor @Observable final class FeedbackCenter`
    - `var banner: Banner?`, where `Banner { text: String, style: .working | .success | .failure }`
    - `var hapticTick: HapticEvent?` (`.tap`, `.success`, `.failure`, `.selection`, plus a counter so repeats still fire)
    - `func tap()`
    - `func run(_ label: String, _ action: () async throws(APIError) -> Void, success: String)`
    - `func track(_ label: String, commandID: Int?, status: …)`, which uses `CommandTracker`
    - `func fail(_ error: APIError)`
    - The banner auto-dismisses 3 s after it reaches success or failure.

- [ ] **Step 1: Write the failing tests** for FeedbackCenter. Inject the tracker's sleep, and make the dismiss delay a parameter.
  - `runShowsWorkingThenSuccess`: the banner goes `.working("Grabbing…")` → `.success("Sent to download client")`, and the haptics are `.tap` then `.success`.
  - `runShowsFailureWithServerMessage`.
  - `trackShowsStillRunningText`: the text is "Search is still running on the server".
  - `nilCommandIDShowsStartedOnly`: an older server with no ID gives `.success("Search started")`.
- [ ] **Step 2: Confirm CI fails.**
- [ ] **Step 3: Implement FeedbackCenter, then the views.**
  - The views are SwiftUI only. Their logic is already tested in Tasks 2–3, and CI compiles them.
  - Haptics use `.sensoryFeedback` keyed on `hapticTick`: `.impact(weight: .light)`, `.success`, `.error` and `.selection`.
  - ReleaseCard is a `Section` per release, laid out in this order:
    - A status badge (an SF Symbol with "Approved" or "Rejected") and the quality on the right.
    - The title, wrapping.
    - The score line, then the rejection reasons in red.
    - A grid of size, ≈bitrate, languages, seeds/leech, indexer, source and age.
    - A `.borderedProminent` Download button and an indexer `Link` button.
  - Swipe to grab, and a long-press menu.
  - A rejected grab asks for confirmation.
  - The empty states follow `ReleaseList.emptyReason`.
  - The toolbar has a Sort `Menu` (fields plus an ascending/descending toggle) and a Filter button with a badge that opens ReleaseFilterSheet (multi-select lists with counts, a source picker, a hide-rejected toggle, a seeders stepper and Clear Filters).
  - The summary row reads "Showing N of M releases".
  - Grab goes through `FeedbackCenter.run`, with success text "Sent to download client".
- [ ] **Step 4: Confirm CI is green** for the tests and the IPA build.
- [ ] **Step 5: Commit** `feat: interactive search screen, action feedback and haptics`.

### Task 6: Device checklist and merge

- [ ] **Step 1:** Run the final whole-branch review, as executing-plans describes, then do the fix pass.
- [ ] **Step 2:** Fast-forward `main` once CI is green.
- [ ] **Step 3:** Post the device checklist for the person:
  - Interactive search on an episode, a season pack and a movie.
  - Filter by two indexers, then Clear Filters.
  - Sort by size both ways.
  - Grab an approved release and check that it appears in Activity.
  - Grab a rejected release and see the confirmation.
  - Tap Search and watch the banner go from running to finished.
  - Feel the haptics on search, grab and toggles.
