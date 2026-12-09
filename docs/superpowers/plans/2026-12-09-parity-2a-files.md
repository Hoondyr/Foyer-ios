# Files, File Details and Delete Implementation Plan (Parity Phase 2a)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every file Sonarr and Radarr know about shows up in the app with the information the web UI shows, opens a File Details screen, and can be deleted one at a time or several at once.

**Architecture:**
- One shared file model, `MediaFile`, lives in LibraryManagerCore and decodes both `episodefile` and `moviefile` JSON. `EpisodeFile` and `MovieFile` become typealiases of it, so existing call sites keep compiling.
- The text the cards and details show is built by pure functions (`FileText`), so it is tested on Linux. A shared `FileSelection` value holds Select mode.
- Delete endpoints live in `ManagerAPI`. The Sonarr and Radarr clients expose them, and the detail models delete and then reload.
- The views (`FileCard`, `FileDetailsScreen`) live in LibraryManagerUI. The series Files screen lives in SonarrUI and the movie Files section in RadarrUI.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, GitHub Actions CI.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md` (section 2: "File cards", "Where files appear", "Selecting and bulk actions" (delete only), "Delete")

## Global Constraints
- No third-party dependencies. Typed throws `throws(APIError)`. UI targets stay inside `#if !os(Linux)`.
- CI is the authority. Each task pushes a tests-only RED commit to `feat/files`, sees CI fail for the expected reason, then pushes GREEN.
- No swipe actions. Actions are buttons and long-press menus.
- Never delete without a confirmation that names what goes. The title is "Delete this file from disk?" for one file and "Delete N files from disk?" for several. The message lists the relative paths.
- One file: `DELETE api/v3/episodefile/{id}` (Radarr `moviefile/{id}`). Several: `DELETE api/v3/episodefile/bulk` with `{"episodeFileIds": [...]}` (Radarr `moviefile/bulk` with `{"movieFileIds": [...]}`).
- Out of scope here (phase 2b): Edit…, Set Quality/Languages/Release Group/Release Type, rename, refresh & scan. Long-press menus in this phase hold only Delete… and Copy Path.

## Review Focus
1. Older servers or files never scanned: no `mediaInfo`, no custom formats, no languages, quality missing. The card must hide the empty parts, with no "Unknown ·", stray separators or "+0" chips.
2. An episode file that no episode points to (orphaned by a manual edit). It still appears on the Files screen, in its season, without an episode label.
3. A delete that fails on the server. The error shows, the files stay listed, and the selection is kept so the person can retry.
4. A reload after a delete removes files that were selected. The selection drops the ids that no longer exist, so the bulk bar never counts files that are gone.
5. Deleting 40 files in one go. The confirmation message stays readable: at most 10 paths, then "and 30 more".

Tests: 1 in Task 2 (`mediaLineSkipsMissingParts`, `cardLinesForBareFile`), 2 in Task 4 (`orphanFileStillListed`), 3 in Task 4 (`failedDeleteKeepsFilesAndReportsError`), 4 in Task 3 (`pruneDropsVanishedIDs`), 5 in Task 3 (`promptCapsPathList`).

---

### Task 1: Shared file model

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/MediaFile.swift`
- Modify: `Packages/Modules/Sources/SonarrCore/SonarrModels.swift` (remove `EpisodeFile`, add `public typealias EpisodeFile = MediaFile`)
- Modify: `Packages/Modules/Sources/RadarrCore/RadarrModels.swift` (remove `MovieFile`, add `public typealias MovieFile = MediaFile`)
- Create: `Packages/Modules/Tests/LibraryManagerCoreTests/Fixtures/episodefile-full.json`, `moviefile-full.json`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/MediaFileTests.swift`

**Interfaces:**
- Produces:
  - `public struct MediaFile: Decodable, Identifiable, Hashable, Sendable` with `id: Int`, `size: Int64`, `qualityName: String`, `relativePath: String?`, `path: String?`, `seasonNumber: Int?`, `dateAdded: Date?`, `releaseGroup: String?`, `sceneName: String?`, `edition: String?`, `languages: [String]`, `customFormats: [String]`, `customFormatScore: Int`, `revision: FileRevision`, `releaseType: FileReleaseType?`, `mediaInfo: MediaInfo?`.
  - The existing `init(id:size:qualityName:relativePath:)` stays, with every new field defaulted, so fakes and fixtures keep working.
  - `public struct FileRevision: Hashable, Sendable { version: Int; real: Int; isRepack: Bool }`. It defaults to version 1, real 0, not a repack.
  - `public enum FileReleaseType: String, LenientEnum { case singleEpisode, multiEpisode, seasonPack, unknown }`, with `title`: "Single Episode", "Multi-Episode", "Season Pack", or nil for unknown.
  - `public struct MediaInfo: Decodable, Hashable, Sendable` with `videoCodec`, `resolution`, `videoDynamicRange`, `videoDynamicRangeType`, `audioCodec`, `audioLanguages`, `subtitles`, `runTime`, `scanType` (`String?`), `audioChannels: Double?`, `audioBitrate`, `videoBitrate`, `videoBitDepth`, `audioStreamCount` (`Int?`), `videoFps: Double?`. Empty strings decode as nil.

- [ ] **Step 1: Failing tests** in `MediaFileTests`:
  - `decodesFullEpisodeFile`: the fixture (a real Sonarr v4 shape: `path`, `seasonNumber` 1, `dateAdded`, `releaseGroup` "NTb", `languages` [English, Japanese], `customFormats` [x265, NTb], `customFormatScore` 307, `releaseType` "multiEpisode", quality revision `{version: 2, real: 0, isRepack: false}`, full `mediaInfo` with `audioChannels` 5.1, `videoDynamicRangeType` "HDR10", `runTime` "23:40", `subtitles` "English/Spanish") decodes every field above.
  - `decodesFullMovieFile`: the Radarr fixture with `edition` "Director's Cut", `isRepack` true, and no `releaseType`. `releaseType` is nil.
  - `decodesBareFile`: `{"id": 9}` decodes with size 0, quality "Unknown", empty arrays, score 0, the default revision, `mediaInfo` nil.
  - `emptyMediaInfoStringsAreNil`: `"videoDynamicRangeType": ""` → nil.
  - `unknownReleaseTypeIsLenient`: `"releaseType": "somethingNew"` → `.unknown`.
- [ ] **Step 2: Push RED.** Expected: CI fails to compile on the missing `MediaFile`.
- [ ] **Step 3: Implement.** Reuse `decodeArray` and `decodeQualityName`. Languages and custom formats are `[{name}]` arrays, read like `Release` does. The revision is read from `quality.revision`.
- [ ] **Step 4: Push GREEN.** Expected: every suite passes, including the existing Sonarr and Radarr file tests.

### Task 2: File text

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/FileText.swift`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/FileTextTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces: `public enum FileText` with:
  - `static func quality(_ file: MediaFile) -> String`: "Bluray-1080p", "Bluray-1080p · Proper" (version > 1 and not a repack), or "Bluray-1080p · Repack".
  - `static func score(_ value: Int) -> String`: "+307", "−20" (with a real minus sign), "0".
  - `static func episodes(_ numbers: [Int]) -> String?`: [] → nil; [5] → "E5"; [5, 6] → "E5–E6"; [5, 6, 7] → "E5–E7"; [1, 3] → "E1, E3".
  - `static func mediaLine(_ info: MediaInfo?) -> String?`: the parts, in this order and joined by " · ": video codec, resolution, dynamic range type (else dynamic range), audio codec with channels ("EAC3 5.1"), audio languages, "Subs " + subtitles, runtime. Nil when no part is present.
  - `static func channels(_ value: Double) -> String`: 5.1 → "5.1", 2 → "2.0", 7.1 → "7.1".
  - `static func detailRows(_ file: MediaFile) -> [FileDetailRow]` (`public struct FileDetailRow: Hashable, Sendable { label: String; value: String }`). The rows, in order and skipping missing values: Path, Relative Path, Size, Added, Quality, Custom Formats, Score, Release Type, Languages, Release Group, Scene Name, Edition, Video Codec, Resolution, Dynamic Range, Bit Depth, Video Bitrate, FPS, Scan Type, Audio Codec, Channels, Audio Bitrate, Audio Streams, Audio Languages, Subtitles, Runtime. Bitrates are formatted as "4.2 Mbps" or "640 kbps".

- [ ] **Step 1: Failing tests:** one per function above with the listed values, plus:
  - `mediaLineSkipsMissingParts` (Review Focus 1): a `MediaInfo` with only `videoCodec` "x265" and `runTime` "23:40" → "x265 · 23:40", and an all-nil one → nil.
  - `cardLinesForBareFile` (Review Focus 1): `quality(bare)` is "Unknown", `mediaLine(nil)` is nil, and `detailRows(bare)` has no row whose value is empty.
  - `detailRowsOrder`: for the full episode fixture, the labels start with ["Path", "Relative Path", "Size", "Added", "Quality", "Custom Formats", "Score", "Release Type"].
- [ ] **Step 2: Push RED.** Expected: CI fails to compile on the missing `FileText`.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Push GREEN.**

### Task 3: Selection and the delete prompt

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/FileSelection.swift`
- Test: `Packages/Modules/Tests/LibraryManagerCoreTests/FileSelectionTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - `public struct FileSelection: Hashable, Sendable` with `isSelecting: Bool`, `ids: Set<Int>`, `mutating func toggle(_ id: Int)`, `mutating func selectAll(_ ids: [Int])`, `mutating func end()` (clears and leaves Select mode), and `mutating func prune(to existing: Set<Int>)`.
  - `public struct FileDeletePrompt: Hashable, Sendable { title: String; message: String; ids: [Int] }` with `init?(files: [MediaFile])`. It returns nil for an empty list.

- [ ] **Step 1: Failing tests:**
  - `toggleAddsAndRemoves`, `selectAllThenEnd` (`end()` empties `ids` and sets `isSelecting` false).
  - `pruneDropsVanishedIDs` (Review Focus 4): ids {1, 2, 3} pruned to {2, 3, 4} → {2, 3}.
  - `promptForOneFile`: title "Delete this file from disk?", and the message is the relative path.
  - `promptForSeveralFiles`: 3 files → "Delete 3 files from disk?", with the paths one per line in the given order. A file without a relative path shows its `path`, and failing that "File <id>".
  - `promptCapsPathList` (Review Focus 5): 40 files → 10 path lines, then "and 30 more".
  - `promptForNoFilesIsNil`.
- [ ] **Step 2: Push RED.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Push GREEN.**

### Task 4: Endpoints, clients and the series model

**Files:**
- Modify: `Packages/Modules/Sources/LibraryManagerCore/ManagerAPI.swift`
- Modify: `Packages/Modules/Sources/SonarrCore/SonarrClient.swift`, `SeriesDetailModel.swift`
- Modify: `Packages/Modules/Tests/SonarrCoreTests/FakeSonarr.swift`
- Test: `Packages/Modules/Tests/SonarrCoreTests/SonarrClientTests.swift`, `Packages/Modules/Tests/SonarrCoreTests/SeriesFilesTests.swift`

**Interfaces:**
- Consumes: Tasks 1 and 3.
- Produces:
  - `public enum FileResource: Sendable { case episodeFile, movieFile }`, with path "episodefile" or "moviefile" and bulk key "episodeFileIds" or "movieFileIds".
  - `ManagerAPI.deleteFile(_ resource: FileResource, id: Int) -> Endpoint<EmptyResponse>` and `ManagerAPI.deleteFiles(_ resource: FileResource, ids: [Int]) -> Endpoint<EmptyResponse>` (the bulk body).
  - `extension HTTPClient { func deleteFiles(_ resource: FileResource, ids: [Int], on: Connection) async throws(APIError) }`. It sends nothing for no ids, the single endpoint for one id and the bulk endpoint for more. Radarr uses it in Task 5.
  - `SonarrServicing.deleteEpisodeFiles(ids: [Int]) async throws(APIError)`.
  - On `SeriesDetailModel`:
    - `public struct SeasonFiles: Identifiable, Hashable, Sendable { seasonNumber: Int; files: [EpisodeFile]; totalSize: Int64; id: Int { seasonNumber } }`
    - `var fileSeasons: [SeasonFiles]`: newest season first and specials last (the same order as `seasonOrder`). Files are sorted by their first episode number, then by relative path. A file's season is its `seasonNumber`, else the season of an episode that points to it, else 0.
    - `var fileCount: Int` and `var filesSize: Int64`.
    - `func episodeNumbers(forFile id: Int) -> [Int]` (sorted).
    - `var selection: FileSelection`. It is pruned to the loaded file ids after every successful load.
    - `func deleteFiles(ids: [Int]) async -> Bool`. On success it ends the selection, reloads, and returns true. On failure it sets `lastActionError`, keeps the files and the selection, and returns false.

- [ ] **Step 1: Failing tests:**
  - Client: `deleteOneEpisodeFile` (`DELETE /sonarr/api/v3/episodefile/5` with no body), `deleteSeveralEpisodeFiles` (`DELETE /sonarr/api/v3/episodefile/bulk` with body `{"episodeFileIds":[5,6]}`), `deleteNoEpisodeFilesSendsNothing` (no request recorded).
  - Model (FakeSonarr gains `deleteEpisodeFiles`, which records `"delete-files/[5, 6]"` and removes them from `fileList`):
    - `fileSeasonsNewestFirstSpecialsLast`: files in seasons 0, 1 and 2 → [2, 1, 0], with counts and sizes per season.
    - `episodeNumbersForMultiEpisodeFile`: two episodes pointing at file 7 → [5, 6].
    - `orphanFileStillListed` (Review Focus 2): a file in season 1 that no episode points to is in season 1's files, and `episodeNumbers` gives [].
    - `deleteReloadsAndEndsSelection`: after `deleteFiles(ids: [5])`, the calls end with `"delete-files/[5]"`, then a reload (`"series/1"`), file 5 is gone and `selection.isSelecting` is false.
    - `failedDeleteKeepsFilesAndReportsError` (Review Focus 3): the fake fails → it returns false, `lastActionError` is set, the files are unchanged, and the selection still holds the ids.
- [ ] **Step 2: Push RED.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Push GREEN.**

### Task 5: Radarr files and extras

**Files:**
- Modify: `Packages/Modules/Sources/RadarrCore/RadarrClient.swift`, `RadarrModels.swift` (add `ExtraFile`), `MovieLibraryModel.swift` (`MovieDetailModel`)
- Create: `Packages/Modules/Tests/RadarrCoreTests/Fixtures/moviefile.json`, `extrafile.json`
- Modify: `Packages/Modules/Tests/RadarrCoreTests/FakeRadarr.swift`
- Test: `Packages/Modules/Tests/RadarrCoreTests/RadarrClientTests.swift`, `Packages/Modules/Tests/RadarrCoreTests/MovieFilesTests.swift`

**Interfaces:**
- Consumes: Tasks 1, 3 and 4 (`HTTPClient.deleteFiles`).
- Produces:
  - `public struct ExtraFile: Decodable, Identifiable, Hashable, Sendable { id: Int; relativePath: String?; type: String? }`
  - On `RadarrServicing`: `movieFiles(movieID: Int) -> [MovieFile]` (`GET api/v3/moviefile?movieId=`), `extraFiles(movieID: Int) -> [ExtraFile]` (`GET api/v3/extrafile?movieId=`), and `deleteMovieFiles(ids: [Int])`.
  - On `MovieDetailModel`: `files: [MovieFile]`, `extras: [ExtraFile]`, `selection: FileSelection`, and `deleteFiles(ids:) async -> Bool` with the same behaviour as the series model.
  - `load()` fetches the movie, the files and the extras together. The movie and the files must succeed. Failed extras just leave the list empty.

- [ ] **Step 1: Failing tests:**
  - Client: `movieFilesAndExtrasDecode` (the query is `movieId=7`), `deleteOneMovieFile` (`DELETE /radarr/api/v3/moviefile/70`), `deleteSeveralMovieFiles` (bulk body `{"movieFileIds":[70,71]}`).
  - Model: `loadFetchesFilesAndExtras`, `extrasFailureStillLoads`, `deleteReloadsMovie`, `failedMovieFileDeleteKeepsFiles`.
- [ ] **Step 2: Push RED.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Push GREEN.**

### Task 6: Shared file views

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerUI/FileCard.swift`, `FileDetailsScreen.swift`, `FileDeleteConfirmation.swift`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces:
  - `public struct FileCard: View`, with `init(file: MediaFile, episodes: String?, isSelecting: Bool = false, isSelected: Bool = false)`. It shows:
    - the relative path (2 lines)
    - `FileText.quality`, then custom formats as chips with the score chip (green when positive, red when negative, none when there are no formats and the score is 0)
    - the release type title, languages, release group
    - size and date added
    - the media line
    - the episode label
    - a leading checkbox in Select mode
  - `public struct FileDetailsScreen: View`, with `init(file: MediaFile, episodes: String?)`. It is a `List` of `FileText.detailRows` as `LabeledContent`, with text selection on. Custom formats show as chips.
  - `extension View { func fileDeleteConfirmation(_ prompt: Binding<FileDeletePrompt?>, delete: @escaping ([Int]) -> Void) -> some View }`. It is a confirmation dialog with the prompt's title and message, a destructive "Delete" button and Cancel. Each screen attaches it where the action started: the card for one file, the bulk bar for a selection.
  - `public struct FileContextMenu: View` (the menu items): Delete… and Copy Path (`UIPasteboard`, using `path` and falling back to the relative path).

- [ ] **Step 1: Implement.** UI only. The logic it shows is covered by Tasks 2 and 3.
- [ ] **Step 2: Push.** Expected: CI builds the app and every suite passes.

### Task 7: Series Files screen

**Files:**
- Create: `Packages/Modules/Sources/SonarrUI/SeriesFilesScreen.swift`
- Modify: `Packages/Modules/Sources/SonarrUI/SeriesDetailScreen.swift`

**Interfaces:**
- Consumes: Tasks 4 and 6.

- [ ] **Step 1: Implement:**
  - **Series screen:** a "Files" row under the header, shown when `fileCount > 0`, reading "42 files · 63.2 GB". It pushes `SeriesFilesScreen(model:)`, sharing the same `SeriesDetailModel`, so a delete there reloads the series too.
  - **Episode rows:** "File Details…" in the long-press menu when the episode has a file. It opens `FileDetailsScreen` in a sheet, inside a `NavigationStack` with a Done button.
  - **Files screen, sections:** one per `fileSeasons` entry. The header reads "Season 2 · 12 files · 18.4 GB" ("Specials" for 0).
  - **Files screen, rows:** each is a `FileCard` with the episode label from `FileText.episodes(model.episodeNumbers(forFile:))`. Tap pushes `FileDetailsScreen`, or toggles the row in Select mode. Long-press shows `FileContextMenu`. Pull to refresh.
  - **Toolbar:** "Select" / "Done". In Select mode, "Select All" / "Deselect All". A bottom bar with "Delete…" (disabled when nothing is selected) and the selected count.
  - **Delete:** builds a `FileDeletePrompt` from the selected (or long-pressed) files, confirms with `fileDeleteConfirmation`, calls `model.deleteFiles`, and gives the success haptic. A failure shows through the screen's existing error banner path (`lastActionError` → `feedback`).
- [ ] **Step 2: Push.** Expected: CI green.

### Task 8: Movie Files section

**Files:**
- Modify: `Packages/Modules/Sources/RadarrUI/MovieDetailScreen.swift`

**Interfaces:**
- Consumes: Tasks 5 and 6.

- [ ] **Step 1: Implement:**
  - **The "File" section** becomes "Files", with a `FileCard` per file. When there are no files, it keeps today's "Missing" status. Tap pushes `FileDetailsScreen`. Long-press shows `FileContextMenu`.
  - **Extra files**, when the server lists any, come under it in an "Extra Files" section: the relative path and type.
  - **Select:** the section header shows "Select" only when there is more than one file. Radarr normally holds one file per movie, so the toolbar stays as it is. Bulk delete works as on the series Files screen.
- [ ] **Step 2: Push.** Expected: CI green.

### Finish
- [ ] Whole-branch review by a fresh opus reviewer (code-reviewer.md, review package, this Review Focus). Important findings get RED→GREEN fixes, and minors are listed as deferred.
- [ ] Merge `feat/files` into `main`, push `main`, and confirm the main build produces the IPA.
