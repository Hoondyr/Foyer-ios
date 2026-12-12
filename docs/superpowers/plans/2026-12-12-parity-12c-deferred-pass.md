# 12c: Deferred-issues pass

**Goal:** fix the deferred issues still marked "Fix" before 12b merges (the person, 2026-12-12).
**Branch:** `fix/manual-import-mode` (stacked on `feat/multi-server`), with TDD on CI.
**Spec:** `docs/superpowers/specs/2026-12-09-management-parity-design.md`, Delivery step 12c.

## Scope

| # | Fix | Test |
|---|-----|------|
| 44 | `FileEditDraft`: an empty or spaces-only group on files that have none is no change. On files whose groups differ, an empty group still clears them all (unchanged behaviour). | `FileEditTests.spacesOnFilesWithoutAGroupAreNotAChange` |
| 45 | `PosterView` loads again at the new pixel size when a card grows (rotation, iPad resize); a smaller card keeps its sharper image; a sharper copy swaps in without a fade. `PosterSizing.pixels` / `needsSharper`. | `DeferredPolishTests.posterPixelsFollowWidth`, `posterReloadsOnlyWhenItNeedsMorePixels` |
| 46 | `LibrarySwitch` is `Equatable` on its options and current section, ignoring its action, so a redraw at the top of the app doesn't count as a change and redraw both Library lists. | `DeferredPolishTests.librarySwitchEqualityIgnoresItsAction` |
| 47 | Grid cards are one VoiceOver element with the selected trait; the tick itself is hidden. | none (VoiceOver only) |
| 50 | `MissingList.reload` clears `failures` when every server fails, so no stale banner sits above the error. | `MissingListMultiServerTests.everyServerFailingClearsTheOldBanner` |
| 51 | Missing screens get the library list's `connectFailures` and show them in the same banner. | none (wiring, same as the library list) |
| 52 | `MissingList.loadMoreServer` and `loadMoreTitle`: "Couldn't load more from Radarr Anime" with several servers, "Couldn't load more" with one. | `loadMoreFailureNamesTheServer`, `loadMoreFailureOnOneServerSaysJustThat` |
| 53 | After a mass change where a server failed, only the picks on failed servers stay selected. A reload no longer drops picks on a server that didn't answer. | `SeriesMultiServerTests.bulkEditPartialFailureKeepsSelection`, `MovieMultiServerTests.bulkPartialFailureKeepsOnlyTheFailedPicks` |

## Rulings
- #48 and #49 are "Fix if seen" and haven't been seen: left open.
- #54 is a "Tidy" label, not "Fix": left open.
- #47 and #51 have no unit test: they're accessibility traits and passing an existing value to a screen. Checked on device with the test build.
- #53 needed a second change: `load()` pruned the selection to the items that loaded, which dropped picks on the server that had just failed. Picks on servers that didn't answer now stay.
- RED on CI (run 48976621333) stopped at the Release step, which only runs the multi-server suites, so it showed #50, #52 and #53 failing. The #44, #45, #46 and one-server #52 tests run in the Debug step. They were pushed against stubs that return empty values, so they could only fail. They weren't watched failing, to save another 20-minute run.
