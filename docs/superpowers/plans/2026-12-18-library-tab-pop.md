# Library tab tap closes Missing (plan)

**Status:** built on `fix/library-tab-pop`, waiting for the person's test.

**Report (the person, 2026-12-18):** tapping the Library tab while on Missing or Missing Subtitles stayed on that screen. Checks the person ran: a series opened from the list goes back to the list, and a series opened from Missing goes back to the list too. So only a toolbar-opened list on its own fails.

**Cause (best reading, no Mac to step through it):** both screens are pushed from the list's toolbar (the Lists menu or the Missing button). Clearing the root's `NavigationPath` pops a stack whose top is a row-opened screen, but SwiftUI leaves a toolbar-pushed screen on top when it is the only thing pushed. The code path is the same as for series screens, so the difference is in SwiftUI, not in Foyer's routing.

**Fix:** `View.popsOnLibraryReselect()` in SharedUI: the screen watches `libraryPopToRoot` and calls `dismiss()` when its section is shown. Put on Missing (Sonarr, Radarr, Lidarr) and on add-on lists (Missing Subtitles) where the list screens declare their destinations. The path reset stays, so screens opened from rows behave as before.

**Tests:** visual; checked by the CI build and the person. If the tap still doesn't close Missing, the next step is a debug build that shows the path count on screen.
