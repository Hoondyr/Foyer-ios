# Module Framework Docs: Design

**Approved by the person, 2026-12-11.** Delivery step 11 of `2026-12-09-management-parity-design.md`.

## Intent
Sonarr and Radarr are now fully featured. Before more services arrive (Prowlarr, qBittorrent, Overseerr/Jellyseerr, Autobrr…), write down how a service is added, so a **future thread** handed "add service X" can build it from the files alone. The person confirmed the reader is mainly a future thread, so the docs favour step-by-step rules over explanation.

## Goals
- `docs/modules/adding-a-service.md`: the general rules. Numbered steps, each pointing at the real Sonarr or Radarr file that shows how it's done: package targets, `ServiceKind`, instances and Keychain, server addresses and fallback URLs, `HTTPClient` and typed errors, raw-JSON writes, `FeedbackCenter` banners and haptics, list/detail/edit screen patterns, web UI links, test fixtures and the RED-on-CI loop. Then the house rules, then a checklist.
- `docs/modules/arr-shaped-services.md`: for services with the *arr API shape (Prowlarr as the worked example): what `LibraryManagerCore` / `LibraryManagerUI` give as is, what needs a small change, what differs.
- CLAUDE.md links both, so every thread finds them.

## Non-goals
- No code, no starter template module (it would go stale).
- No decision on navigation or non-API-key sign-in.

## Anti-goals
- An arr template dressed up as a general guide: many future services don't work the arr way.
- Guessing at things the navigation step will decide.

## Constraints
- Every claim points at a file that exists on main; names match the code.
- Two parts are marked **"Decided in the navigation step (roadmap 12)"**: where a service appears in the app (today `ServiceModule` only offers a library tab, calendar, queue, history and item screens), and sign-in that isn't an API key (today `testConnection(baseURL:apiKey:)` and the Keychain store hold one key).

## Approaches
- **Rule books in the repo with file pointers** (chosen): exact, checkable, found by every thread through CLAUDE.md.
- A narrative tutorial: reads well, but a thread needs exact rules. Dropped.
- A starter template module: is code, goes stale. Dropped.

## Left to the builder
Section order inside each doc, wording, how much code to quote (short signatures only).
