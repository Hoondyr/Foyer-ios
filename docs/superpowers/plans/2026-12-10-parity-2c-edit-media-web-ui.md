# Parity Phase 2c: Edit Series and Movies, Tags, Open Web UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Edit a series (monitoring, new seasons, quality profile, series type, season folders, path with move, tags) or a movie (monitoring, minimum availability, quality profile, path with move, tags). Open the web UI from each series, each movie, and each server in Settings, with quick links to the sections the app doesn't cover.

**Architecture:**
- Each service gets a pure edit draft that starts from the decoded series or movie. The draft writes only the changed keys into the server's own JSON, sent with `PUT …/{id}?moveFiles=`.
- Tags and folder-path splitting are shared in LibraryManagerCore.
- Web links are data on `ServiceKind` in Core, so Settings (SharedUI) can show them without knowing about Sonarr or Radarr. A future service adds its own links the same way.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md`. Sections used: "Edit series or movie", "Open in Web UI" and "5. Open Web UI".

## Global Constraints
- Swift 6, iOS 27, typed throws (`throws(APIError)`), no third-party dependencies. CI on GitHub Actions is the authority.
- TDD: push a failing test to CI first, then the code that passes it.
- No swipe actions.
- Haptics and banners go through `FeedbackCenter`.
- Writes use the raw-JSON round trip, and only changed fields are replaced.
- Core and SharedUI stay independent of LibraryManagerCore.
- No trailing "…" on buttons or menu items. This overrides the spec's "Edit…".
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Review Focus
1. **Saving without touching the path never moves files.** `moveFiles` is only asked about, and only sent as `true`, when the path changed. Pinned in Task 3 (`untouchedPathSendsNoMove`).
2. **Paths on a Windows server.** Splitting and joining use the server's own separator (`\` when the root uses it), so `D:\TV` plus `Show` becomes `D:\TV\Show`. Pinned in Task 2 (`windowsRootJoinsWithBackslash`).
3. **A series whose path isn't under any root folder.** The form shows its parent folder as the root, and saving without changes leaves the path exactly as it was. Pinned in Task 2 (`pathOutsideRootsSplitsAtParent`) and Task 3 (`untouchedDraftIsEmpty`).
4. **A typed tag that already exists, in another case or with spaces.** It selects the existing tag instead of creating a duplicate. Pinned in Task 2 (`existingTagIsReusedNotCreated`).
5. **Web UI behind a URL base** (`https://host/sonarr/`). Links keep the base path, and the active URL (main or fallback) is used. Pinned in Task 1 (`linksKeepBasePath`).

---

### Task 1: Web UI links

**Files:**
- Create: `Sources/Core/Instances/WebLink.swift`
- Modify: `Sources/Core/Instances/ServiceKind.swift`, `Sources/SonarrUI/SonarrModule.swift`, `Sources/RadarrUI/RadarrModule.swift`, `Sources/SharedUI/InstanceEditor.swift`
- Test: `Tests/CoreTests/WebLinkTests.swift`

**Interfaces:**
- Produces:
  - `public struct WebLink: Hashable, Sendable { title: String; path: String; systemImage: String; func url(base: URL) -> URL }`. It appends `path` to `base` and keeps base's path: `https://h/sonarr/` + `settings/profiles` gives `https://h/sonarr/settings/profiles`. It works the same with or without a trailing slash on the base.
  - `ServiceKind.webLinks: [WebLink]`, an init parameter with default `[]`.
  - `public static func WebLink.media(_ kind: String, slug: String) -> WebLink`, with path `"\(kind)/\(slug)"`. Used by the detail screens with `series` or `movie`.

The links are named here, in this order:

| Title | Sonarr path | Radarr path |
|---|---|---|
| Media Management | settings/mediamanagement | settings/mediamanagement |
| Profiles | settings/profiles | settings/profiles |
| Custom Formats | settings/customformats | settings/customformats |
| Indexers | settings/indexers | settings/indexers |
| Download Clients | settings/downloadclients | settings/downloadclients |
| Import Lists | settings/importlists | settings/importlists |
| Connect | settings/connect | settings/connect |
| Tags | settings/tags | settings/tags |
| System | system/status | system/status |
| Collections | (none) | collections |
| Discover | (none) | add/discover |
| Library Import | add/import | add/import |

UI changes, in `InstanceEditor`, edit mode only:
- An "Open Web UI" button.
- A "More in the Web UI" section listing `kind.webLinks`.
- Both open in Safari through `openURL`, at `environment.activeRoutes[instance.id] ?? instance.baseURL`.

- [ ] **Step 1: Write the failing tests.**
  - `linksKeepBasePath`: the base `https://h/sonarr/` gives the expected URL, both with and without the trailing slash.
  - `rootBaseURL`: `http://10.0.0.2:8989` plus `system/status` gives `http://10.0.0.2:8989/system/status`.
  - `mediaLinkUsesSlug`: `WebLink.media("series", slug: "the-expanse").path == "series/the-expanse"`.
  - `kindDefaultsToNoLinks`.
- [ ] **Step 2:** Push the tests on their own. Expect CI to fail because `WebLink` doesn't exist yet.
- [ ] **Step 3:** Implement the code, fill in each module's table, and add the InstanceEditor section. Push, and expect CI to pass.
- [ ] **Step 4: Commit:** `feat: web UI links in Settings, as data on each service kind`

### Task 2: Tags, folder paths, and patch with a query

**Files:**
- Create: `Sources/LibraryManagerCore/MediaTag.swift` and `Sources/LibraryManagerCore/FolderPath.swift`
- Modify: `Sources/LibraryManagerCore/ManagerAPI.swift`
- Test: `Tests/LibraryManagerCoreTests/MediaTagTests.swift`, `FolderPathTests.swift` and `TagAPITests.swift` (all using StubURLProtocol)

**Interfaces:**
- Produces:
  - `public struct MediaTag: Codable, Identifiable, Hashable, Sendable { id: Int; label: String }`.
  - `public enum TagLabel { static func normalized(_ text: String) -> String }`. It trims, lowercases, and turns runs of spaces into "-". *My call: this matches what the servers accept for tag labels.*
  - `TagLabel.match(_ text: String, in tags: [MediaTag]) -> MediaTag?`, which compares normalized labels.
  - `public protocol TagSource: Sendable { func tags() async throws(APIError) -> [MediaTag]; func createTag(label: String) async throws(APIError) -> MediaTag }`.
  - Endpoints: `ManagerAPI.tags()` is `GET api/v3/tag`. `ManagerAPI.createTag(label:)` is `POST api/v3/tag` with body `{"label": …}` and returns a `MediaTag`.
  - `public struct FolderPath: Equatable, Sendable { root: String; folder: String; static func split(_ path: String, roots: [String]) -> FolderPath; var joined: String }`:
    - `split` picks the longest root that is a prefix of the path, with a separator boundary.
    - With no match, the root is the parent folder.
    - `joined` uses `\` when the root contains `\` and no `/`, and `/` otherwise. It never doubles a separator.
  - `HTTPClient.patch(_ path: String, query: [URLQueryItem], on: Connection, _ change: (inout JSONValue) -> Void)`:
    - The GET goes to `path` with no query.
    - The PUT goes to `path` with the query.
    - The existing `patch(_:on:_:)` calls this with `[]`.
  - `ManagerAPI.put(_ path:, query:, _ body:)`. The existing `put(_:_:)` stays.

- [ ] **Step 1: Write the failing tests.**
  - `normalizesLabel`: `"  Kids TV "` gives `"kids-tv"`.
  - `existingTagIsReusedNotCreated`: `match("Kids TV", in: [MediaTag(id: 3, label: "kids-tv")])?.id == 3`.
  - `splitsUnderLongestRoot`: `/tv/anime/Show` with roots `["/tv", "/tv/anime"]` gives root `/tv/anime`, folder `Show`.
  - `rootWithTrailingSlash`: root `/tv/` gives folder `Show`, and `joined == "/tv/Show"`.
  - `pathOutsideRootsSplitsAtParent`: `/media/x/Show` with roots `["/tv"]` gives root `/media/x`, folder `Show`.
  - `windowsRootJoinsWithBackslash`: `FolderPath(root: "D:\\TV", folder: "Show").joined == "D:\\TV\\Show"`. Splitting `D:\TV\Show` with roots `["D:\\TV\\"]` gives folder `Show`.
  - `similarPrefixIsNotARoot`: `/tv2/Show` with root `/tv` splits at the parent `/tv2`.
  - `listsTags`: GET path and decode.
  - `createsTag`: POST body `{"label":"kids-tv"}`, returns the new id.
  - `patchSendsQueryOnPutOnly`: the GET has no query, and the PUT query is `moveFiles=true`.
- [ ] **Step 2:** Push the tests on their own (RED).
- [ ] **Step 3:** Implement the code. Push, and expect CI to pass.
- [ ] **Step 4: Commit:** `feat: tags, folder path split and join, patch with a query`

### Task 3: Sonarr series edit

**Files:**
- Modify: `Sources/SonarrCore/SonarrModels.swift`, `SonarrClient.swift` and `SeriesDetailModel.swift`
- Modify: `Tests/SonarrCoreTests/FakeSonarr.swift`
- Create: `Sources/SonarrCore/SeriesEdit.swift`
- Test: `Tests/SonarrCoreTests/SeriesEditTests.swift`, `SonarrClientTests.swift` and `SeriesDetailModelTests.swift`

**Interfaces:**
- Consumes: `MediaTag`, `TagSource`, `FolderPath` and `patch(_:query:on:_:)` (Task 2).
- Produces:
  - New `Series` fields, decoded leniently and added to the memberwise init with defaults:
    - `path: String?`
    - `seriesType: SeriesType` (standard, daily, anime; an unknown value decodes as standard)
    - `seasonFolder: Bool` (default true)
    - `tags: [Int]`
    - `titleSlug: String?`
    - `monitorNewItems: NewSeasonMonitoring` (all, none; unknown or missing decodes as all)
  - `public struct SeriesEditDraft: Equatable, Sendable`:
    - `init(series: Series)`
    - Properties: `monitored`, `monitorNewItems`, `qualityProfileID`, `seriesType`, `seasonFolder`, `path: String`, `tagIDs: Set<Int>`
    - `var isEmpty: Bool` (nothing differs from the series)
    - `var pathChanged: Bool`
    - `func apply(to raw: JSONValue) -> JSONValue`. It writes only changed keys: `monitored`, `monitorNewItems`, `qualityProfileId`, `seriesType`, `seasonFolder`, `path`, and `tags` as a sorted array.
  - `SonarrServicing: TagSource`, plus `updateSeries(id: Int, _ draft: SeriesEditDraft, moveFiles: Bool)`. This calls `patch("api/v3/series/\(id)", query: [moveFiles=true|false])` and applies the draft.
  - `SeriesDetailModel.save(_ draft: SeriesEditDraft, moveFiles: Bool) async -> Bool`. On failure it sets `lastActionError` and returns false. On success it reloads and returns true. An empty draft returns true without sending anything.

- [ ] **Step 1: Write the failing tests.**
  - `decodesEditFields`: from the `series-1` fixture, after adding the fields to the fixture if they're missing.
  - `missingEditFieldsUseDefaults`.
  - `untouchedDraftIsEmpty`.
  - `applyWritesOnlyChangedKeys`: change `seriesType` to anime. The result equals the raw JSON except `seriesType`, and keeps unknown keys.
  - `tagsWrittenSorted`.
  - `untouchedPathSendsNoMove`: `pathChanged == false` and the path key is untouched.
  - `updateSendsMoveFilesQuery`: the stub PUT URL query is `moveFiles=true`, and the body path is the new one.
  - `saveReloadsSeries`: the fake records `"update-series/1/true"`, followed by `"series/1"`.
  - `saveFailureReported`.
- [ ] **Step 2:** Push the tests on their own (RED).
- [ ] **Step 3:** Implement the code. Push, and expect CI to pass.
- [ ] **Step 4: Commit:** `feat: series edit draft saved with the server's own JSON and moveFiles`

### Task 4: Radarr movie edit

**Files:**
- Modify: `Sources/RadarrCore/RadarrModels.swift`, `RadarrClient.swift`, `MovieLibraryModel.swift` and `Tests/RadarrCoreTests/FakeRadarr.swift`
- Create: `Sources/RadarrCore/MovieEdit.swift`
- Test: `Tests/RadarrCoreTests/MovieEditTests.swift` and `RadarrClientTests.swift`

**Interfaces:**
- Produces:
  - New `Movie` fields: `path: String?`, `minimumAvailability: MinimumAvailability` (an unknown value such as tba decodes as released; harmless because only changed keys are written), `tags: [Int]` and `titleSlug: String?`.
  - `MovieEditDraft`: the same shape as `SeriesEditDraft`, with fields `monitored`, `minimumAvailability`, `qualityProfileID`, `path`, `tagIDs`, and `isEmpty`, `pathChanged`, `apply(to:)`.
  - `RadarrServicing: TagSource` plus `updateMovie(id:_:moveFiles:)`, which uses `PUT api/v3/movie/{id}?moveFiles=`.
  - `MovieDetailModel.save(_:moveFiles:) -> Bool`.

- [ ] **Step 1: Write the failing tests.** These mirror Task 3: `decodesEditFields`, `untouchedDraftIsEmpty`, `applyWritesOnlyChangedKeys` (minimumAvailability), `untouchedPathSendsNoMove`, `updateSendsMoveFilesQuery`, `saveReloadsMovie`.
- [ ] **Step 2:** Push the tests on their own (RED).
- [ ] **Step 3:** Implement the code. Push, and expect CI to pass.
- [ ] **Step 4: Commit:** `feat: movie edit draft saved with moveFiles`

### Task 5: Edit forms, tag picker, Open Web UI on detail screens

**Files:**
- Create: `Sources/LibraryManagerUI/TagPicker.swift`, `Sources/SonarrUI/SeriesEditForm.swift` and `Sources/RadarrUI/MovieEditForm.swift`
- Modify: `Sources/SonarrUI/SeriesDetailScreen.swift` and `Sources/RadarrUI/MovieDetailScreen.swift`

**Interfaces:**
- Consumes everything from Tasks 1–4.
- `TagPicker(source: any TagSource, selection: Binding<Set<Int>>)`:
  - A list with checkmarks.
  - A "New Tag" text field with an "Add" button. Add reuses a matching tag (`TagLabel.match`) or creates it with `createTag(label: TagLabel.normalized(text))`, then selects it.
  - Errors go to the form's own `.feedbackBanner()`.
- `SeriesEditForm(series:, client:, save: (SeriesEditDraft, Bool) async -> Bool)`. A sheet with its own NavigationStack, titled "Edit Series". Sections:
  - Monitored (toggle), New Seasons (picker: All, None)
  - Quality Profile (picker from `qualityProfiles()`)
  - Series Type (Standard, Daily, Anime), Season Folders (toggle)
  - Path: a root folder picker from `rootFolders()` plus a folder name field, through `FolderPath`
  - Tags (a NavigationLink to TagPicker, showing the tag labels)
- `MovieEditForm`: the same structure, with Monitored, Minimum Availability (Announced, In Cinemas, Released), Quality Profile, Path and Tags.
- Save:
  - Disabled while the draft is empty.
  - When `pathChanged`, it asks with a confirmationDialog "Move files to the new folder?", with buttons Move, Don't Move and Cancel.
  - On success it dismisses and shows a banner "Saved \(title)".
  - Swiping the sheet down is disabled while there are unsaved changes.
  - The sheet carries its own `.feedbackBanner()`.
- Detail ••• menus gain:
  - "Edit" (pencil) at the top.
  - "Open Web UI" (safari). It opens `WebLink.media("series"|"movie", slug:)` at `session.connection.baseURL`, and only shows when `titleSlug` is present.

- [ ] **Step 1:** Build the forms and the menu items. Push, and expect CI to pass (build plus the full suite).
- [ ] **Step 2: Commit:** `feat: Edit Series and Edit Movie forms with tags and move, Open Web UI from details`

### Finish
- [ ] Final whole-branch review: an opus reviewer using code-reviewer.md, the review package, and this plan's Review Focus. Re-grade the findings. Fix Critical and Important ones with a failing test first. Defer minors.
- [ ] Tick this plan, fast-forward `main`, dispatch a build, and copy the plan to `/mnt/project-files/foyer/`.
