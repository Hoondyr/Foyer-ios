# Downloads on detail screens — design

**Status:** approved by the person 2026-12-14 ("Yea sounds good"). Short design (a small change).

## Why
A show's detail screen said "Missing" for episodes that Activity showed downloading or queued (screenshots, 2026-12-14). The detail screens only look at files on disk and never ask the server's queue. The person wants the detail screen to tell the truth about what is on its way.

## What the person sees
- **Episode rows** (show detail): in place of "Missing", the Activity status in Activity's colours: "Downloading 34% · 52s left" in purple with a thin progress bar under the row text, "Queued" in grey, and Importing, Paused, Needs Attention and Failed the same way. An episode with a file keeps its green quality line.
- **Season header:** "1 of 12 episodes · 1 downloading" (or "· 3 queued" when nothing in the season is downloading).
- **Movie screen:** the Files section shows the same status line and progress bar where it says Missing now.
- **Album screen** shows the status line and bar under the header facts; **album rows on an artist screen** show it in place of the track count line's colour state (the status line is added under it).
- **Live:** while a detail screen is open it asks for that one show's, movie's or artist's queue every 5 seconds, like Activity. When an item leaves the queue (imported or removed), the screen reloads once so the row turns green by itself.
- **No new buttons.** Managing a download stays in Activity.

## Non-goals / anti-goals
- No queue state on library lists or posters (not asked).
- No cached queue; a failed queue call keeps the last known state quietly (no error banner for a background poll).

## Approaches
1. **Per-item queue endpoint** (`GET queue/details?seriesId=` / `?movieId=` / `?artistId=`), polled every 5 s while the screen is open. Small answers, exactly what the web UI's detail pages use. **Picked.**
2. Reuse the full `queue` call and filter on the phone: one call shape, but fetches every download every 5 s on every open screen.
3. Share Activity's poll through the environment: no extra calls, but Activity only polls while its tab is on screen and Core/SharedUI must stay free of service types.

## Builder notes
- One shared value `DownloadState` (Core): status, progress, time left, size. When several queue records point at one item, the one with the highest-priority status (Activity's sort rank) wins.
- Endpoints verified against server source on 2026-12-14: Sonarr `api/v3/queue/details?seriesId&includeEpisode`, Radarr `api/v3/queue/details?movieId`, Lidarr `api/v1/queue/details?artistId` (album included by default). Records carry top-level `episodeId`, `movieId`, `albumId`.
