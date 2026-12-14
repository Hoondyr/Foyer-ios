# Downloads on detail screens Implementation Plan

**Status:** done, merged into main 2026-12-14 after the person tested it.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Episode, movie and album detail screens show live queue state (Downloading with progress, Queued, …) instead of "Missing".

**Architecture:** A Core `DownloadState` value; each client gets a `queueDetails` call for one item; detail models keep a map of states and a `refreshDownloads()` the screens poll every 5 s; SharedUI gets a `DownloadStatusView` reusing Activity's labels and colours.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing; CI on GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-14-detail-downloads-design.md`

## Global Constraints
- No third-party dependencies. Core and SharedUI stay independent of LibraryManagerCore.
- Status colours follow Activity (downloading purple, queued/paused grey, importing green, warning orange, failed red).
- Typed throws (`throws(APIError)`). No swipe actions. Plain names.
- Branch `feat/detail-downloads`; commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Review Focus
- A season pack (several queue records with one download id, one per episode) marks every covered episode, not just one.
- A queue call that fails during polling keeps the last states and shows no banner.
- An item that leaves the queue triggers exactly one reload, not one per poll.
- Unmatched queue records (no episode/movie/album id) are ignored, not crashed on.
- Leaving the screen stops the poll (task cancellation).

---

### Task 1: DownloadState in Core, mapping in LibraryManagerCore
**Files:** Create `Packages/Modules/Sources/Core/Aggregation/DownloadState.swift`; modify `ActivityItem.swift` (make `sortRank` public); modify `LibraryManagerCore/ActivityStatusMapping.swift`; test `Tests/LibraryManagerCoreTests/DownloadStateTests.swift`.
**Produces:** `public struct DownloadState: Hashable, Sendable { status: ActivityStatus; progress: Double; timeLeft: Duration?; sizeBytes: Int64 }`, `static func preferred(_ a: DownloadState?, _ b: DownloadState) -> DownloadState` (lower `sortRank` wins, tie keeps `a`); LibraryManagerCore `downloadState(status:trackedDownloadState:size:sizeleft:timeleft:) -> DownloadState`.
- [ ] Tests: `downloadState(status:"downloading", …size:100,sizeleft:25,timeleft:"00:00:52")` → `.downloading`, progress 0.75, timeLeft 52 s; `preferred(queued, downloading)` → downloading; `preferred(downloading, queued)` → downloading.
- [ ] Implement, commit.

### Task 2: queueDetails on the three clients
**Files:** `SonarrClient.swift`, `SonarrModels.swift` (`episodeId: Int?`), `RadarrClient.swift`, `RadarrModels.swift` (`movieId: Int?`), `LidarrClient.swift`, `LidarrModels.swift` (`albumId: Int?`), the three fakes; tests in each `*ClientTests.swift`.
**Produces:** `queueDetails(seriesID: Int) -> [SonarrQueueRecord]` (GET `api/v3/queue/details?seriesId=&includeEpisode=true`), `queueDetails(movieID: Int) -> [RadarrQueueRecord]` (`api/v3/queue/details?movieId=`), `queueDetails(artistID: Int) -> [LidarrQueueRecord]` (`api/v1/queue/details?artistId=&includeAlbum=true`), each on its servicing protocol. Fakes: `queueReply` settable, call recorded as `"queue-details"`.
- [ ] Tests: each path and query; the details endpoint answers a bare JSON array; top-level ids decode.
- [ ] Implement, commit.

### Task 3: Models
**Files:** `SeriesDetailModel.swift`, `MovieLibraryModel.swift` (MovieDetailModel), `ArtistDetailModel.swift`, `AlbumDetailModel.swift`; tests in the matching model test files.
**Produces:** `SeriesDetailModel.downloads: [Int: DownloadState]` (by episode id), `downloadSummary(season: Int) -> (downloading: Int, queued: Int)`; `MovieDetailModel.download: DownloadState?`; `ArtistDetailModel.downloads: [Int: DownloadState]` (by album id); `AlbumDetailModel.download: DownloadState?` (artist queue filtered by album id; needs the album loaded). Each has `public func refreshDownloads() async`: fetch, fold records with `preferred`, ignore records without an id, on error keep the old value; if an id that was present is now gone, call `load()` once.
- [ ] Tests (Sonarr in full, one each for the others): season-pack records map two episodes; failure keeps states and sets no `lastActionError`; a vanished id reloads (calls contains "series/1" twice) and a steady queue doesn't.
- [ ] Implement, commit.

### Task 4: Screens
**Files:** `SharedUI/ActivityScreen.swift` (make `label`/`color` public), create `SharedUI/DownloadStatusView.swift` (`DownloadStatusText(state:) -> Text` "Downloading 34% · 52s left", `DownloadProgressBar(state:)` thin tinted bar shown while downloading/paused/queued with progress > 0); `SonarrUI/SeriesDetailScreen.swift` (EpisodeRow `download: DownloadState?` wins over missing/unaired; SeasonHeader suffix), `RadarrUI/MovieDetailScreen.swift`, `LidarrUI/AlbumDetailScreen.swift`, `LidarrUI/ArtistDetailScreen.swift`. Each screen adds a `.task { while !Task.isCancelled { await model.refreshDownloads(); try? await Task.sleep(for: .seconds(5)) } }`.
- [ ] Build on CI, commit, push the test build.
