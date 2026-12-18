# Servers S5: SSH terminal — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** built 2026-12-14 (Tasks 1 to 7), opus review done and its 8 Important findings fixed, test build sent; The person's first test found two bugs (generated keys refused by Citadel's reader; fixed with Foyer's own key writer) and asked for three changes (copy banners in sheets, a red session count on the Terminal tile instead of the floating button, sessions kept through the background and reconnected); a second test build carried them, and the person said it "works good". Round 3: Back closes a session (hold for Keep Running), Close Sessions on the Terminal tile's long press, no three-dot menu in the terminal. Round 4: a More menu (New Session, Leave Without Closing) instead of +, Back a plain close, key bar keys one size. Decisions are in the Servers spec, "S5 building" and "S5 test feedback". **Done: merged into main 2026-12-18** (the person: "ssh looks great go ahead").
Earlier status: plan written 2026-12-14. Branch `feat/servers` (S4 merged into main 2026-12-14). Execution: Native (superpowers:executing-plans), one fresh opus review at the end.

**Goal:** SSH hosts as Foyer servers, a shared SSH Keys list with an install command, a real terminal (SwiftTerm) with several sessions and a floating button, and a console inside a Portainer container on the same terminal screen. Also, from the S4 approval: the Updates tile always shows a count.

**Architecture:** A new Foundation-only `SSHCore` (key and host records, host-key trust, install command, key bar bytes, session list) tested on CI like the other cores, and an Apple-only `SSHUI` that holds the only code touching Citadel and SwiftTerm. SSH plugs into the Servers tab through the existing hooks (`machineSource`, `machineTiles`, `machineShortcuts`). Two small new hooks: a Settings link (SSH Keys) and an app-wide overlay (the floating terminal button).

**Tech Stack:** Swift 6, SwiftUI iOS 27, typed throws, Swift Testing. Citadel 0.12.1 (exact) with the Wellz26 SwiftNIO SSH fork pinned to 0.3.8 (exact, a direct dependency so the version can't drift), SwiftTerm 1.99.6 (exact).

**Spec:** `docs/superpowers/specs/2026-12-12-servers-design.md` (sections "SSH", "Easy key setup", "Settled after the builder check", "After S4").

## Global Constraints
- Third-party code: only Citadel (with its own dependencies: SwiftNIO, the SwiftNIO SSH fork, Swift Crypto, swift-log, BigInt) and SwiftTerm. Pinned with `exact:` in `Packages/Modules/Package.swift` (Citadel `0.12.1`, `https://github.com/Wellz26/swift-nio-ssh.git` `0.3.8`, SwiftTerm `1.99.6`), declared only on Apple platforms (`#if !os(Linux)`). Updating any of them is a decision for the person, after reading the diff.
- Keys: Ed25519 and RSA; password sign-in not offered. Private keys and passphrases only in the Keychain.
- Host key: trust on first connect after the person accepts the SHA256 fingerprint; a changed key stops with a red warning and an Accept New Key button.
- UI rules: no swipe actions; plain button names without a trailing "…"; anything negative shows an X; destructive actions ask first (from the row or button tapped); FeedbackCenter banners.
- Every important decision goes into the spec's "Decisions made while building" and this plan; copy both to `/mnt/project-files/foyer/`.
- TDD: tests first, RED seen on CI, then GREEN.

## Review Focus
1. **A changed host key** never connects silently: the connection stops, the warning shows old and new fingerprints, and only Accept New Key replaces it. Test: `HostKeyTrustTests.changedKeyIsRefused`.
2. **The install command** is safe to paste twice (no duplicate line) and works when `~/.ssh` doesn't exist. Test: `InstallCommandTests.idempotentAndCreatesFolder`.
3. **Ctrl on the key bar** turns the next letter into its control byte (Ctrl-C is 0x03) and then turns itself off. Test: `KeyBarTests.ctrlAppliesOnce`.
4. **The app going to the background** leaves sessions listed as Disconnected with Reconnect, never as connected. Test: `SessionListTests.backgroundMarksDisconnected`.
5. **A key with a passphrase** that's typed wrong says so (X, "Wrong passphrase") instead of a generic failure. Covered by `SSHKeyParseTests` in SSHUI only on device; the review checks the error mapping.

---

### Task 1: The Updates tile always has a count
**Files:** modify `PortainerCore/ImageUpdates.swift`, `PortainerUI/PortainerTiles.swift`; test `ImageUpdatesTests.swift`.
- `ImageUpdateCache` saves its entries to UserDefaults (`portainer.imageUpdates`, JSON: server, env, date, statuses) and loads them at start; `init(defaults: UserDefaults = .standard)`.
- `results(server:env:)` returns saved results of any age (the tile always has a count); `isFresh(server:env:maxAge:)` says whether a check is due. Updates screen keeps its 15-minute reuse (`check(force:)` unchanged).
- `ImageUpdateCache.refreshIfDue(server:env:client:credentials:)` runs one background check when the saved result is older than an hour or missing, at most one at a time per environment. The Updates tile calls it when built.
- Tests: `savedResultsSurviveANewCache` (store, new cache on the same defaults, results come back), `oldResultsStillCount` (a result 3 hours old is returned and `isFresh(maxAge: 3600)` is false), `refreshRunsOnceWhenDue` (two calls in a row ask the registry once).

### Task 2: SSHCore
**Files:** create `Sources/SSHCore/` (`SSHKeyRecord.swift`, `HostKeyTrust.swift`, `InstallCommand.swift`, `KeyBar.swift`, `SessionList.swift`), `Tests/SSHCoreTests/`; `Package.swift` adds the target and test target (Linux too).
- `SSHKeyRecord {id: UUID, name, kind: .ed25519 | .rsa, publicKey: String (OpenSSH line), created}`; `SSHKeyStore(defaults:, secrets:)`: list in UserDefaults (`ssh.keys`), private key (OpenSSH PEM text) and passphrase in the Keychain (`ssh.key.<id>`, `ssh.passphrase.<id>`); `add`, `remove`, `privateKey(for:)`.
- `HostKeyTrust(defaults:)`: `check(host: String, port: Int, fingerprint: String) -> .trusted | .unknown | .changed(old: String)`, `accept(...)`. Saved per "host:port".
- `InstallCommand.make(publicKey:) -> String`: `mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && grep -qxF '<key>' ~/.ssh/authorized_keys || echo '<key>' >> ~/.ssh/authorized_keys` with the key single-quoted safely.
- `KeyBar`: keys Esc, Ctrl, Tab, ←, ↑, ↓, →, `|`, `~`, `/`, `-`; `bytes(for:)` (arrows as `ESC [ A` etc.); `KeyBarState.apply(_ input: [UInt8]) -> [UInt8]` with Ctrl latching once.
- `SessionList` (@MainActor @Observable): sessions `{id, title, host, state: .connecting | .connected | .disconnected(String?)}`, `open`, `close`, `markAllDisconnected()` (app to background), `count`.
- Tests: `SSHKeyStoreTests` (addKeepsPrivateKeyInSecrets, removeDeletesSecrets), `HostKeyTrustTests` (firstConnectIsUnknown, acceptedIsTrusted, changedKeyIsRefused), `InstallCommandTests` (idempotentAndCreatesFolder, quotesTheKey), `KeyBarTests` (arrowsSendEscapeSequences, ctrlAppliesOnce, ctrlLetterIsControlByte), `SessionListTests` (openAndClose, backgroundMarksDisconnected).

### Task 3: SSH as a server kind
**Files:** `Core/Instances/SignIn.swift` (`.sshKey`), `SharedUI/InstanceEditor.swift`, new `SSHUI/SSHModule.swift`, `App` registration, `project.yml` (SSHUI product).
- `ServiceKind(id: "ssh", displayName: "SSH", systemImage: "terminal", defaultPort: 22, signIn: .sshKey, probe: .tcpConnect)`. The address is `ssh://user@host:port`; the server form for `.sshKey` shows Username and a Key picker (from `SSHKeyStore`, with Copy Install Command) instead of an API key, plus the **Machine** picker (spec: default the machine whose Beszel host matches the address).
- Reachability for `.tcpConnect`: a TCP connect to host:port within 5 seconds (`NWConnection`), in SharedUI's prober.
- `machineSource`: one `MachineSummary` per SSH host, role `.ssh` (new), merged onto the picked machine like Docker machines (`MachineLinks` gains `.ssh`); with none picked it gets its own card.
- Tile **Terminal** (order `.terminal`) on the joined machine; long-press shortcut Terminal on the card.
- Tests (CoreTests): `MachineMergeTests.sshJoinsPickedMachine`, `sshWithoutMachineHasOwnCard`, `defaultMachineMatchesHost`.

### Task 4: SSH Keys in Settings
**Files:** `SharedUI/ServiceModule.swift` (`settingsLinks() -> [SettingsLink]`, default `[]`), `SharedUI/SettingsScreen.swift`, `SSHUI/SSHKeysScreen.swift`, `SSHUI/SSHKeyCrypto.swift`.
- Screen: list of keys (name, kind, created; long-press Copy Public Key, Copy Install Command, Delete — asks first, and says which hosts use it). Toolbar **Generate Key** (name, optional passphrase → Ed25519 via CryptoKit; stored as OpenSSH private key text) and **Import Key** (paste or file; Citadel's `init(sshEd25519:decryptionKey:)` / `init(sshRsa:decryptionKey:)` checks it). After generating: the public key with **Copy Public Key** and **Copy Install Command**.

### Task 5: Terminal
**Files:** `SSHUI/TerminalSession.swift`, `SSHUI/TerminalScreen.swift`, `SSHUI/KeyBarView.swift`, `SSHUI/SessionsOverlay.swift`, `SharedUI` overlay hook (`ServiceModule.appOverlay() -> AnyView?`, shown above the tab bar by the root view).
- `TerminalSession` (@MainActor, one per open session): connects with Citadel (`SSHClient.connect(host:port:authenticationMethod:hostKeyValidator:)`), a custom host-key validator that asks `HostKeyTrust` and, for unknown or changed keys, suspends until the person answers on screen; then `withPTY` (`xterm-256color`, the view's cols × rows) feeding output into SwiftTerm's `TerminalView.feed(byteArray:)` and the delegate's `send` / `sizeChanged` back into the PTY.
- Screen: full screen, SwiftTerm view, key bar as the input accessory view, pinch for font size (saved), copy and paste through SwiftTerm, title from the host. Disconnected shows an X and **Reconnect**.
- Sessions: `SessionList.shared`; the overlay shows a floating terminal button with the count on every screen while any are open, opening the session list (switch, close — asks first). Going to the background marks them Disconnected.

### Task 6: Container console
**Files:** `PortainerCore/PortainerClient.swift` (`createExec(env:id:shell:) -> String`), `PortainerUI/ConsoleSession.swift`, Container screen action **Console**.
- `POST api/endpoints/{env}/docker/containers/{id}/exec` with `AttachStdin/Stdout/Stderr`, `Tty: true`, `Cmd: ["/bin/sh", "-c", "command -v bash >/dev/null && exec bash || exec sh"]`; then a WebSocket to `api/websocket/exec?id=<exec>&endpointId=<env>` with `X-API-Key`, bytes both ways, resize via `POST api/endpoints/{env}/docker/exec/{id}/resize?h=&w=`.
- The console uses the same terminal screen and key bar (TerminalScreen takes a `TerminalTransport` protocol: SSH or console).
- Tests: `ImageClientTests`-style `ExecClientTests.createExecSendsTty`, `resizeSendsSize`.

### Task 7: Docs, review and test build
- Spec decisions, this plan's status, roadmap; copy to project files. Whole-branch opus review with this Review Focus; fix Important ones test-first; minors to `deferred-issues.md`. Test build: generate a key, install it, add a host, accept its key, use the terminal (htop, nano), several sessions and the floating button, background and Reconnect, a container console, the Updates tile count.
