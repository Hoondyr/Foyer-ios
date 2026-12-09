# Interactive search and action feedback: design

**Status:** short design (a small feature). Approaches were chosen in the thread on 2026-12-09.

## Why
Device testing showed two gaps:
- There was no way to pick a release by hand. The web UI's interactive search is how the person handles anything automatic search gets wrong.
- Tapping Search gave almost no feedback, so it wasn't clear whether anything happened.

## Goals
- Interactive search from an episode, a season, and a movie. It lists every release the server finds, and you can grab one.
- Every field the web UI shows sits on the card itself. The person said "all info would be shown as it's all important". Nothing is hidden behind a tap.
- Clear feedback for Search, Grab and every other command: what started, when it finished, and whether it failed.

## Non-goals
- Copying the reference screenshot's look. The person said to keep only the information.
- Overriding the episode or movie mapping when grabbing an unparsed release. The web UI's "select series/episode" flow is left out; the server's error message is shown instead.
- Release filters saved on the server. Sorting and hiding live only on the phone.

## Approaches
- **A. Native grouped list, one inset section per release (chosen by the person).** It scrolls long result lists smoothly, gets swipe and long-press for free, and matches the rest of the app.
- B. Custom floating cards. These look more distinctive, but take more code, scroll worse, and feel less native.
- C. Compact rows that open a detail card. Ruled out because the person wants every field visible at once.

## The card (all fields)
- **Status:** a green "Approved" or red "Rejected" badge. A rejected card lists every rejection reason in red.
- **Title:** the full release title, which wraps.
- **Quality:** the quality name.
- **Score:** a signed custom-format score with the format names, e.g. "+1810 · 1080p, DD+ ATMOS".
- **Size and bitrate:** bitrate is an estimate, size ÷ runtime, shown as "≈ 8.6 Mbps".
  - Movie: the movie runtime.
  - Episode: the series runtime × the number of episodes in the release.
  - Full season: the runtime × the episode count of that season.
  - When the runtime is unknown, bitrate is left out.
- **Languages.**
- **Seeders/leechers:** torrent only.
- **Indexer.**
- **Source:** Torrent or Usenet.
- **Age:** "6 days ago", from the publish date.
- **Actions:**
  - A full-width Download button.
  - A button that opens the indexer page (`infoUrl`) in Safari. It's hidden when there's no URL.
  - Swipe to grab, and a long-press menu with Download and Open Indexer Page.
  - Grabbing a rejected release asks for confirmation first.

## The screen
- Sheet title: the episode ("S02E05 · Title"), the season ("Season 2"), or the movie title.
- While loading: a spinner with "Searching indexers…". Server-side searches can take 10–60 seconds, so the request timeout for this call is 120 s.
- Default order: approved first, then by score, then by quality weight.
- A toolbar menu:
  - Sort by Default, Size, Seeders or Age.
  - Hide Rejected toggle.
  - A count, e.g. "42 releases, 30 rejected".
- An empty result shows the system "No Results" view with a retry button.

## API (Sonarr and Radarr v3)
- Search:
  - `GET api/v3/release?episodeId=` for an episode.
  - `?seriesId=&seasonNumber=` for a season (Sonarr).
  - `?movieId=` for a movie (Radarr).
- Grab: `POST api/v3/release` with `{"guid","indexerId"}`.
- Commands: `POST api/v3/command` returns `{id}`. `GET api/v3/command/{id}` gives `status` (queued, started, completed, failed, aborted, cancelled) and `message`.
- Shared release decoding, card model, sort and filter logic go in LibraryManagerCore. Each service only supplies the search and grab calls.

## Feedback
- A shared banner at the bottom of the screen.
  - Search runs show "Searching Season 2…" with a spinner, polled every 2 s until the command ends, for up to 5 minutes.
  - When it ends, the banner shows "Search finished" or "Search failed: <message>", with a success or error haptic, then fades after 3 s.
- Grab shows "Sent to download client" or the server's error.
- Monitor toggles keep their current haptic. Their errors move from the alert into the same banner.

## Left to the builder
- Exact spacing, fonts and the icon for each field, as long as it's native SF Symbols and system styles.
- How the banner is shared between screens: an environment object is fine.
