# Gotchas

Hard-won traps, indexed from [AGENTS.md](../../AGENTS.md#gotchas). Add new ones here
and a one-line pointer in the AGENTS.md index.

- **Greeter sessions (Plasma Bigscreen)** — fixed 2026-11-15 after a long chase;
  all of these are easy to hit again:
  - The greeter (noctalia-greeter) reads sessions from greetd's `XDG_DATA_DIRS`
    (`sessionData.desktops`) **and** the system profile's
    `share/wayland-sessions`; on a name clash the profile's file wins. Upstream's
    `plasma-bigscreen-wayland.desktop` is also named "Plasma Bigscreen", so it
    hid ours; `environment.extraSetup` in `modules/system/bigscreen.nix` removes
    it. `noctalia-greeter sessions` (with `XDG_DATA_DIRS` set) lists what it sees.
  - It silently ignores a `.desktop` file whose `[Desktop Entry]` line has
    leading whitespace (an indented Nix `''` string); build the file from a list
    joined with newlines.
  - greetd bakes the session directory into its config at boot, and
    `rebuild.sh test` does not restart it: after a `test`, run
    `sudo systemctl restart greetd` (logs you out) or the greeter keeps the old
    session list. A reboot would undo the `test`.
  - kwin and plasmashell are systemd user units, so they take their environment
    from the user manager, which already holds Home Manager's `environment.d`
    Qt values (`QT_STYLE_OVERRIDE=kvantum`, `QT_QPA_PLATFORMTHEME=qt5ct`); a
    shell `unset` in the session script cannot clear them, so the script uses
    `systemctl --user set-environment`. Without it the shell fails with
    `module "kvantum" is not installed` and shows a white screen.
  - Do not symlinkJoin or otherwise copy the `plasma-bigscreen` package: Plasma
    rejects plasmoid files that resolve outside their package directory ("Path
    traversal attempt detected", "package org.kde.bigscreen.homescreen does not
    exist").
  - A tty1 `exec start-hyprland` in the zsh profile hijacks every greeter
    session (greetd runs them through the login shell with `DISPLAY` unset);
    keep it out. The plain "Plasma (Wayland)" session that `plasma6.enable`
    adds comes from `plasma-workspace.sessions` and cannot be removed cleanly.

- **Waydroid Android userdata is `~/.local/share/waydroid`**, not
  `/var/lib/waydroid/userdata.img` (`waydroid.host_data_path`). Replacing the
  images or running `waydroid init -f` does not reset it. Stale data from an
  older Android release makes `zygote`/`system_server` crash-loop after an
  image bump — symptoms: Container RUNNING but IP `UNKNOWN`, `show-full-ui`
  stuck on `waydroidplatform`, and the kernel log repeating
  `process with updatable components 'zygote' exited 4 times before boot
  completed`. Stop the session, `rm -rf ~/.local/share/waydroid`, restart; the
  installer script now does this (`modules/scripts/waydroid-atv-install.sh`).
- **Waydroid is black on THEOCIDE while the display is on NVIDIA** — confirmed
  2026-10-25, and it is not an image/prop bug. Waydroid's probe skips
  `nvidia`, so it renders on the AMD iGPU (`renderD129`), while Hyprland scans
  out DP-3/HDMI-A-1 from NVIDIA (`card1`); the AMD dmabufs are never presented
  and Hyprland logs no EGL/import error. A forced-Mesa `mpv` reproduces it
  (NVIDIA client visible, AMD client black). Don't chase ATV logcat. See
  `docs/waydroid/PLAN.md` → "Handoff — paused 2026-10-25" for the A/B evidence
  and the topology/upstream options.
- **Xodus Nexus is a pinned AppImage** (`modules/home-manager/apps/xodus-nexus.nix`,
  `THEOCIDE` only). Nix packages only the launcher; its Xodus backend and
  Nexus runtime self-install from GitHub into the user data directory on first
  run (Settings → Xodus backend / Nexus runtime → Install). The launcher cannot
  self-update from its read-only store path — bump the module's `version` and
  `hash` instead. It needs an unlocked keyring, provided by the shared `keyring`
  fragments (`modules/essentials/keyring.nix`: `gnome-keyring` + greetd PAM
  unlocking; add it to both the host's NixOS list and its `machine.nix`
  imports). T3 Code's desktop app also stores its saved connections there
  ("Desktop secure storage is unavailable" means the keyring is locked). The passkey "Continue in browser"
  fallback needs Google Chrome.
- **Secrets and firmware are gitignored** and must never be committed
  (`client_secret.json`, `token.json`, `config.json`, `firmware/`). The
  YouTube automation needs `token.json` present on the target host. The T2
  Wi-Fi/Bluetooth firmware is proprietary and lives outside the repo (store path
  pinned by hash via `modules/system/t2-firmware.nix`); never read, print or
  attach its contents. See `docs/firmware.md`.
- **YouTube playlist sync is quota-bound** (MENTICIDE, `modules/server/youtube-automation.nix`
  + `modules/scripts/sync_playlist.py`). The Data API allows 10,000 units/day
  (reads 1, playlist insert/delete 50); polling every subscription's uploads
  playlist every 15 minutes exhausted it on 2026-10-31 (`quotaExceeded` on every
  run, queue stale ~11h; resets midnight Pacific). The script now reads each
  channel's public RSS feed and falls back to a 1-unit `playlistItems.list` only
  for channels whose feed fails; `youtube.com/feeds` is flaky (404/500, sticky
  per channel — some feeds failed 12/12 in testing), so the timer is hourly.
  The script is Nix-managed (store path, symlinked into the state dir); only
  `config.json` / `token.json` are hand-placed in `/var/lib/youtube-sync/` (the
  `youtube-sync` user's home, mode 0700). Before 2026-11-18 they lived in a stale
  hand-made clone at `/var/lib/nixos-config/modules/server/youtube/`; that path is
  dead, and `config.json` holds `target_playlist_id` (lose it and the script
  creates a new playlist). `token.json` held an empty file on 2026-11-18
  (`JSONDecodeError … char 0`): the script used to rewrite it on every hourly
  refresh with a truncating `open(..., "w")`, so an interrupted write could empty
  it. Now the refreshed access token stays in memory and the file is only
  replaced (atomically, a failed save is a journal warning, not a failure) when
  Google rotates the refresh token. If it is ever lost, mint a new one
  (`docs/secrets.md` §4.8, `nix run .#youtube-sync-auth`). `setup_auth.py` is
  `modules/scripts/setup_auth.py`; the copy in `modules/_archive/youtube-support/`
  is the retired original — don't edit it. Check health with `journalctl -u youtube-playlist-sync` and the quota
  graph in Google Cloud Console (YouTube Data API v3 → Quotas).
- **TubeHaus** (MENTICIDE, `modules/server/tubehaus.nix`). Upstream's images, run
  as rootful podman containers (`--cap-add=NET_ADMIN` for WARP; its routing stays
  in the container's namespace). Three traps:
  - **No server-setting env vars.** The server skips its first-start setup code
    (`_installed_before()`) if `TUBEHAUS_AUTH` or any of `HT_PUBLIC_MODE`,
    `HT_ACCOUNTS`, `HT_MAX_ACCOUNTS`, `HT_GUESTS`, `HT_SAVED_MAX_GB`,
    `HT_MAX_HEIGHT`, `HT_MAX_VIEWERS`, `HT_RATE_PER_MIN`, `HT_NAME`, `HT_LINKS`,
    `HT_SUB_LANG`, `HT_WHISPER_LANG`, `HT_OIDC_*` is set, and then env-fixed
    `accounts` lets the first stranger sign up as owner. Only `HT_PUBLIC_URL` and
    `HT_VID_PREFETCH` are safe. Settings live in `/var/lib/tubehaus/data/config.json`.
  - **One network namespace.** `tubehaus-web` and `tubehaus-bgutil` run with
    `--network=container:tubehaus`, so they are `partOf` its unit and restart
    with it; the published port belongs on `tubehaus`.
  - **Version coupling.** `tubehaus` and `tubehaus-web` images must be the same
    `version`; YouTube breakage is fixed upstream, so a bump is the usual repair.
    Image tags are the release without the `v` (`2.10.0`).
    The desktop app (`modules/home-manager/apps/tubehaus-app.nix`) is versioned
    separately (`app-v*` releases) and its numbers do not track the server's
    (app 3.0.1 pairs with server 2.10.0); each app release's notes name the
    server it needs. Diff the app's `ServerSync.kt`/`RecSync.kt` against
    `syncPath` on every app bump: 3.0.x added `/api/p/yt/block`.
  - **The tunnel carries sync only, never video.** cloudflared forwards just the
    `syncPath` regex (the apps' library endpoints); everything else is the
    tunnel's 404, so no video can pass through Cloudflare. The web UI is for
    SSH/Tailscale. The apps default to *Play videos through the server* ON, which
    fails over this tunnel until switched off in each app. If an app version adds
    a sync endpoint, add it to `syncPath`. Reason and Cloudflare-terms notes:
    README "Video and the tunnel".
  The playlist sync (`modules/scripts/tubehaus_sync.py`) only talks to the
  loopback port with the owner account's password from
  `/var/lib/tubehaus-sync/password`; the playlists exist only inside TubeHaus.
  - **Desktop app window.** The Java app needs `_JAVA_AWT_WM_NONREPARENTING=1`
    (set in the `buildFHSEnv` `profile` of `tubehaus-app.nix`), or under Hyprland
    it draws in a corner of the window with black bars and resizing does not
    help. It runs under XWayland, so it is blurry on the 1.5x monitor; do not
    "fix" that with `xwayland.force_zero_scaling`, which shrinks every XWayland app.
  - **`IPAddressAllow` and podman ports.** `127.0.0.1:8092` is a podman port
    mapping, so the kernel rewrites the destination to the container's address
    on podman's bridge (`10.88.0.0/16`) before a unit's `IPAddressDeny=any`
    filter sees the packet. `IPAddressAllow = "localhost"` alone makes every
    request time out (the host's own `curl` works, so it looks like a healthy
    server). Any hardened unit that calls a published container port must also
    allow `10.88.0.0/16`; test with `systemd-run -p IPAddressDeny=any -p
    IPAddressAllow=...`, not a bare `curl`.
- **Obsidian** (MENTICIDE, `modules/server/obsidian.nix`). LinuxServer's Selkies
  image run as one rootful podman container, on demand. Traps:
  - **Auth is all or nothing.** Without `PASSWORD` the image has no authentication
    and its UI has a terminal with passwordless `sudo`. The module passes the
    password only as `FILE__PASSWORD` from `/var/lib/obsidian/password` and an
    `ExecStartPre` refuses to start without it; never put the value in
    `environment` (Nix store) and never add a Cloudflare tunnel without a
    Cloudflare Access policy (the module is Tailscale-only on purpose).
  - **HTTPS only.** The image needs a secure context, so the published port is the
    container's HTTPS `3001` (self-signed); `tailscale serve` must use
    `https+insecure://127.0.0.1:8093`. Port 443 is T3 Code's: Obsidian is on 8443.
  - **Limits live on `obsidian.slice` and in podman flags.** `oci-containers`
    starts the container with `--cgroups=enabled`, which may put it outside the
    unit's own cgroup, so `MemoryMax=` on the service alone is not trusted; the
    container uses `--cgroup-parent=obsidian.slice` plus `--memory`/`--cpus`.
    `Restart` is forced to `no` because `RuntimeMaxSec=12h` (a timeout) would
    otherwise be restarted by the module's `on-failure`.
  - **Pinned by digest, and prunable.** `image` is `tag@sha256:<manifest list>`.
    TubeHaus's weekly `podman system prune --all` removes images no container
    uses, so a stopped Obsidian loses its image and the next start pulls ~2 GB
    again (`TimeoutStartSec` is 20 min for that).
  - **`PUID`/`PGID` are the fixed uid/gid 3001** of the `obsidian` user, so vault
    files must be owned by it (`chown -R obsidian:obsidian`); a dynamically
    allocated system uid would not be known at evaluation time.
- **cloudflared tunnel commands and sudo** <a id="cloudflared-tunnel-commands-and-sudo"></a>
  — never hand the human `sudo cloudflared tunnel create|list|route|delete`.
  `sudo` resets `HOME`, so root cannot find the origin cert and the command fails
  with `Cannot determine default origin certificate path` /
  `client didn't specify origincert path`. This has bitten more than once, and the
  human is already logged in (`cloudflared tunnel login` was done as their own
  user). The working form runs cloudflared as the user, without `sudo`:
  `cloudflared tunnel create <app>` (writes `~/.cloudflared/<uuid>.json`), then
  `sudo` only for the copy:
  `sudo install -m 600 -o root -g root ~/.cloudflared/<uuid>.json /var/lib/cloudflared/<app>.json`
  and `rm` the copy in the home directory. Do not copy the cert into
  `/var/lib/cloudflared`. Agents cannot read that directory or the cert (the guard
  blocks it), so the human runs these commands.
- **Do not add a `nix flake check` step** back into `rebuild.sh` — the live
  rebuild feed is intentionally streamed through `bat` and only errors are shown
  on failure (see the `PIPESTATUS` handling).
- `system.stateVersion` differs per host — leave it alone unless you know what
  you're doing.
- **The `rebuild` zsh alias runs a copy of `rebuild.sh` in the Nix store**
  (`bash ${../../../rebuild.sh}`), frozen at the last rebuild. After editing the
  script, run `./rebuild.sh` from `~/.nixos` (or rebuild once) — agents must
  always use `./rebuild.sh`, never the alias.
- Flakes only see **tracked** files, so `rebuild.sh build`/`switch` stage with
  `git add --all` first (same as the interactive flow) — new modules are
  invisible to `nixos-rebuild` until staged.
- `stylix.enableReleaseChecks = false` is set in host `home.nix` files to avoid
  the release-mismatch error — keep it consistent across hosts.
- **MENTICIDE does not import `essentials/users.nix`** — it defines its own
  `users.users.cairo` in `hosts/MENTICIDE/machine.nix`, so anything the shared
  users module sets (currently `shell = pkgs.zsh`) must be duplicated there.
  Without `shell = pkgs.zsh`, SSH sessions land in bash and none of the
  home-manager zsh config (aliases `rebuild`/`cd = "z"`, zoxide
  integration) loads. **Do not "fix" this by importing the shared module on
  MENTICIDE**: it sets `extraGroups = [ … "seat" … "plugdev" ]` and those groups
  are not created by any module MENTICIDE imports (they exist on the desktop
  hosts only), so user activation fails with `group does not exist` and the
  switch aborts — and it would also enable `hardware.uinput` + the uinput/input
  groups for xremap, which a headless server never uses. When changing
  `essentials/users.nix`, mirror the change in MENTICIDE's user block.
- **pnpm `packageManager` pins in server FODs** — pnpm's
  `manage-package-manager-versions` self-downloads whatever version
  `package.json` pins whenever it differs from the running `pkgs.pnpm`; that
  fetch fails inside the build sandbox (`Failed to switch pnpm to vX … ENOENT`)
  and silently makes a "fixed-output" derivation depend on a second registry
  download of a pnpm binary. This broke the abt-sidecar deps FOD on
  2026-10-20; the fix (strip `packageManager` with the node one-liner before
  the first pnpm command, re-fetch the FOD hash) is in
  `modules/server/actual-budget-tweaks.nix`. `modules/server/reactflux.nix`
  goes through nixpkgs' `fetchPnpmDeps`/`pnpmConfigHook`, which set
  `pnpm_config_pm_on_fail=ignore`, so a pin that differs from `pkgs.pnpm` no
  longer self-downloads there; the ABT derivation still needs the strip when
  bumping it or after a nixpkgs bump changes `pkgs.pnpm_10`.
- **Server pnpm FOD hashes are not reproducible** — a separate, related trap:
  a hand-rolled `pnpmDeps` fixed-output derivation keeps per-file `checkedAt`
  timestamps in the store's index files and the registry metadata cache (live
  dist-tags, etags), so its `outputHash` differs on **every fetch**, not just
  across the THEOCIDE/MENTICIDE pins (2026-11-06: three fetches of one
  derivation gave `4qTSmVb…`, `W7+saec…` and `ZoJaD+u…`). Symptom is `error:
  hash mismatch in fixed-output derivation` on an otherwise-unchanged tree, and
  pasting the `got:` value never converges. **Both server FODs are fixed**
  (2026-11-06), each verified by fetching twice (same hash) and by a full
  `build MENTICIDE`; a new hash is needed only when the source rev, the lockfile
  or the pnpm version changes (build with a fake hash once, copy `got:`).
  `actual-budget-tweaks.nix` keeps a hand-rolled FOD with the metadata cache
  kept out of `$out` and the timestamps, `tmp` and `projects` stripped.
  `reactflux.nix` uses nixpkgs' `fetchPnpmDeps` (`fetcherVersion = 4`, the
  pnpm 11 SQLite index dumped to SQL text) with `pnpmConfigHook` in the build.
  Prefer `fetchPnpmDeps` for a new pnpm project. If a hash mismatch still
  appears on MENTICIDE only, build on THEOCIDE and ship the result
  ([workflow.md](workflow.md#machines-and-what-each-may-do)).

- **Waydroid software rendering on proprietary NVIDIA is not viable** — Waydroid
  1.6.3's GPU probe hard-blocks the proprietary `nvidia` driver (`unsupported =
  ["nvidia"]` in `tools/helpers/gpu.py`). Forcing software rendering on
  `renderD128` caused the HWC/composer to crash-loop (window opens/closes
  rapidly). Same-GPU software rendering does not bypass this.

- **`rebuild.sh` output and plain-command exclusions** — `rebuild.sh` streams
  to the screen only when stdout is a terminal. Piped (`| tail`) or in an agent
  shell, the output goes to `.log/nixos-<action>.log` (e.g.
  `nixos-dry-activate.log`) and the screen shows only the header line; read that
  file instead. Likewise `gh`, `git push`, `./rebuild.sh` and the absolute-path
  `/run/current-system/sw/bin/theme-shots` leave the sandbox
  only as plain commands (`sandbox.excludedCommands`): chained with `&&`/`;`,
  piped, or containing **command substitution (a backtick or `$(`)** anywhere,
  even inside quotes, they run sandboxed and `gh` fails with "run gh auth login"
  (exit 4). Read vs write does not matter: plain `gh issue view`, `gh issue
  comment --body "..."` and `gh pr create` all authenticate (re-tested
  2026-11-18 against a nonexistent issue). Length, newlines, parentheses, quoted
  `|` and a lone `$VAR` are fine. Markdown bodies are full of backticks, so
  never put one inline: write the body with the Write tool (not a heredoc or
  `cat >`, which is a second command) and pass `--body-file <absolute path>`
  (e.g. the scratchpad). Do not use `$TMPDIR` in the path: the sandbox and the
  excluded command see different values.

- **`cannot create Unix domain socket: Operation not permitted` from `nix` or
  `./rebuild.sh`** — the command ran sandboxed, not unsandboxed; the policy is
  not missing a socket allowance (the nix daemon socket is deliberately never
  opened inside the sandbox, see security.md). Reproduced 2026-12-17: plain
  `./rebuild.sh eval THEOCIDE` and plain `nix eval …` work; the same command
  fails when it is chained, piped, or flags sit between `nix` and the
  subcommand (`nix --extra-experimental-features … build` matches no
  `nix build *` entry). The usual trap is a **scratch clone outside the
  working directories** (`$scratchpad/clone`, `/tmp/…`): the shell cannot stay
  `cd`'d there (cwd resets to the worktree), so the only way in is `cd <clone>
  && ./rebuild.sh …`, which is chained and therefore sandboxed. Fix: run
  `./rebuild.sh` as a plain command from the thread's own worktree (a branch
  there is the intended place), or, for another checkout, use the excluded
  `nix` commands by path as plain commands, e.g. `nix eval --raw
  path:<clone>#nixosConfigurations.THEOCIDE.config.system.build.toplevel.drvPath`
  (verified) or `nix build <clone>#…`. Do not widen `excludedCommands` for this.

- **Sandbox placeholders in `git status`** — inside a sandboxed worktree,
  `/dev/null` placeholder files (`.zshrc`, `.mcp.json`, `.claude/settings.json`,
  …) show as untracked and `.git/config.lock` exists, so `git checkout -b` fails
  on writing the upstream setting. Use `--no-track` and stage by path, never
  `git add --all`. They exist only in the sandbox view.

- **`gh auth status` output trips the secret-guard** — the masked
  `Token: github_pat_****…` line matches the weak "credential assignment"
  pattern and the prompt is blocked before the model sees it. Start the message
  with `[allow-secret-pattern]` (square brackets included); a real full token is
  a strong match and is never bypassed.

- **Build `result` links pin whole closures** — `./rebuild.sh build` leaves a
  `result` symlink in the checkout, which is a GC root, so every worktree that
  ever built a host keeps a full system closure alive past the weekly
  `nh clean` (`modules/essentials/nix-gc.nix`). When a branch is merged, remove its
  worktree (or at least its `result` link) before assuming the disk will recover.
