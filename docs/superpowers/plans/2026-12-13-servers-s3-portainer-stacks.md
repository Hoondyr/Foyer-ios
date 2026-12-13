# Servers S3: Portainer stacks and the tile grid — Implementation Plan

**Status:** plan written 2026-12-13; built 2026-12-13 (Tasks 1 to 4, tests RED then GREEN on CI); reviewed (3 Important fixed, 11 minors deferred as #86 to #96). **Done**, merged into main 2026-12-13 after the person's feedback (search fields always shown; one machine, one screen with Overview) ("looks great"). Branch `feat/servers` (S2 merged into main 2026-12-13).

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Portainer stacks managed as in the web UI (list, start, stop, redeploy, Git pull and redeploy, edit the compose file and variables, create, delete), and the machine screen becomes the tile grid the person picked.

**Architecture:**
- `PortainerCore` gains stack models, client calls and tested view models (`StacksModel`, `StackModel`, `StackEditorModel`), plus a pure `StackList.rows` that merges Portainer's stacks with the Compose projects seen on containers (projects Portainer didn't start are "Limited": view only).
- `SharedUI` replaces the `machineSection` hook with `machineTiles` (a module adds tiles to another module's machine screen) and draws them with `MachineTileGrid`. The `machineSections` environment value becomes `machineTiles`.
- Beszel's machine screen becomes a one-line header plus the grid. Its charts move to a **Charts** screen (range picker and the same charts, each still opening its detail screen). Portainer adds **Containers** and **Stacks** tiles; the Docker card goes away.
- `PortainerUI` gains the Stacks list, the stack screen, the compose editor (a UIKit text view with no autocorrect, smart quotes or smart dashes) and Create Stack.

**Tech Stack:** Swift 6, SwiftUI (iOS 27), Swift Testing, CI on GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md` (Portainer → Stacks; "Machine screen layout: a tile grid" under Decisions made while building).

## Global Constraints
- No swipe actions. Plain button names, no trailing "…". Anything negative shows an X. `FeedbackCenter` for results; long jobs (deploys) go through `FeedbackCenter.run`.
- Destructive actions ask first: Stop, Redeploy, Pull and Redeploy, Update the Stack, Delete.
- A swipe down never throws away an edit (`interactiveDismissDisabled` while dirty; Cancel asks first when dirty).
- Writes send the stack's own values back with only the changed ones replaced (variables, prune setting).
- Updates send both `RepullImageAndRedeploy` and the deprecated `PullImage` (Portainer 2.27 LTS to 2.45).
- No third-party code. Test first, RED seen on CI before GREEN.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` only.

## Portainer facts (checked against Portainer's `develop` source, 2026-12-13)
- `GET api/stacks?filters={"EndpointID":N}` → `[Stack]`: `Id`, `Name`, `Type` (1 Swarm, 2 Compose, 3 Kubernetes), `EndpointId`, `Status` (1 active, 2 inactive; newer values decode as unknown), `Env` (`[{name, value}]`, may be null), `GitConfig` (`URL`, `ReferenceName`, `ConfigFilePath`, may be null), `Option` (`Prune`, may be null), `CreationDate`, `UpdateDate` (Unix seconds).
- `GET api/stacks/{id}/file` → `{StackFileContent}`.
- `POST api/stacks/{id}/start?endpointId=N`, `POST api/stacks/{id}/stop?endpointId=N`.
- `PUT api/stacks/{id}?endpointId=N` with `{StackFileContent, Env, Prune, RepullImageAndRedeploy, PullImage}`.
- `PUT api/stacks/{id}/git/redeploy?endpointId=N` with `{RepositoryReferenceName, RepositoryAuthentication, RepositoryUsername, RepositoryPassword, Env, Prune, RepullImageAndRedeploy, PullImage}`. Newer Portainer keeps the saved Git credentials on its own; **2.27 uses the saved password only when `RepositoryAuthentication` is true and the user name is sent**, so Foyer sends the saved user name (`GitConfig.Authentication.Username`) with an empty password (found in review, checked against `release/2.27`).
- `DELETE api/stacks/{id}?endpointId=N&external=false`.
- `POST api/stacks/create/standalone/string?endpointId=N` with `{Name, StackFileContent, Env}` → `Stack`.

## Review Focus
1. **A Compose project Portainer didn't start** (its containers carry `com.docker.compose.project` but no stack has that name in this environment): shown as Limited, its containers listed, no Edit, Start, Stop, Redeploy or Delete. Test: `StackListTests.projectsPortainerDidNotStartAreLimited`.
2. **A stack with the same name in another environment**: only this environment's stacks are listed and counted. Test: `PortainerClientTests.stacksAreFilteredByEnvironment` (query) and `StackListTests.otherEnvironmentsAreIgnored`.
3. **Null `Env`, `GitConfig` or `Option`** from Portainer decode to empty or nil, not a failed list. Test: `PortainerClientTests.stackWithNullsDecodes`.
4. **A failed update keeps the draft** and stays dirty, so nothing typed is lost. Test: `StackEditorModelTests.failedSaveKeepsTheDraft`.
5. **A new stack's name** with capitals, spaces or symbols is refused before sending, with the reason. Test: `StackEditorModelTests.stackNamesFollowDockerRules`.

---

### Task 1: Stack models and client

**Files:**
- Create: `Sources/PortainerCore/StackModels.swift`
- Modify: `Sources/PortainerCore/PortainerClient.swift`
- Test: `Tests/PortainerCoreTests/PortainerClientTests.swift`, fixtures `stacks.json` (one Compose stack with env and Option, one Git stack, one with null Env/GitConfig/Option), `stack-file.json`, `stack.json`
- Modify: `Tests/PortainerCoreTests/FakePortainer.swift`

**Interfaces:**
- Produces: `PortainerStack: Decodable, Sendable, Identifiable, Hashable {id: Int, name: String, type: StackType, endpointID: Int, status: StackStatus, variables: [StackVariable], git: StackGit?, prune: Bool, created: Date?, updated: Date?; isGit: Bool}`; `StackType` (LenientEnum: swarm 1, compose 2, kubernetes 3, unknown); `StackStatus` (active 1, inactive 2, unknown); `StackVariable: Codable, Hashable, Sendable {name, value}` (JSON keys `name`, `value`); `StackGit {url, reference, path}`; `StackDeployOptions {repull: Bool, prune: Bool}`.
- Produces on `PortainerServicing`: `stacks(env:) -> [PortainerStack]`, `stackFile(id:) -> String`, `startStack(id:env:)`, `stopStack(id:env:)`, `updateStack(id:env:file:variables:options:)`, `gitRedeploy(id:env:reference:variables:options:)`, `deleteStack(id:env:)`, `createStack(env:name:file:variables:) -> PortainerStack`.

- [ ] **Step 1: Write the failing tests** in `PortainerClientTests`: `stacksDecode` (names, types, status, variables, Git URL and reference, prune, dates), `stackWithNullsDecodes` (variables `[]`, git nil, prune false), `stacksAreFilteredByEnvironment` (path `api/stacks`, query `filters={"EndpointID":3}`), `stackFileReadsContent`, `startStopAndDeleteSendEndpointID` (paths and `endpointId=3`, delete has `external=false`), `updateSendsFileVariablesAndBothPullFlags` (body has `StackFileContent`, `Env` as `[{name,value}]`, `Prune`, `RepullImageAndRedeploy` and `PullImage` both equal to `options.repull`), `gitRedeploySendsReference`, `createSendsNameFileAndVariables` (path `api/stacks/create/standalone/string`, query `endpointId=3`). Stub the protocol methods in `PortainerClient` and `FakePortainer` with `fatalError`-free placeholders that return empty values.
- [ ] **Step 2: Push; RED on CI** with only these tests failing.
- [ ] **Step 3: Implement** the client calls and decoding.
- [ ] **Step 4: GREEN on CI** (comes with Task 2's RED/GREEN to save CI runs if both are ready).
- [ ] **Step 5: Commit.**

### Task 2: Stack list and view models

**Files:**
- Create: `Sources/PortainerCore/StackList.swift`, `Sources/PortainerCore/StackModels+ViewModels.swift` (named `StackViewModels.swift`)
- Test: `Tests/PortainerCoreTests/StackListTests.swift`, `Tests/PortainerCoreTests/StackViewModelsTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces: `StackRow: Identifiable, Hashable {id: String (name), name, stack: PortainerStack?, containers: [DockerContainer], running: Int; isLimited: Bool (stack == nil)}`; `StackList.rows(stacks: [PortainerStack], containers: [DockerContainer], env: Int) -> [StackRow]` (sorted by name, case-insensitive; Portainer stacks of other environments dropped; a Portainer stack with no containers still listed).
- Produces: `@MainActor @Observable StacksModel(env:client:)` with `state: Loadable<[StackRow]>`, `search`, `visibleRows`, `load()` (stacks and containers together); `StackModel(env:name:client:)` with `row: Loadable<StackRow>`, `file: String?`, `load()`, `start()`, `stop()`, `redeploy(options:)` (sends the current file and variables), `pullAndRedeploy(options:)` (Git, its own reference), `delete() -> Bool`; each action reloads afterwards, even after a failure, and throws `APIError` for `FeedbackCenter`. `StackEditorModel(env:client:stack: PortainerStack?, file: String)` with `name`, `file`, `variables: [StackVariable]`, `isDirty`, `nameProblem: String?`, `variablesProblem: String?`, `save(options:)` (update) and `create() -> PortainerStack`.
- Name rule (Docker Compose project names): lowercase letters, digits, `-` and `_`, starting with a letter or digit. Problems: "Use lowercase letters, numbers, - and _ only." / "Start with a letter or number." / "Enter a name." Variables: names can't be empty or repeat ("Each variable needs a name." / "Variable names must be different.").

- [ ] **Step 1: Write the failing tests:** `StackListTests.projectsPortainerDidNotStartAreLimited`, `.otherEnvironmentsAreIgnored`, `.stacksWithoutContainersAreListed`, `.runningCountsOnlyRunningContainers`, `.sortedByNameIgnoringCase`; `StacksModelTests.searchMatchesNames`; `StackModelTests.redeploySendsCurrentFileAndVariables`, `.pullAndRedeployUsesGitReference`, `.actionsReloadEvenAfterFailure`, `.deleteReturnsTrueAndSendsEndpoint`; `StackEditorModelTests.stackNamesFollowDockerRules` (`"media"` ok, `"Media"`, `"my stack"`, `"-x"`, `""` refused with the texts above), `.variablesNeedUniqueNames`, `.dirtyOnlyAfterAChange`, `.failedSaveKeepsTheDraft`, `.saveKeepsUntouchedVariablesAndPrune`.
- [ ] **Step 2: RED on CI** (only these failing).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: GREEN on CI.**
- [ ] **Step 5: Commit.**

### Task 3: Tile grid on the machine screen

**Files:**
- Modify: `Sources/SharedUI/ServiceModule.swift` (replace `machineSection` with `machineTiles`; `@Entry machineTiles: [MachineTile]`)
- Create: `Sources/SharedUI/MachineTiles.swift` (`MachineTile`, `MachineTileGrid`, `MachineHeader`)
- Modify: `Sources/SharedUI/ServersScreen.swift`, `Sources/BeszelUI/MachineScreen.swift` (+ new `ChartsScreen.swift`), `Sources/PortainerUI/PortainerModule.swift`, `DockerSection.swift` (becomes `PortainerTiles.swift`: tiles plus the Portainer-only machine screen)
- Test: `Tests/SharedUITests/MachineTileTests.swift`

**Interfaces:**
- Produces: `MachineTile: Identifiable {id: String, title, systemImage, badge: String?, troubled: Bool, order: MachineTile.Order, destination: AnyView}`; `MachineTile.Order: Int, Comparable` with `charts 0, containers 10, stacks 20, images 30, updates 40, terminal 50, tools 60, snippets 70, media 80, other 90`; `MachineTile.arranged(_:) -> [MachineTile]` (by order, then title).
- Produces: `ServiceModule.machineTiles(for: MachineSummary, instance:, context:) -> [MachineTile]` (`@MainActor`, default `[]`), for the module's own machine and for machines joined to another card.
- `MachineTileGrid(tiles:)`: `LazyVGrid` with three flexible columns; each tile a rounded square (secondary background, 16 pt corners), the symbol, the title, the badge (red with an X symbol when `troubled`), opening `destination`.
- `MachineHeader`: one line: status dot and word, CPU and memory percent when known; under it the OS line (Beszel only).
- Beszel tiles: **Charts** (opens `ChartsScreen`: range picker and today's charts, each opening its detail screen), **Fans and Batteries** (when reported, `.other`), **Containers** (Beszel's read-only list, only when no other module adds a containers tile), **Alerts** (count; red X when one is triggered; `.other`).
- Portainer tiles: **Containers** (count; red X when troubled), **Stacks** (opens `StacksScreen`). Long-press shortcuts gain **Stacks**.
- Portainer-only machine: the header plus the same tiles.

- [ ] **Step 1: Write the failing test** `MachineTileTests.arrangedByOrderThenTitle`.
- [ ] **Step 2: RED on CI.**
- [ ] **Step 3: Implement** the hook, grid, header, Charts screen and both modules' tiles; remove `machineSection`, `machineSections` and the Docker card.
- [ ] **Step 4: GREEN on CI.**
- [ ] **Step 5: Commit.**

### Task 4: Stacks screens

**Files:**
- Create: `Sources/PortainerUI/StacksScreen.swift`, `StackScreen.swift`, `StackEditorScreen.swift`, `CodeEditor.swift`, `StackDeploySheet.swift`

**Interfaces:**
- Consumes: Tasks 1 to 3. Container rows and actions reuse `ContainerActionButtons` and `ContainerActionDialogs`.
- **Stacks list:** rows with name, Active/Inactive (green or grey dot), "Git" or "Compose", "N of M running", "Limited" for Limited rows; search; toolbar **Create Stack**; pull to refresh; empty "No Stacks".
- **Stack screen:** status section (status, type, Git URL and reference, created, updated); actions: **Start** or **Stop**, **Redeploy** (Compose) or **Pull and Redeploy** (Git), **Edit Stack** (Compose only), **Delete** (destructive, in the toolbar menu); each asks first and runs through `FeedbackCenter.run` ("Redeploying media", "Redeployed media"). Containers section with the same rows and actions as the containers list. Limited stacks: a footnote "Started outside Portainer. View only." and only the containers.
- **Deploy sheet** (Redeploy, Pull and Redeploy, Update the Stack): switches **Re-pull Images and Redeploy** and **Prune Services** (starts from the stack's own prune), then the action button.
- **Editor:** full screen; `CodeEditor` (UITextView, monospaced, `autocorrectionType = .no`, `autocapitalizationType = .none`, `smartQuotesType = .no`, `smartDashesType = .no`, `spellCheckingType = .no`); a **Variables** screen with name and value rows (add, edit, remove; remove with the X button on the row, no swipe); **Update the Stack** opens the deploy sheet; Cancel asks when dirty; `interactiveDismissDisabled(isDirty)`; problems shown under the fields in red with an X.
- **Create Stack:** the same editor with a Name field; **Deploy**; on success the new stack opens.

- [ ] **Step 1:** Build. **Step 2:** CI green. **Step 3:** Commit.

### Task 5: Docs, review and test build
- [ ] Update `docs/modules/adding-a-service.md` (`machineTiles` in place of `machineSection`), the spec's "Decisions made while building" (S3 calls), this plan's status, the roadmap; copy them to `/mnt/project-files/foyer/`.
- [ ] Whole-branch review (superpowers:requesting-code-review) with this Review Focus; fix Critical and Important test-first; minors to `deferred-issues.md`.
- [ ] Send the test build: the machine screen's tiles and the Charts screen; Stacks list with a Limited project; Start and Stop; Redeploy with re-pull; edit a compose file and a variable, Update the Stack; a Git stack's Pull and Redeploy; Create Stack and Delete it.
- [x] After approval: fast-forward main, mark S3 done.
