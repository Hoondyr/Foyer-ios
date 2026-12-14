# Purple bar for downloads in the Library (plan)

**Status:** asked for by the person 2026-12-14, built on `feat/library-downloading`.

**Ask (the person, 2026-12-14):** "can we also have the bar be purple like the webui has, the one on the library screen."

**What it does:** while anything of a series is in the download queue, its progress bar in the Library (list and grid) is purple, as in Sonarr's series index. A movie in the queue reads "Downloading" in purple in place of its file status (list and grid), as in Radarr. Artists get the same purple bar, for consistency. Purple is Activity's downloading colour. Any queue entry counts (queued too), as in the web UIs.

**How:** each library model reads every ticked server's queue on each load (`queuedItems(on:queue:item:)` in LibraryManagerCore) and keeps `downloading: Set<ServedID>`. A server whose queue fails adds nothing. The Library doesn't poll; pull to refresh or coming back reloads it. Queue records now also decode top-level `seriesId` (Sonarr) and `artistId` (Lidarr).

**Tests:** Sonarr and Radarr library models mark exactly the queued items; unmatched records are ignored.

## Round 2 (the person, 2026-12-14)
"It doesn't show … the bar may be purple but it's empty": a show with no files had a purple but empty bar. Sonarr's web UI fills its bar with files only too, but writes "(+N downloading)" next to it. Foyer now fills the bar with files plus the episodes in the queue that have no file yet (an upgrade of an episode that has a file doesn't add), so it shows, and the list row reads "0/12 +2". `downloading` is now `[ServedID: Int]`: the count of new episodes for Sonarr, 0 for movies and artists.
