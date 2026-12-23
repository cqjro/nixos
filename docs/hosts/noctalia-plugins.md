# Noctalia plugins

Noctalia (the shell on every graphical host) loads plugins from git sources it
clones itself. This repo only decides **which ids are enabled on which host**,
installs the binaries each plugin shells out to, and binds keys. Everything is
in `modules/home-manager/desktop/noctalia-shell.nix`.

## Turning a plugin on or off per host

Every plugin in the `registry` becomes a bool option, set in the host's
`modules/hosts/<HOST>/home.nix`:

```nix
noctalia.plugins."mera/localsend" = false;     # off on this host
noctalia.plugins."rylos/tailnet"  = true;      # on where the registry default is off
```

- The option also controls the plugin's dependencies: a host that turns it off
  does not install its binaries (`packagesFor`).
- A typo in an id fails at evaluation (the options are generated from the
  registry), so `./rebuild.sh check HOST` catches it.
- Plugin settings that belong in the config live in `pluginSettings` (written
  to `[plugin_settings."<id>"]` only for enabled plugins).
- To add a plugin: one line in `registry`, its binaries in `packagesFor`, and
  (optional) a chain line in `modules/home-manager/keyboard/xremap.nix`.
- The locked noctalia input (5.4.0) supports plugin API 3..43. A plugin that
  needs a newer API is skipped by the shell with a warning; do not list it until
  the input is bumped.

## What runs where

| Plugin | Default | Off / on elsewhere | Key |
| --- | --- | --- | --- |
| `nightwatch75/file-search` | on | | `Super+R F` |
| `dmopp/settings-to-nix` | on | | none (open it from the Control Center) |
| `mindnbytes/nix-status` | on | off on CHRONOCIDE (evaluates the flake) | `Super+R I` |
| `alexander/screen-toolkit` | on | off on CHRONOCIDE (ffmpeg, tesseract, imagemagick) | `Super+I` then `T` menu, `O` ocr, `Q` qr, `C` colour, `M` measure, `A` annotate, `V` record, `X` stop |
| `knyrps/nix-search` | on | off on CHRONOCIDE | `Super+R X` (launcher `/nix`) |
| `srounce/systemd` | on | | `Super+R Y` (launcher `/svc`) |
| `jamesfeeder/special-workspaces` | on | off on CHRONOCIDE (Hyprland only) | bar widget |
| `mera/localsend` | on | off on CHRONOCIDE | `Super+R D` |
| `tmelik/system-monitor` | on | | bar widget |
| `liamwh/emoji-picker` | on | | `Super+R E` |
| `samuelskovbakke/calculator-plus` | on | | `Super+R Q` |
| `rxtsel/portctl` | on | | `Super+R G` |
| `rylos/tailnet` | off | **on** on THEOCIDE (the only graphical host with the tailscale daemon) | `Super+R T` |
| `raycursive/niri-displays` | off | **on** on REGICIDE and CHRONOCIDE | `Super+R M` |
| `riversyx/noctaproton-vpn` | off | **on** on THEOCIDE and REGICIDE | `Super+R U` |

The chain keys are plain xremap lines, so the `Super+/` cheatsheet lists them.
A key for a plugin that is off on the current host does nothing.

Keep chain prefixes off the letters the window manager binds: xremap swallows a
`Super+<letter>` chord before Hyprland or niri see it. The prefixes in use are
`T O P G B R X A C D I` and `/`; Hyprland and niri keep `Q M V F H J K L S`, the
digits, `Space`, `Return` and `Tab`. This plugin set adds only the `Super+I`
chain (screen-toolkit), the rest are second keys inside `Super+R`.

Placing a plugin's **bar widget** is still done in the Noctalia settings (Bar →
widgets), or `bar.*` in `programs.noctalia.settings`; enabling a plugin only
makes its entries available.

## Bar widgets

Every enabled plugin that ships a bar widget gets one on the bar, so it does not
have to be remembered. `noctalia-shell.nix` defines a named `[widget.plugin-<name>]`
per plugin (`type = "<author>/<plugin>:<entry>"`) and lists it in the bar:
indicators and buttons after the tray (left to right: tailnet, Proton VPN, ports,
nix-status, then screen-toolkit, emoji, calculator, LocalSend, niri-displays),
`special-workspaces` and then `system-monitor` right after the workspaces widget
(the right group is the crowded one on the second monitor), and a plain search button
for nix-search (it has no widget of its own; it opens the launcher on `/nix `).
`file-search`, `settings-to-nix` and `systemd` are left out: the systemd widget
watches one unit and shows an empty "no unit set" circle until it is given one
(middle-click it, or add one instance per unit in Settings → Bar), so only the
launcher `/svc` is used.

**The games glyph.** The special-workspaces widget labels each chip with the
Hyprland workspace's name and has no icon setting, so the games special workspace
is itself named with the Nerd Font glyph nf-md-controller_classic (U+F0B82,
`gamesName` in `desktop/hyprland.nix`; niri keeps its `games` workspace). The
glyph's size is the widget's `font_size`, set in `widgetSettings` in
`noctalia-shell.nix`; raise or lower it if it looks off next to the workspace
numbers. A workspace's name is also what `hyprctl` and window rules see
(`special:<glyph>`), so type it by copying `gamesName`.

A host picks how many with `noctalia.barWidgets` in `modules/hosts/<HOST>/home.nix`:
`"all"` (default), `"status"` (only the live indicators: tailnet, VPN, ports,
nix-status, system-monitor; CHRONOCIDE) or `"none"`. A plugin turned off
for the host never gets a widget.

**The GUI wins.** Noctalia's Settings window saves its own layout to
`~/.local/state/noctalia/settings.toml`, and that file overrides `config.toml`.
If a bar layout was ever saved there on a machine, the `start` and `end` lists
from Nix are ignored on it (the widget definitions still apply). Then add the
widgets once in Settings → Bar → Add widget (they are listed as
`<author>/<plugin>:<entry>`) and keep them with the `settings-to-nix` export, or
remove the saved `bar` lists from that file.

Setting `end` replaces Noctalia's default list, so `noctalia-shell.nix` restates
it (media, tray, notifications, clipboard, network, bluetooth, volume, brightness,
battery, control-center, session). If a Noctalia bump changes the default list,
update `defaultStart`, `defaultEndBefore` and `defaultEndAfter` to match
(`src/config/config_types.h` upstream).

## Things that need a machine or a human

- **LocalSend** needs TCP and UDP 53317 open: set in THEOCIDE's and REGICIDE's
  `machine.nix`. Close the official LocalSend app first, it uses the same port.
- **Tailscale panel** runs `tailscale up|down|set` as the desktop user:
  THEOCIDE sets `services.tailscale.extraSetFlags = [ "--operator=cairo" ]`.
  That runs `tailscale set --operator=cairo` from the oneshot unit
  `tailscaled-set`. A `test` activation installs the unit but does not start
  it (seen on THEOCIDE): start it once with `sudo systemctl start
  tailscaled-set.service`, or reboot. `tailscale debug prefs | grep -i operator`
  then shows `"OperatorUser": "cairo"`.
- **Recording** (screen-toolkit): it uses `gpu-screen-recorder`. If a recording
  fails with a permissions error on a KMS capture, the NixOS side needs
  `programs.gpu-screen-recorder.enable`; not added yet, test it first.
- **Launcher with a prefilled query** (`Super+R X`, `Super+R Y`) passes the
  query as a second argument to `panel-toggle launcher`. Noctalia documents this
  for built-in providers (`"/wall"`); it was confirmed to open prefilled for
  the plugin providers on THEOCIDE. If a plugin update breaks it, bind
  `panel-toggle launcher` and type `/nix `.
- **PATH:** the plugin binaries are installed with `home.packages` and found
  through the user manager's PATH (`/etc/profiles/per-user/cairo/bin`, confirmed
  on THEOCIDE with `systemctl --user show-environment`). If a plugin reports a
  missing binary after a switch, log out and in once.
- **Proton VPN** (`riversyx/noctaproton-vpn`): run `protonvpn signin` once in a
  terminal (interactive; never paste credentials into an agent thread). It
  drives `protonvpn` and NetworkManager, so connect, disconnect, status and the
  kill switch work; **split tunnelling does not**, because it needs Proton's root
  daemon `proton.VPN.service`, which nixpkgs does not package (no NixOS module
  exists either). nixpkgs has `proton-vpn-cli` 1.0.2 and the plugin README asks
  for 1.0.3+; if the panel misbehaves, that is the first suspect. Connecting
  makes `proton0` the default route and the kill switch blocks non-VPN traffic,
  which can cut Tailscale/SSH to the machine: leave the kill switch and
  autoconnect off.
- **niri-displays** applies changes with `niri msg output ...` at runtime and
  writes nothing: a niri restart, a config reload or a rebuild that changes
  `config.kdl` puts the declarative values (`niri.outputs.*`) back. Use it to
  try a mode or scale, then copy the winner into `niri.outputs`.
- `settings-to-nix` writes `~/.config/noctalia/gui-settings.nix` (a restore
  script plus the settings as Nix); copy what you want to keep into
  `noctalia-shell.nix` by hand. It never touches the repo.

## Looked at and left out

| Plugin | Why not |
| --- | --- |
| `pmason314/rss-feeds`, `nilsonlinux/rss-notifier` | Neither supports auth, tokens or custom headers (read 2026-11-20), so neither can read a Miniflux instance. Both only work with public feed URLs |
| `0rgl/ask-claude` | Runs `claude -p`; the transcript lands in Claude Code's local history (`~/.claude/projects`) and "continue" is `claude --resume` in a terminal. Nothing reaches claude.ai |
| `raycursive/discord-voice` | Talks to the official Discord client's local RPC socket (StreamKit OAuth); Vesktop, Vencord and arRPC are not mentioned. It would work with the official Discord client, which THEOCIDE and REGICIDE also run |
| `marccvictoria/llamanager` | Needs Ollama; tracked under the TODO item "Ollama and local models" |
| `noctalia/screen_recorder` | Needs plugin API 56 (Noctalia 5.6.0); the lock is 5.4.0. `screen-toolkit` records instead |
| `davemhammer/tailscale` | Chosen against `rylos/tailnet`: no desktop widget, no Control Center tile, no Taildrop, no health warnings in the panel |
