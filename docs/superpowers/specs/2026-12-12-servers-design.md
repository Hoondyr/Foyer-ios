# Servers tab (Beszel, Portainer, SSH): design

Roadmap step 14 (tail): "Then the Servers tab (Beszel, Portainer, SSH)". Follows `docs/superpowers/specs/2026-12-11-navigation-design.md` (decisions 5 and 6, "How each later service slots in") and `docs/modules/adding-a-service.md`.

**Status:** **approved by the person on 2026-12-12** ("all except files sound good"). Their additions: Portainer is a full manager, Beszel has detail screens, and SSH follows YOMO (server tools, snippets, easy key setup). S1 (Servers tab and Beszel) is next.

## Why

The person runs their media stack on their own machines. Today, checking whether a machine is healthy means opening Beszel's web UI; managing Docker means Portainer's web UI; fixing something by hand means an SSH app. They want those in Foyer, in one place, and native:
- **Beszel** is for **glancing**: is every machine up, and how loaded is it.
- **Portainer** is for **doing** (the person, 2026-12-12: "it is gonna be a much more doing"): stacks and containers managed as in Portainer's web UI, including editing a stack's compose file, redeploying it and recreating one container.
- **SSH** is for **doing**: a real terminal on the server.

## Decisions made with the person

1. **One thread, one branch** (`feat/servers`), because all three share the Servers tab, the machine card and the server form (the person, 2026-12-12). Test builds come one after another (see "Delivery").
2. **Servers is the fifth tab**: Library, Calendar, Activity, Servers, Settings (navigation spec, goals).
3. **A card per machine** with Beszel's status, its Docker containers (Portainer) and a terminal (SSH) a tap away (navigation spec decision 5; the person approved the sketch 2026-12-12).
4. **SSH signs in with a private key** kept in the Keychain (navigation spec decision 6).
5. **One SSH library and SwiftTerm** are the only third-party code (the person, 2026-12-11 and 2026-12-12). SwiftTerm draws the terminal: colours, cursor, full-screen tools such as `htop` and `nano`.
6. **Portainer is a full manager** (the person, 2026-12-12): stack management like the web UI (edit the compose file, redeploy, start and stop, create, delete), one container recreated on its own, and the rest of the web UI's Docker functions. Scope below.
7. **Beszel details** (the person, 2026-12-12): every per-device stat Beszel exposes can be drilled into, for example read and write for each drive (see "The machine screen", Details).
8. **Prior art: YOMO**, which the person says does SSH very well. Its terminal, key handling and connection habits are the model for ours (see "SSH").

## Machines: what a card is

A **machine** is one computer. Each source knows machines its own way:
- a **Beszel system** (one hub watches many systems);
- a **Portainer environment** (one Portainer server manages many environments; each is a Docker host);
- an **SSH host** (one Foyer SSH server entry per host).

The Servers tab shows one card per machine. Cards are built like this:
- Every Beszel system is a machine.
- Each Portainer environment joins the Beszel system with the same name or host (case-insensitive name match first, then the host part of the environment's URL against the system's host). One that matches nothing gets its own card.
- Each SSH host joins a machine through a **Machine** picker in its server form (listing the machines known so far, default: the one whose Beszel host matches the SSH address). With none picked it gets its own card.
- A card's long-press menu has **Link Portainer Environment** to fix a wrong or missing automatic match by hand. Hand links are kept on the phone and win over the automatic match.

Several Beszel hubs, Portainer servers and SSH hosts can be set up; all machines from all of them are shown together. A hub or server that can't be reached shows in a banner (`ServerFailuresBanner`) and doesn't hide the rest.

## The Servers tab

```
Servers                                   ⟳
┌──────────────────────────────────────┐
│ ● nas                     up 12 days │
│ CPU  ▇▇▇▁▁▁▁▁  31%   Temp 54°        │
│ Mem  ▇▇▇▇▇▁▁▁  64%                   │
│ Disk ▇▇▇▇▇▇▁▁  78%                   │
│ 🐳 23 running · 2 stopped    >_      │
└──────────────────────────────────────┘
┌──────────────────────────────────────┐
│ ○ backup-pi                    down  │
│ Last seen 14 min ago                 │
└──────────────────────────────────────┘
```

- Status dot coloured as Beszel's web UI does (up green, down red, paused grey, pending orange).
- CPU, memory and disk as bars, the hottest temperature sensor, uptime. A machine with no Beszel shows only its name and what it has.
- The Docker line when Portainer manages the machine: running and stopped counts; red when a container is unhealthy or exited with an error.
- `>_` when an SSH host is linked: opens the terminal straight away.
- Tap the card: the machine screen. Long-press: Open Terminal, Containers, Stacks, Open in Beszel, Open in Portainer, Link Portainer Environment.
- Sorted: down machines first, then by name. *(Builder's call.)*
- Pull to refresh. While the tab is on screen it also refreshes every 30 seconds (Beszel's agents report about once a minute). *(Builder's call.)*
- With nothing set up: "No Servers. Add Beszel, Portainer or an SSH host in Settings."

## The machine screen

Top to bottom:
1. **Header:** status, uptime, OS and kernel, CPU model and core count (Beszel's system info).
2. **Charts** (Beszel's history, drawn with Swift Charts): CPU, memory, disk use, disk I/O, network, temperatures, plus GPU when present. A range picker: 1 hour, 12 hours, 24 hours, 1 week (mapped to Beszel's stored record types). *(Builder's call: these four ranges.)*
3. **Details** (the person, 2026-12-12: "some way to go into the details to see more detailed info it exposes, i.e. read/write of all drives"). Each chart opens a detail screen with everything Beszel stores for that part, current values plus charts over the same ranges. Rows appear only when the machine reports them:
   - **CPU:** total, each core, the split (user, system, I/O wait, steal, IRQ, nice), load average (1, 5 and 15 minutes).
   - **Memory:** used, buffers and cache, ZFS ARC, swap.
   - **Disks:** the root disk and **each extra disk or filesystem** on its own row: size, used, read and write speed, total read and written, utilisation and wait times. Tap a disk for its charts.
   - **ZFS pools:** size, allocated, health, read and write speed.
   - **Network:** total, and **each interface**: upload and download speed and totals. Wi-Fi signal when reported.
   - **Temperatures:** every sensor, with its chart.
   - **GPUs:** each GPU's use, memory, power and engines.
   - **Fans and batteries** when reported.
   - **Containers:** Beszel's per-container CPU, memory and network.
4. **Docker** (Portainer): Containers, Stacks, Images, Volumes, Networks rows, each with a count, each opening its screen for this machine's environment. Without Portainer, Beszel's own per-container CPU and memory list is shown instead (read only).
5. **Terminal** button when an SSH host is linked.
6. Beszel alerts set for this machine, read only. *(Builder's call; editing alerts stays in Beszel's web UI.)*

## Beszel

- **Sign-in.** The latest Beszel release (v0.21.2) has no API keys; its sign-in is email and password (PocketBase). API keys exist in Beszel's unreleased main code (`POST /api/beszel/api-keys`, static tokens). So the Beszel server form has **Email and Password**, with an **API Key** choice for when the person's Beszel has keys. The password is kept in the Keychain like API keys are. Foyer signs in, keeps the session token in memory, and signs in again when it expires. *(Builder's call, confirmed against Beszel's source on 2026-12-12.)*
- An account that uses OAuth only, or has a one-time-code step, can't sign in with a password; the form says so and points to API keys. *(Builder's call.)*
- Read only in Foyer. Adding systems, alert rules and Beszel's settings stay in its web UI (web links in Settings).

## Portainer

Signs in with a Portainer **access token** (`X-API-Key`), the same model as the arr keys. Scope is **Docker standalone environments**, every environment the token can see.

### Stacks (the web UI's Stacks pages)
- **List:** name, status (active or inactive), type (from a compose file, from Git), number of containers, and whether Portainer can manage it (stacks started outside Portainer show "Limited" as the web UI does: no edit, view only).
- **Actions:** Start, Stop, Redeploy, Delete (asks first). Git stacks: **Pull and Redeploy**.
- **Editor:** the compose file in a full-screen monospaced editor (no autocorrect, no smart quotes), and the stack's **environment variables** as name–value rows (add, edit, remove). **Update the Stack** opens options as in the web UI: **Re-pull images and redeploy**, **Prune services**. It asks first, then follows the deploy in the banner. A swipe down never throws away an edit.
- **Create Stack:** a name, the compose editor and environment variables, then Deploy. *(Builder's call: from a typed or pasted compose file. Creating from Git or from a template stays in the web UI.)*
- A stack's screen lists its containers, with the same actions as the container list.

### Containers
- **List:** name, stack, image, state (running, exited, paused, restarting) and health; grouped by stack, with a running or stopped filter and search. *(Builder's call: grouped by stack.)*
- **Actions** (long-press, and on the container screen): Start, Stop, Restart, Kill, Pause or Resume, **Recreate** (with a "Pull latest image" switch, as the web UI does), Rename, Remove (asks first, with "Remove volumes" as the web UI offers).
- **Container screen:** status and health, image, created and started times, restart policy, ports (tap to open in Safari), environment variables, labels, mounts and volumes, networks and IPs, and live CPU, memory and network use.
- **Logs:** the last 100 lines by default (100, 500, 1000, all), follow on or off, timestamps on or off, search, and share.
- **Console:** a shell inside the container (`/bin/sh` or `/bin/bash`), in the same terminal screen as SSH.
- Not in Foyer: the web UI's container create and "Duplicate/Edit" form (dozens of fields). It's linked to the web UI from the container screen. *(Builder's call, for the person to check.)*

### Images, volumes and networks
- **Images:** list with tags, size, created, and "Unused". Pull an image by name, remove (asks first), and Remove Unused.
- **Volumes:** list with driver, mount point and "Unused". Remove (asks first) and Remove Unused.
- **Networks:** list with driver, subnet and connected containers. Remove (asks first; Docker's built-in networks can't be removed).

### Not in scope for Portainer
Kubernetes and Swarm environments, Edge agents, app templates, registries, users and teams, Portainer's own settings. They stay in Portainer's web UI through web links in Settings. *(Builder's call: the person runs plain Docker; Swarm and Kubernetes can come later if wanted.)*

## SSH

- **Server form:** name, address and port (default 22), fallback address (LAN and remote, like other servers), username, the **Machine** picker, and a **key** picked from the SSH Keys list.
- **SSH Keys** (Settings): paste one, import a file, or **Generate Key** (Ed25519), which shows the public key with a Copy button for `authorized_keys`. Optional passphrase. Keys and passphrases live in the Keychain; hosts can share a key. *(Builder's call: Ed25519 and RSA keys accepted; password sign-in not offered.)*
- **Host key:** checked on the first connect, shown as a fingerprint to accept, then remembered. A changed host key stops the connection with a red warning; the person can accept the new key from there.
- **Terminal screen:** full screen, SwiftTerm, with a key bar above the keyboard (Esc, Ctrl, Tab, arrows, `|`, `~`, `/`, `-`), pinch to change the font size, copy and paste, and the screen sized to the phone and redrawn on rotation.
- **Sessions:** several sessions can be open at once (any hosts). ~~A floating terminal button~~ *(replaced, see "S5 test feedback")*: the host's **Terminal tile shows a red count** of its open sessions, and the terminal's **Sessions** menu switches between them. Sessions stay connected through short trips to the background and reconnect by themselves when the app comes back. *(From YOMO, the person, 2026-12-12; changed 2026-12-14.)*

### Easy key setup (the person, 2026-12-12: "it just works")
- The SSH Keys screen and a host's form offer **Copy Install Command**: one line to paste into the server once, which adds Foyer's public key to `~/.ssh/authorized_keys` with the right permissions. After that, connecting just works.

### Server tools over SSH (from the person's YOMO screenshots, 2026-12-12)
Reached from the machine screen when an SSH host is linked. Actions that need root run `sudo` in a temporary terminal so the password is typed there, never stored (as YOMO does).
- **Systemd:** Services, Timers, Sockets and All; counts of active, failed, inactive and masked; system and user units; search and filter. A unit screen: state badges; Restart, Stop or Start, Reload, Enable or Disable, Mask or Unmask; **Journal Logs** (severity, time range, follow live); **Unit File and Drop-ins**; runtime details (state, boot state, PID, memory, started).
- **System Logs:** System, SSH and Auth, Kernel; All, Warnings and up, Errors with counts; search lines or process; follow live.
- **Cron Jobs:** the user's crontab, editable (add, edit, delete, with a schedule helper); the system cron read only; each job's schedule in words ("Every day at 03:00") and its next run; search.
- **Authorized Keys:** the server's `authorized_keys` entries with type and fingerprint, which of Foyer's keys are installed; add one of Foyer's keys, remove an entry (asks first).
- **tmux:** list sessions, create, attach in the terminal, rename, kill (asks first). Starting a session in tmux keeps work running after the phone disconnects.
- **Snippets:** saved commands, grouped, for one host or all. Run in a terminal, or run and show the output in a sheet.

### Additions (proposed by Claude, confirmed by the person 2026-12-12)
- **Processes:** a top-style list (CPU, memory, user, command) sorted and searchable, with Kill and Force Kill (asks first).
- **Updates:** pending package updates (apt, dnf or pacman, detected), with Upgrade All run in a temporary terminal; a "Restart required" note.
- **Power:** Reboot and Shut Down on the machine screen (ask first, `sudo` in a temporary terminal).

Not planned: an SFTP file browser (dropped by the person, 2026-12-12), port forwarding, Mosh, jump hosts, broadcast input to several terminals. They can be asked for later.

## Changes to the shared parts

- **Sign-in kinds.** `ServiceKind` says how a kind signs in: API key (today's arr kinds and Portainer), email and password or API key (Beszel), or SSH key (SSH). The server form shows the matching fields. Today's saved servers keep working unchanged.
- **A Servers hook.** `ServiceModule` gains an optional hook (default `nil`) through which a kind supplies its machines and the screens behind them. `Core` and `SharedUI` never import Beszel, Portainer or SSH targets.
- **Long jobs** such as a stack deploy are followed with `FeedbackCenter.run`; Portainer answers when the deploy has finished.
- **Reachability:** Beszel uses `/api/health`, Portainer `/api/system/status`, SSH a TCP connect to the port; fallback addresses work as for other servers.

## Goals (summed up)
- A Servers tab that tells at a glance which machines are up and how loaded they are.
- Portainer stacks and containers managed from the phone as in the web UI, including compose edits, redeploys and recreating one container.
- A real terminal over SSH, and a console inside a container.

## Non-goals
- Anything listed under "Not in scope" above.
- Notifications for alerts or a down machine (Beszel's own notifications do this).
- Home screen widgets for the Servers tab (could come with the widgets step).

## Anti-goals
- A Servers tab that's slow to show the picture: cards draw from what they have and fill in as each source answers.
- Destructive Docker actions with one tap: removing, stopping a stack and redeploying always ask first.
- Losing a compose edit or a stack's settings Foyer doesn't model: writes send the stack's own values back with only the changed ones replaced.

## Constraints
- All standing rules: no swipe actions, plain button names, X for negatives, `FeedbackCenter`, test first on CI, floating bottom buttons.
- Third-party code: only the SSH library and SwiftTerm.
- Swift Charts (Apple's) for the charts.

## Approaches (how it's built)
- **Chosen: one module per service plus a shared Servers screen.** `BeszelCore/UI`, `PortainerCore/UI` and `SSHCore/UI`, each with its own client. `SharedUI` owns the Servers tab and merges machines from every module through the new hook. Matches how the Library and add-ons already work.
- Dropped: one "Servers" module holding all three. It would tie Portainer's large manager to Beszel's read-only views and break the one-service-per-module rule in `adding-a-service.md`.
- Dropped: Portainer as a Library section. It isn't a media library, and the navigation spec gives it the Servers tab.

## Delivery
One branch, `feat/servers`, test builds in this order. Each gets its own plan in `docs/superpowers/plans/`.
1. **S1: Servers tab and Beszel** (**done**, merged 2026-12-13). Sign-in kinds, the Servers hook, cards, machine screen with charts and the per-device detail screens.
2. **S2: Portainer containers** (**done**, merged 2026-12-13). Containers list and screen, actions including Recreate, logs; Docker line on cards.
3. **S3: Portainer stacks** (**done**, merged 2026-12-13, with the tile grid). Stack list, editor, redeploy, create, delete; Git pull and redeploy.
4. **S4: Portainer images, volumes and networks, plus Updates.** Updates (the person asked, 2026-12-13): a list of containers whose image has a newer version, each with a link to see what changed and a Recreate with Pull Latest Image button. Portainer already works this out (`GET /api/docker/{env}/containers/{id}/image_status` gives `updated`, `outdated`, `skipped`, `processing` or `error`, comparing the local digest with the registry's). The link comes from the image's `org.opencontainers.image.source` label (its GitHub repo's releases page) and falls back to the registry page (Docker Hub tags, the GitHub package). It also puts an "Update available" mark on container rows and a count on the Docker card. Planned in S4 because it is about images; S4's plan settles the details.
5. **S5: SSH terminal** (done, merged 2026-12-18). Keys, install command, host keys, the terminal, several sessions with the floating button, and the container console on the same terminal screen.
6. **S6: Server tools and live numbers.** Live CPU, RAM and temperature over SSH on the Servers tab (see "S5 test feedback"), then Systemd, System Logs, Cron Jobs, Authorized Keys, tmux, Processes, Updates and Power.
7. **S7: Snippets.**
8. **Later, after S7: Tracearr** (the person asked, 2026-12-13; not planned yet, needs its own short design). Tracearr has a key-signed public REST API (`Authorization: Bearer trr_pub_…`, made under Tracearr's Settings): `/health` (each media server, online or not, and its live stream count), `/stats` and `/stats/today`, `/streams` (what's playing now, with `POST /streams/{id}/terminate` to stop one), `/history`, `/users`, `/violations` and `/activity`. It fits as a new service in the Servers tab through the same hooks Portainer uses: the media server shows as a card (or joins the machine running it), with a Media section of live streams and today's plays, a Streams screen with Stop Stream, and History and Violations screens. Its CPU and memory charts for Jellyfin come from the Tracearr SSE plugin and may not be in the public API; the design checks that against a live server first.

**Main is fast-forwarded after each build the person approves** (the person, 2026-12-12), so S1 lands in main before S2 is built on top. The branch keeps its name throughout.

## Settled after the builder check (2026-12-12)
- **Versions.** Beszel: the latest release, v0.21.2, which already reports every per-device stat listed under Details (checked against its source). Portainer: Community Edition, current releases (2.45 at the time of writing) back to the 2.27 LTS; stacks are created with `POST /api/stacks/create/standalone/string`, and updates send both `RepullImageAndRedeploy` and the older `PullImage`. Recreate is `POST /api/docker/{environmentId}/containers/{id}/recreate` (Portainer's own route). *(Builder's call.)*
- **Container console with an access token.** Portainer's `/api/websocket/exec` uses the same sign-in check as the rest of the API, which accepts `X-API-Key` (checked in Portainer's source). No Portainer password is needed. The plan's first S5 step confirms it against a live server.
- **The SSH library's own dependencies are allowed.** Citadel brings Apple's SwiftNIO, SwiftNIO SSH and Swift Crypto, plus swift-log and BigInt. These count as the one SSH library. *(Builder's call, for the person to check.)* The SSH and SwiftTerm code lives only in the Apple-only targets, so the Linux test job is unaffected; `SSHCore` holds only Foundation logic (host key store, key parsing rules, matching).
- **SSH keys are a shared list**, as YOMO does: Settings has an **SSH Keys** screen (generate, paste, import, copy public key, delete), and each host picks a key. *(Builder's call.)*
- **Machine matching also uses Docker's host name.** A Portainer environment added the default way is called "local" and has no host in its URL, so the match also compares the Docker host's name (`Name` from `/docker/info`) with the Beszel system's name and host. Hand links still win. *(Builder's call.)*

## Decisions made while building
### S1 (Beszel), 2026-12-12
- **Sign-in kinds live in `Core`.** `ServiceKind.signIn` is `.apiKey` (default) or `.emailPassword`. The saved secret is a `LoginSecret`: a small JSON login for email and password, or the raw token for an API key, so a kind can offer both. The server form shows a Password | API Key picker only for email-and-password kinds; changing just the email keeps the saved password.
- **Reachability checks are probe rules.** `ServiceKind.probe` says which path to ask and what counts as an answer (`.statusOK`, or `.healthCode200` for PocketBase's `{"code":200}`). The arr services keep today's ping through `.arrPing(prefix:)`.
- **Requests without an API key.** `HTTPClient` leaves out `X-Api-Key` when the key is empty, and `Endpoint.headers` carries extra headers (Beszel's `Authorization` token).
- **Beszel sign-in.** One session per Beszel server caches its token and shares one sign-in between screens loading at once. A refused token signs in again once; a second refusal says the email or password was rejected, and that OAuth or one-time-code accounts need a Beszel API key.
- **Chart ranges map to Beszel's record types:** 1 hour uses 1-minute records, 12 hours 10-minute, 24 hours 20-minute and 1 week 120-minute. The chosen range is remembered across machines.
- **Machines list.** A tested `MachinesModel` in `Core` loads every source at once; one server failing shows the failures banner above the other cards, and only every server failing is an error. Cards sort down machines first, then by name. The list refreshes every 30 seconds while on screen and on pull.
- **Down machines** show no usage bars, only "Last seen …".
- **Card colours:** usage bars are green under 65%, orange under 85%, red above.
- **After the S1 test (the person, 2026-12-13):**
  - **Disks on cards are a choice.** Long-press a card, then **Disks on Card**, to tick which disks it shows (Root, Pool, Parity1 and so on); several can be on, and the last one can't be turned off. Saved per machine on this device. With only Root shown the bar keeps its "Disk" label; otherwise each bar is named. A chosen disk that disappears falls back to Root.
  - **No Details card on the machine screen.** The charts already open their detail screens, so the list repeated them. Only screens with no chart keep a row: Fans and Batteries, and Containers.
  - S.M.A.R.T. rows have full-width separators.
- **Trusting a self-signed certificate (the person, 2026-12-13: they reach Portainer on its HTTPS port 9443 with Portainer's own certificate).** For any server, when Test Connection fails because the certificate isn't trusted, the server form shows a **Certificate for host:port** section with the SHA-256 fingerprint and **Trust This Certificate**. Foyer then trusts exactly that certificate for that host and port (pinned on the phone, not a secret). A different certificate later is refused, and the form says the certificate changed, in red, before offering to trust the new one. **Forget This Certificate** removes the pin. Real certificates keep using the system's own check.
### S2 (Portainer containers), 2026-12-13
- **Merging.** A Portainer environment joins a Beszel card by the person's hand link, then name, then host, then Docker host name (`docker info`). Each card takes one environment; any others keep their own cards. Hand links live on the phone. **Link Portainer Environment** offers Automatic, None or any environment.
- **Docker line counts are live** (the container list on each refresh), not Portainer's snapshot. Unhealthy means "(unhealthy)" in the status, and failed means exited with a non-zero code. Either one turns the line red with an X.
- **An environment Portainer calls up but whose containers don't answer** shows as unknown, and its Docker card says Portainer can't reach it.
- **Logs follow by polling** every 2 seconds, using the last line's timestamp. **Live stats** refresh every 5 seconds while the container screen is open. Both stop when the screen closes.
- **Container screen actions reload after failing**, so a container removed elsewhere shows as gone.
- **Recreate** uses Portainer's own route with a Pull Latest Image switch. **Remove** has a Remove Volumes switch. **Kill** asks first.
- **Containers is a long-press shortcut** on a card, and a row in the machine screen's Docker card.
- **After the S2 test (the person, 2026-12-13: "navigation is quite broken and all logs are coloured red"):**
  - Container rows push with view links: value links registered on a screen inside the Servers tab's path pushed twice.
  - Log lines aren't coloured by stream: many apps log everything to stderr.
  - With Portainer joined, the machine screen drops Beszel's own Containers row, since the Docker card has one.
- **After the second S2 test (the person, 2026-12-13):**
  - The container screen's Health row had a big gap and a short separator: it's a plain icon and text now with a full-width line, and Image sits under its label.
  - **Logs remember Lines, Follow and Timestamps** between visits, for every container (`portainer.logs.tail`, `.follow`, `.timestamps` in settings). **Timestamps start on.**
  - An **Updates** view is wanted; it goes into S4 (see Delivery).
- **Machine screen layout: a tile grid** (the person picked option A, 2026-12-13, worried the screen would get cluttered). The machine screen opens with a one-line header (name, status, CPU and memory), then a grid of tiles, three to a row: Charts, Containers (with its count), Stacks, Images, Updates (with a count), Terminal, Tools, Snippets, Media (Tracearr). Each tile opens its own screen. A tile appears only when that machine has it (no Portainer, no Docker tiles; no SSH host, no Terminal, Tools or Snippets). The charts and the Docker card move off the machine screen into Charts and Containers. The Servers tab's cards stay as they are. Rejected: tabs inside the machine screen (one more layer, and Docker alone still holds five things), and splitting the Servers tab into Machines, Docker and Terminal (empty-feeling with one or two servers). **S3 switches the machine screen to the grid**, and every later step adds its tiles there. Modules add tiles through a hook in place of `machineSection`.

### S3 (Portainer stacks and the tile grid), 2026-12-13
- **Tiles replace sections.** `ServiceModule.machineTiles` (default `[]`) gives `MachineTile`s with an `order` slot (charts, containers, stacks, images, updates, terminal, tools, snippets, media, other); `MachineTileGrid` draws them three to a row under `MachineHeader` (status, CPU, memory). `machineSection` and the Docker card are gone.
- **Beszel's tiles:** Charts (the range picker and charts, each still opening its detail screen), Fans (fans and batteries, when reported), Containers (its read-only list, only when Portainer adds no Containers tile) and Alerts (red with an X when one is triggered).
- **Portainer's tiles:** Containers ("N of M running", or the unhealthy and failed counts in red; "Can't reach" when Portainer has no data) and Stacks. **Stacks** is also a long-press shortcut.
- **Limited stacks** are Compose projects seen on containers (`com.docker.compose.project`) with no Portainer stack of that name in this environment: listed with their containers, no actions.
- **Redeploy** sends the stack's own file and variables back; **Pull and Redeploy** (Git) sends its own branch. The deploy sheet starts from the stack's own Prune setting, with Re-pull off.
- **The compose editor** is a UIKit text view (no autocorrect, capitals, spell check, smart quotes or dashes). Variables are rows on their own screen, removed with an X button. Update the Stack needs a change; Cancel asks before discarding; swipe down is blocked while dirty; a failed update keeps the draft.
- **Pull and Redeploy keeps saved Git credentials** on Portainer 2.27 by sending the saved user name with an empty password (2.27 drops them otherwise).
- **The editor shows its own banner** (the full-screen editor hides the app's), and Deploy, Update the Stack and Cancel are locked while a deploy runs.
- **Search fields stay shown** on Containers, Stacks and Logs (the person, 2026-12-13: a search bar flashed over the list while the screen slid in, then hid itself).
- **One machine, no card** (the person, 2026-12-13): when every source answers and the merged list has exactly one machine, the Servers (Machines) view shows that machine's screen directly, titled with its name. The card and its long-press menu aren't shown then; with two or more machines, or when a source fails, the cards come back.
- **One machine, one screen** (the person, 2026-12-13: "that looks good"): with exactly one machine (every source answering), the Servers tab drops the Machines | Overview switch and shows one scrolling screen titled with the machine's name: the machine header and tiles first, then Overview's Quick Links, Services board and Warnings. Pull to refresh reloads all of it; the toolbar keeps Open in Beszel and adds + for a quick link. With two or more machines, or a source failing, the switch and the cards come back. Built on top of Overview once it is on main.
- **Create Stack** checks the name first (lowercase letters, numbers, `-` and `_`, starting with a letter or number) and opens the new stack after deploying. Delete keeps volumes and asks first.

### S4 planning, 2026-12-13
- **Portainer CE has no image status.** The `image_status` route used for "update available" is Business Edition only (CE's web UI hides it behind `isBE`; checked in Portainer's source). So Foyer works out updates itself: Docker's `distribution/{image}/json` gives the registry's current digest for the tag, compared with the local image's `RepoDigests`. Images built locally show "Built locally"; private registries without saved credentials show "Couldn't check". Results are kept for 15 minutes per environment. Plan: `docs/superpowers/plans/2026-12-13-servers-s4-images-volumes-networks-updates.md`.
- **Volumes and Networks get tiles too**, next to Images.

### S4 building, 2026-12-14
- The Images, Volumes and Networks tiles carry no count: tiles are drawn without fetching, and a count would mean three calls every time the machine screen draws. The Updates tile shows "N updates" or "Up to date" from the last check (kept 15 minutes), and "Check" when there is none.
- "Open in Portainer" sits on each of the Images, Volumes and Networks screens (it needs the environment), instead of in Portainer's server-wide web links.
- Container rows and the container screen show "Update available" from the last check; on the container screen it opens the "what's new" page.
- Images: long-press a row for Remove (asks first) and Copy Name; the toolbar has Pull Image (a sheet with the name, then the pull runs in the banner) and Remove Unused (asks; reports "Removed N images, freed X"). Volumes and Networks remove the same way; built-in networks (bridge, host, none) have no Remove.

### S4 round 2, 2026-12-14 (the person tested S4: "Looks good", with six asks)
- Confirmations open from the row or button tapped, not the top of the screen.
- Tiles can be hidden and reordered: long-press a tile for Hide and Edit Tiles (switches and drag handles). One layout for all machines. Volumes and Networks stay until hidden.
- The machine screen's web button is a menu: Open in Portainer first, then Open in Beszel.
- Images uses a disc icon.
- The Stacks tile shows "x of y running", counted from the containers.
- Updates rows are quieter (the person: the buttons had too much text): name, image (one line) and status, with two round icon buttons on the right for an update (see what's new; recreate with the latest image). Long-press shows both with their full names.
- Private registries: Registry Sign-ins (host, username, token) on the Updates screen, kept in the phone's Keychain per Portainer server and sent with the update check. Portainer's own saved registries can't be used: its proxy only fills them in for pulls, and it never hands their passwords out.

### S4 round 3, 2026-12-14 (the person: "servers looks good")
- The Stacks tile counts Portainer's stacks too: stopping a stack in Portainer removes its containers, so "2 of 2 running" hid two stopped stacks. Stacks = Portainer's stacks for the environment plus compose projects Portainer doesn't manage; a stack runs when Portainer calls it active or any of its containers runs.
- The Images tile shows the disk space images take ("12.4 GB"), from Docker's `system/df?type=image` `LayersSize`, which counts shared layers once (adding up each image's size would count them again).
- The machine header adds the temperature Beszel reports ("· 52°C").
- CPU and RAM look a little behind because Beszel's agent reports about once a minute (an average over that minute); Foyer already reloads every 30 seconds. Live numbers come with SSH (S6's Processes tool).

### After S4, 2026-12-14 (the person: "server looks good"; S4 merged into main)
- **The Updates tile always has a count** (the person: remembered or checked before Updates is opened, whichever makes more sense). Both: the last result is saved on the phone (per Portainer server and environment), so the tile shows "N updates" right away, even after the app restarts; and when the machine screen shows a result older than an hour, or none, Foyer checks again in the background (the same check as the Updates screen: one registry question per image, four at a time, using Registry Sign-ins). Built alongside S5.

### S5 planning, 2026-12-14
- **SSH library: Citadel 0.12.1, pinned** (the person picked it on a card, after first picking 0.11.1). Citadel 0.12 moved from its author's SwiftNIO SSH fork (Joannis, last changed September 2025) to Wellington Mukahiwa's fork (Wellz26) through PR #127, merged by Citadel's author for Mac Catalyst. Read line by line: the fork adds three small changes over the author's (the Catalyst build fix, no window adjust after a local close, and the GHSA-998x-vgvp-xwpc fix that stops a server corrupting memory before sign-in). Pinned exactly: Citadel `0.12.1`, the fork `0.3.8` (a direct dependency so it can't drift), SwiftTerm `1.99.6`. Updating any of them is the person's call after reading the diff.
- Plan: `docs/superpowers/plans/2026-12-14-servers-s5-ssh-terminal.md`.

### S5 building, 2026-12-14
- **CI no longer cancels a running build** when a new push arrives (the person: too much CI time was wasted). The workflow's `cancel-in-progress` is false; GitHub keeps one waiting run per branch. Rule in CLAUDE.md: batch commits, don't push while a build runs, never cancel a nearly-done build.
- **SwiftTerm's build plugin** (build info and a terminfo table, read before allowing it) runs on CI through `-skipPackagePluginValidation` on every `xcodebuild`.
- **Where things live:** `SSHCore` (Foundation: keys list, host-key trust, install command, key bar, session list), `TerminalUI` (SwiftTerm screen, key bar, sessions button; shared by SSH and the container console), `SSHUI` (Citadel). swift-nio is named directly (the range Citadel already needs) only so SSHUI can use NIOCore's types.
- **An SSH host's card** is saved on the server (`machine`: Automatic, None, or a machine). Automatic joins the machine with the same host as the SSH address, checked live. The picked key's id is the server's Keychain secret; the private key has its own Keychain item.
- **Reachability for SSH** is a TCP connect to the port (Overview, address switching and Test Connection). Test Connection checks the port and that the key exists; a full sign-in happens when the terminal opens, where the host-key question can be asked.
- **Generated keys** (Ed25519) are saved without a passphrase: the Keychain protects them, and Citadel writes only unencrypted keys. Passphrases are for imported keys.
- **Generated keys are written by Foyer, not Citadel** (2026-12-14, first S5 test build). Citadel 0.12.1's `makeSSHRepresentation` adds a whole block of padding when the private section is already a multiple of 8 bytes, and its own reader then refuses the key ("That isn't an OpenSSH private key"). With the comment "foyer" that happened every time. `SSHCore/OpenSSHKeyFormat` writes the key the way OpenSSH does (checked against a key written by Python's `cryptography`), and keys from the first test build are repaired when read, so they keep working without being made again.
- **RSA keys** can be imported, but Citadel signs RSA with SHA-1, which OpenSSH 8.8 and later refuse by default. The import screen and the sign-in error say so and suggest an Ed25519 key.
- **The terminal** opens pushed from the Terminal tile or the long-press shortcut (it reopens that host's last session; New Session adds one), and full screen from the floating button. Arrows on the key bar follow the program's cursor mode (htop, nano). Reconnect uses the address the app uses now (home or fallback). A shell that exits ends the session as Disconnected without an error.
- **Container console:** Console on a running container's screen. It starts `bash` or `sh` through Portainer's exec, talks over Portainer's exec WebSocket with the access token, and resizes once the shell is running.

### S5 test feedback, 2026-12-14
- **The username is case-sensitive.** The first failed sign-in was "Invalid user Winoox" on the server: the host's username had a capital letter. The field already doesn't capitalize by itself; nothing to change.
- **Copy buttons show their banner in sheets** (the person: Copy Install Command "only gives haptic feedback"). The copy worked, but the banner was drawn behind the Generate Key, Import Key and server form sheets. Those sheets now have their own `feedbackBanner()`.
- **No floating terminal button** (the person: "lets not have the dot with terminals follow your around instead lets just have a red N on the Terminal card for all running terminal sessions"). `MachineTile` gains an `accessory` view drawn in its top corner; SSH puts `SessionCountBadge` there (the host's open sessions, red, hidden at 0). The terminal's toolbar has a **Sessions** menu: pick Session 1, 2 …, New Session, Close Session (asks first). Container consoles have no tile count.
- **Sessions survive the background** (the person: "it instantly disconnects once its in the background even for half a second" and doesn't reconnect). Going to the background no longer disconnects. Foyer asks iOS for background time (about 30 s) and keeps the connections; if iOS ends that time, the sessions are closed cleanly. Coming back, every session that was live before and is down now connects again by itself (`SessionList.live` / `toReconnect`). The shell on the server starts fresh after a reconnect; the screen keeps the old output. Keeping the server-side shell alive is tmux, in S6.
- **Live CPU, RAM and temperature over SSH, in S6** (the person: "didnt we say we would use ssh to ahve live data? for those … if its gonna come to the main screen in that phase thats fine if not lets add it to that phase"). We had said live numbers come with SSH (S4 round 3). S6 starts with it: when a machine has an SSH host, its card on the Servers tab and its screen's header show CPU, RAM and temperature read over SSH every few seconds while shown (from `/proc` and `/sys/class/thermal` or `sensors`, over one kept connection); machines without SSH keep Beszel's numbers, and Beszel's charts stay as they are. The S6 plan works out the details.
- **Closing sessions is quick** (the person, round 2: "Looks great and works good, but now its very annoying to close a session"; they chose "an option to keep it alive and back closing it"). In the terminal, **Back closes the session**; holding Back offers **Keep Running**, which goes back and leaves it open (the Terminal tile's red count shows it). The terminal toolbar has no three-dot menu: one session gives a New Session button, several give a Sessions menu (switch, New Session). The Terminal tile's long-press menu has **Close Session** / **Close N Sessions** above Hide and Edit Tiles (`MachineTile.menu`), with no extra question: the person asked for a quick way, and the long press is already the deliberate step.
- **Round 4, 2026-12-18** (the person: "i meant that we should have the option to leave without closing via the + button … make it a ... button instead and have the 2 options of adding a new one + leaving without closing"; "the SSH screen has quite inconsistent button sizes"). Back is a plain button that closes the session (the hold-for-Keep-Running menu is gone). The top-right button is a **More (…) menu**: the session switcher when there are several, **New Session**, and **Leave Without Closing**. Every key on the **key bar is the same size** (46 pt wide, same height, corners and 15 pt font; the bar scrolls). The app-wide button consistency guide is its own thread. The SSH screens were then checked against that guide (`foyer/ui/guidelines.md`, now a project rule): Cancel is an X, Copy uses `doc.on.doc`, failures use `xmark.octagon.fill`, Reconnect in the status strip is `.bordered` small, the session count is `.caption` semibold, key bar spacing is 4, and the tile's Close Session sits last after a divider. **One deliberate exception:** Close Session on the tile does not ask first (guide section 3 says destructive actions ask), because the person asked for a quick way to kill sessions and closing a terminal loses no saved data.
- **Round 5, 2026-12-18** (the person: "UI looks great and ssh functionality is nice", then four things). (1) The Terminal tile no longer shows 1 while its terminal slides in: `TerminalSessions.shown` is the session on screen, set before the session is listed, and the tile's count leaves it out (`SessionList.count(forKey:excluding:)`). (2) Opening the terminal is smoother: the bar, title and black background are there from the first frame, and the session (SwiftTerm's view, the connection and the keyboard) is made 0.35 s later, after the push. (3) Smaller key bar keys so the whole bar fits (see the UI guide, section 11). (3b, the person: "now we have wasted space on the bar at the right") The keys grow together to fill the bar's width. (4) **Text Size** in the More menu: a picker of 8 to 24 pt, the same setting pinch changes. The SSH sheets use `SheetCancelButton` and the terminal uses `MoreMenu` from the shared design pieces.

### S6 planning, 2026-12-18
- **S6 in three parts** (the person agreed): S6a live CPU, RAM and temperature over SSH; S6b Processes, Power and package Updates; S6c Systemd, System Logs, Cron Jobs, Authorized Keys and tmux. Each gets its own test build. Plan for S6a: `docs/superpowers/plans/2026-12-18-servers-s6a-live-numbers.md`.
- **Refresh every 3 seconds** (the person: "3 is fine"), only while the Servers tab is on screen and the app is active. One quiet SSH connection per host; it never asks about a host key (the terminal does that), so an untrusted host simply keeps Beszel's numbers.
- **When a read fails** (builder ruling, then review, 2026-12-18): the card falls back to Beszel's numbers at once (no 10 s hold). Each read has an 8 s limit, so a dead connection that never errors also falls back instead of freezing the last numbers. A dropped connection is retried every 15 s; a refused login, a missing key or an untrusted host key is **not** retried until the next visit to the Servers tab, so a server's fail2ban never sees a login every 15 s.
- **S6a approved, 2026-12-18** (the person: "Looks great and yea the pause is fine"). The live numbers also pause while Control Center or a system sheet is over the app (the app is not active); the person is fine with that.

### S6b design, 2026-12-18 (the person: "Looks good")
- **A Tools tile** on the machine screen (SSH hosts only) opens a list: Processes and System Updates now; S6c adds Systemd, System Logs, Cron Jobs, Authorized Keys and tmux there. The existing Updates tile stays for container images; package updates are called **System Updates** to tell them apart.
- **Processes:** a top-style list refreshed every 3 s while open: CPU, memory, user, command; sort by CPU or memory; search. Long-press a row: Kill or Force Kill (asks first). For another user's process it offers Kill with sudo, run in a temporary terminal.
- **System Updates:** detects apt, dnf or pacman; lists pending packages with their new versions; a "Restart required" note when the server says so; **Upgrade All** opens a terminal running the upgrade with `sudo`.
- **Power:** Reboot and Shut Down in the machine screen's More (…) menu; both ask first, then open a terminal with `sudo`.

### tmux direction for S6c, 2026-12-18 (the person: "for tmux i wanna have it be treated like a terminal ie give a badge on terminal can open and close the tmux session via 3dot, but do not close tmux upon leaving automatically")
- tmux sessions count like terminal sessions: they add to the Terminal tile's red badge.
- The terminal's More (…) menu opens (attaches to) and closes (kills) tmux sessions.
- Leaving a tmux terminal never kills the tmux session (Back detaches); only the explicit close in the menu kills it.

### S6b decisions while building, 2026-12-18
- **Terminals that run a command** (Reboot, Shut Down, Upgrade All, Kill With Sudo) are new sessions that type the command once. A reconnect never types it again, and **New Session** from their More menu opens a plain shell, so a reboot can't happen twice by accident.
- **Back in a command terminal asks first while it's connected** ("Close Terminal" or "Leave Without Closing"), so an upgrade isn't stopped halfway. Plain terminals still close on Back. (The person chose this, 2026-12-18.)
- **Root logins skip `sudo`** (Proxmox and minimal Debian have none). Power uses `reboot` and `poweroff`, which work on systemd and OpenRC.
- **Processes CPU is top-style from `/proc/<pid>/stat` ticks** (`ps`'s own CPU column is a lifetime average and its `times` column is whole seconds, which gives 0/33/67/100% steps). The first reading shows `ps`'s value. The list holds still while a Kill question is open, reads only while the app is active, and reconnects once before showing an error.
- **BusyBox hosts** (no CPU or memory columns in `ps`) still list processes, with a dash for CPU and RAM.
- **A failed update check is an error, not "Up to Date"**: dnf's exit 100 and checkupdates' exit 2 are fine, anything else shows what the check printed.
- Package checks get 90 seconds (dnf refreshes metadata); every other tool command gets 8.
- **S6b approved, 2026-12-18** (the person: "Looks great and works nice") and merged into main. **No web link button on the machine screen** (the person: "can we remove the web link and leave only the 3 dot menu, we can get to portainer and beszel from settings"): the top bar keeps only More (…). Shipped with S6c ("U can just include that with the next stage").

### S6c design, 2026-12-18 (the person: "Yea")
- **Two test builds:** S6c1 tmux, Authorized Keys and Cron Jobs (with the web link removal); S6c2 Systemd and System Logs.
- **tmux:** running tmux sessions on the server add to the Terminal tile's red count. The terminal's More (…) menu has a tmux section: each running session (tap to open it), **New tmux Session**, and, in a tmux terminal, **Close tmux Session** (asks first; kills it on the server). Back from a tmux terminal only leaves: the tmux session keeps running. Reconnecting a tmux terminal attaches to the same session again. Tools gets a tmux list too, with Rename. *(Builder's calls: new sessions are named `foyer-1`, `foyer-2` …, renamable; a tmux terminal attaches with `tmux new-session -A -s <name>`, so opening one that has ended starts it again.)*
- **Authorized Keys:** the server's `~/.ssh/authorized_keys` entries with type, name (comment) and SHA256 fingerprint; Foyer's own keys are marked. Add one of Foyer's keys; Remove an entry (asks first; the key this host signs in with can't be removed from here).
- **Cron Jobs:** the user's crontab: each job's schedule in words ("Every day at 03:00") and its next run; Add, Edit, Delete (asks first); a schedule helper with presets (every N minutes, hourly, daily, weekly, monthly) or a custom five-field schedule. Comments and variables in the crontab are kept as they are. System cron (`/etc/crontab`, `/etc/cron.d`) is shown read-only.
- **Systemd and System Logs** (S6c2) as in "Server tools over SSH". Root actions try `sudo -n` quietly first; if the server wants a password, they open a terminal like Upgrade All.

### S6c1 builder's calls, 2026-12-18
- **Removing a key never empties the file by accident:** the file is rewritten only when `grep -v` ran (exit 0 or 1). A read error leaves it alone.
- **Cron saves read first:** each save reads the crontab again. An edit or delete applies only if that line still holds the same job; otherwise "The crontab changed on the server. Try again." A new job is added to the end of the fresh copy.
- **tmux stays lower case** in titles ("New tmux Session"). The UI check knows it (`LOWERCASE_NAMES`).
- **Rename a tmux session** uses an alert with a text field, like Rename Container.

### S6c1 round 2, 2026-12-19 (the person tested S6c1: "looks good but…"; chose "Picker when there's a choice")
- **Terminal tile tap:** with no terminal open and no tmux session running it opens a new terminal straight away. Otherwise a short sheet: **Open** (each open terminal, "Terminal 1", "Terminal 2"), **tmux** (each running session with its window count), then **New Terminal** and **New tmux Session** (only when tmux is installed). Tapping a row opens that one. Long-press a tmux row there to Close it (asks first).
- **Terminal tile long-press:** with more than one terminal open, a **Close** submenu lists each terminal, then **Close All**. Running tmux sessions get their own section; closing one asks first and ends it on the server.
- **In a tmux terminal** the 3-dot menu has **Rename tmux Session** next to Close tmux Session. Renaming reconnects to the session under its new name.
- **Authorized Keys:** `+` also has **Paste a Public Key**: a sheet with the key (any `ssh-…`/`ecdsa-…`/`sk-…` line) and an optional name. Save is enabled only for a valid key; a key already on the server says so instead of adding it twice.
- **Round 2 approved, 2026-12-19** (the person: "looks great … otherwise all good"), with one change: **no Leave Without Closing in a tmux terminal's 3-dot menu**, since Back already leaves the tmux session running. Ships with the S6c2 build (the person: "then fold that change into it").
- **Later, not now:** a per-server setting to make New Terminal start tmux by default (option 3 in the brainstorm).

## Decisions made while building S6c2 (Systemd, System Logs)
- **Filtering units:** a toolbar Filter menu (Active, Failed, Inactive, Masked with counts, and System / User Units) instead of tappable count chips, with the counts as a line above the list. Chips stay reserved for badges (UI guide).
- **Masked units** offer only Unmask. Template units (`foo@.service`) are left out of the list.
- **When systemctl can't list units** (it ran but failed), the screen says "Couldn't Read Units" with its error, rather than an empty list.
- **Unit actions** run `sudo -n` quietly; when the server wants a password they offer "Run With Sudo?", which opens a terminal like Upgrade All. Destructive actions (Stop, Disable, Mask) ask first.
- **Follow** in Journal Logs and System Logs is one live `journalctl -f` stream, not polling. Whether to use sudo is decided once when the logs load, so following doesn't fill the auth log. It keeps the last 2000 lines.
- **Approved 2026-12-19** (the person: "looks great") and merged into main.
- **Partial access:** when journalctl says it can't see every message (no sudo and not in the systemd-journal group), a note at the top says so.

## Left to the builder
- Exact names of the hook and machine types; where the machine-matching rule lives (a tested model in `Core`, preferred).
- Which SSH library (Citadel on Apple's SwiftNIO SSH is the starting point) and how it's added through `project.yml` and `Package.swift`.
- How Beszel record types map to the four chart ranges.
- The compose editor's exact look, as long as it is monospaced, has no autocorrect and keeps edits on swipe down.
