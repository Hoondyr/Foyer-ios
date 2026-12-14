# Pull to refresh asks the download client (plan)

**Status:** asked for by the person 2026-12-14, built on `feat/queue-refresh`.

**Ask (the person, 2026-12-14):** pulling to refresh showed the server's stale queue. In the web UI the Queue's Refresh button makes Sonarr/Radarr check the download client at once. Foyer's pull to refresh should do the same, on Activity and on the series, movie, artist and album screens ("downloads in details … would also get fixed in there?").

**What it does:** pull to refresh first sends the `RefreshMonitoredDownloads` command (what the web UI's Queue refresh sends, checked in Sonarr, Radarr and Lidarr's frontend source 2026-12-14), waits for it to finish (checking every 0.5 s, at most 10 s), then reloads. On Activity every enabled server does this at once. Failures are quiet; the reload after it shows any problem. The 5-second background poll does not send the command, only a pull does.

**Pieces:**
- `ActivitySource.refreshFromDownloadClients()` in Core, with a do-nothing default for sources that have no such command.
- `refreshDownloadClients(start:status:tracker:)` in LibraryManagerCore (CommandTracker underneath).
- `refreshMonitoredDownloads() -> Int?` on the Sonarr, Radarr and Lidarr clients (Lidarr on v1).
- `refreshFromDownloadClient()` on the series, movie, artist and album detail models; their pull to refresh calls it before reloading.

**Tests:** client command bodies, helper waits for the command and skips when there's no id or the start fails, series model call order (refresh, command status, queue).
