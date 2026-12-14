# Lidarr: Design

**Status:** approved by the person on 2026-12-12 (shape, two test builds, artist-only Add search). This is roadmap step 14 of `2026-12-09-management-parity-design.md`, built in parallel with Bazarr. Where this spec and its "Decisions made while building" section differ, the decisions section wins.

## Intent and the why
The person runs Lidarr next to Sonarr and Radarr and wants to manage their music from Foyer the same way they now manage shows and movies, without opening Lidarr's web UI for everyday work. They want it to keep the same idea as Sonarr and Radarr. Everything the app does for a series or movie should have a Lidarr counterpart, adapted to artists, albums and tracks.

## Decisions made with the person
1. **Same shape as Sonarr and Radarr** (the person, 2026-12-12): a Music section in the Library tab, with details, files, add, edit, mass edit, multi-server ticks, Missing, manual import, history, and Calendar and Activity rows.
2. **Add searches artists only** (the person, 2026-12-12): they add an artist and then pick albums from it, the usual Lidarr flow. Albums are then monitored and searched from the artist's screen. There is no album search in Add.
3. **Two test builds on one branch** (the person, 2026-12-12, picked both options): `feat/lidarr`.
   - **14a:** the Music section (list, grid, sort, filter, search, ticks), the artist and album screens, Add, Edit Artist, monitor toggles, album searches, and Calendar, Queue and History rows.
   - **14b:** files (cards, details, edit, delete), Rename, Refresh & Scan on albums, Interactive Search, manual import (queue and folder), the mass editor, and Missing.
   - Merged into main only when the person is happy with the 14b build.

## Goals
### Music section (Library)
- A third Library switch entry, **Music** (`music.note`), shown when a Lidarr server is enabled.
- Artist list and grid, like Series: poster (artist image from the server), name, album count, a track progress bar (have / wanted, same colours as Sonarr's series bar), and the server name when several servers are ticked.
- Sort: Name, Date Added, Size, Progress. Filter: All, Monitored, Unmonitored, Continuing, Ended, Missing Tracks. Search by name. All remembered, like Series.
- Several Lidarr servers can be ticked and merge, with per-server identity (`ServedID`), a banner for failing servers, and Release-build tests for the merge.
- Toolbar: Missing (14b), the server tick menu, +, Select (14b), Sort and Filter.

### Artist screen
- Header: artist image as backdrop, name, facts line (status, album count, size), the quality profile chip that opens Edit, overview.
- Albums grouped by Lidarr's album type, in this order: Album, EP, Single, Broadcast, Other. Within a group, newest release first. Each album row: cover, title, year, have/total tracks, a monitor toggle (bookmark, like seasons), and a long-press menu (Search, Interactive Search from 14b, Monitor/Unmonitor, Album Files from 14b).
- An artist-level monitor toggle in the toolbar, like series.
- ••• menu: Search Monitored, Refresh & Scan, Edit, Files (14b), Rename Files (14b), Delete.
- History section with the latest 5 events and Show All, like series.

### Album screen
- Pushed from the artist screen (and opened from Calendar and Missing).
- Header: album cover, title, artist, release date, type, track count, duration.
- Toolbar: monitor toggle, Search, and a ••• menu with Interactive Search (14b) and Files (14b).
- Tracks grouped by medium (Disc 1, Disc 2) when there is more than one. Each row: track number, title, duration, a file mark (green tick when it has a file, grey when missing), long-press File Details (14b).
- Files section (14b), like the movie screen's.
- History section for the album, latest 5 and Show All.

### Add
- + searches artists (`artist/lookup`). Rows show image, name, type and disambiguation; artists already in the library say so.
- The options form: root folder, quality profile, **metadata profile** (Lidarr only, decides which release types are tracked), Monitor (All Albums, Future Albums, Missing Albums, Existing Albums, First Album, Latest Album, None), Monitor New Albums (All, None, New), tags, and "Start Search Now" off by default (the person's earlier rule).
- With several servers ticked, + asks which server first, as Series does.

### Edit artist
- Monitored, Monitor New Albums, quality profile, metadata profile, path (root folder plus folder, asks "Move files to the new folder?"), tags. Same draft rules as Edit Series.

### Calendar and Activity
- Calendar: monitored album releases (`calendar`, with the artist), "Artist – Album" rows with the album cover, opening the album screen.
- Queue: Lidarr's queue as Activity rows ("Artist – Album", progress, time left, status colours as in Sonarr), with Remove and, from 14b, Manual Import.
- History: Lidarr's history in Activity's History, with its events mapped to the shared events (Grabbed, Imported, Download Failed, File Deleted, File Renamed, Ignored). Two Lidarr events have no shared meaning yet, so the shared list gains them: Import Incomplete (red, like Download Failed) and File Retagged. Mark as Failed on grabs.

### 14b
- **Files:** track file cards (path, quality, size, date, audio codec, bitrate, sample rate, bit depth, channels, custom formats and score, release group). File Details, Copy Path, Edit (quality and release group; Lidarr files have no languages), Delete one or many, Select mode with floating Edit N / Delete N.
  - Artist ••• Files opens a Files screen grouped by album, newest first. The album screen has a Files section.
- **Rename Files:** artist-level preview (`rename?artistId=`), as series.
- **Interactive Search:** per album (`release?albumId=`), with the shared release list, filters and grab.
- **Manual Import:** from a queue item and from a folder (Missing toolbar). Each file maps to an artist, an album and its tracks, with quality and release group. The album edition (release) is left to the server's pick.
- **Mass editor:** Select on the Music list. Monitor, Unmonitor, Quality Profile, Metadata Profile, Root Folder (asks Move files?), Tags (add/remove/replace), Monitor New Albums. Delete N with Delete Files and Add Import List Exclusion toggles. Profile, metadata profile, folder and tags only when every pick is on one server.
- **Missing:** missing albums across ticked servers, newest release first, paged. Rows: cover, "Artist – Album", release date, have/total. Search button, long-press Search, Interactive Search, Unmonitor, Open Album. Search All (`MissingAlbumSearch`) asks first. Manual Import from a folder (`DownloadedAlbumsScan`, Hardlink/Copy by default as decided on 2026-12-12).

### Web UI links (Settings)
Media Management, Profiles, Quality, Custom Formats, Indexers, Download Clients, Import Lists, Connect, Metadata, Tags, System, and Unmapped Files. Paths checked against Lidarr's frontend routes in the plan (Lidarr has no Library Import page, so Unmapped Files takes its place).

## Non-goals
- Adding a single album from search (decision 2).
- Picking an album's edition (Lidarr "releases"), retagging audio files, artist members and links, Cutoff Unmet, album studio. These stay in the web UI.
- Deleting a single album (Lidarr allows it; unmonitoring covers the everyday case). Web UI.
- Per-track monitoring: Lidarr has none.
- Playing music. Foyer manages the library; it isn't a player.

## Anti-goals
- A Music section that feels different from Series: the same toolbar, menus, banners, empty states and grid.
- Losing fields the app doesn't model. Every artist, album and file write is a raw-JSON round trip.
- Breaking Sonarr or Radarr while making the shared calls speak Lidarr's API version.
- Slowing the Library: Music loads with the other sections, as 12a decided.

## Constraints
- Every rule in `docs/modules/adding-a-service.md` and `docs/modules/arr-shaped-services.md`, and the roadmap's standing rules (no swipe actions, plain names with no "…", floating buttons with no bar, X for negatives, `FeedbackCenter`, server-only images, test first on CI, no third-party dependencies).
- Lidarr's API is `api/v1`. The shared endpoints in `LibraryManagerCore` gain an API version that defaults to v3 first (arr guide Step 0), with tests that Sonarr and Radarr still send v3.
- Lidarr v2 and later (current releases). Fields that vary are read leniently.
- Bazarr is built at the same time in another thread and edits the series and movie detail screens. Lidarr avoids those files. Shared files both threads touch (`Package.swift`, `project.yml`, `App/FoyerApp.swift`, the CI test list) get additive changes only, so either branch merges cleanly after the other.

## Approaches
- **Chosen: a `LidarrCore` / `LidarrUI` module on the shared library pieces**, copying Sonarr's structure (artist → album → track mirrors series → season → episode), with Step 0 first. The shared pieces (files, add form, edit sheet, mass editor, Missing list, release search, manual import, history and queue mapping) are reused; where they name `series` and `movie` (`FileResource`, `ImportKind`, editor paths) they gain a Lidarr case.
- Dropped: a separate copy of `ManagerAPI` with v1 paths. The arr guide forbids it, because two copies drift.
- Dropped: building Lidarr standalone without the library pieces. More code, and the Music section would drift from Series and Movies, which is the anti-goal.

## Builder's calls (for the person to check)
- Album groups and their order (Album, EP, Single, Broadcast, Other), newest first inside each.
- The album gets its own screen rather than expanding inline like seasons do, because albums have covers and up to dozens of tracks.
- Artist progress counts monitored albums' tracks (Lidarr's own `trackFileCount / trackCount`), so it matches the web UI.
- Calendar rows open the album; Missing rows open the album too.
- Missing order: release date newest first, then album title, then album id (a complete order for the multi-server merge).
- 14a ships the queue's Remove; Manual Import on a queue item comes in 14b with the editor.

## Left to the builder
- Exact layouts, following the Series and Movie screens.
- How the manual import editor's track picker is laid out.
- How the album row shows have/total (text or a small bar).

## Decisions made while building
*(Recorded here as they are made.)*
- 14a plan: `docs/superpowers/plans/2026-12-12-lidarr-14a.md` (2026-12-12). Calendar and Activity history rows open the album. The Music section sits after Movies.
- The person approved the builder's calls on 2026-12-12: the Unmapped Files web link in place of Library Import, the two new History events (Import Incomplete in red, File Retagged), and Calendar and History rows opening the album.
- 14a built 2026-12-12. The Music toolbar has + and Sort and Filter only; Select and Missing arrive with 14b. Artist images use the same 2:3 poster frame as series and movies; album covers are square.
- History's Failed filter is Download Failed only, as in Lidarr's own menu; Import Incomplete shows under All.
- The album screen is pushed from the artist screen, so monitoring an album there updates the artist's rows at once (found in the 14a review).
- 14a test feedback (2026-12-12): some artist posters stayed blank and search felt slow. Lidarr hands out its local cover path even when its own download of that cover failed, so the server answers 404 and the web UI shows a blank too. Every cover (all services, in `CoverImages`) now carries the public copy as a fallback that `ImageLoader` tries next. Lidarr posters and album covers ask for the 500px copies the web UI uses (the server answers with the full one when it has none); backdrops stay full size. Search result posters load straight from the public host, with the server's proxy as the fallback. Search itself is the same metadata lookup the web UI makes, through the person's server to Lidarr's metadata service, so its speed isn't ours to change. An artist with no poster at all keeps the placeholder, as in the web UI.
- 14b plan: `docs/superpowers/plans/2026-12-12-lidarr-14b.md` (2026-12-12). Lidarr edits files through `trackfile/editor` (it has no bulk PUT), so File Edit for music sends only the changed quality and release group. File Edit and the import editor have no Languages for music.
- Manual import for music: Artist, Album, Tracks, Quality, Release Group. Picking an album clears its tracks and edition; the re-check lets the server pick the edition and match the tracks, as the web UI does. A file stays blocked until it has an edition and tracks.
- Track file cards read "Track 3 · Title"; the artist's Files screen groups files by album, newest first. The artist ••• menu shows Files and Rename Files only when the artist has files. The album row's long-press has Interactive Search; "Album Files" is the album screen itself, which has a Files section.
- **Missing art from Deezer** (the person, 2026-12-12, after 14b testing): some artists and albums have no art in Lidarr or its web UI, because fanart.tv and the Cover Art Archive have none. Foyer fills those in from Deezer, matched by ID and never by name. This is the one agreed exception to the rule that images come only from the server.
  - **When:** only when Lidarr gives nothing Foyer can show for the item. Either Lidarr lists no image of that type, or it lists one but neither its own copy nor the public copy loads. A Lidarr image that loads is never replaced. It covers artist posters and album covers. Backgrounds (fanart) have no Deezer equivalent, so they stay empty.
  - **How:** artist: `GET https://musicbrainz.org/ws/2/artist/{foreignArtistId}?inc=url-rels&fmt=json` finds the `deezer.com/artist/{id}` link, then `GET https://api.deezer.com/artist/{id}` gives `picture_big` (500px). Album: `GET https://musicbrainz.org/ws/2/release?release-group={foreignAlbumId}&inc=url-rels&fmt=json&limit=100` finds the first `deezer.com/album/{id}` link on any release, then `GET https://api.deezer.com/album/{id}` gives `cover_big`. No Deezer link, or a Deezer placeholder (empty image hash), means no art, and the grey placeholder stays. An album with no art anywhere falls back to its artist's poster, on the album screen and in the artist's album list.
  - **Data sent:** to MusicBrainz, only the MusicBrainz ID with the User-Agent `Foyer/1.0 (iOS)`. To Deezer, only the Deezer ID, then the image URL Deezer returned. No server address, API key, names, library list or account goes to either service. Both see the phone's IP address, as with any request.
  - **Limits:** at most one MusicBrainz request per second, as MusicBrainz's rules require. Results are cached on the phone. A found image is kept for 30 days and "no art" for 7 days, then looked up again. A reply that isn't JSON (for example a bot check page) or a Deezer rate-limit error is a failure, retried next time, never remembered as "no art". Turning the switch back on forgets every answer. With no Lidarr background, the artist header shows the Deezer picture blurred (the person, 2026-12-12).
  - **Newest album cover** (the person, 2026-12-12): when an artist has no picture from Lidarr or Deezer, the poster and the blurred background use the cover of the artist's newest released album, from Lidarr's `lastAlbum` (its metadata cover first, then its Deezer cover). If that album has no cover either, the placeholder stays. Example: トゲナシトゲアリ's MusicBrainz page links a Deezer artist that no longer exists.
  - **Apple Music artist pictures** (the person, 2026-12-12: Apple Music before Deezer, from a gist they found): artists only, asked before Deezer by default. The MusicBrainz reply already fetched gives the Apple Music link. Foyer requests `https://music.apple.com/{storefront}/artist/{id}` (storefront and numeric ID only, never the name slug) with the same User-Agent. It reads the page's `og:image` (only on Apple's `mzstatic.com` image host) and asks for `…/500x500bb.jpg`. This reads a public web page rather than an API, so it may break if Apple changes the page. It then fails quietly and the album cover shows. Same cache. The free iTunes lookup has no artist pictures, and Apple Music's API needs a paid developer token.
  - **Wikidata** (asked 2026-12-12): not added; the person checked トゲナシトゲアリ's item and it has no image. It would follow the same rules (MusicBrainz's Wikidata link, then the item's image property, a Wikimedia Commons file, IDs only).
  - **Settings** (the person, 2026-12-12): in the Lidarr server editor, a "Missing Art" section with a switch for Apple Music and one for Deezer (both on), "Ask First" (Apple Music by default, shown when both are on), and "Clear Artwork Cache". Any change clears the cache. With both off, nothing is sent. One setting for every Lidarr server: the person asked about per-server settings and accepted global as simpler, because the image loader doesn't know which server a picture belongs to. Order of art for an artist: Lidarr's copies, then the sources in the chosen order, then the newest album's cover. Albums use Deezer only. If a lookup fails for a passing reason (a service busy or unreachable), the picture stays blank for now rather than falling through to the album cover, and the next load asks again. Otherwise the poster flipped between the Apple picture and the album cover (found in testing, 2026-12-12).
- 14b test feedback (the person, 2026-12-12): Lidarr's release resource has no languages and no bitrate. Interactive search for music hides the Languages row and estimates the bitrate in kbps from the album's length, as TV and movies do from runtime (`ReleaseSearching.showsLanguages` and `bitrateInKbps`, defaults true and false). The album screen has no ••• menu: Interactive Search and Refresh & Scan sit in the top bar next to Monitor and Search.
