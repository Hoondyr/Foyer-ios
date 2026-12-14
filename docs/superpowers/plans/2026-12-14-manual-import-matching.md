# Manual Import matching, search and order, plus the Missing reload loop (plan)

**Status:** built on `fix/manual-import-matching`. The person tested the Manual Import changes and was happy with them; the season monitor follow-up below is waiting for a test.

**Asks (the person, 2026-12-14):**
1. A screen recording: Missing, opened from the Library's Lists menu, kept flashing (title without its count, empty toolbar pill, rows blanking and posters falling back to placeholders) and was slow to open a series.
2. In Manual Import, ticking a language left "Unknown" ticked next to it.
3. Manual Import needs a search, a sensible order, and Sonarr-style matching: pick the series and the episodes are matched from the filename. A folder of 136 files showed every file as "No series chosen · Unknown · Unknown".
4. Nothing should start ticked, as in Sonarr's own Manual Import.

## Causes (systematic debugging)

- **Missing loop.** The Lists menu (shown when Bazarr adds Missing Subtitles) pushed Missing with `navigationDestination(item:)` inside a `NavigationStack(path:)`. A row on Missing then pushes a value route onto the path, and SwiftUI kept rebuilding the item-pushed screen: fresh `@State`, so `MissingList` went back to idle and reloaded, over and over. Screens pushed with `NavigationLink(value:)` (Lidarr, or no add-ons) don't do this.
- **Nothing matched.** Sonarr's `GET manualimport?folder=` skips parsing when it can't tell the series from the folder name and the folder holds more than 100 video files (`ProcessDownloadDirectory` in Sonarr's `ManualImportService`): every file comes back with quality Unknown, language Unknown and no series. Sonarr's web UI shows the same. Picking a series re-checks the file (`POST manualimport` with the series and no episodes), and Sonarr then parses the filename for that series. Our merge kept "Unknown" because it only filled empty fields, and the single-file editor only re-checked after Save, so the season and episodes had to be picked by hand.

## Decisions

- Library roots hand down `libraryPush` (environment), which appends a route to their path. The Lists menu pushes `MissingRoute` or `ExtraListRoute(id:)`, and Missing's long-press Open pushes its own route. No more `navigationDestination(item:)` for these.
- Unknown (language id 0) can't sit next to another language: ticking a language unticks Unknown, ticking Unknown unticks the rest. Applies to every language picker (Manual Import and Edit File).
- No auto-matching of big folders (the person chose this over asking Sonarr to parse each filename). Files stay as Sonarr sends them until a series is picked.
- Picking a series in the file editor re-checks that file at once and fills season, episodes, quality, languages and release group from Sonarr's answer, keeping anything the person already set. A spinner shows in place of Season while it checks.
- A re-check's quality and languages replace "Unknown" (but never a quality or language the person picked).
- The file list is sorted A to Z by name (natural order, like the web UI's default) and has a search bar that matches the name or the match line. While searching, Select All becomes Select Shown. The header reads "12 of 136 files · 3 selected".
- Nothing starts selected (the person, 2026-12-14). A file becomes selected when a re-check comes back clean, as before.

## Follow-up: season and episode monitoring under an unmonitored series

The person found that on a series that isn't monitored, a season could still be unmonitored (but not monitored), and asked that neither be possible. Foyer had copied Sonarr's web UI, which disables the toggle only when the series and the season are both unmonitored. Now `MonitorRules.canToggle` is just "the series is monitored", for seasons and episodes alike (they share the rule), on the header button, the long-press menu and the episode rows.

## Tests

`LanguageSelectionTests` (Unknown is exclusive); `ManualImportModelTests`: nothing starts selected, A to Z order, search by name and series, Select Shown, a re-check replaces Unknown quality and language and fills season and episodes, a picked quality and language survive a re-check. `MonitorRulesTests`: no season or episode toggles under an unmonitored series.

## Merge note

The parity spec copy in the project files has this as Delivery step 21 and in "Decisions made while building". Copy those lines into the repo's spec when merging, after the other open branches.
