# Services shaped like Sonarr and Radarr

Read [adding-a-service.md](adding-a-service.md) first. Its steps and house rules all apply. This guide covers what changes when the new service shares the *arr API shape: what you can reuse from `LibraryManagerCore` and `LibraryManagerUI` as is, what needs a small change first, and what differs.

Paths are relative to `Packages/Modules/`.

## Is it arr-shaped?

It is when it has most of these:

- An `X-Api-Key` header and `GET /ping` answering `{"status": "OK"}`.
- `system/status`, `tag`, `command` and `command/{id}` under one API version prefix.
- `PUT` replaces the whole resource.
- Paged lists as `{page, pageSize, totalRecords, records}`.

Two kinds of arr-shaped services matter here:

- **Library arrs:** Lidarr (music) and Readarr (books). They manage a library of items with files, quality profiles, root folders, a queue, history, calendar and Wanted → Missing, just like Sonarr and Radarr.
- **Arrs that aren't libraries:** Prowlarr. It manages indexers and searches them for the other arrs. It has no files, profiles, root folders, queue, calendar or Missing.

`Core` already speaks the arr connection model: `X-Api-Key` in `HTTPClient`, `/ping` in `URLProber`, and the API key in `Connection`. So an arr-shaped service needs no sign-in change. A library arr adds a Library section (navigation spec). Prowlarr has no agreed place yet, see below.

## Step 0: the API version prefix (small change, do it first)

`ManagerAPI` (`Sources/LibraryManagerCore/ManagerAPI.swift`) hard-codes `api/v3/`, and so do a few paths in `BulkEdit.swift`, `CoverImages.swift`, `ImportFolders.swift` and `MediaTag.swift`. Sonarr and Radarr use v3. Prowlarr, Lidarr and Readarr use **v1**. Check each against the service's source.

Before reusing any shared endpoint, make the version a parameter:

1. Give each shared endpoint (or `ManagerAPI` as a whole) an `APIVersion` with a default of v3, so Sonarr and Radarr don't change.
2. Add a test that each existing Sonarr and Radarr endpoint still sends `api/v3/...`. The current client tests already pin most paths; run them.
3. Add a test that the new service's calls send `api/v1/...`.

Don't copy `ManagerAPI` into the new target with v1 paths. Two copies drift apart.

## Reuse as is

These need nothing beyond Step 0:

| Piece | Where | Use |
|---|---|---|
| Lenient models, raw-JSON `patch` | `ManagerModels.swift`, `HTTPClient.patch` in `ManagerAPI.swift` | Safe writes and lenient arrays |
| `SystemStatus` | `ManagerModels.swift` | `testConnection` returns its `version` |
| `ArrStatusSource` | `ArrStatusSource.swift` | Return it from `statusSource(for:context:)` with the kind's `APIVersion`: version, update and `health` warnings on the Overview |
| Commands: `ManagerAPI.command`, `commandStatus`, `commandID(from:)`, `CommandTracker`, `CommandStatus`, `CommandOutcome` | `ManagerAPI.swift`, `CommandTracker.swift`, `Release.swift` | Start a server command and follow it |
| Banner words: `CommandFeedback`, `SearchFeedback` | `CommandFeedback.swift`, `SearchFeedback.swift` | With `FeedbackCenter.command` / `.search` (`Sources/LibraryManagerUI/SearchFeedback+Run.swift`) |
| Tags: `MediaTag`, `TagSource`, `TagPicker`, `BulkTagsSheet` | `MediaTag.swift`, `Sources/LibraryManagerUI/MediaEditSheet.swift`, `BulkEditViews.swift` | Every arr has `tag` |
| Paging: `PagedRecords`, `MissingList`, `MissingPagingRow` | `History.swift`, `MissingList.swift`, `Sources/LibraryManagerUI/MissingPagingRow.swift` | Any paged list, not only Missing |
| History: `HistoryFields` and `historyItem(...)` | `History.swift` | Map records to the shared `HistoryItem` for Activity's History (`HistorySource` in `Sources/Core/Aggregation/HistoryItem.swift`) |
| Queue status: `activityStatus(status:trackedDownloadState:)`, `TimeLeftParser` | `ActivityStatusMapping.swift`, `TimeLeftParser.swift` | Map queue records to `ActivityItem` |
| Select mode and bulk UI: `SelectableRow`, `BulkActionButtons`, `BulkChoiceSheet`, `BulkDeleteSheet` | `Sources/LibraryManagerUI/BulkEditViews.swift` | Any list with a mass editor |

## Reuse for library arrs (Lidarr, Readarr)

These assume a library with files. They fit Lidarr and Readarr once Step 0 is done. Each needs the service's own resource names, and some need small changes:

- **Files:** `MediaFile`, `FileText`, `FileCard`, `FileDetailsScreen`, `FileEditDraft` / `FileEditForm`, `FileSelection` and the file delete confirmation.
  - `FileResource` in `ManagerAPI.swift` names `episodefile` and `moviefile`. Add a case such as `trackfile` or `bookfile`.
  - Lidarr and Readarr files carry media-specific fields (tracks, audio quality). Map what fits into `MediaFile`. Keep the rest as raw JSON.
- **Adding items:** `AddMediaOptionsModel`, `AddMediaOptionsForm`, `AddMediaSearchScreen`, `FolderPath`, `QualityProfile`, `RootFolder`. Lidarr and Readarr also have metadata profiles, which need an extra picker.
- **Edit and mass edit:** `MediaEditLists`, `MediaEditSheet`, `MediaPathRows`, `TagMode`, `MediaDeletePrompt`. The editor endpoints follow the same pattern (`artist/editor`, `author/editor`).
- **Release search:** `Release`, `ReleaseList`, `ReleaseFilter`, `ReleaseSearching`, `InteractiveSearchScreen`, `ReleaseCard`, `ReleaseFilterSheet`. Implement `ReleaseSearching` for the service's item, as `EpisodeReleaseSearch` and `MovieReleaseSearch` do. Check `Release` against the service's release resource first.
- **Several servers (12b):** the library model takes `[ServerClient<any <Name>Servicing>]` and holds `Served<Item>` rows (see `SeriesLibraryModel` and `MovieLibraryModel`). Merged sorting breaks ties by server name. `MissingList(servers:pageSize:order:load:)` merges Missing across servers with `MissingMerge`, which needs the service's own Missing order as a complete comparison (`Episode.missingOrder`, `Movie.missingOrder`). Search All with several servers starts one command per server.
- **Rename and manual import:** `RenamePreview`, `RenameFilesSheet`, `ManualImportFile`, `ManualImportModel`, `ManagerManualImporter`, `ManualImportScreen`, `ImportFolderSheet`.
  - `ImportKind` names `series` and `movie`. Add cases.
  - `ManualImportFile` uses Sonarr's and Radarr's field names. Check the service's `manualimport` resource and map its differences.
  - Import modes are `ImportMode.copy` ("Hardlink/Copy Files", the default) and `.move` ("Move Files"), as in Radarr's own UI. There is no "Auto". Import Automatically sends `importMode: "copy"` with the scan command (`ImportKind.scanCommand`), so it never moves files (the person, 2026-12-12).
- **Wanted → Missing:** `MissingList` plus the service's own `wanted/missing` sort keys and search-all command name (`MissingEpisodeSearch` and `MissingMoviesSearch` today).
- **Library list and grid:** the list screen goes in the Library as a `LibrarySection`. Put `LibrarySwitchRow()` as the list's first row (`listHeaderRow()`) and at the top of the grid, add `.librarySwitchInset(<nothing on screen>)` for loading, failed and empty states, and end Select mode when `isLibrarySectionActive` turns false. Offer List and Grid with `LibraryLayout` in Sort and Filter, stored once for all sections as `library.layout`, and build cards with `PosterCard` and `posterGridColumns` (see `SeriesListScreen` and `MovieListScreen`).
- **Detail header:** the poster, title and facts line, then the quality profile as a `ProfileChip` that opens Edit (`QualityProfile.name(of:in:)`).
- **Empty filters:** `FilterEmptyText` with a Show All button, as in `SeriesListScreen`.
- **Images:** `CoverImages.source(_:type:connection:)` for posters. `PosterView` loads again, sharper, when a card grows. Lidarr and Readarr use cover types like `cover`, so check the cover types the service sends.

### What Lidarr taught (14a/14b)

Lidarr is built (`LidarrCore`, `LidarrUI`); read it before Readarr. Points that weren't obvious from Sonarr and Radarr:

- **Covers:** the server hands out its local cover URL even when its own download failed, so it can answer 404. `ImageSource` carries `fallbacks`, and `CoverImages.source` falls back to the public `remoteUrl`. Use `resizedHeight:` for the server's small copies (`poster-500.jpg`, `cover-500.jpg`), as the web UI does. Lookup results load the public copy first, with the server's `MediaCoverProxy` as fallback.
- **Files:** `trackfile` has no `relativePath` and no languages; `FileCard` shows the file name. Audio facts come as text (`audioBitRate: "320 kbps"`, `audioBits`, `audioSampleRate`), and "0 kbps"-style values mean unknown. Use `FileEditForm(showsLanguages: false)`.
- **Editing file quality:** there's no `PUT trackfile/bulk`. `PUT trackfile/editor` replaces the whole quality, revision included, so send one request per revision (`updateTrackFiles(_ files:_:)`), or Proper/Repack is lost.
- **Manual import:** files carry artist, album, `albumReleaseId` (the edition) and tracks. Send null, not 0, for an unknown album or release; the server then matches the edition and the tracks itself on re-check. Load track choices by edition (`track?albumReleaseId=`), never by album, or picks can belong to another edition. The scan command is `DownloadedAlbumsScan`.
- **Rename:** previews carry `trackFileId`; the command is `RenameFiles {artistId, files}`.
- **Missing:** albums, `MissingAlbumSearch`, sorted by `releaseDate` (newest first, undated last).

Copy `RadarrCore` and `RadarrUI` as the structure to follow. Radarr has one item level (movie), which is closer to Readarr books than Sonarr's series, season and episode levels. Lidarr has artist, album and track levels, closer to Sonarr.

## What differs: Prowlarr, worked through

Prowlarr is arr-shaped but not a library. Reuse the connection, commands, tags, paging and history pieces above. Build the rest in `ProwlarrCore` / `ProwlarrUI` without the library types.

**Before building, confirm every endpoint below against Prowlarr's source (`src/Prowlarr.Api.V1`).** These are the expected shapes, not checked facts.

| Prowlarr | Expected API (v1) | In Foyer |
|---|---|---|
| Connection test | `GET api/v1/system/status` | `testConnection` → `SystemStatus.version` |
| Indexers | `GET api/v1/indexer`, `PUT api/v1/indexer/{id}` | A list screen. Enable, disable and edit go through the raw-JSON `patch` (indexer settings are large and service-specific, so never model all of them) |
| Indexer test | `POST api/v1/indexer/test` | A row action, with the result in the banner (an X when it fails) |
| Search | `GET api/v1/search?query=&categories=&indexerIds=` | A search screen. Results resemble `Release` but have their own fields. Make a `ProwlarrRelease` model rather than stretching `Release` |
| Grab | `POST api/v1/search` with the result | A row action, through `feedback.run` |
| History | `GET api/v1/history` (paged) | A `HistorySource` for Activity's History, with Prowlarr's event types mapped to `HistoryEvent` (add cases only when the meaning is new; the rest go to `.unknown`) |
| Stats | `GET api/v1/indexerstats` | A read-only detail section |
| Apps (the arrs it syncs to) | `GET api/v1/applications` | Read-only list. Editing goes to the web UI |
| Tags | `api/v1/tag` | Shared tag pieces after Step 0 |
| Commands | `api/v1/command` | Shared command tracking after Step 0 |

Not applicable to Prowlarr. Return `nil` or leave these out: `calendarSource`, `activitySource` (Prowlarr has no download queue), `detailView(mediaID:...)`, `manualImportView`, files, quality profiles, root folders, Missing, rename.

**⚠ Where Prowlarr appears isn't decided.** The navigation spec gives a place to library services (Library sections), Bazarr (inside the detail screens) and Beszel, Portainer and SSH (a Servers tab). It doesn't cover Prowlarr. Ask the person before building, and don't add a tab of its own without their decision.

Web links (`ServiceKind.webLinks`): the parts of Prowlarr's settings the app won't cover, such as indexer proxies, download clients, notifications and system. Check the web UI's routes for the exact paths.

## Checklist (in addition to adding-a-service.md)

- [ ] Shared endpoints take an API version; Sonarr and Radarr still send `api/v3` (tests green).
- [ ] Only the pieces the service really has are reused. Library pieces aren't forced onto a non-library service.
- [ ] Shared enums (`FileResource`, `ImportKind`, `HistoryEvent`) gained cases only where needed, each with a test.
- [ ] Every endpoint checked against the service's source and written in the plan's server facts.
- [ ] Where the service appears follows the navigation spec, or the person agreed it (Prowlarr).
- [ ] Several ticked servers work for the library and Missing, with the service's own Missing order.
