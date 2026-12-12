# Navigation for More Services: Design

**Status:** **approved by the person on 2026-12-11**, with the grid option (decision 7) added at approval. This is roadmap step 12 of `2026-12-09-management-parity-design.md`. **12a (Library tab, switch, grid) built 2026-12-11**; 12b (multi-server ticks) is next.

## Intent and the why
The person wants more services in Foyer without the tab bar filling up with one tab per service. They open the app **to do something** (not to browse), so the design keeps doing-things fast. The services they plan, in order:
1. **Lidarr** (music library), next.
2. **Bazarr** (subtitles for Sonarr's and Radarr's items), next.
3. **Beszel** (server monitoring), **Portainer** (managing Docker on the server) and **SSH**, later. Beszel is mostly for **glancing**. Portainer and SSH are also for **doing** (the person, 2026-12-11): managing containers, and working on the server in a terminal.

Today the tab bar is Series, Movies, Calendar, Activity, Settings. That is five, and iPhone shows five before the rest go under "More". A third library would already overflow.

## Decisions made with the person
1. **One Library tab with a switch at the top, one service at a time** (for example Series | Movies | Music). Everything inside a service works as it does today: sort and filter, Select and mass edit, Missing, Add. A mixed list of every service was considered and dropped: doing things is per service, and Select, sort and filter differ per service.
2. **Several servers of one kind can show together.** Inside a service, today's single-server switch becomes a **tick list**. Tick several Sonarr servers to see every show from all of them.
3. **The same show on two ticked servers appears twice**, once per server, each labelled with its server. The person almost never holds two copies, so they can't test this; tests must cover it.
4. **Bazarr goes inside the shows and movies**, not into the Library switch:
   - A Subtitles section on each episode and movie.
   - A "Missing Subtitles" list next to Missing.
5. **Beszel, Portainer and SSH** come later and share their own place. Proposed: a **Servers** tab with a card per machine (Beszel's status), with its Docker containers (Portainer) and a terminal (SSH) a tap away.
6. **Sign-in (the person, 2026-12-11):** Beszel and Portainer are expected to work with API keys, so they fit today's API-key model. SSH uses a **private key**, kept in the Keychain like API keys are. The Servers phase confirms each service's key support against its docs before building (Beszel's sign-in in particular must be checked).

7. **Grid option (the person, at approval):** besides the list, each Library service can show **poster cards in a grid**, about three per row on iPhone (as many as fit), so more fits on screen. The person accepts that a card shows less than a row. It's an option next to the list, not a replacement.
   - Builder's call: a List / Grid choice in the Sort and Filter menu, remembered for each service.
   - Builder's call: a card shows the poster, the title on one line, and one short status line (series: episode progress bar; movie: downloaded, missing or not available yet), plus the server name when several servers are ticked.
   - Builder's call: tapping, the long-press menu, Select mode (a tick on the poster) and the floating bulk buttons work the same as in the list.

## Goals
- Tab bar: **Library, Calendar, Activity, Settings**. Servers is added later as the fifth (Beszel, Portainer, SSH).
- Library switch shows only services with at least one enabled server. With one service, the switch is hidden. The last chosen service is remembered.
- Multi-server ticks per service, remembered. At least one server stays ticked. With one server, there is no tick menu (as today).
- With more than one server ticked:
  - Rows show the server name under the title.
  - + Add asks which server first.
  - Select and mass edit work across servers: each server gets its share of the change in one request, and the banner reports the total.
  - Missing merges across servers in each service's own order (Sonarr newest air date first, Radarr A to Z). It still pages as you scroll, without rows jumping (same cutoff idea as History's merge).
  - Search, sort and filter apply to the merged list.
  - A failing server doesn't hide the others. It shows in a banner like Calendar and Activity do.
- Detail, edit, files, history and every other action act on the row's own server.

## Builder's calls (from the review, for the person to check)
These weren't discussed. They're my calls, chosen to keep acting as quick and clear as today:
1. **Mass edits that depend on the server** (Quality Profile, Root Folder, Tags; Radarr's Minimum Availability is fine): these values belong to one server, so they're offered only when every selected item is on one server. A note says "Pick items from one server to change profile, folder or tags". Monitor, Unmonitor, Series Type, Season Folders and Delete work across servers.
2. **Missing with several servers ticked:** Missing uses the Library's ticks. Search All sends the command to every ticked server and asks first with the total. Manual Import asks which server first, as + Add does.
3. **A change that fails on some servers:** one X banner naming what failed, for example "Updated 12 series. Failed on Sonarr 4K: <reason>". A green tick only when every server succeeded.
4. **Switching service keeps your place:** each section keeps its own navigation, as separate tabs do today. Switching to Movies and back returns to the show you were on.
5. **Extra lists per service:** a section can offer extra lists next to its list. Missing is the first, and Bazarr's Missing Subtitles joins it later. With one entry it stays a toolbar button. With more, it becomes a menu.

## Non-goals (this phase)
- Lidarr, Bazarr, Beszel and SSH themselves. Each gets its own spec and plan, following `docs/modules/adding-a-service.md`.
- SSH private-key sign-in and anything else non-API-key (Servers phase).
- Merging duplicate items into one row.
- Changing Calendar or Activity. They already merge every server, and Calendar's filter stays.

## Anti-goals
- A Library that's slower to act in than today's tabs: one extra tap to switch service at most, none to act once you're there.
- A merged list where you can't tell which server an action hits.

## Approaches (how it's built)
- **Chosen: services provide Library sections, not tabs.**
  - `ServiceModule.libraryTab(for:context:)` is replaced by a section: a switch label, a symbol, and the list screen for the ticked servers.
  - A shared `LibraryScreen` in `SharedUI` owns the switch, the tick menu and the remembered choices.
  - `RootView` shows one Library tab.
- Dropped: keep a tab per service and group them (`TabSection`). iPad's sidebar groups them nicely, but iPhone's tab bar still overflows, which is the problem being solved.
- Dropped: a mixed list across services (decision 1).

## How each later service slots in
- **Lidarr:** a third Library section ("Music"), built from the arr pieces (`docs/modules/arr-shaped-services.md`). It needs the API version step from that guide first.
- **Bazarr:** a module with no Library section. It adds:
  - a Subtitles section to the Sonarr episode and Radarr movie screens;
  - a Missing Subtitles list, reached from the Library like Missing.

  This needs a new optional `ServiceModule` hook through which one module adds a section to another's detail screen. It is designed in the Bazarr spec. Bazarr links to a particular Sonarr and Radarr server; its server settings say which ones (default: the only one).
- **Lidarr (the person, 2026-12-12):** follows the same patterns as Sonarr and Radarr (Library section, details, files, manual import, mass edit, multi-server, Missing, history), adapted to artists/albums/tracks.
- **Bazarr placement (the person, 2026-12-12):** on the movie detail screen, the Bazarr section goes directly below the Files card, in the same card style. For series the person picked (2026-12-12) subtitle tags on episode rows with a long-press Subtitles sheet, plus a Subtitles screen from the ⋯ menu and a season's long-press menu. Details: `docs/superpowers/specs/2026-12-12-bazarr-design.md`.
- **Beszel, Portainer and SSH:** modules with a Servers card instead of a Library section, via another optional hook added in that phase. Portainer and Beszel use API keys. SSH adds a private key to the server form.
  - **Known constraint for that phase:** iOS has no built-in SSH client, and the project allows no third-party Swift dependencies. A terminal therefore means writing an SSH client on top of Network.framework and CryptoKit, which is a large job. The Servers spec must size it and agree with the person before building. Options then: build SSH ourselves; allow one SSH dependency as an exception; or use SSH for a few fixed commands only. **Decided by the person (2026-12-11): allow one SSH library** as the single exception to the no-dependencies rule, for a real terminal. Prior art to study in that phase: the iOS app **YOMO**, which the person says does SSH very well. Look at how it handles the terminal, keys and connections before designing ours.

## Constraints
- Every rule in `docs/modules/adding-a-service.md` and the roadmap spec's standing rules (no swipe actions, floating buttons, X for negatives, `FeedbackCenter`, raw-JSON writes, test first on CI).
- `Core` and `SharedUI` stay free of `LibraryManagerCore`. The Library screen talks to modules only through `ServiceModule`.
- Saved data keeps working: today's `sonarr.selectedInstance` and `radarr.selectedInstance` become the first ticked server on upgrade.
- Fallback URLs and route changes still reload the right server's rows.

## Left to the builder
- The exact name and shape of the section type, and whether merging lives in each service's library model or in a shared helper. A shared helper is preferred where Sonarr and Radarr would repeat the same code.
- How the tick menu looks (a toolbar menu with toggles, like Calendar's filter, is the starting point).
- Where the server name sits in a row (under the title, secondary style).
- Phase split (builder's call): **12a** Library tab with the per-service switch, plus the grid option; **12b** multi-server ticks, merged lists, cross-server mass edit and Missing.
