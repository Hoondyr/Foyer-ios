# Parity Phase 12a: Library Tab and Grid Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:**
- The Series and Movies tabs become one **Library** tab with a **switch at the top** (Series | Movies, later Music). Everything inside a service works as today.
- Each service can show its library as a **list** (today) or a **grid of poster cards**, about three per row on iPhone. The choice sits in the Sort and Filter menu and is remembered per service.

**Architecture:**
- A module no longer adds a tab. It adds a **library section** (`LibrarySection`: id, title, symbol, content). `AppEnvironment.librarySections()` lists the sections of services that have an enabled server.
- A shared `LibraryScreen` in SharedUI owns the switch and the remembered choice. Each section keeps its own navigation stack alive, so switching back returns to where you were. A section is only built the first time it's opened, so Movies doesn't load while you stay in Series.
- The switch is handed to the section through the environment. The section's list or grid places it as its first row (the pattern Activity uses, which stops the pull-to-refresh jump). While the section is loading or failed, the switch sits above the content so you can always switch away.
- The grid is a `LazyVGrid` of poster cards in each UI target. Tap, long-press and Select behave as in the list, using the same menu builders.

**Tech Stack:** Swift 6, SwiftUI, iOS 27, Swift Testing, local SPM package `Packages/Modules`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-11-navigation-design.md` (decisions 1 and 7, "Builder's calls", phase split), plus the parity spec `docs/superpowers/specs/2026-12-09-management-parity-design.md` "Decisions made while building".

## Global Constraints
- Swift 6, iOS 27, typed throws, no third-party dependencies. CI on GitHub Actions is the authority (no Mac, no local Swift).
- TDD: push a failing test to CI first, then the code. Purely visual work is checked by the CI build.
- No swipe actions: buttons and long-press menus only.
- Plain names. No trailing "…" on buttons or menu items.
- Status colours follow Sonarr and Radarr. Posters come only from the server.
- Floating bottom buttons with no blur bar (BulkActionButtons stays as is).
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. No session links.
- Branch: `feat/library-tab`. Record decisions in the parity spec's "Decisions made while building" and in this plan as they are made.

## Decisions taken in this plan (builder's calls, flagged to the person)
- **Tab bar:** Library (`books.vertical`), Calendar, Activity, Settings.
- **Switch:** a segmented control at the top of the list, showing only services with an enabled server, in registration order (Series, Movies). Hidden when there's only one. The last choice is remembered (`library.section`); if that service is gone, the first one is shown.
- **No services:** the Library tab shows "No Services" with the text "Add a server in Settings." (no button: Settings is one tap away in the tab bar).
- **Switching away ends Select mode** in the section you leave, as leaving the tab does today.
- **Server picker** stays where it is (top left, only with several servers). 12b turns it into ticks.
- **Grid layout:** adaptive columns, minimum 105 points wide, 12 points apart: three per row on every current iPhone in portrait, more on iPad and in landscape.
- **Card content:**
  - Series: poster, title on one line, a progress bar tinted like the list's (no "files/total" text, to keep cards short).
  - Movies: poster, title on one line, one status word coloured like the list: "Downloaded" (green), "Missing" (red), "Not downloaded" (grey, unmonitored), "Not released" (grey).
  - Unmonitored items show a small `bookmark.slash` badge on the poster corner; monitored ones show nothing (the list's orange bookmark would be noise on every card).
- **Select in the grid:** tapping a card ticks it; a tick circle sits on the poster's top-right corner.
- **List / Grid choice:** a "Layout" picker at the top of the Sort and Filter menu, default List. *(Changed after testing, 2026-12-11, the person)* One setting for every section, stored as `library.layout`.

## Review Focus
1. A section whose server is unreachable or still loading must still show the switch, or you're stuck in it. (Task 2 places the switch above loading and failed states.)
2. A remembered section whose service was since disabled or deleted must fall back to the first available one, not show a blank tab. (`LibrarySelection.resolve` tests.)
3. Switching sections while in Select mode must end Select mode in the section you left, so a hidden selection can't be bulk-deleted later. (Task 2, `isLibrarySectionActive`.)
4. Search with no matches in grid layout shows the same "No results" as the list. (Task 4.)
5. A movie that's available but unmonitored and has no file reads "Not downloaded", not "Missing". (`MovieFileState` tests.)

---

### Task 1: Library sections replace library tabs

**Files:**
- Modify: `Packages/Modules/Sources/SharedUI/ServiceModule.swift` (`LibraryTab` → `LibrarySection`, `libraryTab(for:context:)` → `librarySection(for:context:)`)
- Create: `Packages/Modules/Sources/SharedUI/LibrarySelection.swift`
- Modify: `Packages/Modules/Sources/SharedUI/AppEnvironment.swift` (`libraryTabs()` → `librarySections()`)
- Modify: `Sources/SonarrUI/SonarrModule.swift`, `Sources/RadarrUI/RadarrModule.swift`, `App/RootView.swift` (rename only; RootView keeps its tabs until Task 2)
- Modify: `Tests/SharedUITests/ServiceRegistryTests.swift` (FakeModule)
- Create: `Tests/SharedUITests/LibrarySectionTests.swift`
- Docs: `docs/modules/adding-a-service.md` (the step that adds a tab now adds a section)

**Interfaces:**
- Produces:
  - `public struct LibrarySection: Identifiable { id: String; title: String; systemImage: String; content: AnyView; init(id:title:systemImage:content: some View) }`
  - `ServiceModule.librarySection(for instances: [ServiceInstance], context: ServiceContext) -> LibrarySection?`
  - `AppEnvironment.librarySections() -> [LibrarySection]`
  - `public enum LibrarySelection { public static func resolve(saved: String, available: [String]) -> String? }`

- [ ] **Step 1: Write the failing tests** in `LibrarySectionTests.swift`:
  - `resolveKeepsSavedSection`: `resolve(saved: "radarr", available: ["sonarr", "radarr"]) == "radarr"`
  - `resolveFallsBackToFirst`: `resolve(saved: "lidarr", available: ["sonarr", "radarr"]) == "sonarr"`; `resolve(saved: "", available: ["radarr"]) == "radarr"`
  - `resolveWithNoSectionsIsNil`: `resolve(saved: "sonarr", available: []) == nil`
  - `sectionsOnlyForKindsWithEnabledServers`: environment with FakeModules for sonarr and radarr that return a section; add one enabled sonarr instance and one disabled radarr instance; `librarySections().map(\.id) == ["sonarr"]`. Then enable radarr: `== ["sonarr", "radarr"]` (registration order).
  Rename `FakeModule` everywhere to the new requirement, returning `LibrarySection(id: kind.id, title: kind.displayName, systemImage: kind.systemImage, content: EmptyView())`. Stub `LibrarySelection.resolve` to return `nil` and `librarySections()` to return `[]` so the target compiles.
- [ ] **Step 2: Push, CI fails** on the four new tests only (expected values vs nil / []).
- [ ] **Step 3: Implement** `resolve` (saved if contained, else first) and `librarySections()` (today's `libraryTabs()` body, renamed). Section titles stay "Series" and "Movies".
- [ ] **Step 4: Push, CI green.**
- [ ] **Step 5: Commit** `feat: library sections replace library tabs`.

### Task 2: Library tab with the switch

**Files:**
- Create: `Packages/Modules/Sources/SharedUI/LibraryScreen.swift` (`LibraryScreen`, `LibrarySwitchRow`, environment values, `librarySwitchInset`)
- Move: `listHeaderRow()` from `ActivityScreen.swift` to `LibraryScreen.swift` and make it `public` (used by the modules now)
- Modify: `App/RootView.swift`, `Sources/SonarrUI/SonarrModule.swift` (root's loading/error states), `Sources/RadarrUI/RadarrModule.swift`, `Sources/SonarrUI/SeriesListScreen.swift`, `Sources/RadarrUI/MovieListScreen.swift`

**Interfaces:**
- Consumes: Task 1's `LibrarySection`, `librarySections()`, `LibrarySelection.resolve`.
- Produces:
  - `public struct LibraryScreen: View { init(sections: [LibrarySection]) }`
  - `public struct LibrarySwitchRow: View` (empty when there's no switch in the environment)
  - `EnvironmentValues.librarySwitch: LibrarySwitch?` where `public struct LibrarySwitch { sections: [(id: String, title: String)]; selection: Binding<String> }` (nil when one section)
  - `EnvironmentValues.isLibrarySectionActive: Bool` (default true)
  - `extension View { public func librarySwitchInset(_ isShown: Bool) -> some View }` (a top `safeAreaInset` with `LibrarySwitchRow`, only when `isShown`)

Steps (visual; the CI build is the check):
- [ ] **Step 1: LibraryScreen.** `@AppStorage("library.section")`; the shown id is `LibrarySelection.resolve(saved:available:)`. Keep a `visited: Set<String>`, add the shown id on appear and on change. Body: a `ZStack` of every visited section's `content`, each with `.opacity(shown ? 1 : 0)`, `.allowsHitTesting(shown)`, `.accessibilityHidden(!shown)`, `.environment(\.isLibrarySectionActive, shown)`, and `.environment(\.librarySwitch, …)` when there are two or more sections. With no sections: `ContentUnavailableView("No Services", systemImage: "books.vertical", description: Text("Add a server in Settings."))`.
- [ ] **Step 2: Switch row.** `LibrarySwitchRow` is a segmented `Picker("Library", selection:)` with `.labelsHidden()`, or `EmptyView` with no switch.
- [ ] **Step 3: Place it.**
  - Series and Movies lists: change `List(model.visible)` to `List { LibrarySwitchRow().listHeaderRow(); ForEach(model.visible) { … } }`. Only add the row when the switch exists, so a lone service has no empty first row.
  - `LoadableView` states other than loaded (and the roots' ProgressView and "Can't Open" states): `.librarySwitchInset(!isLoaded)`.
  - Each list screen: `.onChange(of: isLibrarySectionActive) { if !$1 { model.selection.end() } }`.
- [ ] **Step 4: RootView.** One `Tab("Library", systemImage: "books.vertical") { LibraryScreen(sections: environment.librarySections()) }`, then Calendar, Activity, Settings.
- [ ] **Step 5: Push, CI green** (build and all tests). Commit `feat: one Library tab with a service switch`.

### Task 3: Layout choice and card status

**Files:**
- Create: `Packages/Modules/Sources/LibraryManagerCore/LibraryLayout.swift`
- Create: `Packages/Modules/Sources/RadarrCore/MovieFileState.swift`
- Modify: `Sources/RadarrUI/MovieListScreen.swift` (`MovieFileStatus` uses `MovieFileState`)
- Test: `Tests/LibraryManagerCoreTests/LibraryLayoutTests.swift`, `Tests/RadarrCoreTests/MovieFileStateTests.swift`

**Interfaces:**
- Produces:
  - `public enum LibraryLayout: String, CaseIterable, Sendable { case list, grid; var title: String /* "List", "Grid" */; var systemImage: String /* "list.bullet", "square.grid.3x2" */ }`
  - `public enum MovieFileState: Equatable, Sendable { case downloaded, missing, notDownloaded, notReleased; public init(_ movie: Movie); public var cardText: String }`

- [ ] **Step 1: Write the failing tests.**
  - `layoutStoresAsPlainNames`: `LibraryLayout(rawValue: "grid") == .grid`, `LibraryLayout.list.rawValue == "list"`, titles "List" and "Grid".
  - `MovieFileStateTests`:
    - `withFileIsDownloaded`: `hasFile` true → `.downloaded`, cardText "Downloaded".
    - `availableMonitoredWithoutFileIsMissing`: → `.missing`, "Missing".
    - `availableUnmonitoredWithoutFileIsNotDownloaded`: → `.notDownloaded`, "Not downloaded".
    - `notAvailableIsNotReleased`: `isAvailable` false or nil, no file → `.notReleased`, "Not released".
  Stub both types (every movie `.notReleased`, empty titles) so the targets compile.
- [ ] **Step 2: Push, CI fails** on the stubbed expectations.
- [ ] **Step 3: Implement** both. `MovieFileStatus` in the list switches over `MovieFileState` (the list keeps its "1080p · 8.4 GB" text for downloaded).
- [ ] **Step 4: Push, CI green.** Commit `feat: layout choice and movie file state`.

### Task 4: Poster grid for Series and Movies

**Files:**
- Modify: `Packages/Modules/Sources/SharedUI/PosterView.swift` (fill-width option)
- Create: `Packages/Modules/Sources/LibraryManagerUI/PosterCard.swift` (shared card shell: poster, tick, unmonitored badge, title, status slot)
- *(Built inline instead, 2026-12-11)* The grids are `seriesGrid` / `movieGrid` inside the list screens, with `SeriesCard` / `MovieCard` next to the rows, because they need the screen's private menu, preview and model.
- Modify: `Sources/SonarrUI/SeriesListScreen.swift`, `Sources/RadarrUI/MovieListScreen.swift`

**Interfaces:**
- Consumes: Task 3's `LibraryLayout`, `MovieFileState`; Task 2's `LibrarySwitchRow`.
- Produces:
  - `PosterView(source: ImageSource?, aspectRatio: CGFloat = 2/3)`: fills its width; measures it with `onGeometryChange` to pick the load size. The fixed-width init is unchanged.
  - `public struct PosterCard<Status: View>: View { init(poster: ImageSource?, title: String, monitored: Bool, selection: Bool? /* nil = not selecting */, @ViewBuilder status: () -> Status) }`

Steps (visual; the CI build is the check):
- [ ] **Step 1: Fill-width PosterView** and `PosterCard`.
- [ ] **Step 2: Menus shared.** Move each list's `.contextMenu { … } preview: { … }` into a private `@ViewBuilder` function on the list screen (`menu(for:)`, `preview(for:)`) so list and grid use the same code.
- [ ] **Step 3: Grids.** `ScrollView { LibrarySwitchRow().padding(.horizontal); LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 16) { … }.padding(.horizontal) }`. Not selecting: `NavigationLink(value: SeriesRoute/MovieRoute)` around the card, `.buttonStyle(.plain)`, the shared context menu. Selecting: a `Button` that toggles selection. Same search-empty overlay as the list. `.refreshable` on the ScrollView.
- [ ] **Step 4: Layout picker.** `@AppStorage("sonarr.layout")` / `("radarr.layout")` of `LibraryLayout`, default `.list`. A "Layout" `Picker` first in the Sort and Filter menu. The screen shows the list or the grid inside the same `LoadableView`, so search, toolbar, Missing, Select and BulkActionButtons stay shared.
- [ ] **Step 5: Push, CI green.** Commit `feat: poster grid option for Series and Movies`.

- *(Final review fix)* Switching away from a section also closes its search (`searchPresented`), so the keyboard doesn't keep typing into a hidden list. The search text is kept.

### Task 5: Docs and finish
- [ ] Parity spec: step 12 status "12a done (date)"; "Decisions made while building" gets this plan's builder's calls. Navigation design: note 12a shipped. `docs/modules/adding-a-service.md` already updated in Task 1; add the layout and switch notes to `arr-shaped-services.md`.
- [ ] Copy changed docs to `/mnt/project-files/foyer/`.
- [ ] Final whole-branch review (opus), one fix pass, fast-forward main once CI is green, report the build to test.

## After testing (2026-12-11)
- The person asked for one List/Grid setting for all sections: `library.layout` replaces `sonarr.layout` and `radarr.layout`.
- The person reported a flash when going to the Library: the roots' `.task(id:)` re-ran on every return to the tab, cleared the session and rebuilt the list. Fixed with `LoadGate` (SharedUI, tested): the roots skip the load when the key they loaded for hasn't changed. A failed load isn't marked, so it's retried on return. Branch `fix/library-flash`.
- The person reported the switch animating oddly and the search bar showing or hiding at random. Each section has its own switch, so an animated change cross-faded two lists and two moving switches; the switch now changes section in a transaction with animations off, and the section's opacity isn't animated. The Series and Movies search bars use `.navigationBarDrawer(displayMode: .always)` so they never tuck away and the switch sits at the same height in both. Visual only, checked by the CI build. Branch `fix/library-switch-animation`.
- Then the person saw the switch's glass pill caught stretched and torn when coming back to a section. Cause: the tap that switches away hides that section's switch mid-animation (opacity 0), and it reappears frozen in that state. `LibrarySwitchRow` now has `.id(isLibrarySectionActive)`, so it's rebuilt when its section is shown or hidden. A single shared switch was rejected because it would need a pinned bar above the list (the Activity pull-to-refresh jump). Branch `fix/library-switch-glass`.
- The person wants the glass pill slide back (it felt nice). `LibraryScreen` now keeps a `pending` selection: the tapped switch shows it and slides its pill, then after 350 ms the section changes in a no-animation transaction. A newer tap cancels the older one. Branch `fix/library-switch-slide`.
- 350 ms felt a bit slow to the person, so the section now changes after 200 ms. Branch `fix/library-switch-faster`.
- The person picked 0.15 s. Branch `fix/library-switch-015`.
- Detail screens: the person asked to drop the name from the top bar (cut off or missing because of the toolbar buttons; the header shows it in full). `SeriesDetailScreen` and `MovieDetailScreen` add an empty `.principal` toolbar item, which hides the title but keeps it for the back button's history menu. Visual only, checked by the CI build. Branch `fix/detail-title`.
- 0.15 s changed the list before the pill arrived. Then an instant list change with the new section's pill slid in code was tried (branch `fix/library-switch-instant-slide`, not merged): iOS only plays the glass slide on a real tap, so the pill just jumped, and the first switch to a section stuttered while it built. Back to the tapped switch sliding first with a 200 ms wait, and every section is built up front (no more `visited`) so the first switch is smooth. The person was asked to choose between 0.2 s, 0.18 s and a single pinned switch. Branch `fix/library-switch-prebuild`.
- The person chose to keep the system switch with 0.2 s (no custom switch). Merged with full tests.
- Sonarr server switching broke: sections are stacked in a ZStack in registration order, so the hidden Movies stack was on top and its navigation bar could still take taps, sending the Series server button to the Radarr picker. Fixed with `.zIndex(isShown ? 1 : 0)` on each section. Visual and touch behaviour only, checked by the CI build and the person.
- Server switching showed mixed names and posters and stale tiles (the person, after testing). Cause in `LoadGate`: switching A → B → A quickly let A's task skip loading (it still remembered A) while B's cut-off load had cleared the screen or, finishing late, put B's list under A's key. `LoadGate` is now `start(key)` (false only if the last finished load was this key and nothing started since; clears the remembered key) and `finish(key, current:)` (drops stale results). Tests in `LoadGateTests`, seen failing first.
- Change of direction (the person): the switch is instant like Activity's Queue | History, so `pending` and the 200 ms wait are gone; `switchTo` sets the section in a no-animation transaction.
- Changing servers no longer blanks the screen: the roots keep the current session while the new one connects and key the list by `shownKey` (the server on screen) instead of `loadKey`. A failed connection still clears to the error screen. Branch `fix/library-instant-switch`.
- Select still blinked and the switch jumped up when changing servers: during the new list's first load, LoadableView showed a spinner with the switch in a top inset (higher than its list-row spot), and Select was disabled because there were no rows. The list screens now render the list or grid (switch row only) with a spinner overlay during the first load (`isFirstLoad`), and Select is disabled only after a load. Branch `fix/server-switch-steady`.
