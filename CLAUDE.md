# Foyer — working rules

- Always use the superpowers plugin skills for work in this repo (brainstorming before new features, writing-plans, executing-plans / subagent-driven-development, test-driven-development, systematic-debugging, verification-before-completion, requesting-code-review).
- v1 is done (`docs/superpowers/specs/2026-12-08-foyer-v1-design.md`). The current roadmap is `docs/superpowers/specs/2026-12-09-management-parity-design.md`: its Delivery section gives the phase order and status, and its "Decisions made while building" section wins over older text.
- Each phase has its own plan in `docs/superpowers/plans/`. Deferred review findings live in `/mnt/project-files/foyer/deferred-issues.md`.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only (no session links).
- There is no Mac. CI on GitHub Actions (`.github/workflows/build.yml`) is the authority for builds and tests. Put `[skip tests]` in a commit message to skip the Test job and still get the IPA, but only when the person asks for a quick build of a small visual tweak.
- No third-party Swift dependencies. The agreed exceptions are an SSH library and SwiftTerm (the terminal screen) for the Servers phase (the person, 2026-12-11 and 2026-12-12).
- Every important decision, preference or change of direction goes in writing, not just chat: update the parity spec's "Decisions made while building" and the current phase plan as decisions are made, so a fresh thread can work from the files alone.
- One branch per piece of work (a feature, or a round of fixes such as all the Library flicker fixes). Send test builds from that branch and keep fixing on it. Merge into main only when the person says they're happy with it, not after every small fix (the person, 2026-12-11).
- Branches get meaningful names, such as `feat/history` or `fix/polish-1`, never an auto-generated `claude/project-…` name. Rename a generated branch before pushing work.
- Adding a new service: follow `docs/modules/adding-a-service.md`, plus `docs/modules/arr-shaped-services.md` for services shaped like Sonarr and Radarr (Prowlarr, Lidarr, Readarr).
- Don't waste CI (the person, 2026-12-14). Builds no longer cancel each other: a push waits for the running build. So batch commits and push once; don't push to a branch while its build is running unless the running one is already known to be useless; never cancel or re-run a build that is nearly done; check for a running build on main before merging into it.
