# Manual import editor: design

**Status:** full design. The approach was chosen in the thread on 2026-12-09.

## Why
Downloads sometimes finish but can't be imported. Common causes:
- The release didn't match the series or movie.
- The episode numbering is off.
- The file isn't an upgrade.
- A sample sits next to the real file.

Today the only fix is the web UI. The person wants to fix this from the phone with a full editor, like the web UI, not just "import as detected". They chose this over the smaller option on purpose.

## Goals
- Open from the ••• menu of any Activity item for Sonarr or Radarr. "Manual Import…" is always there and shows as the first action when the item is waiting or blocked on import.
- List every file the server finds for that download, with its current match, quality, languages, release group, size and rejection reasons.
- Edit any file:
  - **Sonarr:** series, season, episodes, quality, languages, release group.
  - **Radarr:** movie, quality, languages, release group.
- Select several files and set the series/movie, season, quality or languages for all of them at once.
- After an edit, ask the server to re-check the file, so its rejections are current.
- Import the selected files with a chosen mode (Move Files or Hardlink/Copy Files; no Auto and no default, see the 2026-12-12 update below). Follow the import command in the feedback banner. Refresh Activity when it finishes.

## Non-goals
- ~~Importing from an arbitrary folder.~~ *Changed by the person on 2026-12-11: folder import is added in Phase 3c (Missing), from a Manual Import button on the Missing screen, with a folder picker, Interactive Import and Move Automatically. See `docs/superpowers/plans/2026-12-11-parity-3c-missing.md`.*
- Deleting files from disk.
- Editing custom formats or indexer flags. These are passed through unchanged.

## Anti-goals
- Importing something the person didn't select or can't see. A file is only imported when its checkbox is on.
- Silently importing a file that still has rejections, without the person seeing them. The import button stays enabled, as in the web UI, but the confirmation lists every selected file that still has a problem.

## Approaches
- **A. File list plus an edit sheet (chosen).** One card per file, with a checkbox, the current match, problems in red, and a tap to edit. Selecting several files enables bulk "Set…" actions. The bottom bar has the Import button and the mode.
- B. Inline editing in each row, like the web table. Rejected: it's cramped on a phone and the pickers fight each other.
- C. A step-by-step wizard, one file at a time. Rejected: it's slow for a 12-file season pack.

## Screens
- **File list (a sheet from Activity).**
  - Title: the download's title.
  - Each card shows:
    - a checkbox
    - the file name (relative path)
    - the size
    - the match line: "Show · S1 · E5–E6" for Sonarr, or "Movie (2001)" for Radarr
    - quality, languages and release group
    - rejection reasons in red
  - Files with no rejections start checked. Files with rejections start unchecked.
  - Toolbar: Select All / None, and a "Set for Selected" menu (series or movie, season, quality, languages).
  - Bottom bar:
    - "Import N Files" (disabled at 0).
    - A mode menu: Move Files, Hardlink/Copy Files. Nothing is chosen at first and Import waits for a choice (2026-12-12).
- **File editor (pushed or sheet, a native Form).**
  - **Series or movie:** a searchable picker over the person's library.
  - **Season (Sonarr):** a picker of the series' seasons.
  - **Episodes (Sonarr):** a multi-select list of that season's episodes, showing number, title and whether each has a file.
  - **Quality:** a picker over all qualities from the server's quality definitions.
  - **Languages:** a multi-select over the server's languages.
  - **Release group:** a text field.
  - Saving re-checks the file with the server and updates its rejections.
- **Confirm.** If any selected file still has rejections, ask first: "Import 2 files with problems?" and list them.

## API (both v3)
- **List files.** `GET api/v3/manualimport?downloadId=<id>&filterExistingFiles=false`
  - Sonarr adds `seriesId` and `seasonNumber` when they're known from the queue record. Radarr adds `movieId`.
  - The download ID comes from the queue record's `downloadId`, which has to be added to the queue models.
- **Re-check.** `POST api/v3/manualimport` with a list of reprocess items, and the server sends back the updated items.
  - Sonarr fields: path, seriesId, seasonNumber, episodeIds, quality, languages, releaseGroup, downloadId, indexerFlags, releaseType.
  - Radarr fields: path, movieId, quality, languages, releaseGroup, downloadId, indexerFlags.
- **Import.** `POST api/v3/command` with `{"name":"ManualImport","importMode":"move|copy","files":[…]}`.
  - Sonarr file: path, folderName, seriesId, episodeIds, quality, languages, releaseGroup, indexerFlags, releaseType, downloadId.
  - Radarr file: path, folderName, movieId, quality, languages, releaseGroup, indexerFlags, downloadId.
  - Follow it with the existing command tracker and banner. Success text: "Imported N files".
- **Pickers.**
  - Qualities: `GET api/v3/qualitydefinition`, which gives `quality {id, name}`.
  - Languages: `GET api/v3/language`.
  - Series or movies: the library list.
  - Episodes: `GET api/v3/episode?seriesId=`.
- **Quality and languages travel as JSON.** The `quality` object (with `revision`) and `languages` are kept as raw JSON from the server and sent back unchanged, unless the person picks a new quality. A new quality is sent as `{"quality": {id, name, …from the definition}, "revision": {"version": 1, "real": 0, "isRepack": false}}`.

## Structure
- **Shared (LibraryManagerCore):**
  - The import file model, decoded with rejections (the same rejection format as releases).
  - Import mode.
  - The selection and bulk-edit logic as a pure, testable `ManualImportModel`.
- **Per service:** the client calls, plus a `ManualImporting` protocol for list, reprocess and import, plus each service's own matching fields (Sonarr: series, season, episodes; Radarr: movie).
- **SharedUI:** Activity's ••• menu gains "Manual Import…".
  - The item carries `downloadID: String?` and `needsImportAction: Bool`.
  - The screen comes from a new `ServiceModule` hook, `manualImportView(for item: ActivityItem, instance:, context:) -> AnyView?`. It works like the calendar's `detailView`. *(Builder's call: Core and SharedUI can't see LibraryManagerCore, so the hook keeps the module layering.)*
  - `needsImportAction` is true when the tracked state is `importPending`, `importBlocked` or `failedPending`, or the status is `warning`.
- **LibraryManagerUI:** the file list and the shared parts of the editor. The Sonarr- and Radarr-specific match editors live in SonarrUI and RadarrUI.

## Versions
- Supported: Sonarr v4 and later, and Radarr v5 and later. These are the person's servers, and they're the shapes used above: `languages` arrays, the re-check POST and `releaseType`. *(Builder's call.)*
- On an older server, the list or re-check call fails. The editor then shows the server's error with a "Use the web UI for this server" note. Nothing is imported.

## Selection after edits *(builder's call)*
- When a file is edited (on its own, or through "Set for Selected"), each changed file is re-checked.
- If the re-check comes back clean, the file becomes checked. The person just fixed it, so they mean to import it.
- If it still has problems, its checkbox stays as the person left it.
- Changing the season clears the episodes picked for that file.
- The sheet closes once the import command is accepted. The banner follows it to the end.

## Constraints
- No third-party dependencies. Swift 6, iOS 27, typed throws. CI is the authority.
- No swipe actions anywhere (the person's standing preference). Use buttons and long-press menus.
- Give haptics and banner feedback through the existing FeedbackCenter.

## Left to the builder
- The exact layout of the card and the form.
- Whether the editor is pushed or shown as a sheet.
- The empty and error views, as long as they follow the existing ContentUnavailableView style.

## Update 2026-12-12: no Auto mode
The person asked to drop "Auto", which Radarr's own Manual Import doesn't offer, after an import moved files they expected to be hardlinked. The mode menu now has only Move Files and Hardlink/Copy Files, nothing is preselected, and Import stays disabled with "Choose Move or Hardlink/Copy" until one is picked. Applies to Sonarr and Radarr alike. Failed imports show the server's message without the .NET exception name.
