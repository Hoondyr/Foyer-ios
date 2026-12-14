# Confirmation popups point at what was tapped (plan)

**Status:** asked for by the person 2026-12-14, built on `fix/dialog-anchors`.

**Ask (the person, 2026-12-14, with a screenshot of "Delete Attack on Titan?" floating at the top of the Library grid and pointing at another show):** "small ui issue with the popup, I've seen this in many places now, can you scan the whole UI for this and fix it anywhere it appears."

**Cause:** on iPhone (iOS 26 and later) a confirmation dialog is a popover from the view it is attached to. Dialogs attached to a whole screen float near the top and point at whatever is there.

**Rule from now on:** hang every confirmation on what was tapped: the row or card for a long-press action (`.confirmation(_:for:pending:)` in SharedUI, shown only while `pending` holds that item), the toolbar button or menu for a toolbar action, the bottom button for a bottom-bar action.

**Fixed (all found by scanning every `confirmationDialog`):**
- Library lists and grids (shows, movies, artists): Delete now on each row and card; Move files on the bulk buttons.
- Show, movie and artist screens: Delete on the ••• menu.
- Missing (episodes, movies, albums): Search All on its button.
- Settings: Remove server on its row. Overview: Delete link on its tile.
- Interactive Search: grabbing a rejected release on its card.
- Manual Import: Import Anyway on the Import button. Import from a folder: Import Automatically on its button.
- Edit show/movie/artist: Move files on Save.
- History (lists, detail screens and the event sheet): Mark as Failed on the row (through the environment) or the sheet's button.
- Stack editor: Discard changes on Cancel.
- Already right: Activity, file deletes, Bazarr subtitles, Portainer rows and menus, Updates.
