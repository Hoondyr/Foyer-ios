# Home tab: design

**Status:** approved by the person on 2026-12-19 after seeing the mockup (thread "Design an at-a-glance Home tab"). Not built yet. The plan is written when S6c2 has merged, so it matches the Servers code as it is then. To be built on `feat/home` after Servers S6c2 merges and before S7 (the person agreed, 2026-12-19), so Home and the Servers work never change the same files at once.

## Why

The person wants a tab that is useful at a glance. When they open the app, one screen should answer three things: what is coming up, what is downloading, and whether anything is broken or filling up, without opening Calendar, Activity or a machine. The Servers tab's Overview already does part of this, with Quick Links, the service status board and health warnings. Home grows from that base.

## Decisions made with the person

1. **Home replaces the Servers tab** (the person picked option A over merging Calendar and Activity into it). The tab bar becomes **Home, Library, Calendar, Activity, Settings**, still five tabs. Calendar and Activity stay as full tabs for the whole list.
2. **The calendar strip shows the upcoming releases themselves**: poster cards in date order, not a strip of day numbers.
3. **Drive capacity is on Home**, from Beszel. The person confirmed that Beszel sees the drives they care about, so Sonarr and Radarr's own disk-space numbers are not used.
4. **Services add their own Home cards** (approach 2, below). Home's built-in cards use the same mechanism, so a later service such as qBittorrent or Tracearr adds a card without editing Home.
5. **Now Playing is planned for Tracearr.** When Tracearr is built, its module adds a Now Playing card near the top of Home that shows only while something is playing (see "Later cards").
6. **One machine keeps its tiles inline** (the person, 2026-12-19, keeping the 2026-12-13 rule): with exactly one machine, the Machines card shows that machine's tile grid right on Home instead of a single card.
7. **Every card on Home can be moved** (the person, 2026-12-19): an Edit Home sheet reorders and hides Home cards, the same way Edit Tiles already works for machine tiles. Machine tiles keep their Edit Tiles sheet, and Quick Links keep drag to reorder.

## What Home shows

Top to bottom, as one scrolling page with a large "Home" title:

```
Home
Now Playing (later, Tracearr)
Upcoming                                  See All ›
[poster] [poster] [poster] [poster] →
 Severance  Dune 2   Andor    …
 Tonight    Sat      Mon 22
Downloading (2)                           See All ›
 ▓▓▓▓░ Dune 64%    ▓░ Severance S2E3 12%
Storage
 nas  /mnt/media  ▓▓▓▓▓▓▓░░  7.1 of 10 TB
 nas  /           ▓▓░░░░░░░  48 of 250 GB
Machines   [ nas  CPU 12%  RAM 41% ] [ pi … ]
⚠ Warnings
Quick Links  [🔺] [◆] [S] [+]
Services     ● Sonarr 42 ms  ● Radarr 38 ms …
```

### Upcoming
- A horizontally scrolling row of poster cards from every enabled calendar source (Sonarr, Radarr, Lidarr), in date order. It reuses `CalendarAggregator` and `CalendarEvent`. *(My call: it covers shows, movies and albums, the same as the Calendar tab.)*
- Each card shows the poster, the title, and a short line: the episode (S2E3) or the kind of release, then the day ("Tonight", "Tomorrow", "Sat", "Mon 22"). A release already downloaded today shows a small checkmark.
- **Range:** from the start of today through the next 14 days, at most 20 cards. *(My call: a glance, not the agenda.)*
- **Tap:** opens the series, movie or album screen, the same as a Calendar row (`detailView(mediaID:…)`), pushed in Home's stack.
- **See All:** switches to the Calendar tab.
- **Empty:** the header stays, with one line under it: "Nothing in the next 14 days." The card is hidden when no calendar source is set up.

### Downloading
- The live queue from every activity source (`ActivityAggregator`), polled every 5 seconds while Home is on screen, as Activity polls.
- Up to three rows, each showing the title, progress bar, percentage and status in Activity's colours. The header shows the total count.
- **Tap a row, or See All:** switches to the Activity tab (queue segment). *(My call: managing downloads stays in Activity; Home only shows them.)*
- **Hidden** when nothing is in the queue.
- **The Activity tab's badge** is set from Home's poll too, through a binding from `RootView`, so it shows the download count even before Activity has been opened. *(My call.)*

### Storage
- One row per drive: the machine name, the drive name, a bar, and "used of total" when Beszel gives sizes (otherwise the percentage).
- Bar colour: the app tint below 80%, orange from 80% and red from 90%. *(My call on the thresholds.)*
- **Which drives:** all drives Beszel reports at first. A "Choose Drives" item in the card's long-press menu, and a More menu on the card header, opens a sheet with a toggle per drive, grouped by machine. This choice is separate from the machine cards' disk choice. *(My call: the cards and Storage serve different glances.)*
- Hidden when no Beszel server is set up.

### Machines
- The same machine cards as the Servers tab today (`ServersScreen`'s cards, `MachinesModel`, live SSH numbers while on screen), in a two-column grid. Tapping one pushes its machine screen with all its tiles (Terminal, Containers, Processes…). Long-press shortcuts stay.
- **With one machine**, the card shows that machine's header and tile grid inline (today's one-machine screen, `machineScreen(only)` and its tiles), instead of a single card to tap. `MachineFooter` is no longer needed, because the other cards already follow on Home.
- Hidden when no machine source is set up.

### Warnings, Quick Links, Services
- These move over from Overview unchanged: the health warning cards (tap opens the fix page), the Quick Links grid with its + tile and long-press menu, and the service status board.
- Order: Warnings come before Quick Links, so a problem is seen first. Services is last.

## Approaches considered

1. **One fixed Home screen:** the Servers tab becomes Home and the new sections are added in code. It's the quickest to build, but every future service means editing Home.
2. **Home cards that services add** (picked): the screen looks the same as 1, but each section is a `HomeCard` handed in by the shared code or by a module. New services add a card without touching Home, and hiding or reordering cards later is a small addition.
3. **A customisable grid like the iPhone home screen**, with card sizes and dragging. It's the most flexible, but it's a lot of custom layout and works against the guide's rule to use system components.

## How cards plug in

- A new type in SharedUI:
  ```swift
  public struct HomeCard: Identifiable {
      public let id: String        // "upcoming", "tracearr.nowPlaying"
      public let slot: Int         // position on Home, low first
      public let content: AnyView  // the card, header included
  }
  ```
- A new hook on `ServiceModule`, with a default of none:
  `@MainActor func homeCards(for instances: [ServiceInstance], context: ServiceContext) -> [HomeCard]`.
  It gets every enabled instance of the module's kind, like `librarySection`.
- Built-in cards (Upcoming, Downloading, Storage, Machines, Warnings, Quick Links, Services) come from SharedUI, because they gather from many services. They are listed in one place, `HomeScreen`, as `HomeCard`s with fixed slots.
- Slots, spaced so later cards can fit between them: Now Playing 50, Upcoming 100, Downloading 200, Storage 300, Machines 400, Warnings 500, Quick Links 600, Services 700. A module card states its own slot.
- **Edit Home** (the toolbar More menu, `ellipsis`, then "Edit Home", icon `square.grid.2x2`, matching Edit Tiles): a sheet with a `List` of every card that could show (all built-in cards and every module card), each with a toggle to show or hide it, and drag handles to reorder. Footer: "Turn cards on or off and drag them into order." The sheet is read-only in the guide's sense (changes apply at once, Done on the right), the same as `EditTilesSheet`. It reuses `TileLayout`'s order and hidden logic, stored under its own key (`home.layout`). A card the person has never placed, such as a new module's card, goes in at its slot's position relative to the cards around it. *(My call.)*
- Each card loads its own data and hides itself when it has nothing to show (for example, Downloading with an empty queue).
- **Pull to refresh** reloads every card. Each card registers a refresh action with a shared refresher, the way `OverviewRefresher` works today. Each card also keeps its own timer while Home is on screen: queue 5 s, machines 30 s, status 30 s, calendar on appear and on pull.
- **When a server fails** (away from home, a server down, a timeout): one `ServerFailuresBanner` at the top of Home lists the servers that didn't answer, as Servers and Library do today. A card that loaded before keeps showing its last data. A card that never loaded hides once its first try fails, so nothing jumps. Each card reports its failures to the shared banner, so `HomeCard` stays view-only. *(My call.)*
- **Leaving Home** (another tab, or the app going to the background) stops the timers and the live SSH numbers, as the Servers tab does now.

## Tab and navigation changes

- `RootView`: the Servers tab becomes `Tab("Home", systemImage: "house", value: "home")`, placed first. The app opens on Home. *(My call: a home tab is where the app starts.)*
- Tapping Home while it shows pops back to the top of Home (today's `serversPopToRoot`, renamed `homePopToRoot`).
- Cards need to switch tabs (See All, a queue row). A new environment action, `selectTab: (String) -> Void`, set by `RootView`, does this.
- Home's toolbar: Add Link (`plus`, as on Overview today), then More with Edit Home, plus Choose Drives when Storage shows.
- The Machines | Overview switch, `ServersTab`, `OverviewScreen` and the `servers.section` setting are removed. Their parts are reused as cards. The empty state "No Servers" goes away. With nothing set up at all, Home shows Quick Links (its + tile) and a line pointing to Settings.
- The UI guide's tab-root list (section 1) changes Servers to Home, in the same commit as the code.

## Later cards (not built in this phase)

- **Now Playing (Tracearr):** slot 50, shown only while at least one stream plays. Each row has the poster or art, the user, the title (episode for shows), a progress bar, quality and Direct Play / Transcoding. Tapping a row opens that stream in Tracearr's screens. It's built with Tracearr, after Servers S7.
- **qBittorrent:** a speeds and active-torrents card, when qBittorrent is added.

## Goals, non-goals, anti-goals

- **Goal:** one look answers what's coming, what's downloading, and whether anything is broken or filling up.
- **Non-goals:** managing downloads, editing machines, or full calendar browsing from Home. Those stay in their tabs and screens. Dragging cards around on Home itself is not planned; ordering happens in the Edit Home sheet, as it does for machine tiles.
- **Anti-goals:** a slow or jumpy Home. Cards must not shift around while loading. Each card keeps its space with a placeholder until its first answer, then shows or hides once. A Home that needs setup before it's useful is also an anti-goal, so the defaults show everything.

## Constraints

- Swift 6, iOS 27, no new dependencies, TDD with the failing test on CI first, CI is the authority.
- Follows `docs/ui/guidelines.md`: large title on Home, icon-only toolbar buttons, More menus use `ellipsis`, Title Case headers, no swipe actions.
- Calendar and Activity tabs keep working as today.

## Left to the builder

- Poster card size (about 100 pt wide, 2:3) and spacing, following the existing card styles.
- Whether Beszel's summary record carries drive sizes or only percentages. If only percentages, read sizes from the stats record (`d`, `du`, and `efs` entries) or show the percentage alone.
- The exact wording of day labels, following the Calendar's section titles.
- How the machine grid adapts on iPad (adaptive columns, as Quick Links do).

## Decisions made while building
- Card titles use `.headline`, like the sections already on Overview. The status board keeps its on-screen name, "Status".
- Machine cards stay one column on iPhone (adaptive, from 320 points, on iPad), because the card is built full width with its disk bars.
- Downloading shows nothing until its first answer. It is hidden whenever the queue is empty, so a placeholder would mostly flash and vanish.
- Upcoming and the queue are loaded by Home itself, not by their cards. Their data survives the page switching between the card list and the one-machine screen, and the Activity badge updates even when Downloading is hidden in Edit Home. The queue polls only while Home shows and the app is active.
- A Machines card whose first load fails shows nothing; the banner at the top names the server.
- With one machine, Home passes the cards before Machines (`MachineFooter.lead`), the cards after it (`content`) and Home's More items (`menu`) to the machine's screen. Module machine screens use `.machineScreenChrome(title:)`, which gives the title "Home" (large) there and merges Home's items into the machine's More menu.
- Choose Drives lives in Home's More menu (not a menu on the card's header).
- Edit Home saves the whole visible order when a card is moved; cards not on the list (a server switched off) keep their saved place after it.
- Drive sizes come from each up machine's newest one-minute stats record (`latestStats`), one extra call per machine each time machines load. If that fails, the bar shows the percentage.
