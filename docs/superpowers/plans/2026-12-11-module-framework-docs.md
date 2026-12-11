# Module Framework Docs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Write the two module rule books and link them from CLAUDE.md.

**Architecture:** Markdown only, under `docs/modules/`. Every step in the docs names a real file on main.

**Tech Stack:** Markdown. No code changes.

**Spec:** `docs/superpowers/specs/2026-12-11-module-framework-docs-design.md`.

## Global Constraints
- No code changes; CI skips docs-only pushes.
- Every file path and type name quoted in the docs must exist on main (checked with `grep`/`ls` before the doc is committed).
- Navigation and non-API-key sign-in are marked "Decided in the navigation step (roadmap 12)", not guessed.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only. Branch `docs/module-framework`.

## Review Focus
1. A path or type name in the docs that doesn't exist (verified by a script in Task 3).
2. A rule stated as general that is really arr-only (read each step of doc 1 asking "does this hold for qBittorrent?").
3. A house rule missing from doc 1 that the spec's "Decisions made while building" or CLAUDE.md states.

---

### Task 1: Adding a service
- [x] Read the files each step points at (`Core/Instances`, `Core/Networking`, `Core/JSON`, `SharedUI/ServiceModule.swift`, `ServiceRegistry.swift`, `FeedbackCenter.swift`, `LoadableView.swift`, `SonarrCore/SonarrClient.swift`, `SonarrUI/SonarrModule.swift`, the app target's registration, `Package.swift`, a test fixture and fake, `.github/workflows/build.yml`).
- [x] Write `docs/modules/adding-a-service.md`: numbered steps with file pointers, house rules, checklist, the two "navigation step" markers.

### Task 2: Services shaped like Sonarr and Radarr
- [x] Read `LibraryManagerCore` / `LibraryManagerUI` and how Sonarr and Radarr plug into them.
- [x] Write `docs/modules/arr-shaped-services.md`: reuse as is / small change / differs, with a Prowlarr mapping (Prowlarr's API facts checked against its source on GitHub, not memory).

### Task 3: Check, link and finish
- [x] Script: extract every backticked path and `Type` from both docs and confirm each exists on main. Fix any miss.
- [x] Re-read doc 1 against Review Focus 2 and 3.
- [x] CLAUDE.md links both docs. The parity spec's Delivery step 11 is marked Done. Copy the docs, this plan and the design to `/mnt/project-files/foyer/`.
- [x] Fast-forward main.

## Built (2026-12-11)
- Both docs written; every backticked path and type was checked against the code by a script (the only misses were placeholders like `<Name>Core` and names the docs propose, such as `APIVersion`).
- Ruling: Prowlarr endpoints are listed as expected shapes to confirm against Prowlarr's source before building, because this session can't read other repositories.
- Ruling: `decodeArray`, `HTTPClient.patch` and `CommandTracker` live in the arr targets today; the general guide says to move them to `Core` when a non-arr service needs them, rather than copy them.
