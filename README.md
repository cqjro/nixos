# NixOS Config

My personal NixOS configuration, managed as a Git flake and spread across four
machines. Everything — desktop shell, terminal, apps, websites, even Discord and
Spotify — is themed from a single base16 palette via [Stylix](https://github.com/danth/stylix).

## Table of Contents

- [Machines](#machines)
- [Repository Layout](#repository-layout)
- [Planned Updates](#planned-updates)
- [The Dendritic Pattern](#dendritic-pattern)
- [Theming](#theming)
- [Key Features](#key-features)
- [AI agents](#ai-agents)
- [Xbox Game Pass (Xodus Nexus)](#xbox-game-pass-xodus-nexus)
- [Pending upstream fixes](#pending-upstream-fixes)
- [Scripts](#scripts)
- [Installation](#installation)
- [Change workflow](#change-workflow)

## Machines

Four hosts are defined in `modules/hosts/host.nix`, each a near-complete
NixOS configuration that picks and chooses its modules from the pool:

| Host | Hardware | Role |
| --- | --- | --- |
| `THEOCIDE` | AMD desktop, NVIDIA GPU, dual 4K monitors (BenQ + MSI OLED) | Main workstation: full Hyprland desktop, gaming, media |
| `REGICIDE` | Apple T2 MacBook (`nixos-hardware` `apple-t2`) | Laptop desktop, touchbar, mobile spicetify/discord |
| `CHRONOCIDE` | MacBook Air early 2015, 11-inch (i7 Broadwell, HD 6000, **4 GB RAM**, 1366x768, Broadcom BCM4360 Wi-Fi) | Memory-constrained laptop on [niri](https://github.com/YaLTeR/niri) + Noctalia (no Hyprland): pinned 6.18 LTS kernel for the Broadcom `wl` driver, zram swap, builds on THEOCIDE. App list, install order and risks: [docs/hosts/CHRONOCIDE.md](docs/hosts/CHRONOCIDE.md) |
| `MENTICIDE` | Apple T2 MacBook | Headless server (no DE): Tailscale, Paperless-ngx, Actual Budget, Linkwarden, Beszel, Glance, Homepage dashboard, Cloudflared, YouTube automation |

Hosts are named after "-cide" terms (killing or erasure); meanings, the names
they replaced (`GOD-KILLER`, `LittleNix`, `REDRUM`) and the candidate list for
future machines are in [docs/host-names.md](docs/host-names.md). The one-time
rollout notes for the 2026-11-15 rename (Tailscale, SSH, T3, ntfy, firmware
staging dirs) are in [docs/host-rename.md](docs/host-rename.md).

All four hosts are built from the same `nixpkgs/nixos-unstable` input. MENTICIDE
used to be built from an older pinned nixpkgs because `linux >= 6.18.47` broke the
t2linux patchset on the T2 Macs; that was fixed in `nixos-hardware` and the pin is
gone. See [Pending upstream fixes](#pending-upstream-fixes) for the workarounds
currently in the tree.

## Repository Layout

```
flake.nix              # Flake inputs (flake-parts + import-tree scaffolding)
rebuild.sh             # Staged rebuild (check/eval/build/test/switch/push/generations) + interactive flow
AGENTS.md              # Shared agent guidance (CLAUDE.md imports it for Claude Code)
.claude/               # Reviewer subagents and workflow skills (start-todo, ship-pr, merge-pr)
.github/               # Pull request template
TODO.md                # Planned updates to the config (wishlist, not tracked as issues)
docs/hosts/            # Per-host guides (CHRONOCIDE: app list, install order, verify checklist)
docs/agents/           # On-demand agent reference: workflow, review tiers, recipes, registry, gotchas
docs/secrets.md          # Secrets audit, rotation runbook, secrets design (sops-nix deferred), T3 request_secret, secret-guard hooks
docs/waydroid/         # Android TV (Waydroid) plan, spike notes and pinned image info

modules/
├── _archive/          # Retired / superseded modules (kept for reference)
├── essentials/        # System services: networking, dbus, bluetooth, audio, printing, users, keyring, nvidia...
├── hosts/             # Per-machine config:
│   ├── host.nix       #   Assembles all nixosConfigurations
│   ├── THEOCIDE/    #   machine.nix / home.nix / hardware.nix / monitors.nix
│   ├── REGICIDE/
│   ├── CHRONOCIDE/    #   MacBook Air 2015 (hardware.nix is a placeholder)
│   └── MENTICIDE/
├── home-manager/      # User-level config
│   ├── ai-tools/      #   claude-code (permissions), mcp-servers (mcp-nixos), t3code, github-cli
│   ├── apps/          #   3d-printing, calibre, dwsim, millennium, mpv, nemo, nixdatifier, spicetify, stirling-pdf, xodus-nexus, zen-browser, ...
│   ├── desktop/       #   hyprland, niri (shared backup session), gtk, noctalia-shell, walker, ...
│   ├── keyboard/      #   xremap (powerful key remaps + app launching)
│   ├── languages/     #   latex, language toolchains
│   └── terminal/      #   zsh, ghostty, nvim, starship, yazi, btop, nom, ...
├── scripts/           # Helper scripts (window focus, pip move, keybind cheatsheet, theme-shots)
├── server/            # MENTICIDE services: paperless, beszel, glance, homepage, actual-budget, linkwarden, miniflux, reactflux, calendar, tubehaus, open-sunsama, cloudflared, tailscale, youtube
├── system/            # System-level config: games, minecraft, bigscreen, waydroid, ios-sideloading, tether, flatpak, rss-sources...
└── theme/             # Everything color-related
    └── webstyling/    #   Per-site CSS themes for the browser
```

## Planned Updates

[`TODO.md`](TODO.md) lists planned updates to this configuration — features
and improvements that are wanted but not yet implemented (system-level items
like Waydroid/Android TV, and MENTICIDE server additions such as Immich and
Pi-hole). It is a working checklist, not a roadmap or issue tracker; items
are removed from it once they land in the tree.

## The Dendritic Pattern

The whole config is organised around a "dendritic" (tree-branching) module
pattern built from three pieces:

1. **[flake-parts](https://flake.parts)** — provides the `flake.modules` option
   namespace, so modules can declare fragments in a structured way instead of
   appending to a flat `imports` list.
2. **[import-tree](https://github.com/vic/import-tree)** — recursively imports
   *every* `.nix` file under `modules/` with zero boilerplate. Adding a new
   file to any directory just works; there is no registry to update.
3. A small convention: each file that wants to expose something declares, at its
   top level,

   ```nix
   flake.modules.nixos."some-module" = { pkgs, ... }: { ... };            # system config
   flake.modules.homeManager."some-module" = { config, ... }: { ... };    # user config
   ```

Hosts then *compose* these fragments explicitly in `host.nix` (system level)
and in each host's `machine.nix` (home-manager level):

```nix
inputs.self.modules.nixos."$name"             # system modules
inputs.self.modules.homeManager."$name"       # user modules
```

Each file is a small, self-contained fragment ("detritus") that does one thing.
Adding a feature to one or two machines is just a matter of adding its name to
that host's import list. Unused fragments are simply never referenced.

## NUR packages removed

All Nix User Repository (NUR) inputs, modules, and NUR-sourced packages have been removed from this configuration. NUR packages can be removed at any time and may require finding new sources or packaging them differently.

## Theming

Colour is defined exactly once in `modules/theme/stylix.nix` as a hand-tuned
base16 scheme (dark, deep purple base, green/cyan/blue/orange accents) and
propagated everywhere by **Stylix** with `autoEnable`, plus a few hand-rolled
targets:

- **Hyprland** — active window border and shadows derive from `base05`; cursor
  theme is Rose Pine (BreezeX).
- **Zen Browser** — `userChrome.css` / `userContent.css` generated from the
  palette (see `home-manager/apps/zen-browser.nix`), plus the per-site CSS in
  `theme/webstyling/*.nix` which restyles *every* page — YouTube, Reddit,
  Google, GitHub, Wikipedia, Instagram, Brave, Claude, and nixpkgs — from the
  `@-moz-document` block in the browser's `userContent.css`. Those rules target
  classes the sites rotate, so `theme-shots` (agents; a throwaway, logged-out headless
  profile of the installed Zen, RAW and THEMED with the branch's generated CSS, viewport and
  full-page, on a fixed 35-page URL list) shows what they do today. Logged-in pages are covered by screenshots you take
  and attach by hand; see [`docs/agents/theme-shots.md`](docs/agents/theme-shots.md).
- **Discord** — a two-hundred-line `quickCss` (via nixcord) remaps every Discord
  CSS variable to the base16 palette: flat `base00` background, `base01`/`base02`
  elevation, `base03` borders, `base05` text, `base0D` brand blue. Applied to
  both nixcord clients — **Vesktop** (`vesktop` + Vencord) and the standalone
  **Discord** package. Both are Electron clients: Vesktop will stop working when
  Discord switches to its native client (nixcord's `discord.phoenix.*` is the
  successor; see `TODO.md`).
- **Spotify** — spicetify with a generated `color.ini` (same mapping) instead of
  a pre-baked theme, so it always matches.
- **Steam** — the **Millennium** client patch with the same palette mapping;
  toggled globally via `manifest.enableMillennium` / `manifest.enableSpicetify`
  (`modules/system/manifest.nix`).
- **OpenRGB** — systemd service for motherboard/mouse lighting.

### Actual Budget theming

Actual Budget runs on MENTICIDE behind the **Actual Budget Tweaks** (ABT) sidecar
(`modules/server/actual-budget-tweaks.nix`), a small reverse proxy that injects
ABT's UI tweaks into every browser that opens `budget.cqjro.ca` — no extension
needed. ABT themes the app from a set of `--ctp-*` CSS tokens, so the sidecar
seeds it with a palette derived from the shared Stylix base16 scheme: Actual
matches the rest of the config out of the box.

- **Switching themes is live.** Open ABT's settings → **Theme Customizer** and
  pick **Native** (Actual's own default look), **Stylix** (the generated
  palette), or any of ABT's built-in/community themes. Your pick is remembered
  and synced into the budget, so it follows you across browsers and devices.
- **The Stylix seed is only a default.** The sidecar writes `user:stylix` into
  ABT's theme storage and selects it only when no theme has ever been chosen;
  it never overrides a later choice.
- **Turning it off entirely.** `services.abt-sidecar.stylixTheme = false`
  (set in `modules/hosts/host.nix`, next to `services.abt-sidecar.enable`)
  drops the Stylix shim and leaves Actual on its stock theme. The seed lives in
  `modules/scripts/abt-browser-shim.js` (the upstream shim plus the seed); the
  base16 → ABT token map is built NixOS-side in `actual-budget-tweaks.nix`.

## Key Features

- **Hyprland** with a **Lua config** (`configType = "lua"`), per-monitor
  declarations parsed from `desc:` strings, disabled borders with soft glow
  shadows, custom bezier curves and animation tuning, and full window/bindings
  via a small Nix → Lua DSL.
- **niri** — a shared, selectable backup session on every graphical host
  (THEOCIDE and REGICIDE keep Hyprland as the default; CHRONOCIDE uses niri
  only). One module generates `~/.config/niri/config.kdl` (validated at build
  time, Stylix colours) from per-host options, mirroring the Hyprland binds and
  rules; see [docs/hosts/niri.md](docs/hosts/niri.md).
- **noctalia** — a full shell bar/panel system (dock, control centre, media
  OSD, widgets, clipboard, session control) controlled through the CLI.
  Community plugins (screen toolkit, nix-status, LocalSend, emoji picker, …) are
  chosen **per host** with `noctalia.plugins."<id>"` options, which also install
  each plugin's binaries; see [docs/hosts/noctalia-plugins.md](docs/hosts/noctalia-plugins.md).
- **Walker** — GTK launcher (Rofi-style) with a fully stylix-themed stylesheet.
- **xremap** — Caps↔Esc/Super remap plus an extensive layered keymap:
  `Super+O` focuses-or-launches your apps (T3 Code, nvim, browser, mail,
  discord…), `Super+P/B/G/R/X/A/D/C` drive media, volume, brightness,
  sessions and panels through `noctalia`, and `Super+/` opens the keybind
  cheatsheet. Screenshots are `Alt+S` / `Alt+Shift+S` (full screen / region) and
  `Alt+Tab` is the window switcher, bound in the window manager. `Super+S` toggles
  the special games workspace (named with a controller glyph so the Noctalia bar shows an icon), where Steam games are sent.
- **Zen Browser** (twilight) — managed profiles with pinned tabs *per workspace*
  (`Entertainment`, `Nix`, `Browsing`), container isolation, ublock-origin /
  Proton Pass / Dark Reader / Stylus, and the webstyling stack above.
- **Store hygiene on every host** (`modules/essentials/nix-gc.nix`) — weekly
  `nh clean` (Sunday 03:00) drops generations older than 14 days but always
  keeps the newest 5 so rollback survives a quiet month; `min-free`/`max-free`
  make nix collect dead paths mid-build when under 5 GiB free (until 15 GiB);
  a weekly `nix store optimise` dedupes afterwards. Both timers are persistent
  with a 30 min random delay, so a machine that was off at 03:00 runs them
  shortly after its next boot. Run a collection by hand with
  `sudo systemctl start nh-clean.service`. The boot menu is capped at the same 5
  generations (`configurationLimit`); to go back further see
  [`docs/rollback.md`](docs/rollback.md).
- **Server stack on MENTICIDE** — Tailscale, Paperless-ngx (paperless storage, tied to
  the stylix `glance` theme only for the glance dashboard), Actual Budget
  (self-hosted finance) with **Actual Budget Tweaks** (a sidecar proxy that
  injects UI tweaks and is seeded with the Stylix palette — see
  [Actual Budget theming](#actual-budget-theming)), Linkwarden (bookmarks), Beszel (server monitoring),
  Glance (feed dashboard, themed by Stylix), Miniflux (RSS reader) with
  ReactFlux (a Miniflux web client), a T3 Code agent server (tailnet-only, see [T3 Code on MENTICIDE](#t3-code-on-menticide)), a Cloudflare-hosted homepage
  (with a Homelab tab listing every exposed app), and a systemd YouTube
  playlist-sync service (hourly; reads subscriptions via the Data API but checks
  each channel's RSS feed for new uploads to stay under the daily API quota)
  backed by a `devShell` (`nix develop .#youtube-sync`). Its state (`config.json`,
  `token.json`) lives in `/var/lib/youtube-sync/`; `nix run .#youtube-sync-auth`
  mints a new OAuth token (see `docs/secrets.md` §4.8).
- **TubeHaus** (`tube.cqjro.ca`, `modules/server/tubehaus.nix`) — a self-hosted
  YouTube front end (no Google account, ads or tracking scripts; Cloudflare WARP
  hides the server's address from YouTube). It is not in nixpkgs, so it runs from
  upstream's images as three rootful podman containers sharing one network
  namespace (server + WARP, web/Caddy, PO-token provider), pinned to one release
  in the module. A systemd timer (`tubehaus-playlist-sync`, every 30 min, script
  `modules/scripts/tubehaus_sync.py`) fills TubeHaus **playlists** from rules
  ("jobs" in the module; the first is "Subscriptions Queue": new uploads from the
  last 24 h of the subscribed channels, no Shorts or live streams). It reads
  TubeHaus's own Subscriptions feed, so it needs no Google OAuth token or API
  quota, but the playlists exist only inside TubeHaus (the `youtube` module still
  fills the real YouTube playlist). The tunnel carries only the apps' library
  sync (a path allowlist in the module, everything else answers 404), never
  video; the desktop app is installed on the non-server hosts (`tubehaus-app`).
  Limits and the first-start steps are in [TubeHaus](#tubehaus).
- **Calendar and contacts** (`cal.cqjro.ca`, `modules/server/calendar.nix`) — a
  self-hosted CalDAV/CardDAV server (**Radicale**, native NixOS module, ~45 MB,
  files plus a git history of every change) with the **Calino** web calendar and
  contacts on the same hostname, for iOS (native Calendar and Contacts or any
  CalDAV app), Android (DAVx5 or Calino's APK), Linux desktops and Thunderbird. AI
  agents reach the calendar (not the contacts) through a small stdio MCP server
  (`modules/scripts/caldav-mcp.py`, THEOCIDE) under a separate `agent` account;
  Open Sunsama can sync with it over loopback. Choice, limits and the setup steps
  are in [Calendar and contacts](#calendar-and-contacts).
- **Open Sunsama** (`tasks.cqjro.ca` web, `tasks-api.cqjro.ca` API and MCP,
  `modules/server/open-sunsama.nix`) — a self-hosted daily planner and
  time-blocking task manager with a REST API, an MCP server (47 tools) and
  Google/Outlook/iCloud/CalDAV calendar sync. Built from source in Nix (no
  upstream image): a Node API on `127.0.0.1:8095` using a dedicated database in
  the shared PostgreSQL, and the web app as static files behind nginx on
  `127.0.0.1:8094`. Personal use only (upstream's license is non-commercial).
  Registration closes after the first account, and the MCP endpoint needs a
  credential on every request. Steps, MCP and calendar details are in
  [Open Sunsama](#open-sunsama).
- **System niceties** — Opt-in experimental features, auto-optimised store,
  Flatpak support, Minecraft + game launchers, Waydroid, iOS sideloading
  toolchain, `mtkclient`/`rockbox-utility` gadget firmware "doodads", and
  printing.
- **Tether** — iPhone ↔ Linux bridge on the desktop hosts (THEOCIDE and
  REGICIDE): notification mirroring (ANCS), SMS/iMessage + contacts
  (MAP/PBAP) over Bluetooth, plus clipboard sync, file transfer and OTP
  handling over Wi-Fi via the iOS app. Defined in `modules/system/tether.nix`
  (wraps `github:zackb/tether`'s NixOS module). See the pairing steps below.
- **Shared rss sources** — `rss-sources` (`modules/system/rss-sources.nix`)
  defines the standard feed list once; the glance rss widget and the `nom`
  terminal reader both consume it, so the same sources appear everywhere. The
  list itself is data, `modules/system/rss-feeds.json` (`url`, `title`, optional
  `category`, `tags`, `limit`), and the module also renders it as OPML, linked
  at `/etc/rss-sources.opml` — import that file into any reader (FreshRSS, Yarr,
  NetNewsWire, …) to bulk-subscribe. `category` becomes the folder/category in
  readers that have one (Miniflux's "Nuclear" holds the nuclear-industry feeds).
  - **Miniflux sync (list → Miniflux, automatic)** — the MENTICIDE unit
    `miniflux-rss-sync` (`modules/server/miniflux-rss-sync.nix`) subscribes
    Miniflux to every feed in the list, creating categories such as "Nuclear".
    It runs on the MENTICIDE switch that changes the list (and at boot), as the
    `miniflux` user over loopback, authenticating with a Miniflux API key kept
    in `/var/lib/miniflux/api-token` (create it once, see "Create app secrets";
    the unit logs `no API key` / `401` until it exists and is valid, and the
    switch still succeeds).
    By default it only adds: a feed you deleted in Miniflux is not re-added (the unit keeps
    `/var/lib/miniflux/rss-sync-snapshot.json`, the URLs it already pushed), and
    a feed that fails to subscribe is retried on the next run. Check it with
    `systemctl status miniflux-rss-sync` / `journalctl -u miniflux-rss-sync`;
    rerun with `sudo systemctl restart miniflux-rss-sync`. Setting
    `miniflux-rss-sync.prune = true` also deletes feeds you drop from the list
    (and their entries); it is off by default, never touches feeds added from a
    phone, and refuses to prune more than 5 feeds (or anything when the list is
    empty) in one run. Rotating your Miniflux login does not affect it; only
    revoking the API key does.
  - **Miniflux → list (manual)** — `rss-sync` on THEOCIDE
    (`modules/scripts/rss-sync.py`, `home-manager/terminal/rss-sync.nix`) is for
    the reverse direction, and every command is a dry run until given its flag:

    | Command | Effect |
    | --- | --- |
    | `rss-sync` / `rss-sync status` | what is new or removed on each side |
    | `rss-sync pull --write` | add feeds you subscribed to in Miniflux/on your phone to the list |
    | `rss-sync pull --write --apply-removals` | also drop feeds you deleted in Miniflux from the list (refuses more than 5 at once, or if Miniflux is empty) |

    `pull` only edits the JSON (and `rss-feeds.synced.json`, its own snapshot of
    URLs both sides agreed on); commit it and rebuild so Glance/`nom`/the OPML
    pick it up. It needs an API token for `https://feed.cqjro.ca` (override with
    `MINIFLUX_URL`): create one in Miniflux (Settings → API Keys), then run
    `mkdir -p ~/.config/rss-sync` and, one line at a time, `printf 'API key: ';
    read -rs v; echo; printf '%s' "$v" | install -m 600 /dev/stdin
    ~/.config/rss-sync/api-token; unset v` (or export `MINIFLUX_TOKEN`).
    `push` and `prune --yes` also exist but are the unit's
    job; running them by hand on THEOCIDE uses a different snapshot than the
    unit. A feed whose URL Miniflux rewrites after a permanent redirect shows up
    as one deletion plus one addition; `pull --write --apply-removals` resolves
    it. With `prune` off, a feed removed from the list but still in Miniflux is
    offered back by `pull`; delete it in Miniflux (or enable `prune`) to stop that.

- **Nixdatifier** — NixOS generations, package diffs, flake-update checks and
  store tools from the desktop: the tray app's icon lives in noctalia's bar
  tray (a click toggles the window), a 6h background timer notifies when flake
  inputs are outdated, and the same package ships the `nixdatifier` CLI/TUI
  (installed CLI-only on MENTICIDE). Its TUI theme is generated from the Stylix
  palette. Every rebuild merges a declarative slice into the widget's
  `~/.config/nixdatifier/standalone.json` and restarts the tray app (flake
  path `~/.nixos`, 20 generations, font scale 1.3, palette colours); all
  other widget settings stay app-owned and survive rebuilds. From
  `github:Muddyblack/nixdatifier` via
  `modules/home-manager/apps/nixdatifier.nix` — not in nixpkgs yet.
- **TV mode (Plasma Bigscreen)** — `THEOCIDE` offers KDE Plasma Bigscreen as a
  second session in the greeter (`modules/system/bigscreen.nix`; Hyprland stays
  the default), with couch apps that also open from Hyprland: Jellyfin Desktop,
  VacuumTube, Steam Big Picture, RetroArch, the Aura browser (built from a
  pinned upstream commit) and KDE Connect (opens TCP/UDP 1714-1764).
  `bigscreen-windowed` runs the Bigscreen shell in a window for testing. Aura
  and RetroArch are on trial. Sessions are chosen only in the greeter: there is
  no tty autostart of Hyprland (from a bare tty run `start-hyprland`), and
  Noctalia and the nixdatifier tray app are skipped in KDE sessions. Enabling
  Plasma also adds a plain "Plasma (Wayland)" greeter entry, which is not a
  supported session on this host (it can show a black screen).
- **Xbox Game Pass** — [Xodus Nexus](https://github.com/domsvoboda/xodus-nexus),
  an Xbox-style launcher for Microsoft Store / PC Game Pass titles, installed on
  `THEOCIDE` via `modules/home-manager/apps/xodus-nexus.nix`. The launcher
  downloads its Xodus backend and Nexus runtime on first run (see
  [Xbox Game Pass (Xodus Nexus)](#xbox-game-pass-xodus-nexus)).
- **DWSIM** — [DWSIM](https://dwsim.org), an open-source chemical process
  simulator, repackaged from the official `.deb` release (not in nixpkgs) by
  `modules/home-manager/apps/dwsim.nix` on `THEOCIDE`. The version and hash
  are the `dwsim.version` / `dwsim.hash` options; `modules/scripts/dwsim-update.sh`
  prints the latest pair.
- **3D printing** — a slicer + modelling toolchain on the desktop hosts
  (THEOCIDE, REGICIDE): **QIDI Studio** as the slicer for QIDI printers
  (a Bambu Studio / PrusaSlicer fork), plus **FreeCAD** and **SolveSpace** for
  parametric CAD, **OpenSCAD** for script-driven solids and **Blender** for mesh
  work — installed via `modules/home-manager/apps/3d-printing.nix`. All are from
  nixpkgs; QIDI Studio is locally re-wrapped to fill gaps in its FHS env
  (`libsoup_3`/`libpng`, the CA bundle, and the GIO TLS backend) and its webview
  User-Agent is patched so online-model login works, until upstream addresses
  both (see [Pending upstream fixes](#pending-upstream-fixes) rows 2 and 3).

## AI agents

`THEOCIDE` runs coding agents through [T3 Code](https://github.com/pingdotgg/t3code)
(`modules/home-manager/ai-tools/t3code.nix`, themed from Stylix) driving Claude
Code, with `gh` for GitHub. T3 Code's window snapshots work on Hyprland because
`t3code` packages the native capture helper (since nixpkgs 0.1.17) and `hyprland.nix` binds
`CTRL + SHIFT + 2` to its global shortcut. Everything is declared in
`modules/home-manager/ai-tools/`:

- **Permissions** (`claude-code.nix`, fragment `claude-code-policy`) — one
  managed policy for THEOCIDE and MENTICIDE in
  `/etc/claude-code/managed-settings.json`, which agents cannot edit. Bash runs
  in a bubblewrap sandbox that hides your home directory and limits the network
  to GitHub and nixos.org; secrets and the T2 firmware are denied; a
  `claude-guard` hook blocks dangerous commands (secret paths, `curl | sh`,
  force pushes, `tailscale serve`, firmware reads). Branch commits, `gh pr
  create`, `gh issue close` and `rebuild.sh check|eval|build` run without a
  prompt, as does `worktree-cleanup` (a merged thread removes its own worktree and
  branch); `sudo`, `rebuild.sh switch|test|push`, `git push`, commits on
  `master` and `gh pr merge` ask. Only hooks from the managed policy run. A second hook,
  `secret-guard`, blocks a message or tool call that carries a key or token and
  guards the T2 firmware paths (on THEOCIDE and MENTICIDE; `docs/secrets.md`).
  Full access keeps the sandbox, denies and guard but refuses every `ask`
  instead of prompting.
  Detail and the smoke test: [`docs/agents/security.md`](docs/agents/security.md).
- **mcp-nixos** (`mcp-servers.nix`) — real NixOS / Home Manager / nixpkgs
  package, option and version data over MCP instead of guessed attribute names,
  delivered to Claude Code via `programs.mcp` + `enableMcpIntegration`.
  The same file registers **Open Sunsama's** stdio MCP server (tasks, time
  blocks, ideas, read-only calendar events) against the self-hosted API; its
  API key is read from `~/.config/open-sunsama/api-key` at start, which agents
  cannot read ([Open Sunsama](#open-sunsama)).
- **Rebuilds** — agents run `./rebuild.sh check|eval|build HOST` freely (silent
  on success without a terminal; the log is `.log/nixos-build.log`).
  `test`/`dry`/`switch` need your approval in T3 *and* your password in a GUI
  dialog. Remote hosts (MENTICIDE) are built by the agent but activated by you in
  a terminal. See [Change workflow](#change-workflow).
- **Agent docs** — `AGENTS.md` is the shared guide for any agent; `CLAUDE.md`
  imports it (`@AGENTS.md`) and adds Claude-only notes; long reference material
  is in `docs/agents/` and is read on demand, keeping per-thread context small.
- **Reviewers and skills** (`.claude/`) — read-only reviewer subagents
  (`nix-reviewer` on Haiku, `lockout-reviewer` on Sonnet for network/SSH/boot
  changes, `deep-reviewer` on Opus as an escalation) and the `start-todo`,
  `ship-pr` and `merge-pr` skills that drive the PR workflow.
- **Pushing** (`github-cli.nix`) — `gh` is git's credential helper over HTTPS,
  so an approved `git push` works from an agent thread without an SSH agent or
  access to `~/.ssh`. The `origin` remote must be
  `https://github.com/cqjro/nixos.git` (`git remote set-url origin …`, one-time,
  not in Nix). Commands that would print the token (`gh auth token`,
  `git credential*`, anything touching `hosts.yml`) are denied, but a push you
  approve still uses your token — consider a fine-grained PAT limited to this
  repo if you want a smaller blast radius.
- **One-time setup in T3** — Settings → Threads → New threads → Permissions →
  **Accept edits** (T3 defaults to Full access, which refuses every `ask` rule);
  pick Supervised per thread for policy, secrets or networking work.
- **Notifications** (`notifications.nix`, fragment `agent-notifications`) — approval,
  completion and failure alerts through `claude-code-policy.hooks`: desktop popups on
  THEOCIDE, ntfy push to a phone on both hosts (ntfy only on MENTICIDE). Setup and
  tests in [`docs/notifications.md`](docs/notifications.md).

## Xbox Game Pass (Xodus Nexus)

`THEOCIDE` installs [Xodus Nexus](https://github.com/domsvoboda/xodus-nexus)
from `modules/home-manager/apps/xodus-nexus.nix`: an Xbox-style launcher for
Microsoft Store and PC Game Pass games that runs them through a shared
Proton-based runtime (no Windows install).

- **What Nix installs** is only the launcher AppImage. On first launch open
  **Settings → Xodus backend → Install backend**, then **Settings → Nexus
  runtime → Install Nexus runtime**. Those downloads are the patched upstream
  Xodus components and live in the user data directory, not the Nix store.
  The launcher itself is version-pinned in the module; bump `version` (and
  `hash`) there to update it.
- **Sign-in** needs an unlocked keyring, provided by the shared `keyring`
  module (`modules/essentials/keyring.nix`: `gnome-keyring` plus greetd PAM
  unlocking, also used by T3 Code's saved connections). If passkey sign-in hangs, use
  **Continue in browser**, which requires Google Chrome (not Chromium/Firefox).
- **Requirements:** a Microsoft account with a valid purchase or Game Pass
  subscription. Compatibility varies by game; see the upstream list.

## Pending upstream fixes

Workarounds currently in the tree because of bugs or gaps **upstream**. Each
entry is a deliberate, temporary reduction in scope — re-check it whenever a
rebuild conversation starts, and drop the workaround once the upstream fix
lands. Keep this list in sync with the agent copy in
`docs/agents/upstream-registry.md` (`./rebuild.sh check` compares the row
numbers), and add a row here in the same commit that introduces a new
workaround.

| # | Workaround | Where | Blocked on | Re-enable when |
| --- | --- | --- | --- | --- |
| 2 | Local override re-wraps `qidi-studio` via `appimageTools.wrapAppImage`: adds `libsoup_3`/`libpng`/`glib-networking` to its FHS env, pins `SSL_CERT_FILE`/`SSL_CERT_DIR` at nixpkgs `cacert`, and points `GIO_EXTRA_MODULES` at glib-networking | `modules/home-manager/apps/3d-printing.nix` | nixpkgs `pkgs/by-name/qi/qidi-studio/package.nix` only lists `webkitgtk_4_1` in `extraPkgs`; the AppImage bundles just its ffmpeg libs, so webkitgtk's runtime deps (`libsoup_3`, `libpng`) never reach the FHS env and the app dies with `libsoup-3.0.so.0: cannot open shared object file`. The env also lacks the Fedora CA path (`/etc/pki/tls/certs/ca-bundle.crt`) the app probes (certificate-store nag) and glib-networking's GIO TLS backend, so every web view reports "TLS support not available". The sibling package `qidi-slicer-bin` already adds `libsoup_3`/`libpng` | upstream `qidi-studio` lists `libsoup_3`/`libpng` in `extraPkgs` (like `qidi-slicer-bin`) **and** the CA + GIO-TLS gaps are addressed; then use `pkgs.qidi-studio` directly and delete the override |
| 3 | Local binary patch of qidi-studio's webview User-Agent (`modules/scripts/patch-qidi-studio-ua.py`) to inject the Safari `Version/… Safari/…` tokens | `modules/home-manager/apps/3d-printing.nix` (`postExtract`) | `QIDITECH/QIDIStudio#244` — the non-Windows branch of `src/slic3r/GUI/Widgets/WebView.cpp` hardcodes a UA with no browser token, so the login / online-model page's UA sniffing can't set the `X-DeviceType` header and `api.qidimaker.com` replies `{"code":2010,"message":"X-DeviceType missing in request header"}`. Windows is unaffected (its UA has `Chrome/… Safari/…`). The token must be Safari, not Chrome: the webview is WebKitGTK, and the qidimaker SPA takes Chrome-only code paths it can't run, rendering the pages blank | upstream appends a standard browser token to the non-Windows UA (both in `WebView()` and `RecreateAll()`); then drop `postExtract`/the patch script and `contents`, reverting to `pkgs.appimageTools.wrapType2` |
| 4 | Store-measurement timeout in nixdatifier's `diskusage` helper raised from 120s to 300s (package patch via `overrideAttrs`) | `modules/home-manager/apps/nixdatifier.nix` (`patchedPackage`, `# TODO-remove:`) | `Muddyblack/nixdatifier`: `package/contents/tools/sh/diskusage` hardcodes `timeout --kill-after=5s 120s` around `nix-store --gc --print-dead`, and that scan alone takes ~119.5s on this store (326k paths, ~244k dead) — the probe is killed at random, so the Tools storage card stays empty while the free-space number (a cheap `df` read) still shows. Not yet reported upstream | upstream raises the cap or makes it configurable; then delete `patchedPackage` and keep the default package |
| 5 | Window outline recoloured to blend with the panel background (same `overrideAttrs` patch as #4) | `modules/home-manager/apps/nixdatifier.nix` (`patchedPackage`, `# TODO-remove:`) | `Muddyblack/nixdatifier`: the root panel `Rectangle` in `FullView.qml` hardcodes `border.color: UI.Theme.wash(fullView.accentColor, .18)` — a 1px outline of the accent colour at 18% opacity. With the dark palette accent (`#007bd3`) that reads as a faint blue frame around the standalone window, and no setting controls it. The patch repaints it with the panel background colour (visually identical to removing it with an opaque background) | upstream makes the border colour/width configurable or drops it; then delete this `substituteInPlace` |
| 6 | Xodus Nexus launcher packaged from its pinned GitHub AppImage (`fetchurl` + `appimageTools.wrapType2`) | `modules/home-manager/apps/xodus-nexus.nix` (`# TODO-remove:`) | not in nixpkgs and upstream `domsvoboda/xodus-nexus` publishes no `flake.nix` or Nix expression — only the AppImage and an `install.sh`. Upstream `xodus-gaming/xodus` is an unpackaged Rust CLI/service with no releases, and Nexus installs its own patched backend at runtime anyway | `pkgs.xodus-nexus` (or equivalent) lands in nixpkgs, or upstream publishes a flake/Nix package; then drop the pin and use the package/flake input |
| 8 | LearnHarness packaged from its pinned GitHub AppImage (`fetchurl` + `appimageTools.wrapType2`, THEOCIDE only) | `modules/home-manager/apps/learnharness.nix` (`# TODO-remove:`) | not in nixpkgs (search.nixos.org unstable has no `learnharness`, checked 2026-11-03), and `amosblomqvist/learnharness` ships no `flake.nix` or Nix expression. The AppImage cannot self-update from the store; bump `version` + `hash` in the module | `pkgs.learnharness` lands in nixpkgs, or upstream publishes a flake/Nix package; then drop the pin and use the package/flake input |
| 12 | `programs.opencode.tui` forced empty and the Stylix theme selected through `programs.opencode.cli.theme = "stylix"` instead | `modules/home-manager/terminal/opencode.nix` (`# TODO-remove:`) | `nix-community/stylix` `modules/opencode/hm.nix` still writes `programs.opencode.tui.theme`, which OpenCode 2 ignores and home-manager warns about; the theme file itself (`programs.opencode.themes.stylix`) is still generated by Stylix | Stylix writes the theme name to `programs.opencode.cli`; then drop `tui = lib.mkForce { }` and `cli.theme` (and the `lib` argument) |
| 14 | DWSIM repackaged from the official amd64 `.deb` release (`fetchurl` + `dpkg-deb` + `autoPatchelfHook`, THEOCIDE only) behind the `dwsim.version` / `dwsim.hash` options | `modules/home-manager/apps/dwsim.nix` (`# TODO-remove:`), `modules/scripts/dwsim-update.sh` | not in nixpkgs (`pkgs/by-name/dw` has no `dwsim`). Upstream (`DanWBR/dwsim10`) ships Linux only as a `.deb` / tarball with its own bundled self-contained .NET runtime, so the module unpacks it and patches the native libs by hand | `pkgs.dwsim` lands in nixpkgs; then **rewrite the module** to install `pkgs.dwsim` (keep the `dwsim` fragment name and the `machine.nix` import), drop the `.deb` derivation, the `version`/`hash` options and `dwsim-update.sh`, and fix the README DWSIM bullet |
| 15 | Aura browser (Plasma Bigscreen) built from upstream commit `d1d8712c` (2026-07-23) with `kdePackages.mkKdeDerivation`, THEOCIDE only | `modules/system/bigscreen.nix` (`# TODO-remove:`) | not in nixpkgs (`pkgs/kde/plasma` has no `aura-browser`). The release tag `v26.11.0` imports `org.kde.bigscreen.ui`, which exists only in Bigscreen 6.8.80+, while nixpkgs ships Bigscreen 6.8.2 (module `org.kde.bigscreen`), so the build is pinned to the last commit before upstream's "Port to bigscreen-ui" (2026-10-30) | `aura-browser` lands in nixpkgs (drop the derivation and use the package), or nixpkgs moves `plasma-bigscreen` to 6.9 or newer (then switch the pin to the `v26.11.0` tag or later). The probe covers only the first; the second needs a look at the nixpkgs Bigscreen version |
| 17 | `productName` "T3 Code (Beta)" restored in the desktop `package.json` of `t3code-unwrapped` (`overrideAttrs` `postInstall` with `jq`, THEOCIDE only) | `modules/home-manager/ai-tools/t3code.nix` (`# TODO-remove:`) | nixpkgs `pkgs/by-name/t3/t3code` 0.1.8 (observed 2026-11-19): the app's `package.json` is named `t3code` with no `productName` (0.1.0 and 0.1.6 had `"productName": "T3 Code (Beta)"`). Electron names the app `productName` or `name`, and Chromium uses that name as the keyring `application` attribute, so safeStorage looked up a new `t3code` key, found none, made one and could not decrypt the saved connections catalog or the local-server credentials: T3 Code started with no environments, projects, settings or theme although `~/.t3` was intact. The old key lives under `application = T3 Code (Beta)` | nixpkgs `t3code` (or upstream `apps/desktop/package.json`) sets `productName` to the name the keyring entry was created under (`T3 Code (Beta)`), or a decision is taken to migrate the key; then drop the `jq` step. If the name ever changes again, copy the old key to the new application name with `secret-tool` (do not print it) and back up `~/.local/share/keyrings` first. **Not a fix, 2026-11-23:** nixpkgs `3cfdb9c246` ("t3code: fix name") removes `productName` and sets `name = "t3code"` on purpose (`jq '.name = "t3code" \| del(.productName)'` in `unwrapped.nix`, same on the locked THEOCIDE rev, 0.1.8; MENTICIDE runs only the headless `t3`, no keyring). The probe fires when that `del(.productName)` line disappears. To follow the new name (the human's call, tracked in TODO.md): back up `~/.local/share/keyrings`, copy the key from `application = T3 Code (Beta)` to `t3code` by hand with `secret-tool` (never printed; a `t3code` entry may already exist from the 0.1.8 runs), then drop the `jq` step, this row, the README row and the probe in one branch |
| 18 | iPhone and iPad use the web app installed as a PWA (Safari, Share > Add to Home Screen) because there is no native iOS client that works with a self-hosted server | `README.md` (Open Sunsama, "PWA on phones", `<!-- TODO-remove: -->`), `modules/server/open-sunsama.nix` (nginx block, `# TODO-remove:`) | upstream (`kaijiabo/open-sunsama`): the Expo app in `apps/expo-mobile` is only an "early Android APK and iOS TestFlight build" and the README says the desktop and mobile apps "connect only to opensunsama.com"; its API address is `process.env.EXPO_PUBLIC_API_URL` with the opensunsama.com default, fixed when the app is built (a build of our own needs an Apple developer account on iOS, so it does not count). The PWA has no offline mode and no push (README) | **both**: a public App Store or TestFlight listing exists **and** the app has a server address you can set inside the app. The probe only reads the upstream README (the roadmap text "iOS TestFlight build today" and the sentence "connect only to opensunsama.com" both gone), so it is a signal: when it fires, look the app up in the App Store (bundle id `app.opensunsama.mobile`) and read `apps/expo-mobile/src/lib/api.ts` by hand. Notify-only (the schedule messages the human through `agent-notify`; no worker): then point the PWA subsection at the app, or leave the row if it is not usable yet, and delete this row, the README row and the probe entry in one branch. The nginx cache rules stay either way |
| 19 | `parsec-bin` source overridden to fetch the `.deb` from the vendor (`https://builds.parsec.app/package/parsec-linux.deb`) instead of the web.archive.org snapshot nixpkgs pins; `version` bumped to match (`overrideAttrs`, THEOCIDE only) | `modules/hosts/THEOCIDE/machine.nix` (`# TODO-remove:`) | nixpkgs `pkgs/by-name/pa/parsec-bin/package.nix` (observed 2026-12-30, version `150_97c`): `src` is `https://web.archive.org/web/20250226223019/https://builds.parsec.app/package/parsec-linux.deb`. The vendor URL is a rolling file, so nixpkgs pinned an archive snapshot, but archive.org answers HTTP 429 and every THEOCIDE build fails on the `parsec-linux.deb` fixed-output derivation. The vendor file no longer matches nixpkgs' hash (it served `150-104a`, hash `sha256-yKRAdxPXLcscWfCCl36B4bno/9Z50GZogs3kyKCCHdI=`), so the override pins that hash. Rolling file: when Parsec ships a new build the pinned hash stops matching and the build fails until `hash` and `version` are bumped | nixpkgs `parsec-bin` stops fetching from web.archive.org (a first-party or mirrored source that builds); then drop the override and use plain `parsec-bin`. The probe fires when `web.archive.org` disappears from that file |
| 20 | `vimiv-qt` built with `dontCheckPythonMetadata = true` (THEOCIDE only) | `modules/home-manager/apps/packages.nix` (`# TODO-remove:`) | nixpkgs `pkgs/by-name/vi/vimiv-qt` (0.9.0): with the 2026-12-28 nixpkgs (`c4761e9`) the `pythonMetadataCheckPhase` fails with "No package metadata was found for vimiv-qt" (the dist-info is named `vimiv`, the derivation pname is `vimiv-qt`) | nixpkgs fixes the package (renames the check, sets `dontCheckPythonMetadata`, or changes pname); then drop the `overrideAttrs` and use plain `vimiv-qt` |
| 21 | `mtkclient` built with `dontCheckPythonMetadata = true` through a `nixpkgs.overlays` entry (THEOCIDE only) | `modules/system/doodads.nix` (`# TODO-remove:`) | nixpkgs `pkgs/by-name/mt/mtkclient` (2.1.4.1): with the 2026-12-28 nixpkgs (`c4761e9`) the `pythonMetadataCheckPhase` fails with "The 'mtkclient' derivation has version '2.1.4.1' but .dist-info/METADATA specifies version '2.1.4'" | nixpkgs fixes the package version or metadata (or sets `dontCheckPythonMetadata`); then drop the overlay and use plain `mtkclient` |
| 22 | `fastmcp` (python package, used by `mcp-nixos`) built with `doCheck = false` through a `pythonPackagesExtensions` overlay (THEOCIDE only) | `modules/hosts/THEOCIDE/machine.nix` (`# TODO-remove:`) | nixpkgs `python3Packages.fastmcp` 3.4.7: with the 2026-12-28 nixpkgs (`c4761e9`) one test fails (`tests/server/auth/test_oauth_proxy_storage.py::TestOAuthProxyStorage::test_storage_data_structure`, an extra `{'issuer': None}` item), which fails `mcp-nixos` and so the home-manager generation | nixpkgs `fastmcp` builds again with its tests (a newer version or a fixed test); then drop the overlay. The probe fires when the package version is no longer 3.4.7 |

## Scheduled threads

Recurring T3 threads (upstream-fix registry polling, evaluation warnings per host, and a
per-machine "merged but not switched yet" notice) share a deterministic pre-step,
`docs/schedules/bin/schedule-precheck`, so a model only runs when something changed. Findings
become GitHub issues and `auto/<slug>` worker branches with PRs; nothing pulls or writes to
`~/.nixos`. Prompts, the issue-permission requirement and the MENTICIDE steps are in
[`docs/schedules/README.md`](docs/schedules/README.md).

## Scripts

- `rebuild.sh` — the daily-driver workflow. Streams the rebuild live with
  syntax highlighting (`bat`), shows only the errors on failure (logs kept in
  `.log/nixos-<action>.log`), and rebuilds locally or remotely
  (`--target-host --elevate sudo`). It works on whichever checkout it lives in
  (a T3 worktree or `~/.nixos`). With no arguments it is interactive: pick a host,
  review the diff, build, commit, then **switch** on `master` or **test** on any
  other branch, and push the current branch. The same steps are
  non-interactive stages so an AI agent can drive them (see
  [Change workflow](#change-workflow)):

  | Stage | Does | Privileges |
  | --- | --- | --- |
  | `check [HOST...]` | script syntax, tracked secrets/firmware, whitespace, registry sync, eval of each host | none |
  | `eval HOST` | evaluate only (prints the drvPath) | none |
  | `build HOST` | build + closure diff against the running system (only THEOCIDE may build another host; elsewhere use `eval`) | none |
  | `test HOST [--target USER@IP]` | activate without a boot entry/generation | sudo (GUI askpass) |
  | `dry HOST [--target USER@IP]` | dry-activate: what a switch would restart | sudo |
  | `revert` | re-activate the recorded generation after a `test` | sudo |
  | `switch HOST [-m MSG] [--target USER@IP]` | `master` only: fetch and fast-forward to `origin/master`, commit a dirty tree with MSG, then switch | sudo |
  | `push` | push the current branch (never forced; `master` only from a terminal) | git credentials |
  | `generations [--target USER@IP]` | each generation with the commit/PR it was built from | none |
- `modules/scripts/focus-window.sh` — focus an app by class/title or launch it.
- `modules/scripts/keybind-cheatsheet.sh` — render the xremap keymap as a
  cheatsheet (`Super+/`).
- `modules/scripts/pip-move.sh` — move the floating picture-in-picture window
  around (`Super+Alt+HJKL`).
- `modules/scripts/parse_xremap.py` — parse the xremap config for reading/grepping.
- `modules/scripts/theme-shots.sh` and `modules/scripts/theme-shots-urls.txt` —
  logged-out RAW-vs-THEMED (viewport and full-page) screenshots of the Zen per-site CSS for agents (an excluded,
  allow-listed command at `/run/current-system/sw/bin/theme-shots`, packaged by
  `modules/theme/theme-shots.nix`). Details, limits and the trust assumptions:
  [`docs/agents/theme-shots.md`](docs/agents/theme-shots.md) and
  `docs/agents/security.md`.
- `modules/scripts/worktree-cleanup.sh` — lets a merged agent thread remove its own
  worktree, `result*` links and local branch (an excluded, allow-listed command at
  `/run/current-system/sw/bin/worktree-cleanup`, packaged by
  `modules/home-manager/ai-tools/worktree-cleanup.nix`; one path argument, refuses unless
  everything is in `origin/master`). `worktree-cleanup-test.sh` runs it against throwaway
  repositories. See `docs/agents/security.md` and `docs/agents/workflow.md`.
- `modules/scripts/theme-shots-compare.sh` — builds the RAW/OLD/NEW comparison set
  (per-page PNGs, `INDEX.md`, `VIEWPORT-COMPARISON.md`) that every site-styling thread
  hands over; run by hand, not packaged. See "Review deliverable" in
  [`docs/agents/theme-shots.md`](docs/agents/theme-shots.md).
- `modules/scripts/abt-browser-shim.js` — the Actual Budget Tweaks browser shim
  (upstream shim + the Stylix theme seed); stamped with the palette at build
  time, see [Actual Budget theming](#actual-budget-theming).

### Tether pairing (per desktop host)

1. Rebuild so Tether (daemon, CLI, `tether-gtk`) is installed and the Bluetooth
   bits are live (`tether-btclass@hci0` + BlueZ experimental).
2. One-time Bluetooth system setup — prints only the commands this machine still
   needs (class-of-device + `bluetoothd --experimental`): `tether --bt-setup`.
   Run `tether bt setup` first if the CLI wants it; both are safe to re-run.
3. Pair over Bluetooth: pick the iPhone in `tether-gtk` (Devices → BLUETOOTH →
   "Pair over Bluetooth"), or `tether bt pair <addr>` (find it with
   `tether bt devices`). Confirm the code on both ends.
4. On the iPhone: Settings → Bluetooth → (i) next to this computer → enable
   **Show Message Notifications** and **Sync Contacts** (can take minutes to
   appear; re-open the page if blank).
5. Wi-Fi pairing (clipboard/file transfer/OTP via the iOS app): install
   "Tether - Linux Companion" from the App Store, open it, accept the pairing on
   both ends (`tether pending` / `tether accept <fingerprint>` from a terminal).

#### If pairing fails: Class of Device quirk (per host)

iOS only offers the "Show Message Notifications" / "Sync Contacts" toggles to a
peer whose Bluetooth Class of Device is **A/V Hands-Free** (`0x000408`, major 4 /
minor 8), and it evaluates that class at pairing/consent time. Two things to know:

- **The class never "sticks" on its own.** `bluetoothd` rewrites the adapter class
  from its own defaults whenever it (re)starts, clobbering both `main.conf`
  (`hardware.bluetooth.settings.General.Class = "0x000408"` in
  `modules/system/tether.nix`) and any `btmgmt` write. `tether --bt-status` may
  report `class=wrong` and `tether --bt-setup` a leftover "1 setup step" even
  though everything is configured. That is **cosmetic for an already-paired
  phone** — the granted session survives a class revert, so messages, contacts
  and notification mirroring keep working.
- **It only matters for a brand-new pair.** If the phone has never granted the
  permissions, re-apply the class *just before* pairing and keep the phone's
  Bluetooth off until then:

  ```bash
  sudo systemctl restart bluetooth
  sudo btmgmt class 4 8        # re-applies A/V Hands-Free until the next bluetoothd restart
  tether bt pair <addr>        # pair while the class is fresh
  ```

  Re-pairing an already-granted phone does **not** need this. If pairing still
  fails and MAP/PBAP are being refused, see the "1 setup step remaining"
  runbook in the Tether `BLUETOOTH.md` docs for the class + re-pair recovery.

Notes: notification mirroring (ANCS) requires iOS 19+; older iOS still gets
messages + contacts. The browser/mail extension opt-ins (`extensions` in
`modules/system/tether.nix`) are left off — enable `"firefox"`/`"chromium"` if
you want the OTP autofill native-messaging hosts.

## Installation

`THEOCIDE` is also where this repo lives (`~/.nixos`), so it is a *self-hosting*
flake — the config in `modules/` is both the shipped system and the source of
this repository's files.

To deploy an existing machine:

```bash
# 1. Clone the flake (SSH)
git clone git@github.com:cqjro/nixos.git ~/.nixos
cd ~/.nixos

# 2. T2 hosts only (MENTICIDE, REGICIDE), before their first build on this machine:
#    put the Apple brcm firmware in /var/lib/firmware-src/<HOST>/brcm (never in
#    the repo) and import it into the Nix store; see docs/firmware.md
nix run .#t2-firmware-import -- MENTICIDE

# 3. Rebuild any host from the repo (flake is self-contained, so this works
#    from any machine with Nix installed)
sudo nixos-rebuild switch --flake ".#THEOCIDE"
#     replace THEOCIDE with REGICIDE or MENTICIDE as appropriate
```

For a fresh install from the live ISO, first bring up NixOS (installer →
`nixos-generate-config` → boot), then (for a T2 host, import its firmware as in
step 2 first):

```bash
# Prefer the standalone installer for correct hardware/partition setup, or:
nixos-install --flake ".#THEOCIDE"
```

Notes:

- All hosts evaluate without `--impure`: the T2 firmware is a hash-pinned store
  path (`modules/system/t2-firmware.nix`), so clean clones and worktrees can
  evaluate every host; only *building* a T2 host needs its firmware imported on
  that machine. The firmware is proprietary — never commit, push or share it
  (see `docs/firmware.md`).
- Remote machines are configured for SSH keys over `git@github.com`, so
  `rebuild.sh` can deploy to any host and push the result back from anywhere.
- Every generation records the commit it was built from
  (`system.configurationRevision` plus a `git-<sha>` boot-menu label, from
  `modules/essentials/config-revision.nix`); `./rebuild.sh generations` lists
  them with the commit subject. See [Change workflow](#change-workflow).

## Change workflow

GitHub (`cqjro/nixos`) is the hub between machines, and every change is a
branch plus a PR. Only merged `master` becomes a recorded generation. The full
agent procedure is in `docs/agents/workflow.md`.

1. **Branch per item.** Each TODO item gets its own T3 thread in its own
   worktree on `todo/<slug>`, branched from `origin/master` (the `start-todo`
   skill sets this up and picks the model from the item's effort score). `~/.nixos`
   stays on a clean `master`.
2. **Verify.** The agent runs `./rebuild.sh check` and `./rebuild.sh build`
   for the affected hosts:
   - **THEOCIDE** builds THEOCIDE and MENTICIDE.
   - **MENTICIDE** builds only itself, and only *evaluates* other hosts (`./rebuild.sh eval HOST`).
3. **Try it without recording it.** `./rebuild.sh test HOST` activates the
   branch build but writes no boot entry or generation. `./rebuild.sh revert`
   or a reboot undoes it. `./rebuild.sh dry HOST` only reports what would
   restart, which is the safer choice for network/SSH changes on headless MENTICIDE.
4. **Review.** Reviews are tiered, cheapest first:
   1. Deterministic checks, which are free.
   2. A Haiku convention reviewer.
   3. A Sonnet lockout reviewer, only for network, SSH, boot or tunnel changes.
   4. Opus, only as an escalation.

   Results go in the PR description (`.github/pull_request_template.md`).
5. **PR and merge.** When you ask, the agent pushes the branch and opens the PR
   (`gh pr create`). The PR is linked to the T3 thread. When you say "merge
   it", the agent runs `gh pr merge --squash --delete-branch`. Approving that
   permission card in T3 *is* the approval, because GitHub won't let you
   approve PRs made with your own token.
6. **Switch.** On each affected host, run
   `cd ~/.nixos && ./rebuild.sh switch HOST` (it fetches and fast-forwards master first). `switch`
   refuses to run off `master`.
7. **Trace a generation.** `./rebuild.sh generations` maps each generation to
   its commit and PR number. Older generations show the message from their
   old `HOST: <gen> … || message` commit.

Agents finish everything they are allowed to run (checks, evals, builds,
branch commits, PR creation, reviews, doc updates) before ending a turn, and stop only for
a human-only step, a real decision, or a hard blocker (AGENTS.md, "Keep
going").

Every agent reply ends with a **Path to close**: one ordered list of the
remaining steps, each tagged *Agent* or *You*, ending with the step that
closes the thread, plus any work delegated to other threads. Once nothing is
left but delegated work or waiting, the agent recommends settling (or snoozing)
the thread instead.

The post-switch "generation metadata" commit is gone. A commit now exists
before the switch, and the generation records it, so `master` only receives
reviewed merges or your own direct commits from the interactive flow.

## One-off tasks

Run the interactive rebuild (build → commit → switch on `master`, or test on a
branch → push):

```bash
./rebuild.sh
```

Or open a dev shell for the YouTube sync tooling:

```bash
nix develop .#youtube-sync
```

## MENTICIDE server setup

MENTICIDE exposes apps through **Cloudflare Tunnels** via `services.cloudflared` in
`modules/server/*.nix`. Each app gets its own tunnel, credentials file and
DNS record. The tunnel UUIDs are in the modules: they are identifiers, not
secrets. The tunnel *credentials* (`/var/lib/cloudflared/<app>.json`) are the
secret and are never in the repo. For a new app, provision the tunnel with the
steps below, commit its UUID in the module, and place the credentials file on
the server.

### 1. One-time Cloudflare auth (per machine)

```bash
ssh <server>
cloudflared tunnel login   # prints a URL: open it on any machine, pick cqjro.ca; saves ~/.cloudflared/cert.pem
```

`cert.pem` stays in your own `~/.cloudflared/`. It is an account-level
certificate (it can create tunnels and edit DNS), so see
[`docs/secrets.md`](docs/secrets.md) §4.3 on whether to keep it.

> **Run every `cloudflared tunnel …` command as your own user, without `sudo`.**
> `sudo` resets `HOME`, so root looks for the cert in root's default paths and
> fails with `Cannot determine default origin certificate path. No file cert.pem
> in [~/.cloudflared …]` / `client didn't specify origincert path`. Use `sudo`
> only to copy the credentials JSON into `/var/lib/cloudflared` (step 3). Do not
> copy the cert there: nothing needs it at runtime.

### 2. Create a tunnel per app

```bash
# no sudo: prints the tunnel UUID and writes ~/.cloudflared/<uuid>.json
cloudflared tunnel create tubehaus
# the same with another <app> name for paperless, glance, beszel, miniflux, reactflux, calendar
# (linkwarden + actual-budget already have IDs, see their modules)
```

Copy each UUID into the matching `tunnels."<uuid>" = { credentialsFile = ...; }`
in `modules/server/{paperless,glance,beszel,miniflux,reactflux,calendar,tubehaus,open-sunsama}.nix`.
(`calendar.nix` ships a placeholder UUID `00000000-0000-4000-8000-000000000096`:
replace it in **both** places in that file, the `tunnels."…"` key and the
`cloudflared-tunnel-…` unit name below it. Open Sunsama's UUID is already set;
its steps are in [Open Sunsama](#open-sunsama).)

### 3. Install the credentials file where Nix expects it

`sudo` is only for this copy; `$HOME` is expanded by your own shell first.

```bash
sudo install -m 600 -o root -g root ~/.cloudflared/<uuid>.json /var/lib/cloudflared/<app>.json
rm ~/.cloudflared/<uuid>.json   # the copy in your home is the tunnel's secret too
```

(`credentialsFile` paths used by the modules: `paperless.json`, `glance.json`,
`beszel.json`, `linkwarden.json`, `actual-budget.json`, `miniflux.json`,
`reactflux.json`, `calendar.json`, `tubehaus.json`, `open-sunsama.json`.)

### 4. Add DNS CNAME records (Cloudflare dashboard → DNS)

For each app hostname add a **CNAME** pointing at `<tunnel-uuid>.cfargotunnel.com`
(proxied). Hostnames used by this config:

| App | Hostname |
| --- | --- |
| Paperless | `docs.cqjro.ca` |
| Glance | `home.cqjro.ca` |
| Beszel | `status.cqjro.ca` |
| Linkwarden | `link.cqjro.ca` |
| Actual Budget | `budget.cqjro.ca` |
| Miniflux | `feed.cqjro.ca` |
| ReactFlux | `flux.cqjro.ca` |
| Calendar | `cal.cqjro.ca` (local port `8096`; Radicale itself is `127.0.0.1:5232`) |
| TubeHaus | `tube.cqjro.ca` (local port `8092`) |
| Open Sunsama (web) | `tasks.cqjro.ca` (local port `8094`) |
| Open Sunsama (API + MCP) | `tasks-api.cqjro.ca` (local port `8095`) |

The ingress rules in the Nix modules handle the traffic; DNS is the only thing
you manage in the dashboard (no `certificateFile` is used here).

### 5. Create app secrets (off the Nix store)

Each secret is typed at a hidden prompt (`read -rs`, works in zsh and bash) and written with
`install -m 600 -o <user>`, so it never lands in shell history, in `ps`, or in
a world-readable file. `printf` is a shell builtin, so the value is not on any
command line either.

```bash
sudo mkdir -p /var/lib/paperless
printf 'Paperless admin password: '; read -rs P; echo
printf '%s\n' "$P" | sudo install -m 600 -o paperless -g paperless /dev/stdin /var/lib/paperless/admin-password
unset P

sudo mkdir -p /var/lib/beszel
# KEY + optional TOKEN come from Beszel → Add System dialog
printf 'Beszel KEY: '; read -rs K; echo; printf 'Beszel TOKEN (optional): '; read -rs T; echo
printf 'KEY=%s\nTOKEN=%s\n' "$K" "$T" | sudo install -m 600 -o beszel-agent -g beszel-agent /dev/stdin /var/lib/beszel/agent.env
unset K T

sudo mkdir -p /var/lib/miniflux
# Miniflux first-run credentials (the module's adminCredentialsFile)
printf 'Miniflux admin password: '; read -rs P; echo
printf 'ADMIN_USERNAME=admin\nADMIN_PASSWORD=%s\n' "$P" | sudo install -m 600 -o miniflux -g miniflux /dev/stdin /var/lib/miniflux/admin.env
unset P
```

(Linkwarden additionally wants `/var/lib/linkwarden/nextauth-secret` and
`postgres-password`, and Actual Budget stores its data in `/var/lib/actual`.
ReactFlux needs no secrets — it's static files served by nginx; the browser
talks straight to the Miniflux API (CORS is enabled on Miniflux's side).
Open Sunsama's three generated secrets are created in its own section.)

### 6. Rebuild and log in once

```bash
./rebuild.sh                              # picks MENTICIDE, then restart cloudflared-tunnel-* if needed
ssh <server> systemctl restart cloudflared-tunnel-*.service
```

- Paperless → `https://docs.cqjro.ca` (superuser `admin` + the password from step 5).
- Beszel → `https://status.cqjro.ca` (create the admin account on first visit,
  then set the agent KEY from step 5 by editing `/var/lib/beszel/agent.env`).
- Glance → `https://home.cqjro.ca` (no login; styled by Stylix from the base16 palette).
- Miniflux → `https://feed.cqjro.ca` (log in with the `admin.env` credentials
  from step 5, then enable an API token under Settings → API Keys, and set a
  `BASE_URL`-matching "External base URL" if you change hosts).
- ReactFlux → `https://flux.cqjro.ca` (add the server as `https://feed.cqjro.ca`
  and paste the Miniflux API token from above; it stores config in your browser).
- Calendar and contacts → `https://cal.cqjro.ca` (Calino) once the users file
  exists, see [Calendar and contacts](#calendar-and-contacts).
- TubeHaus → first-start setup first (see [TubeHaus](#tubehaus)). `https://tube.cqjro.ca`
  is the **sync endpoint for the apps** and answers 404 in a browser by design;
  the web UI is `http://localhost:8092` through an SSH tunnel or over Tailscale.
- Open Sunsama → create its secrets and the first account **before** the tunnel
  exists (see [Open Sunsama](#open-sunsama)); then `https://tasks.cqjro.ca`.

The feed-sync unit (`miniflux-rss-sync`) needs its own Miniflux API key (Settings
→ API Keys, description e.g. "rss-sync MENTICIDE"), stored where only the
`miniflux` user reads it. Run these one line at a time:

```bash
printf 'Miniflux API key: '; read -rs K; echo
printf '%s' "$K" | sudo install -m 600 -o miniflux -g miniflux /dev/stdin /var/lib/miniflux/api-token
unset K
sudo systemctl restart miniflux-rss-sync
```

### Calendar and contacts

`modules/server/calendar.nix`. A standard CalDAV/CardDAV server plus a web
calendar, chosen to be small, to speak plain CalDAV/CardDAV (every phone, desktop
app, Open Sunsama and an MCP server then work unchanged) and to be a native NixOS
module. Calendars and address books are the same kind of Radicale collection on
the same instance, hostname, logins, git history and backup. Proton Calendar itself
is hosted and end-to-end encrypted; none of these options encrypt calendar or
contact data on the server (the disk is MENTICIDE's), which is the price of
standard CalDAV/CardDAV.

**Why Radicale + Calino** (measured where marked, otherwise an estimate):

| | Radicale 3.9 (chosen) | RustiCal 0.20 | Xandikos 0.4 | Davis 5.6 / Baïkal 0.13 | Nextcloud Calendar | Stalwart 0.16 |
| --- | --- | --- | --- | --- | --- | --- |
| RAM | ~43 MB RSS (measured) | tens of MB (Rust) | tens of MB (Python) | 100+ MB (PHP-FPM + web server) | 500 MB to 1 GB+ (PHP, DB, cron) | 100+ MB (a whole mail server) |
| Storage | plain `.ics` files, git-versioned here | SQLite | git-backed files | SQLite or MySQL | DB + files | its own store |
| Web UI | tiny admin page only (+ Calino, below) | admin and app tokens, no calendar view | none | admin only | full calendar | admin only |
| iOS / Android | native CalDAV account / DAVx5 | same | same | same | same, plus its own apps | same |
| MCP / agents | any CalDAV MCP; rights file isolates an agent account | same | same | same | same | same |
| NixOS module | `services.radicale`, hardened, small | `services.rustical` (pre-1.0) | `services.xandikos` | `services.davis` (Baïkal: package only) | `services.nextcloud` (heavy) | `services.stalwart` |

Radicale wins on footprint, maturity and one feature the others lack for this
setup: a **rights file**, which lets the agent account read the calendar but not
rewrite it (below). Calino is the web calendar: a static React app (month, week,
day, agenda, drag and drop, natural-language quick add, tasks, dark mode, PWA)
served from the same hostname, so it needs no CORS and no extra service. It is a
young one-maintainer project (0.x, pinned to a release commit in the module);
if it ever breaks, drop the `root` and the `/` location from the module and the
CalDAV side is unaffected. Its credentials sit in the browser's storage (obfuscated, not
encrypted).

**One-time setup (human).** MENTICIDE only. One line at a time; passwords are
typed at hidden prompts and never reach a command line or the history. The users
file is htpasswd with bcrypt (`htpasswd -nBi` reads the password from stdin).

```bash
sudo install -m 600 -o radicale -g radicale /dev/null /var/lib/radicale/users
# your login is email-shaped on purpose: Open Sunsama's connect form requires it
printf 'Password for cairo@cal.cqjro.ca: '; read -rs P; echo
printf '%s' "$P" | nix shell nixpkgs#apacheHttpd -c htpasswd -niBC 12 cairo@cal.cqjro.ca | sudo tee -a /var/lib/radicale/users >/dev/null
printf 'Password for the agent account: '; read -rs P; echo
printf '%s' "$P" | nix shell nixpkgs#apacheHttpd -c htpasswd -niBC 12 agent | sudo tee -a /var/lib/radicale/users >/dev/null
unset P
sudo systemctl restart radicale
```

Use long random passwords (a password manager's "generate"); there is no
lockout, see below. Then the tunnel: README "Cloudflare Tunnels" steps 1-4 with
the name `calendar` and the hostname `cal.cqjro.ca` (put the UUID in both places
in `modules/server/calendar.nix`, commit, switch). Until `calendar.json` exists
the tunnel unit is skipped (not failed) and `https://cal.cqjro.ca/` is simply
unreachable; it does not start by itself when the file appears, so after
installing it run `sudo systemctl restart cloudflared-tunnel-<uuid>` (or switch). Check: `curl -sI https://cal.cqjro.ca/.well-known/caldav` shows
`301` with `Location: /radicale/`, and `curl -s -o /dev/null -w '%{http_code}\n'
https://cal.cqjro.ca/radicale/` shows `401`.

**Clients.** Server `cal.cqjro.ca` (the DAV root is `https://cal.cqjro.ca/radicale/`;
`/.well-known/caldav` and `/.well-known/carddav` both redirect there), login
`cairo@cal.cqjro.ca`. **iOS needs HTTPS**, so none of the phone steps work before
the tunnel is up. Calendars and contacts use the same server, login and password.
Contacts: your address book is called **Contacts** (collection id `contacts`),
created empty on your first login.

- **iOS / iPadOS**:
  - Calendar: Settings → Calendar → Accounts → Add Account → Other → Add CalDAV
    Account → server `cal.cqjro.ca`, your login and password, Next.
  - Contacts: Settings → Contacts → Accounts → Add Account → Other → Add CardDAV
    Account → the same three values. Contacts you save to this account sync to the
    server (set it as the default account under Settings → Contacts → Default
    Account).
  - Third-party apps that speak CalDAV/CardDAV take the same values (not tested
    here). Calino also installs as a PWA (Share → Add to Home Screen), without
    notifications on iOS.
- **Android**: install DAVx5 → add account → "Login with URL and user name" →
  `https://cal.cqjro.ca/radicale/`, your login and password. One DAVx5 account
  carries both: tick the calendars and the address book it finds (contacts need
  DAVx5's contacts permission). Calino's own app is an APK on its GitHub releases
  page (sideloaded, not on Play).
- **Linux**:
  - Thunderbird: Calendar → New Calendar → On the Network → CalDAV →
    `https://cal.cqjro.ca/radicale/<login>/<calendar>/`; Contacts (address book
    tab) → New Address Book → Add CardDAV Address Book → server
    `https://cal.cqjro.ca/radicale/`, your login.
  - GNOME: Evolution → File → New → Address Book (type CardDAV) with the same URL
    and login; GNOME Contacts then shows that book (and Evolution/GNOME Calendar
    the calendars).
  - KDE: Kontact / KAddressBook → Akonadi "DAV groupware" resource → generic DAV
    server `https://cal.cqjro.ca/radicale/`, which provides calendars and contacts.
  - None of the Linux clients were tested here.
- **Web**: `https://cal.cqjro.ca` (Calino): Settings → add a CalDAV account with
  server `https://cal.cqjro.ca/radicale/` and your login. Calino also reads and
  edits CardDAV address books on that account (a contacts view appears once it
  finds one; per its README and changelog, not tested here). Collection management (create/import/export a calendar or address
  book) is also on `https://cal.cqjro.ca/radicale/` (Radicale's own page).

Create the first calendar from any client (iOS: Calendars → Add Calendar) or the
Radicale page; a CalDAV client lists only calendars in its own account home.

**Contacts.**
- **Where they live.** Address books are
  `/var/lib/radicale/collections/collection-root/<login>/contacts/`, one vCard file
  per contact (the client names the files) next to your calendars, so the git
  history (every change is a commit; undo with `git revert`) and the `tar` backup
  below already cover them. The `contacts` book is created automatically when a
  login first connects; if yours connected before this change was switched in,
  create it once (hidden password prompt, no secret on the line):
  `curl -u 'cairo@cal.cqjro.ca' -X MKCOL -H 'Content-Type: application/xml' --data '<mkcol xmlns="DAV:" xmlns:C="urn:ietf:params:xml:ns:carddav"><set><prop><resourcetype><collection/><C:addressbook/></resourcetype><displayname>Contacts</displayname></prop></set></mkcol>' https://cal.cqjro.ca/radicale/cairo@cal.cqjro.ca/contacts/`.
- **Who can see them.** Only you. The `agent` account has **no access** to address
  books (verified: 403 on read, write and listing), and the `caldav` MCP server
  does not do contacts (not now, on purpose: contacts are more sensitive than the
  calendar). Radicale cannot tell an address book from a calendar by path, so the
  rules treat ids starting with `contacts` as address books: keep that prefix if you
  create another one (`contacts-work`). An address book a client creates with a
  random id (DAVx5 "create address book") is not covered by the agent exclusion.
  `calendar.agentMayReadContacts = true;` (in `modules/hosts/host.nix`) lets `agent`
  read, never write, the `contacts*` books.
- **Importing your existing contacts.** Export a `.vcf` from your current provider
  (any provider can; one file with all contacts is fine), then either:
  - open it in a desktop client that has this account (Thunderbird: Tools → Import
    → Address Books → vCard, into the CardDAV book; Evolution and GNOME Contacts
    have an import too) and let it sync; or
  - upload it in one request, as the human (curl asks for the password, so it
    never reaches a command line):
    `curl -u 'cairo@cal.cqjro.ca' -X PUT -H 'Content-Type: text/vcard' --data-binary @contacts.vcf https://cal.cqjro.ca/radicale/cairo@cal.cqjro.ca/contacts-import/`.
    A new id such as `contacts-import` creates a **new address book** (tested: a
    3-contact `.vcf` became 3 cards); PUT to the existing `contacts/` **replaces
    its entire contents** (also tested), so only do that into an empty book. The
    replace is allowed for you (`O`) and refused for everyone else.
  - `vdirsyncer` or another sync tool works too (CardDAV storage, same URL and login).
  Then check the count in a client, and keep the exported file somewhere safe until
  you have.
- **Web UI.** Calino already lists and edits contacts, so there is no second web
  app. I looked at **Natel** (MIT, 44 stars, last pushed 2026-12-15), a separate
  contacts editor that runs as its own container or Node server, keeps your
  CardDAV password in memory for the session and needs another port, proxy rule
  and update stream. Declined: Calino covers browsing and editing, and Natel would
  be a second web service holding your login for little gain. The heavier suites
  (DAVe, InfCloud-era clients) are older or multi-service.

**Agents (MCP).** The `caldav` MCP server (`modules/home-manager/ai-tools/mcp-servers.nix`,
THEOCIDE) is `modules/scripts/caldav-mcp.py`: one file on nixpkgs' `mcp`, `caldav`
and `icalendar` libraries, speaking stdio, with tools `list_calendars`,
`list_events`, `get_event`, `create_event`, `update_event` (plus `delete_event`
only if you ask, below). I wrote it instead of using a third-party server because
every candidate (ni-c/caldav-mcp, Stefan-Schmidbauer/caldav-mcp, spy4x/caldav-mcp and
others) is a 0-6 star one-person repo that would hold the calendar password; this
one is auditable in a screen. It logs in as `agent`, which the rights file
(`rights` in the module) confines: it owns its own calendars, can **read** your
calendars (never your contacts), and **may also create and change events in them**
(`calendar.agentMayWriteHuman = true;` in `modules/hosts/host.nix`, which you
turned on). It can never delete or overwrite a whole calendar or address book,
and never touches `contacts*`; tested against a live Radicale. One side effect of
write access (Radicale checks `w` on the new collection's own path): over plain
CalDAV the `agent` login can also add a stray extra calendar to your account.
The MCP has no tool for that, you can delete it, and git history shows it. Writes it makes are git
commits in `/var/lib/radicale/collections`. The MCP tool `delete_event` does not
exist unless you add `ALLOW_DELETE=1` to its settings file, but note that the
server rights alone (`w`) would let anything holding the `agent` password delete
single events over plain CalDAV; git history is the safety net.
To turn the write access off again (either works, pick by how fast you need it):
set `calendar.agentMayWriteHuman = false;` in `modules/hosts/host.nix` and switch
MENTICIDE (the server then refuses the agent's writes, 403), or, with no rebuild,
add `READ_ONLY=1` to the settings file (the MCP drops every write tool; the
server itself is unchanged). Changing the `agent` password in
`/var/lib/radicale/users` revokes it at once. In Claude Code the
three read tools are allow-listed and `create_event`/`update_event` prompt.

Create the agent's settings file on THEOCIDE (the path is `Read`-denied to agents; the
password never touches a command line):

```bash
mkdir -p ~/.config/caldav-mcp && chmod 700 ~/.config/caldav-mcp
printf 'Agent account password: '; read -rs P; echo
printf 'URL=https://cal.cqjro.ca/radicale/\nUSERNAME=agent\nPASSWORD=%s\nEXTRA_HOMES=https://cal.cqjro.ca/radicale/cairo@cal.cqjro.ca/\n' "$P" | install -m 600 /dev/stdin ~/.config/caldav-mcp/credentials
unset P
cd ~/.nixos && nix run .#caldav-mcp -- --check
```

(`--check` prints how many calendars the login sees; or start a Claude Code
session and ask it to `list_calendars`.) The `agent` login needs one calendar of
its own before it can create events: log in to `https://cal.cqjro.ca/radicale/`
as `agent` and create it (name it `Agent`).
To see what the agent wrote in your own apps, add a second CalDAV account `agent`
there (events it writes into your calendars already show in yours). To undo a bad write:
`sudo -u radicale git -C /var/lib/radicale/collections log` then `git revert`.

**Open Sunsama** (checked against its source, `apps/api/src/routes/calendar-caldav.ts`
and `services/calendar-providers/icloud.ts`): its "iCloud" connector is a generic
`tsdav` CalDAV client with Basic auth that accepts a custom `caldavUrl` and has no
private-address guard, so on MENTICIDE connect it to
`http://127.0.0.1:8096/radicale/` (or `https://cal.cqjro.ca/radicale/` from
elsewhere). Things that will bite: the form validates the username as an **email**
(hence `cairo@cal.cqjro.ca`), it says "Apple ID/app-specific password" in its
errors, the account needs at least one calendar before connecting, and Radicale has
no app passwords, so Open Sunsama would hold your own login (it then sees and
can edit all your calendars). A separate Radicale user for it would be isolated,
but a CalDAV client only lists calendars in its own account, so it would see
none of yours. Pick one; the module changes nothing for Open Sunsama either way.

**Exposure and limits.** Everything needs a login (`auth.type = htpasswd`, bcrypt).
Radicale pads every failed login to 0.5-3 s and allows two concurrent password
checks per user, nginx allows 30 requests/s per client address (taken from
Cloudflare's `CF-Connecting-IP`), and Cloudflare sits in front. There is no
account lockout or IP ban (Radicale has none, and `fail2ban` would only see
`127.0.0.1` behind cloudflared), so the defence is a long random password, and an
attacker hammering `cairo@cal.cqjro.ca` can make *your* logins slow (a nuisance, not an entry).
Optional: a Cloudflare WAF rate-limiting rule for `cal.cqjro.ca/radicale/*`.
**Cloudflare Access must not front this hostname**: iOS, DAVx5 and Thunderbird
cannot complete its login, so sync would silently stop. If Cloudflare's Bot Fight
Mode challenges the clients' requests, turn it off for this hostname.
`radicale` runs with `MemoryMax=256M`, `CPUWeight=50`; nginx (shared with
ReactFlux) `MemoryMax=192M`.

**Backup.** The state is `/var/lib/radicale/collections` (calendars, contacts and
its git history) and `/var/lib/radicale/users`; nothing else. The git history
undoes mistakes, **not** a lost disk. There is no scheduled backup in this repo
(see `docs/rollback.md` for generations, which do not cover data); copy it
off the machine now and then:

```bash
sudo tar -C /var/lib/radicale -czf ~/calendar-$(date +%F).tgz collections users
```

then `scp` it away and delete the local copy. Restore: stop `radicale`, unpack
over `/var/lib/radicale`, `sudo chown -R radicale:radicale /var/lib/radicale`,
start it.

**Bumping Calino.** Change `calinoRev` and both hashes in the module (build once
with `lib.fakeHash` and copy what Nix reports); `nix build .#calino` checks it.

### TubeHaus

`modules/server/tubehaus.nix`, [upstream](https://github.com/biolend83/tubehaus)
(AGPL-3.0, one maintainer, beta). Podman runs three containers in one network
namespace; only `127.0.0.1:8092` is published, and cloudflared maps
`tube.cqjro.ca` to it, **for the apps' library-sync endpoints only** (see
[Video and the tunnel](#video-and-the-tunnel)). Library, accounts and settings are in
`/var/lib/tubehaus/data` (**back this up**, or use Settings → My data → Export);
the WARP registration is in `/var/lib/tubehaus/warp` (disposable).

**Before the switch** (the first start pulls ~2 GB and blocks the switch while it
does):

- Create `/var/lib/cloudflared/tubehaus.json` first (the tunnel steps above). If it
  is missing, only the TubeHaus tunnel unit fails; the other tunnels are unaffected,
  and `sudo systemctl restart cloudflared-tunnel-17734bc8-6f77-4b81-813f-3d3b94233170`
  starts it once the file exists.
- Check headroom: `df -h /` should show at least 5-10 GB free (this disk has filled
  before; the images live under `/var/lib/containers`).
- Optionally pre-pull the images so the switch does not wait on the registry:
  `sudo podman pull ghcr.io/biolend83/tubehaus:2.10.0 ghcr.io/biolend83/tubehaus-web:2.10.0 docker.io/brainicism/bgutil-ytdlp-pot-provider:latest`
- Run `./rebuild.sh dry MENTICIDE` first, then `./rebuild.sh switch MENTICIDE` from
  the console or inside `tmux`, not over a bare SSH session: a slow or unreachable
  registry makes the switch wait up to 20 minutes per container unit
  (`TimeoutStartSec`), and a dropped session mid-switch leaves activation half done.
  Do not use `test` for this: it does not undo pulled images or the data. Roll back
  with `sudo nixos-rebuild --rollback switch` or the previous boot generation; sshd,
  Tailscale and the network config are untouched, so recovery stays available.

**First start** (do this *before* the DNS record exists, so nobody else can reach
the address meanwhile):

1. After the switch the first start pulls ~2 GB of images; watch
   `sudo journalctl -fu podman-tubehaus`. Check `sudo podman ps` shows
   `tubehaus` as `healthy`, then run the upstream self-check:
   `sudo podman exec tubehaus python3 /app/server/tubehaus_server.py --doctor`
   (every line `[ok]`; the live-stream/whisper lines are optional).
2. Open it through an SSH tunnel: `ssh -L 8092:127.0.0.1:8092 <MENTICIDE>`, then
   `http://localhost:8092`. A new server asks for a 6-digit **setup code**, printed
   once in the log (`sudo podman logs tubehaus 2>&1 | grep -A1 'setup code'`),
   then how it will be used: pick **Just me** and make your account (the module's
   `syncAccount` is `cqjro`; change it there if you pick another name).
3. Create the sync password file (same password as that account; typed at a hidden
   prompt, never on a command line):
   ```bash
   printf 'TubeHaus password: '; read -rs P; echo
   printf '%s' "$P" | sudo install -m 600 -o tubehaus-sync -g tubehaus-sync /dev/stdin /var/lib/tubehaus-sync/password
   unset P
   ```
4. Import your subscriptions (Settings → My data → Import from file; Google
   Takeout `subscriptions.csv`, an OPML or a NewPipe/FreeTube export all work).
   TubeHaus keeps its own subscription list from then on: it does **not** follow
   later changes on youtube.com.
5. Test the sync once, then let the timer run it:
   `sudo systemctl start tubehaus-playlist-sync && journalctl -u tubehaus-playlist-sync -n 30`.
   A "Subscriptions Queue" playlist appears under Library → Playlists.

**Do not set any server-setting variable in the module** (`TUBEHAUS_AUTH`,
`HT_NAME`, `HT_ACCOUNTS`, `HT_MAX_ACCOUNTS`, `HT_GUESTS`, `HT_PUBLIC_MODE`,
`HT_SAVED_MAX_GB`, `HT_SUB_LANG`, `HT_OIDC_*`, …): one of them makes the server
skip the setup code, and a fixed `TUBEHAUS_AUTH=accounts` lets the first stranger
to open the address make the owner account. Change settings in the web UI instead
(Settings → Server settings).

**Playlist sync.** `tubehaus-playlist-sync` runs `modules/scripts/tubehaus_sync.py`
with the job list in the module (`syncJobs`). A job is one playlist plus the rule
that fills it (`source = "subscriptions"`, `lookback_hours`, `exclude_shorts`,
`exclude_live`, `min_length`/`max_length`, `group` = a TubeHaus subscription
group, `channels`, `max_items`, `newest_first`; header of the script lists them
all). Add another attrset to `syncJobs` for another playlist (for example
`{ name = "tech"; playlist = "Tech"; group = "Tech"; lookback_hours = 72; }`), or
register a new `source` function in the script for a different kind of rule.
It signs in over HTTP Basic as the owner account on the loopback port only
(`IPAddressAllow = localhost`), reads the same feed as the Subscriptions page,
and never touches youtube.com or the YouTube Data API.

**Limits and considerations** (from the upstream README):

- **Playlists live only in TubeHaus.** They cannot be played from the YouTube app
  or Android Auto; the existing `youtube-playlist-sync` still fills the real one.
- **Age-restricted, members-only and paid videos do not play** (no Google account).
- **Library is per account on the server**; with "Just me" there is exactly one.
  Anyone who can open the address and has no account can only reach the sign-in page.
- **Sign-in rate limits are shared.** Caddy replaces `X-Forwarded-For`, so the server
  sees one private address for every visitor and its 10-attempts-per-10-minutes
  sign-in limit applies to everyone together: a stranger spamming wrong passwords
  can lock sign-in for ten minutes (open sessions keep working; the sync retries
  at the next tick).
- **YouTube breaks third-party clients every few months.** When videos stop playing:
  read the [release notes](https://github.com/biolend83/tubehaus/releases), bump
  `version` in the module (server and web images must match), rebuild, switch.
- **WARP rotates the exit address when YouTube flags it** (look for `[warp] rotated`
  in the logs); if it never connects, the container may also need
  `--device=/dev/net/tun` (add it to `extraOptions`).

### Video and the tunnel

TubeHaus can stream video through itself, and the self-hosted **web app always
does**: the browser asks the server, which fetches from YouTube (through WARP)
and relays every byte (`/companion/videoplayback`, `/api/p/hls`, `/api/p/dash`,
`/latest_version`). The upstream README says so ("video is streamed through your
server. Watch your provider's traffic limits"). The **apps** are different, with
one catch:

- The apps talk to YouTube themselves. Connected to a server, they sync only the
  library (subscriptions, history, positions, playlists, a few KB of JSON).
- **But "Play videos through the server" is ON by default** in the apps
  (`serverPlayback = true`, `Library.kt` on upstream's `linux-app`/`android-app`
  branches; the Linux app's README still says "videos never go through a TubeHaus
  server", which that code contradicts). With it on, an app routes its video via
  the server. Turn it **off** in each app: Settings → TubeHaus server → *Play
  videos through the server*.

**Cloudflare's terms.** The Service-Specific Terms let Cloudflare "disable or
limit your access to or use of the CDN … if you use or are suspected of using the
CDN without such Paid Services to serve video or a disproportionate percentage of
pictures, audio files, or other large files"; outside Enterprise the paid
services (Stream, R2, Images) are the route for video. Cloudflare's 2023 blog says
video is fine on the CDN when a Cloudflare service hosts it. The text names the
**CDN**, not Tunnel, and Cloudflare's own staff and the community disagree on
whether personal Tunnel streaming is covered (some users reported warnings after
heavy Tunnel streaming), so assume it could be enforced. Library sync is not
video and is not at risk. Streaming video through this tunnel would be.

So the module enforces it instead of trusting a setting: cloudflared forwards only
the exact paths the apps call to sync (`syncPath` in `modules/server/tubehaus.nix`:
`/api/p/health`, `/api/p/auth/me`, and `/api/p/yt/` `export|import|list|sub|pos|
watched|mstate|hist/del|block|rec|rec/{merge,reset,sig}|pl/{new,del,move,rename}`);
every other path, including the web app, `/api/v1/*`, `/companion/*`, `/api/p/hls`,
`/api/p/dash`, `/api/p/live`, `/api/p/yt/dl` and `/api/p/yt/saved/file`, gets the
tunnel's 404. An app left on "Play videos through the server" then fails to play
(upstream does not retry the device's own engine on that error, as far as I could
tell) instead of silently streaming through Cloudflare: switch the toggle off.
Consequences:

- `https://tube.cqjro.ca` in a browser shows a 404. The web UI is
  `http://localhost:8092` through `ssh -L 8092:127.0.0.1:8092 <MENTICIDE>`, or over
  Tailscale (the module publishes only loopback; `tailscale serve` is run by the
  human). Watching in the web app is therefore a Tailscale thing, never the tunnel.
- The app's "Sign in with the browser" needs the `/activate` page and does not work
  through the tunnel; enter the account name and password in the app instead.
- Send to TV and the server's downloads (`/yt/cast/*`, `/yt/dl`) do not work through
  the tunnel either.
- If a new app version needs another sync endpoint, sync reports an error: add the
  path to `syncPath`.

**Check that the block works** (from any machine, after the DNS record exists;
the first four must be `404`, the last two prove the sync path still reaches the
server):

```bash
for p in / /api/v1/videos/dQw4w9WgXcQ /companion/videoplayback /api/p/yt/dl /api/p/health /api/p/yt/export; do
  printf '%-34s' "$p"; curl -s -o /dev/null -w '%{http_code}\n' "https://tube.cqjro.ca$p"
done
```

Expected: `404` for the first four, `200` for `/api/p/health` and `401` (or `403`) for
`/api/p/yt/export` (it reached the server, which wants a login). A `200` on any
of the first four means the `path` rule is not active: do not use the apps until
it is fixed.

**Changing or removing it.** The whole mechanism is the `path = syncPath;` line in
the tunnel's `ingress` and the `syncPath` regex at the top of
`modules/server/tubehaus.nix`. Add an endpoint by extending the regex (Go/RE2
syntax: anchored, no lookahead). Deleting the `path` line sends every request,
including video, through Cloudflare again, which is exactly what this is there
to avoid. To use the web app away from home without the tunnel, use Tailscale.

### Desktop app (non-server hosts)

`modules/home-manager/apps/tubehaus-app.nix` (`tubehaus-app` on THEOCIDE, REGICIDE
and CHRONOCIDE) installs upstream's Linux app: the release `.deb`, pinned by hash,
run in an FHS environment with libmpv. It is a bundled-JVM Compose app (memory
use not measured; on the 4 GB CHRONOCIDE close it when not watching). Bump `version`
(the `app-v*` release, which is numbered separately from the server's `v*`) and the
hash together. After the first switch, in the app: Settings → TubeHaus server →
address `https://tube.cqjro.ca`, the account name and password, **Connect**; then
turn **off** *Play videos through the server*. The app then keeps its subscriptions,
history, positions and playlists in step with the server (and so with the
"Subscriptions Queue" playlist the timer fills).

The app runs under XWayland on Hyprland. The wrapper sets
`_JAVA_AWT_WM_NONREPARENTING=1`; without it the window draws at its first size in
a corner of the tiled window with black bars (resizing does not help). XWayland
renders at 1x and Hyprland stretches it, so on a fractionally scaled monitor
(THEOCIDE's 1.5x BenQ) the app is slightly blurry while the 1.0x OLED is sharp.
That is a limit of the app (Compose/Skiko on AWT has no native Wayland backend),
and the global `xwayland.force_zero_scaling` is not worth setting for it, since it
would make every other XWayland app tiny.

### Open Sunsama

`modules/server/open-sunsama.nix`, packages in `modules/server/_open-sunsama/`,
[upstream](https://github.com/kaijiabo/open-sunsama) (renamed from
`ShadowWalker2014/open-sunsama`; pinned to tag `v1.2.10`). A daily planner and
time-blocking task manager: tasks by day, subtasks, time blocks, "ideas" boards,
a focus timer, calendar sync, a REST API and an MCP server. **License:** a custom
*non-commercial* one (personal use is allowed; do not use it commercially).

**What runs.** Upstream publishes no image, so everything is built in Nix
(`package.nix`; a MENTICIDE closure is built on THEOCIDE, never on MENTICIDE):

| Piece | What | Where |
| --- | --- | --- |
| `open-sunsama-api` (systemd) | the Hono/Node 24 API, WebSocket, PG Boss job queue, MCP endpoint; dedicated user `open-sunsama` | `127.0.0.1:8095` |
| nginx virtual host | the web app (Vite build) as static files, SPA fallback | `127.0.0.1:8094` |
| database `opensunsama` | in MENTICIDE's existing PostgreSQL 18 (own role, owner of the database, SCRAM password over loopback) | `127.0.0.1:5432` |
| `open-sunsama-db-password` (oneshot) | sets that role's password from a credential file, before the API starts | |
| Cloudflare tunnel | `tasks.cqjro.ca` → web, `tasks-api.cqjro.ca` → API (MCP, OAuth, WebSocket) | placeholder UUID, see below |

Redis is **not** deployed: upstream's compose file starts one only for WebSocket
fan-out between several API replicas, and with `REDIS_URL` unset the API
broadcasts events directly, which is right for one process. The shared
PostgreSQL is reused instead of a second Postgres container (a dedicated
database and role, nothing shared with linkwarden/miniflux/paperless).

**Two small, opt-in patches** change upstream (each does nothing unless its
environment variable is set; the module sets both): `SINGLE_USER=true` closes
`POST /auth/register` once one account exists (upstream has no way to close
sign-up, and every account can make the server send CalDAV requests to a URL it
chooses, so an open sign-up on a public hostname would be an SSRF door into
MENTICIDE's loopback services); `LISTEN_HOST=127.0.0.1` binds the API to loopback
(upstream listens on every interface). Separately, the database password goes in
`PGPASSWORD`, not in `DATABASE_URL`, because PG Boss logs the first 50 characters
of the URL.

**Footprint on MENTICIDE** (measured on THEOCIDE with the same build, a fresh
PostgreSQL 18 and no load; the units cap it): the API is ~310 MB resident
(333 MB peak) and 0.07 % of one core idle; PostgreSQL adds 9 connections (tens of
MB, it shares the existing instance); nginx is negligible. `MemoryHigh=576M`,
`MemoryMax=768M`, `CPUWeight=50`. Disk: API closure 329 MiB (it includes Node 24),
web 28 MiB, an empty database ~44 MB. The one-time dependency download (bun's
package cache for upstream's whole workspace, including its mobile apps) is a
940 MB fixed-output derivation that exists on the build machine only; it is not
part of the MENTICIDE closure.

**First-time setup** (order matters: the first account to register owns the
instance, so do it before the public hostnames exist). Run these one at a time:

1. Merge, then `./rebuild.sh switch MENTICIDE` (the API and the password unit are
   skipped, not failed, until the files in step 2 exist; the tunnel unit is
   skipped until step 5).
2. Create the three secrets. They are generated and piped straight into the
   file, so the values appear on no command line, in no history and nowhere on
   screen. MENTICIDE has no `openssl`, so they come from `/dev/urandom`; the directory
   is the service user's home, which the switch in step 1 creates:

   ```bash
   (head -c 48 /dev/urandom | base64 -w0; echo) | sudo install -m 600 -o root -g root /dev/stdin /var/lib/open-sunsama/jwt-secret
   (head -c 32 /dev/urandom | od -An -vtx1 | tr -d " \n"; echo) | sudo install -m 600 -o root -g root /dev/stdin /var/lib/open-sunsama/calendar-key
   (head -c 24 /dev/urandom | od -An -vtx1 | tr -d " \n"; echo) | sudo install -m 600 -o root -g root /dev/stdin /var/lib/open-sunsama/db-password
   sudo systemctl restart open-sunsama-db-password open-sunsama-api
   ```

   Back up `calendar-key` with the database: stored calendar credentials cannot
   be decrypted without it. Replacing `jwt-secret` logs everyone out.
3. Check it is up: `systemctl status open-sunsama-api`,
   `curl -s http://127.0.0.1:8095/health`.
4. Register the account on MENTICIDE itself (loopback, so it never crosses the
   tunnel). The password is typed at a hidden prompt and goes to `curl` on stdin:

   ```bash
   printf 'Open Sunsama email: '; read -r E; printf 'Password: '; read -rs P; echo
   printf '{"email":"%s","password":"%s","name":"cqjro"}' "$E" "$P" | curl -sS -X POST http://127.0.0.1:8095/auth/register -H 'content-type: application/json' --data-binary @-
   unset E P
   ```

   A second attempt answers `403 Registration is closed on this server`. There is
   no email service, so there is no password-reset mail: change the password in
   Settings while logged in, and keep it in your password manager.
5. Create the tunnel and DNS (README steps 1-4 above): `cloudflared tunnel create
   open-sunsama` (no `sudo`), put its UUID in `tunnelId` in
   `modules/server/open-sunsama.nix`, install the credentials as
   `/var/lib/cloudflared/open-sunsama.json`, add **two** proxied CNAMEs
   (`tasks` and `tasks-api`) to `<uuid>.cfargotunnel.com`, rebuild and switch.
6. Open `https://tasks.cqjro.ca` and log in.

**Public exposure.** The API host answers anonymous callers only at the login,
refresh, OAuth-discovery and OAuth-token routes (and returns `401` with a
`WWW-Authenticate` header at `/mcp`); everything else needs a JWT, an API key
or an OAuth token. Sign-up is closed (above). There is no rate limit on
`/auth/login`, so use a long password. `/oauth/register` (RFC 7591 dynamic client
registration) is open by design, as MCP clients need it; it only creates client
rows. Cloudflare Access in front of the **web** host is possible; do not put it
in front of the API host, or agents and MCP clients cannot reach `/mcp`.

#### MCP for agents

Verified against the built server (not the docs): the API serves a **stateless
Streamable HTTP** MCP endpoint at `POST https://tasks-api.cqjro.ca/mcp`, with
**47 tools** at v1.2.10 (the "24/47/51" figures online are other versions):

| Area | Tools |
| --- | --- |
| tasks (9) | `list_tasks` `get_task` `create_task` `update_task` `complete_task` `uncomplete_task` `delete_task` `schedule_task` `reorder_tasks` |
| subtasks (5) | `list_subtasks` `create_subtask` `toggle_subtask` `update_subtask` `delete_subtask` |
| time blocks (7) | `list_time_blocks` `get_time_block` `create_time_block` `update_time_block` `delete_time_block` `link_task_to_time_block` `get_schedule_for_day` |
| calendar (1) | `list_calendar_events` (**read-only**) |
| ideas (22) | boards, columns, ideas and idea subtasks: list/create/update/delete/reorder, plus `get_idea`, `bulk_ideas`, `promote_idea` (idea → task) |
| user (2) | `get_user_profile` `update_user_profile` |

*Authentication.* Both routes work self-hosted: an **API key** (`X-API-Key:
os_…` or `Authorization: Bearer os_…`, created in Settings → API Keys with the
scopes you choose) and **OAuth 2.1 with PKCE** (the discovery documents at
`/.well-known/oauth-protected-resource/mcp` and `/.well-known/oauth-authorization-server`
name `https://tasks-api.cqjro.ca` as issuer, dynamic client registration is on,
and the consent screen is the web app's `/oauth-consent`). OAuth is what a
claude.ai or ChatGPT *connector* uses: add `https://tasks-api.cqjro.ca/mcp` as a
custom connector and sign in. Every tool call runs through the normal REST routes
with the caller's own credential, so scopes apply (a key without `tasks:write`
cannot call `create_task`). The API key route is enough for everything below.

*Claude Code on THEOCIDE* (registered in `modules/home-manager/ai-tools/mcp-servers.nix`):
the stdio server (`open-sunsama-mcp`, built from upstream's `mcp/` package) is
started by a wrapper that reads the key from `~/.config/open-sunsama/api-key`
and points it at `https://tasks-api.cqjro.ca`. The key is never in the store or
the config, and agents cannot read that directory (`Read(~/.config/open-sunsama/**)`
is denied in the managed policy). Create the key once, after logging in:
Settings → API Keys → New key, scopes `tasks:*`, `time-blocks:*`, `ideas:*`,
`calendar:read`, `user:read` (leave `user:write`, `integrations:*` off unless you
want agents to edit the profile; `user:write` is also the scope that lets a key
create calendar events), then:

```bash
mkdir -p ~/.config/open-sunsama && chmod 700 ~/.config/open-sunsama
printf 'Open Sunsama API key: '; read -rs K; echo
printf '%s' "$K" | install -m 600 /dev/stdin ~/.config/open-sunsama/api-key
unset K
```

Restart Claude Code (the server shows as `open-sunsama`). Any other MCP client
that can send headers uses the HTTP endpoint instead, with `X-API-Key` read from
that client's own secret store.

#### Calendar sync

Read from `apps/api/src/services/calendar-providers/` and exercised end to end
against a real Radicale 3.9.3 on loopback (2026-12-25): **generic CalDAV works
with no patch**, two-way.

- Google and Outlook need OAuth client IDs you create yourself
  (`GOOGLE_CLIENT_ID/SECRET`, `MICROSOFT_CLIENT_ID/SECRET` in the API
  environment; not configured here). The **iCloud** provider is plain CalDAV with
  Basic auth, and its connect form has an optional **CalDAV URL** (the API field
  `caldavUrl`, stored per account), so it talks to any CalDAV server (Radicale,
  Baikal, Nextcloud, Fastmail…). The calendar settings' *iCloud* dialog: email,
  password, and the server URL (for this repo's calendar,
  `http://127.0.0.1:8096/radicale/`: the API runs on the host, so loopback works;
  `/radicale/` is needed because the root of that port is the web calendar).
- The account shows as provider "icloud", and the **username must be an email
  address** (the form validates `email`): give the CalDAV server a user such as
  `you@cqjro.ca`.
- *Pull:* every connected calendar is re-read about every 15 minutes (a job runs
  every 5 minutes and syncs accounts older than 15), or on demand
  (`POST /calendar/accounts/:id/sync`, the "sync" button). Events made in another
  CalDAV client appeared after a sync.
- *Push:* events you create, edit or delete **in Open Sunsama's calendar view**
  are written to the server first (a new `.ics`, `SEQUENCE` bumped on edit,
  recurrence rules preserved, delete removes it).
- What does **not** sync: time blocks and tasks stay inside Open Sunsama (they
  are not written to the CalDAV calendar), and the MCP calendar tool is
  read-only (`list_calendar_events`; no create, update or sync tool). An agent
  can plan time blocks around the calendar's events, not edit the calendar.
- The calendar on `127.0.0.1:8096` ([Calendar and contacts](#calendar-and-contacts))
  needs nothing in this module. Nothing here touches the calendar server's own
  configuration.

#### PWA on phones

<!-- TODO-remove: stop-gap for the missing native iOS app (registry row 18,
     docs/agents/upstream-registry.md). When upstream ships an iOS app that can
     use a self-hosted server, rewrite this subsection and delete the row. -->

Upstream's phone apps are not usable here (the Expo app is an early TestFlight
and APK build that only talks to opensunsama.com), so phones use the web app
installed as a PWA. It is the same app as in the browser, served by this module.

- **iPhone / iPad:** open `https://tasks.cqjro.ca` in Safari, log in, then Share
  → **Add to Home Screen** → Add. It must be installed from that hostname: the
  manifest, the service worker and the session are per origin, so a copy made
  from any other address (or a Tailscale/LAN URL, which is not HTTPS) is a
  different app. The home-screen app keeps **its own storage**, separate from
  Safari's, so log in again once inside it (the session is a token in
  `localStorage`); signing out of Safari does not sign it out, and vice versa.
- **Android:** open `https://tasks.cqjro.ca` in Chrome, then ⋮ → **Install app**
  (Chrome offers it because the manifest and icons qualify; the app also shows its
  own install hint).

*Checked against the source and the generated nginx config* (the real nginx 1.30
binary run on loopback with the vhost NixOS generates, serving the built web app):

| What | Result |
| --- | --- |
| `/site.webmanifest` | `200`, `Content-Type: application/manifest+json` (nginx's mime table here comes from `mailcap` and maps `.webmanifest`), `id` and `start_url` `/app`, `scope` `/`, `display: standalone` |
| `/app` and `/app/...` | `200` `text/html`: not files, so the SPA fallback serves `index.html`, and the app redirects to `/login` when there is no token |
| `/sw.js` | `200`, `Cache-Control: no-cache`, from the root, so its scope `/` is allowed (the app registers it with scope `/`) |
| icons | `/android-chrome-192x192.png`, `/android-chrome-512x512.png` and `/apple-touch-icon.png` all `200` `image/png` |
| API address and CORS | the built bundle has `https://tasks-api.cqjro.ca` baked in; an installed PWA runs at the origin `https://tasks.cqjro.ca`, the same as the browser tab, which `CORS_ORIGIN` already lists (preflight checked) |

One fix came out of this: store files carry a 1970 modification time, so without a
`Cache-Control` header a browser may keep a heuristic copy of the manifest or an
icon for years. Everything that is not a hashed asset is now `no-cache`
(revalidated, a cheap `304`).

**Limits, stated plainly.** There is **no offline support**: upstream's
`sw.js` only handles push and notification clicks (no `fetch` handler, no cache),
so the app shell comes from the network on every launch and a cold start without a
connection will most likely fail (the app keeps a query cache in `localStorage`,
which helps only once it has loaded). **Push notifications are not set up and not
verified:** the service worker is registered only when push is switched on in
Settings, the API stays silent about push until `VAPID_PUBLIC_KEY` and
`VAPID_PRIVATE_KEY` are set (this module sets none; they would be secrets under
`/var/lib/open-sunsama`), and iOS delivers web push only to a home-screen install
on iOS 16.4 or later. No app code is patched for either.

#### Operating notes

- Logs: `journalctl -u open-sunsama-api`. Version bump: change `rev`, `version`
  and `srcHash` in `_open-sunsama/config.nix`, set `outputHash` of `bunDeps` in
  `package.nix` to a fake hash, build, paste the real one; check that the two
  `.patch` files still apply.
- Backup: `sudo -u postgres pg_dump opensunsama` plus the three secret files.

#### Desktop client

Home-manager fragment `open-sunsama` (`modules/home-manager/apps/open-sunsama.nix`)
on THEOCIDE, REGICIDE and CHRONOCIDE (not MENTICIDE, which is headless).
Upstream's README says the desktop app only talks to opensunsama.com, and its
release builds do: the API address is a build-time setting (`VITE_API_URL`), and
the Tauri app also names that host in two more places. So the app is **built
from source** (`_open-sunsama/desktop.nix`, a `rustPlatform.buildRustPackage` +
`cargo-tauri.hook`, the same pattern as nixpkgs' `cc-switch`) with the web build
that already has `https://tasks-api.cqjro.ca` baked in, and three patches at
build time:

- `capabilities/default.json`: the HTTP plugin only allows
  `https://api.opensunsama.com/**` and `wss://api.opensunsama.com/**`; the app
  sends every API call through it, so both are rewritten to the self-hosted host
  (without this, every request is refused inside the app);
- `tauri.conf.json`: the updater endpoint points at the self-hosted API (which
  answers `204`, "no update", so the in-app update check does nothing), and
  `createUpdaterArtifacts` is off (it needs upstream's signing key);
- `beforeBuildCommand` is removed: the frontend is the Nix web build.

**Updates arrive through `nixos-rebuild`, not in the app:** the updater asks the
self-hosted API once per launch (silently, 3 seconds after the app opens; it
never retries or loops) and gets `204` because that server holds no releases, so
it cannot spam errors, and the manual "Check for updates" item only ever says "up
to date", which means "no in-app update exists", not "this is the newest version".

The server's `CORS_ORIGIN` already lists `tauri://localhost` and
`http://tauri.localhost`, the webview origins. Log in with the account from the
setup above. Cost: ~23 MB on disk; the WebKitGTK window is ~300-500 MB resident,
so on CHRONOCIDE (4 GB) close it when idle or use `https://tasks.cqjro.ca` in
the browser. The first build compiles the Tauri crates (several minutes) and
needs the same 940 MB bun cache as the server; CHRONOCIDE builds on THEOCIDE
(`--build-host`), REGICIDE builds on itself.

### T3 Code on MENTICIDE

Agents can run on either machine because **each machine runs its own T3 server**
(an "environment"); clients connect to one or more of them over Tailscale. There
is no Cloudflare tunnel for T3.

| Environment | Server | Reached at |
| --- | --- | --- |
| THEOCIDE | the desktop app's local backend (`127.0.0.1:3773`) | the app itself; for other devices publish it with `tailscale serve` (see [Reaching THEOCIDE from other devices](#reaching-theocide-from-other-devices)) |
| MENTICIDE | `t3code.service` (`modules/server/t3code.nix`, `127.0.0.1:8088`) | `https://menticide.<tailnet>.ts.net`, published by `t3code-tailscale-serve.service` |

Prerequisites: MagicDNS + HTTPS certificates enabled in the Tailscale admin
console. **Client and server versions must match:** the desktop app refuses an
older server ("This client requires a newer server"). `t3code.nix` uses
`pkgs.t3code` and `pkgs.claude-code` from the shared `nixpkgs` input (the build
THEOCIDE runs), so after a `nix flake update nixpkgs` switch both machines. T3 only
lists a Claude model when the CLI meets that model's minimum version. The server only drives the provider, it does not ship one, so the module
puts `claude`, `gh`, `git`, `bash` and `nix` on the unit's `PATH` (and `claude`/`gh`/`t3`
in the system profile), makes `gh` git's credential helper for the service only,
sets the service's git identity, adds the `t3code` user to `systemd-journal` (read
logs, no access to your home) and puts the sandbox tools on its `PATH`. The Claude
policy is the same `claude-code-policy` fragment as THEOCIDE's (see "AI agents"
above). Log in once as the
`t3code` user after the switch — credentials land in `/var/lib/t3code`, never in
the store:

```bash
# run from t3code's home, not ~/.nixos: t3code cannot read /home/cairo (EACCES on .claude/settings.json)
sudo -u t3code -H sh -c 'cd ~ && claude'   # follow the login URL, paste the code, then /exit
sudo -u t3code -H sh -c 'cd ~ && gh auth login'   # GitHub.com -> HTTPS -> browser/device code (token lands in plain text in ~/.config/gh/hosts.yml, mode 0600; there is no keyring on a headless host)
sudo systemctl restart t3code
```

Then, on MENTICIDE, mint a pairing token for each device (default TTL 5 min):

```bash
sudo -u t3code -H t3 pair --label theocide                # token for the desktop app
sudo -u t3code -H t3 pair --label iphone --ttl 15m \
  --scope orchestration:read --scope orchestration:operate  # phone: view + drive threads only
```

**The printed link points at the wrong host.** `t3 serve` binds to
`127.0.0.1:8088`, so the link and QR from `t3 pair` say `http://127.0.0.1:8088/…`,
which the client cannot reach (`Failed to fetch remote environment endpoint
http://127.0.0.1:8088/…`). Replace only that part with
`https://menticide.<tailnet>.ts.net` (no `:8088`, no `http`, and **no trailing dot** —
`tailscale status --json | jq -r .Self.DNSName` ends in one), keeping the path
and token as printed. `t3 pair --tailscale` is not an alternative: it would make
the `t3code` user run `tailscale serve` itself, without the rights to, and
compete with `t3code-tailscale-serve` for port 443.

Tokens are single-use and expire after `--ttl` (5 min default). "This credential
is invalid" means the token expired, was already tried (including the failed
`127.0.0.1` attempt) or was minted before a switch/restart — mint a new one and
use it once.

In the THEOCIDE app, add MENTICIDE under Settings → Connections with the edited
link. The app stores saved connections in the system keyring; if it fails with
"Desktop secure storage is unavailable in this system context", the keyring is
locked — see [Keyring](#keyring-gnome-keyring) below. Threads on both machines
then show up in the same client. Pairing scopes include `terminal:operate` and
`filesystem:write` by default, so keep phone tokens narrow and revoke devices
from the connections list.

#### Working on either machine

The repo is one project on both servers: MENTICIDE has its own clone (owned by
`t3code` in `/var/lib/t3code`) and MENTICIDE builds were tested from it, so a
thread started on the MENTICIDE environment can edit, check, evaluate and build
MENTICIDE like one on THEOCIDE (every other host is eval-only there: only THEOCIDE builds other hosts, so the thread pushes the branch and delegates that build to a THEOCIDE thread itself, queued until THEOCIDE is reachable if it is off; the human is only asked for sudo/activation). T3 does not move
code between machines: GitHub is the hub, a thread stays on the server that runs
it, and a branch lives on one machine at a time (push, then fetch on the other).

The clone stays current by itself: the `menticide-clone-ff` timer
(`modules/server/menticide-clone-ff.nix`) fast-forwards its `master` to `origin/master`
every 15 minutes and at boot, and skips (one journal line) unless the checkout is
a clean `master`. See [workflow.md](docs/agents/workflow.md#checkouts).

Agents never switch a host by themselves. `claude-guard` refuses
`rebuild.sh switch|test|dry|revert|deploy` and `nixos-rebuild
switch|boot|test|dry-activate` in Auto and Full access; an agent that needs one
launches a Supervised child thread (its approval card is yours) or hands you the
command. From your phone:

- **THEOCIDE:** open the THEOCIDE environment's terminal in T3 (a real tty,
  so `sudo` asks for the password right there) and run `cd ~/.nixos &&
  ./rebuild.sh switch THEOCIDE` as a plain command (tested 2026-11-06). A
  `systemd-run --user --wait` wrapper without `--pty` and `--working-directory`
  gives the command no tty (so it falls back to the desktop's GUI password
  dialog), no output and the wrong directory. A token with terminal scope is as
  powerful as your user: mint it only when needed and revoke it if the phone is
  lost.
- **MENTICIDE:** `ssh menticide`, then `./rebuild.sh switch MENTICIDE`.

#### Reaching THEOCIDE from other devices

Nothing exposes the desktop backend by default, so a phone gets
`Remote environment endpoint https://theocide.<tailnet>.ts.net/.well-known/t3/environment
timed out`. Publish it once on THEOCIDE (MagicDNS + HTTPS certificates must be
enabled, as above):

```bash
sudo tailscale serve --bg --https=443 http://127.0.0.1:3773
tailscale serve status            # https://theocide.<tailnet>.ts.net -> 127.0.0.1:3773
```

The mapping is saved in tailscaled's state and survives reboots and rebuilds. Then
open `https://theocide.<tailnet>.ts.net/.well-known/t3/environment` on the phone
(Tailscale connected) — it should return JSON — and pair from the desktop app's
own pairing link/QR, not `t3 pair` (that targets a different server).

- **Port 443 is the right HTTPS port** (the app's default too). The backend port
  `3773` is whatever the app listens on (`ss -ltnp | grep electron`); if it ever
  changes, re-run the command with the new port.
- **The app's "Tailscale HTTPS" toggle silently does nothing** unless your user
  may change Tailscale settings: it runs the same `tailscale serve --bg
  --https=443 …` as your normal user and the rejection is not shown. Making
  yourself the operator (`sudo tailscale set --operator=$USER`) fixes the toggle
  but lets anything running as you (including agents) change Tailscale settings
  without a password. Prefer the one-off `sudo` command above; if you set the
  operator, undo it with `sudo tailscale set --operator=` — the saved mapping
  stays. Do not switch the toggle off afterwards: that runs `serve … off`, which
  needs the same rights (remove it deliberately with
  `sudo tailscale serve --https=443 off`).
- THEOCIDE is only reachable while the desktop app is running and the machine
  is awake; MENTICIDE's service is always up.

#### Keyring (gnome-keyring)

Electron's secure storage (T3's saved connections, Xodus Nexus' sign-in) needs an
unlocked Secret Service. The `keyring` fragments in `modules/essentials/keyring.nix`
provide `gnome-keyring` and unlock the login keyring from the greetd PAM session;
the NixOS fragment is in the THEOCIDE and REGICIDE lists in `host.nix`, and the
home-manager one in THEOCIDE's `machine.nix` imports. The unlock happens only at a **password** login
(not autologin/fingerprint), only after logging out and back in once, and only if
the keyring's password equals the login password. To unlock the running session
without logging out: `gnome-keyring-daemon --unlock`, then type the password.

## File access permissions (MENTICIDE)

Every service runs as its own dedicated system user (same pattern as `linkwarden`
and `actual-budget`). Users, homes and data dirs are provisioned by Nix
(`createHome = true`); secrets and agents' keys are created by hand and persist
across rebuilds.

| Path | Owner | Mode | Readable by |
| --- | --- | --- | --- |
| `/var/lib/paperless{,/media,/consume}` | `paperless:paperless` | 0700 | paperless-* services |
| `/var/lib/beszel-hub` (hub DB) | `beszel-hub:beszel-hub` | 0700 | beszel-hub |
| `/var/lib/beszel-agent` (agent DB) | `beszel-agent:beszel-agent` | 0700 | beszel-agent |
| `/var/lib/glance` (cache/DB) | `glance:glance` | 0700 | glance |
| `/var/lib/linkwarden` | `linkwarden:linkwarden` | 0700 | linkwarden |
| `/var/lib/actual` | `actual:actual` | 0700 | actual-budget |
| `/var/lib/miniflux` | `miniflux:miniflux` | 0700 | miniflux (data + `admin.env`) |
| `/var/lib/cloudflared/*.json` | `root:root` | 0600 | cloudflared-* (as root) |
| `/var/lib/paperless/admin-password` | `paperless:paperless` | 0600 | paperless (via credential) |
| `/var/lib/beszel/agent.env` | `beszel-agent:beszel-agent` | 0600 | beszel-agent (EnvironmentFile) |
| `/var/lib/glance/glance.env` | `glance:glance` | 0600 | glance (EnvironmentFile) |
| `/var/lib/miniflux/admin.env` | `miniflux:miniflux` | 0600 | miniflux (EnvironmentFile) |
| `/var/lib/miniflux/api-token` | `miniflux:miniflux` | 0600 | miniflux-rss-sync (`RSS_SYNC_TOKEN_FILE`) |
| `/var/lib/radicale` (+ `collections/`, a git repo of every change) | `radicale:radicale` | 0700 / 0750 | radicale (calendars, contacts; **back this up**) |
| `/var/lib/radicale/users` | `radicale:radicale` | 0600 | radicale (htpasswd, bcrypt) |
| `/var/lib/tubehaus{,/data,/warp}` | `root:root` | 0700 | the TubeHaus containers (rootful podman; library, accounts, WARP registration) |
| `/var/lib/tubehaus-sync` | `tubehaus-sync:tubehaus-sync` | 0700 | tubehaus-playlist-sync |
| `/var/lib/tubehaus-sync/password` | `tubehaus-sync:tubehaus-sync` | 0600 | tubehaus-playlist-sync (via credential) |
| `/var/lib/open-sunsama` | `open-sunsama:open-sunsama` | 0700 | open-sunsama-api (holds only the three files below; the data is in PostgreSQL) |
| `/var/lib/open-sunsama/{jwt-secret,calendar-key,db-password}` | `root:root` | 0600 | open-sunsama-api and open-sunsama-db-password (via `LoadCredential`) |
| `/var/lib/t3code` | `t3code:t3code` | 0700 | t3code (incl. `.claude/` login and `.config/gh/hosts.yml` token) |

Admin access is via `sudo` (`cairo` is in `wheel`) — keep the service dirs at
`0700` and owned by their own user so each app stays isolated from the others
(no shared `homelab` group needed).

- Verify identities: `id paperless glance beszel-hub beszel-agent miniflux`
- Inspect ownership: `sudo ls -l /var/lib`

Re-apply ownership after restoring a backup or copying files in as root:

```bash
sudo chown -R paperless:paperless   /var/lib/paperless
sudo chown -R beszel-hub:beszel-hub /var/lib/beszel-hub
sudo chown -R beszel-agent:beszel-agent /var/lib/beszel-agent
sudo chown -R glance:glance         /var/lib/glance
sudo chown -R miniflux:miniflux     /var/lib/miniflux
sudo chmod 600 /var/lib/paperless/admin-password /var/lib/beszel/agent.env /var/lib/glance/glance.env /var/lib/miniflux/admin.env
```

These users are not interactive logins, so operate as them with `sudo -u`:

```bash
sudo -u paperless -H bash                            # inspect the paperless home
sudo -u glance    -H glance --config /run/glance/glance.yaml --help
sudo -u beszel-hub -H beszel-hub --help
sudo -u beszel-agent -H true                          # sanity check
```

The initial data dirs are created with these owners by Nix on first activation;
after that ownership is stable across rebuilds — `chown -R` above is only needed
for restores or root-created files.

## Troubleshooting

### GitHub API rate limits

`nix flake update` may hit GitHub's API rate limit for unauthenticated requests. To fix this:

1. Create a read-only GitHub PAT (Fine-grained with `Contents: Read` for your referenced repos, or an empty-scope classic PAT).
2. Add it to `~/.config/nix/nix.conf` (outside of this repo):

   ```conf
   access-tokens = github.com=ghp_YOUR_TOKEN_HERE
   ```

3. Run `chmod 600 ~/.config/nix/nix.conf` and try `nix flake update` again.

This file is never tracked by git and is only used for API authentication, not for your SSH pushes.

### Troubleshooting tunnels

```bash
ssh <server>
sudo journalctl -u cloudflared-tunnel-<app> -f
cloudflared tunnel list   # as your own user, no sudo (it needs your ~/.cloudflared/cert.pem)
curl -s http://127.0.0.1:8091 -H "Host: docs.cqjro.ca" | head    # app up on the origin?
```

---

## Disclaimer

This configuration is maintained with the assistance of AI tooling. Changes may
be generated, reviewed, or committed with AI help, and should be treated
accordingly before being applied to any machine.
