# Servers S4: images, volumes, networks and Updates — Implementation Plan

**Status: Done.** Merged into main 2026-12-14 after the person approved the round 3 build ("server looks good"). Plan written 2026-12-13. Tasks 1 to 4 built 2026-12-14 (RED seen on CI run 49179722748, GREEN 36d1587). Review: two Important findings fixed test-first (a container on a moved tag shows Update available; Pull Image by digest pulls that digest), minors deferred as #97–#101. First test build sent 2026-12-14 (run 49189007225); the person: "Looks good" plus the round 2 asks below. Round 2 built test-first (RED runs 49237111239 and 49241308455), reviewed (one Important fixed, minors #102–#106 deferred); round 2 test build from run 49245499621 (d208f03). Waiting for the person. Rulings: no counts on the Images, Volumes and Networks tiles; Open in Portainer per screen; `ImageUpdateCache` is observable; the server id is passed to the container screens. Branch `feat/servers` (S3 merged into main 2026-12-13).

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The rest of Portainer's Docker pages (Images, Volumes, Networks) as machine tiles, and the Updates view the person asked for: containers whose image has a newer version, a link to see what changed, and Recreate with Pull Latest Image.

**Architecture:**
- `PortainerCore` gains models, client calls and tested view models for images, volumes and networks, all through Portainer's Docker pass-through (`api/endpoints/{env}/docker/…`).
- **Updates are worked out by Foyer, not Portainer.** Portainer's image status (`api/docker/{env}/containers/{id}/image_status`) exists only in Business Edition; Community Edition's web UI hides it (`isBE` in `ImageStatus.tsx`, checked 2026-12-13) and its API has no such route. Foyer asks Docker instead: `GET distribution/{image}/json` makes the Docker host ask the registry for the tag's current digest, and that is compared with the local image's `RepoDigests`. A pure, tested `ImageUpdates` does the comparison; `UpdateLink` picks the "what changed" page.
- Results are kept in memory per environment for 15 minutes (`ImageUpdateCache`), so the machine screen's Updates tile can show a count without asking every registry each time.
- `PortainerUI` adds Images, Volumes, Networks and Updates tiles and screens. Container rows and the container screen show "Update available" when the cache knows.

**Tech Stack:** Swift 6, SwiftUI (iOS 27), Swift Testing, CI on GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md` (Portainer → Images, volumes and networks; Delivery item 4 for Updates; Decisions made while building).

## Global Constraints
- No swipe actions; plain button names, no trailing "…"; negatives show an X; `FeedbackCenter` for results and long jobs; destructive actions ask first (Remove, Remove Unused, Recreate).
- No third-party code. Test first, RED seen on CI before GREEN.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Docker API facts (Docker Engine API 1.41+, through Portainer's pass-through)
- `GET images/json` → `[{Id, RepoTags (may be null or ["<none>:<none>"]), RepoDigests (may be null), Created (Unix), Size}]`.
- `POST images/create?fromImage=<name>&tag=<tag>` streams JSON lines; a failure can arrive as a line with `error`/`errorDetail` under HTTP 200.
- `DELETE images/{id}` (409 when a container uses it; Foyer doesn't force). `POST images/prune?filters={"dangling":["false"]}` removes every unused image → `{ImagesDeleted, SpaceReclaimed}`.
- `GET volumes` → `{Volumes: [{Name, Driver, Mountpoint, CreatedAt, Labels}]}`. `DELETE volumes/{name}`. `POST volumes/prune?filters={"all":["true"]}` removes unused named volumes too → `{VolumesDeleted, SpaceReclaimed}`.
- `GET networks` → `[{Id, Name, Driver, Scope, IPAM: {Config: [{Subnet, Gateway}]}}]` (the list has no containers). `DELETE networks/{id}`. Built-in: `bridge`, `host`, `none`.
- `containers/json` also gives `ImageID`, `Mounts` (`[{Type, Name}]`, volumes have `Type: "volume"`) and `NetworkSettings.Networks` (keys are network names). Unused images, unused volumes and a network's containers come from these.
- `GET distribution/{name}/json` → `{Descriptor: {digest}}` (the tag's digest on the registry; private registries without saved credentials fail, shown as "Couldn't check").

## Review Focus
1. **An image Foyer can't check** (built locally, so no `RepoDigests`; a private registry; the image named by its id): shown as "Couldn't check" or "Built locally", never as up to date or as an update. Test: `ImageUpdatesTests.uncheckableImagesAreNotCalledUpToDate`.
2. **Two containers on the same image** ask the registry once. Test: `ImageUpdatesTests.eachImageIsCheckedOnce`.
3. **A pull that fails inside a 200 stream** is reported as a failure. Test: `ImageClientTests.pullStreamErrorThrows`.
4. **Built-in networks** (bridge, host, none) offer no Remove. Test: `NetworksModelTests.builtInNetworksCannotBeRemoved`.
5. **Unused** is worked out from all containers, stopped ones included: an image or volume used only by a stopped container is not unused. Test: `ImagesModelTests.stoppedContainersStillUseTheirImages`, `VolumesModelTests.stoppedContainersStillUseTheirVolumes`.

---

### Task 1: Models and client calls

**Files:** create `Sources/PortainerCore/DockerResources.swift`; modify `PortainerClient.swift`, `PortainerModels.swift` (`DockerContainer` gains `imageID: String`, `volumes: [String]`, `networks: [String]`), `PortainerModule.swift` (lazy client), `FakePortainer.swift`. Tests: `Tests/PortainerCoreTests/ImageClientTests.swift`, fixtures `images.json`, `volumes.json`, `networks.json`, `pull-ok.txt`, `pull-error.txt`, `prune-images.json`, `distribution.json`; extend `containers.json` with `ImageID`, `Mounts`, `NetworkSettings`.

**Interfaces:**
- Produces: `DockerImage {id, tags: [String] (no "<none>:<none>"), digests: [String] (the sha256 part of RepoDigests), created: Date?, size: Int64}`; `DockerVolume {name, driver, mountpoint, created: Date?}`; `DockerNetwork {id, name, driver, scope, subnets: [String]; isBuiltIn}`; `PruneResult {count: Int, reclaimed: Int64}`.
- Produces on `PortainerServicing`: `images(env:)`, `pullImage(env:reference:)`, `removeImage(env:id:)`, `pruneImages(env:) -> PruneResult`, `volumes(env:)`, `removeVolume(env:name:)`, `pruneVolumes(env:) -> PruneResult`, `networks(env:)`, `removeNetwork(env:id:)`, `registryDigest(env:reference:) -> String`.
- `ImageReference.split(_:) -> (name: String, tag: String)` ("nginx" → ("nginx", "latest"); "ghcr.io/a/b:1.2" → ("ghcr.io/a/b", "1.2"); "host:5000/x" → ("host:5000/x", "latest"); digests "x@sha256:…" keep the name and tag "").

- [ ] **Step 1: failing tests:** `imagesDecode` (tags without `<none>`, digests, size, created), `containersHaveImageVolumesAndNetworks`, `pullSendsNameAndTag`, `pullStreamErrorThrows` (`APIError.server(status: 200, message: "manifest unknown")`), `removeImageDoesNotForce`, `pruneImagesRemovesAllUnused` (filters query, result), `volumesDecode`, `pruneVolumesIncludesNamed`, `networksDecode` (subnets, built-in), `registryDigestReadsDescriptor` (path `distribution/ghcr.io/a/b:latest/json`), `imageReferenceSplits`.
- [ ] **Step 2:** RED on CI (with Task 2 and 3's tests). **Step 3:** implement. **Step 4:** GREEN. **Step 5:** commit.

### Task 2: Images, volumes and networks view models

**Files:** create `Sources/PortainerCore/DockerResourceModels.swift`; tests `Tests/PortainerCoreTests/DockerResourceModelsTests.swift`.

**Interfaces:**
- `ImagesModel(env:client:)`: `state: Loadable<[ImageRow]>` (`ImageRow {image, usedBy: [String] (container names); isUnused}`), sorted by first tag, untagged last; `search`; `pull(_ reference:)`, `remove(_:)`, `pruneUnused() -> PruneResult`; each reloads after, even on failure.
- `VolumesModel(env:client:)`: `VolumeRow {volume, usedBy; isUnused}`; `remove`, `pruneUnused`.
- `NetworksModel(env:client:)`: `NetworkRow {network, containers: [String]; canRemove: !isBuiltIn}`; `remove`.

- [ ] **Step 1: failing tests:** `ImagesModelTests.unusedImagesHaveNoContainers`, `.stoppedContainersStillUseTheirImages`, `.untaggedImagesSortLast`, `.actionsReloadEvenAfterFailure`; `VolumesModelTests.stoppedContainersStillUseTheirVolumes`, `.pruneReportsCount`; `NetworksModelTests.containersAreListedPerNetwork`, `.builtInNetworksCannotBeRemoved`.
- [ ] Steps 2 to 5 as Task 1.

### Task 3: Updates

**Files:** create `Sources/PortainerCore/ImageUpdates.swift`; tests `Tests/PortainerCoreTests/ImageUpdatesTests.swift`.

**Interfaces:**
- `ImageUpdateStatus: upToDate, updateAvailable, builtLocally, couldNotCheck`.
- `ImageUpdates.check(containers: [DockerContainer], images: [DockerImage], digest: (String) async throws(APIError) -> String) async -> [String: ImageUpdateStatus]` keyed by container id; one registry call per image reference, at most 4 at a time; image named by id or with no tag → `couldNotCheck`; no `RepoDigests` → `builtLocally`; a remote digest in the image's digests → `upToDate`, else `updateAvailable`; a failed call → `couldNotCheck`.
- `UpdateLink.url(image: String, labels: [String: String]) -> URL?`: `org.opencontainers.image.source` on github.com → `<source>/releases`; another http(s) source → itself; Docker Hub (no registry host, or `docker.io`) → `https://hub.docker.com/r/<namespace>/<name>/tags` (`_/<name>` for official images); `ghcr.io/<owner>/<name>` → `https://ghcr.io/<owner>/<name>` (GitHub's package page); `lscr.io/linuxserver/<name>` → `https://github.com/linuxserver/docker-<name>/releases`; otherwise nil.
- `@MainActor ImageUpdateCache.shared`: `results(server: UUID, env: Int) -> (date: Date, statuses: [String: ImageUpdateStatus])?`, `store(...)`, valid for 15 minutes.
- `UpdatesModel(server:env:client:)`: `state: Loadable<[UpdateRow]>` (`UpdateRow {container, status, link: URL?}`; updates first, then couldn't-check, then up to date), `check(force: Bool)` (uses the cache unless forced), `recreate(_:)` (pull latest, then the row is checked again).

- [ ] **Step 1: failing tests:** `ImageUpdatesTests.newerDigestIsAnUpdate`, `.sameDigestIsUpToDate`, `.uncheckableImagesAreNotCalledUpToDate`, `.eachImageIsCheckedOnce`, `.failedCheckIsCouldNotCheck`; `UpdateLinkTests.githubSourceOpensReleases`, `.dockerHubOfficialAndNamespaced`, `.ghcrAndLinuxServer`, `.unknownRegistryHasNoLink`; `UpdatesModelTests.updatesFirst`, `.usesCacheUntilForced`, `.recreatePullsAndChecksAgain`.
- [ ] Steps 2 to 5 as Task 1.

### Task 4: Screens and tiles

**Files:** create `Sources/PortainerUI/ImagesScreen.swift`, `VolumesScreen.swift`, `NetworksScreen.swift`, `UpdatesScreen.swift`; modify `PortainerTiles.swift`, `ContainersScreen.swift` (row mark), `ContainerScreen.swift` ("Update available" row with the link), `PortainerModule.swift` (web links gain Images, Volumes, Networks).

- **Tiles** (order `.images` for Images, Volumes, Networks; `.updates` for Updates): Images ("N, M unused"), Volumes, Networks, Updates ("N updates" from the cache, "Check" when none cached).
- **Images:** rows with first tag (or "Untagged" and the short id), size, created, "Unused"; long-press Remove; toolbar **Pull Image** (a sheet with the name, then progress in the banner) and **Remove Unused** (asks, then "Removed N images, freed X").
- **Volumes:** name, driver, "Unused", used by; Remove; Remove Unused.
- **Networks:** name, driver, subnet, containers; Remove only for non-built-in.
- **Updates:** rows with the container, image, status; "Update available" rows have **See What's New** (opens the link) and **Recreate with Latest Image** (asks first; runs in the banner); a **Check Again** toolbar button; the time of the last check.
- Container rows: a small "Update available" line when the cache says so.

- [ ] **Step 1:** Build. **Step 2:** CI green. **Step 3:** Commit.

### Task 5: Docs, review and test build
- [ ] Update `docs/modules/adding-a-service.md` if hooks change, the spec's Decisions (S4 calls, the CE finding), this plan's status, the roadmap; copy them to `/mnt/project-files/foyer/`.
- [ ] Whole-branch review (superpowers:requesting-code-review, opus) with this Review Focus; fix Critical and Important test-first; minors to `deferred-issues.md`.
- [ ] Send the test build: the new tiles; pull an image; remove one; Remove Unused for images and volumes; networks; Updates with a link and a recreate.
- [ ] After approval: fast-forward main, mark S4 done.


---

## Round 2: the person's feedback on the first S4 build (2026-12-14)

The person: "Looks good", then six asks. Decisions (also in the spec's "S4 round 2"):

1. **Confirmations open from what was tapped.** On iOS 26+ a confirmation shows as a popover pointing at the view it is attached to; ours were attached to the whole screen, so they pointed at the top. Each confirmation moves onto its row (per-row `isPresented`, as in Activity) or onto its toolbar button. Applies to Images, Volumes, Networks, Updates and the container actions on Containers, Stack and Container screens.
2. **Hide and reorder tiles.** `TileLayout` (Core, Codable): `order: [String]`, `hidden: Set<String>`; `arrange(keys:) -> (shown: [String], hidden: [String])` keeps saved order, puts tiles it hasn't seen after the saved ones in their default order; `hide`, `show`, `move(_:to:)`. Saved once for all machines in UserDefaults (`servers.tileLayout`) by tile key. `MachineTile.key` (default: the title, lowercased). Long-press a tile: **Hide** and **Edit Tiles**; Edit Tiles is a sheet with every tile, a switch each and drag handles. Volumes and Networks stay visible until hidden.
3. **Web button** on the machine screen is a menu: Open in Portainer first (when Portainer is joined), then Open in Beszel. `@Entry machineWebPages: [MachineWebPage]` from ServersScreen.
4. **Images icon:** `opticaldisc` (a disk image).
5. **Stacks tile badge** "x of y running": `DockerSummary.stacks` and `.runningStacks`, counted from containers' compose project labels (a stack runs when any of its containers runs). Stacks with no containers at all aren't counted (cost: a stopped-and-removed stack is missing from the count).
6. **Private registries.** Portainer's Docker proxy passes `X-Registry-Auth` through unchanged for `distribution/…` (only `images/create` and push swap in Portainer's saved registries, by `registryId`; checked in `api/http/proxy/factory/docker/transport.go`), and Portainer never returns saved registry passwords. So Foyer keeps its own: `RegistryCredential {host, username, token}`, stored as JSON in the Keychain per Portainer server (`portainer.registries.<server id>`). `RegistryAuth.header(for reference:, credentials:) -> String?` matches the reference's registry host (`docker.io` when none) and builds base64url JSON `{username, password, serveraddress}`. `registryDigest(env:reference:auth:)` sends it. Updates gets a **Registry Sign-ins** screen (toolbar) to add and remove them.

7. **Quieter Updates rows** (the person, 2026-12-14: too much text on the buttons): name, image on one line, status label; for an update, two round icon-only buttons (safari: See What's New; arrow.down.circle: Recreate with Latest Image) with their names kept for VoiceOver and in the long-press menu.

Tests (RED first): `TileLayoutTests` (savedOrder, unseenTilesGoLast, hiddenAreSeparate, moveReorders, codableRoundTrip), `PortainerMachinesTests.stacksAreCountedFromContainers`, `RegistryAuthTests` (matchesHost, dockerHubWhenNoHost, noMatchIsNil, headerIsBase64URLJSON), `ImageClientTests.digestSendsRegistryAuth`, `UpdatesModelTests.privateImageUsesItsSignIn`, `RegistryCredentialStoreTests.savesAndLoads`.


## Round 3 (2026-12-14)
The person: "servers looks good", with: the Stacks tile said 2 of 2 running with 4 stacks (2 stopped); temperature in the at-a-glance header; CPU and RAM look stale.
- `PortainerMachines` also asks `stacks(env:)` (a failure falls back to the containers' compose labels). Test: `PortainerMachinesTests.stoppedStacksComeFromPortainer`.
- Images tile badge: `imagesDiskUsage(env:) -> Int64` (`GET system/df?type=image`, `LayersSize`), fetched with the machine list into `DockerSummary.imagesBytes`; shown in file-style units. Tests: `ImageClientTests.imagesDiskUsageReadsLayersSize`, and `stoppedStacksComeFromPortainer` checks `imagesBytes`.
- `MachineHeader` shows `machine.temperature`.
- Stale CPU and RAM: Beszel's one-minute agent interval, not Foyer (already reloading every 30 s). No change; live numbers with SSH in S6.

Round 3 built test-first (RED run 49276548657, GREEN 8d80d78); test build from run 49280960933 (second attempt: the first hung starting the simulator). Waiting for the person.
