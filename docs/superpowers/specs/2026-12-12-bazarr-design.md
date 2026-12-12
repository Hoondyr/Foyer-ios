# Bazarr: design

Roadmap step 14 (Bazarr half). Follows `docs/superpowers/specs/2026-12-11-navigation-design.md` ("How each later service slots in") and `docs/modules/adding-a-service.md`.

## Why

The person runs Bazarr next to Sonarr and Radarr to get subtitles. Today they have to open Bazarr's web UI to see which episodes or movies are missing subtitles, or to fix one. Foyer should show subtitles where the person already is (the show and movie screens) and let them fix a gap in a couple of taps. Bazarr is not a library: it has no Library section of its own.

## Goals

1. **Movies: a Subtitles card directly below the Files card**, in the same card style (the person, 2026-12-12).
2. **Series (the person picked A + B, 2026-12-12):**
   - **A. Tags on episode rows.** Each episode row shows small subtitle tags (for example `EN`). A missing wanted language shows as a red X tag. Long-pressing an episode adds **Subtitles**, which opens a sheet with that episode's Subtitles card.
   - **B. A Subtitles screen**, like Files: opened from the series' ⋯ menu (whole series) and from a season's long-press menu (that season). It lists seasons, then episodes with their tags, with a Search button per episode and Search Missing for everything shown.
3. **The Subtitles card** (movie, and the episode sheet) shows:
   - One row per subtitle Bazarr knows: language name, Forced / HI badges, and whether it's an external file or embedded in the video.
   - One row per wanted language that's missing, with a red X and a Search button.
   - Header buttons: **Search** (search all missing) and **Manual Search** (Bazarr's provider results; pick one to download).
   - Long-press an external subtitle: **Sync** (Bazarr's sync to the audio) and **Delete** (confirmation first).
   - The item's **language profile**, which can be changed (a profile is what tells Bazarr which languages are wanted; with none, nothing is wanted). Bazarr sets profiles per series, not per episode, so the episode sheet shows the series' profile and says that a change applies to the whole series.
4. **Missing Subtitles lists** (navigation design decision 5): Series and Movies each get a "Missing Subtitles" list next to Missing (from Bazarr's wanted lists), with Search per row and Search All. With two extra lists the toolbar button becomes a menu.
5. **Linking.** A Bazarr server is set up in Settings like any server (URL, fallback URL, API key). Its server form adds **Sonarr server** and **Radarr server** pickers saying which of the person's servers this Bazarr serves. Default: the only one of that kind; "None" is allowed. Bazarr's subtitles only show on screens of the linked servers.

## Non-goals

- Uploading a subtitle file from the phone, translating, editing subtitle contents (timing, OCR fixes), Bazarr's settings, providers and system pages. These stay in Bazarr's web UI, reached through web links in Settings.
- Bazarr history and blacklist screens.
- Mass-editing language profiles from the Library's Select mode (could come later).
- Several Bazarr servers for one Sonarr/Radarr server. One Bazarr per linked server; if two are linked to the same server, the first one wins.

## Anti-goals

- Slowing down the series or movie screen: Bazarr data loads alongside, never before. If Bazarr is unreachable, the screen looks as it does today plus a quiet error line in the Subtitles card (movie) or no tags (series), never a blocking error.
- Screens that look bolted on: the card matches the Files card; tags match the existing episode row style.

## Constraints

- All standing rules: no swipe actions, plain button names, X for negatives, `FeedbackCenter`, test first on CI, no third-party code.
- `Core` and `SharedUI` never import Bazarr, Sonarr or Radarr targets. Sonarr and Radarr screens never import Bazarr.
- Saved data keeps working: the new link field on a server is optional.

## Approaches (how the Bazarr parts get into the Sonarr and Radarr screens)

1. **An optional `ServiceModule` hook returning a "detail add-on" for a given Sonarr or Radarr server** *(chosen, builder's call; the person handed over the how)*. `SharedUI` defines small neutral types (which server, which movie / series / episode). The Sonarr and Radarr screens ask the registry for add-ons for their server and place the views the add-on returns (a movie section, an episode tag row, an episode sheet, a series screen, extra lists). Bazarr implements it. Any later service that decorates items (for example a future Plex "watched" add-on) can use the same hook.
2. *Build Bazarr views inside SonarrUI and RadarrUI.* Dropped: breaks the module rule and couples arr screens to Bazarr.
3. *A data-only hook (Bazarr returns subtitle data, Sonarr and Radarr draw it).* Dropped: every arr screen would need to know subtitles, and the card's actions (search, sync, delete) would leak into them.

## Server facts (checked against Bazarr's source, master as of 2026-10)

All paths under `/api/`; key in the `X-API-KEY` header (HTTP headers are case-insensitive, so the shared `X-Api-Key` works). Ids are the Sonarr/Radarr ids.
- `GET system/ping` (no key): reachability. `GET system/status`: version for Test Connection.
- `GET movies?radarrid[]=…` → `data[]` with `subtitles[]` (`name, code2, code3, path, forced, hi, file_size`; `path` null = embedded), `missing_subtitles[]`, `profileId`.
- `GET episodes?seriesid[]=…` (or `episodeid[]=…`) → same shape per episode with `sonarrEpisodeId`, `season`, `episode`.
- `GET series?seriesid[]=…` → `profileId`, counts.
- `PATCH movies/subtitles` / `PATCH episodes/subtitles` (`radarrid` or `seriesid`+`episodeid`, `language`, `forced`, `hi`): search and download one language.
- `PATCH movies?radarrid=…&action=search-missing`, `PATCH series?seriesid=…&action=search-missing`: search all missing.
- `GET providers/movies?radarrid=…`, `GET providers/episodes?episodeid=…`: manual search results; `POST` the same path with `provider`, `subtitle`, `hi`, `forced`, `original_format` to download one.
- `DELETE movies/subtitles` / `DELETE episodes/subtitles` (`language`, `forced`, `hi`, `path`): delete one.
- `PATCH subtitles` with `action=sync`, `language`, `path`, `type`, `id`: sync one.
- `GET system/languages/profiles`: profiles. `POST movies` / `POST series` with `radarrid`/`seriesid` and `profileid` (`none` clears): set a profile.
- `GET movies/wanted`, `GET episodes/wanted` (`start`, `length`): Missing Subtitles lists.

The plan re-checks each request's exact parameters (query vs form) against the source before writing the client.

## Left to the builder

- The exact hook shape and type names, as long as `SharedUI` stays neutral.
- Tag styling, within "matches the episode row".
- How the Subtitles card shows "Bazarr not reachable" (an error line inside the card).
- How long Search waits: Bazarr's single-language search answers when done; search-missing starts a background job, so show "Searching…" then reload the card after it returns.
