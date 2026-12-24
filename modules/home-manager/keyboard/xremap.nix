{ inputs, ... }:
{
	flake.modules.homeManager."xremap" = { lib, ... }: {
		imports = [
			inputs.xremap-flake.homeManagerModules.default
		];
		# The module already sets Restart=always; add a short back-off and lift
		# systemd's default start limit (5 starts / 10s) so a flapping device
		# (KVM off/on) can never leave the unit permanently "failed".
		systemd.user.services.xremap = {
			Unit.StartLimitIntervalSec = 0;
			Service.RestartSec = 2;
		};

		# xremap only grabs the keyboards present when it starts. Without --watch
		# a KVM switch / USB re-enumeration leaves it running (so systemd sees no
		# failure and Restart= never fires) but attached to nothing, and every
		# keybind is dead until the next restart. --watch re-grabs
		# keyboards as they reappear.
		services.xremap = {
			enable = true;
			# Per-compositor client; a niri-only host sets withHypr = false and
			# withNiri = true (modules/hosts/CHRONOCIDE/home.nix). No keymap is
			# per-application, so this only decides which IPC xremap links against.
			withHypr = lib.mkDefault true;
			watch = true;
			config = {
				modmap = [
				{
					name = "Remap Caps as Super/Escape";
					remap = {
						CapsLock = {
							held = "Super_L";
							alone = "esc";
							alone_timeout_millis = 150;
						};
					};
				}
				];
				keymap = [
				{
					name = "Program Workflow Remaps";
					remap = {
						super-t.remap.t.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "ghostty"]; # Open a new terminal
						super-o = {
							remap = {
# Terminal apps
								t.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "t3code-desktop" "t3code" ""]; # Focus or launch T3 Code (terminal: Super+T, T)
								e.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "title" "ghostty -e nvim" "nvim" "1"]; # Focus or launch Neovim

# Core applications
								n.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "obsidian" "obsidian" "1"]; # Focus or launch Obsidian
								z.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "zen-twilight" "zen-twilight" "2"]; # Focus or launch Zen browser
								p.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "proton-mail --ozone-platform-hint=wayland" "Proton Mail" "3"]; # Focus or launch Proton Mail
								v.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "vesktop --enable-features=WebRTCPipeWireCapturer --ozone-platform-hint=wayland" "vesktop" "4"]; # Focus or launch Discord (Vesktop)

# Terminal utilities
								m.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "title" "ghostty -e ncspot" "ncspot" "5"]; # Focus or launch ncspot (Spotify TUI)
								y.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "title" "ghostty -e yazi" "yazi" "6"]; # Focus or launch Yazi file manager
								b.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "title" "ghostty -e btop" "btop" "7"]; # Focus or launch btop system monitor

# Gaming & Files
								s.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "steam" "steam" "8"]; # Focus or launch Steam
								f.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "nemo" "nemo" ""]; # Focus or launch Nemo file manager
								h.launch = ["systemd-run" "--user" "--scope" "--collect" "--" "bash" "${../../scripts/focus-window.sh}" "--by" "class" "tubehaus" "app-tubehaus-desktop-MainKt" "9"]; # Focus or launch TubeHaus (YouTube client)
							};
						};

# Media Controls - Super+P (player)
						super-p = {
							remap = {
								j.launch = ["noctalia" "msg" "media" "previous"]; # Previous track
								k.launch = ["noctalia" "msg" "media" "next"]; # Next track
								l.launch = ["noctalia" "msg" "media" "playPause"]; # Play/pause media
								u.launch = ["noctalia" "msg" "media" "toggle"]; # Toggle media player
							};
						};

# Volume Controls - Super+G (gain) (Verified: volume-up/down/mute/osd)
						super-g = {
							remap = {
								j.launch = ["noctalia" "msg" "volume-down"]; # Decrease volume
								k.launch = ["noctalia" "msg" "volume-up"]; # Increase volume
								l.launch = ["noctalia" "msg" "volume-mute"]; # Mute/unmute volume
								u.launch = ["noctalia" "msg" "volume-osd"]; # Show volume OSD
							};
						};

# Brightness Controls - Super+B (Verified: brightness-up/down/osd)
						super-b = {
							remap = {
								j.launch = ["noctalia" "msg" "brightness-down"]; # Decrease brightness
								k.launch = ["noctalia" "msg" "brightness-up"]; # Increase brightness
								u.launch = ["noctalia" "msg" "brightness-osd"]; # Show brightness OSD
							};
						};

# System Controls - Super+R (Verified from help output)
						super-r = {
							remap = {
								o.launch = ["noctalia" "msg" "panel-toggle" "launcher"]; # Toggle app launcher
								f.launch = ["noctalia" "msg" "settings-open-plugin" "nightwatch75/file-search"]; # Open file search plugin
								c.launch = ["noctalia" "msg" "panel-toggle" "calculator"]; # Toggle calculator panel
								n.launch = ["noctalia" "msg" "network-toggle"]; # Toggle network
								p.launch = ["noctalia" "msg" "panel-toggle" "session"]; # Open power/session menu (lock, suspend, reboot, shutdown)
								b.launch = ["noctalia" "msg" "bluetooth-toggle"]; # Toggle Bluetooth
								v.launch = ["noctalia" "msg" "notification-dnd-toggle"]; # Toggle do-not-disturb
								k.launch = ["noctalia" "msg" "caffeine-toggle"]; # Toggle caffeine (prevent sleep)
								l.launch = ["noctalia" "msg" "nightlight-force-toggle"]; # Toggle night light
								e.launch = ["noctalia" "msg" "panel-toggle" "liamwh/emoji-picker:wide"]; # Emoji and symbol picker (plugin)
								q.launch = ["noctalia" "msg" "panel-toggle" "samuelskovbakke/calculator-plus:panel"]; # qalc calculator with history (plugin)
								x.launch = ["noctalia" "msg" "panel-toggle" "launcher" "/nix "]; # Search nixpkgs, NixOS and Home Manager options (plugin)
								y.launch = ["noctalia" "msg" "panel-toggle" "launcher" "/svc "]; # Find and start/stop systemd units (plugin)
								i.launch = ["noctalia" "msg" "panel-toggle" "mindnbytes/nix-status:details"]; # NixOS generations and flake status (plugin)
								d.launch = ["noctalia" "msg" "panel-toggle" "mera/localsend:panel"]; # LocalSend panel (plugin)
								t.launch = ["noctalia" "msg" "panel-toggle" "rylos/tailnet:panel"]; # Tailscale peers and exit nodes (plugin)
								g.launch = ["noctalia" "msg" "panel-toggle" "rxtsel/portctl:panel"]; # Listening ports and kill (plugin)
								u.launch = ["noctalia" "msg" "panel-toggle" "riversyx/noctaproton-vpn:panel"]; # Proton VPN panel (plugin)
								m.launch = ["noctalia" "msg" "panel-toggle" "raycursive/niri-displays:panel"]; # niri display resolution, scale and rotation (plugin)
								w.launch = ["noctalia" "msg" "dock-toggle"]; # Toggle dock
							};
						};

# Lock/Session Controls - Super+X (exit) (Verified: session <action>, dpms)
						super-x = {
							remap = {
								l.launch = ["noctalia" "msg" "session" "lock"]; # Lock session
								s.launch = ["noctalia" "msg" "session" "suspend"]; # Suspend system
								h.launch = ["noctalia" "msg" "dpms-off"]; # Turn off display (DPMS)
								r.launch = ["noctalia" "msg" "session" "reboot"]; # Reboot system
							};
						};

# Panel Shortcuts - Super+A (Additional panels)
						super-a = {
							remap = {
								l.launch = ["noctalia" "msg" "panel-toggle" "launcher"]; # Toggle app launcher
								c.launch = ["noctalia" "msg" "panel-toggle" "control-center"]; # Toggle control center
								a.launch = ["noctalia" "msg" "panel-toggle" "control-center" "audio"]; # Open control center: audio tab
								b.launch = ["noctalia" "msg" "panel-toggle" "control-center" "bluetooth"]; # Open control center: Bluetooth tab
								n.launch = ["noctalia" "msg" "panel-toggle" "control-center" "network"]; # Open control center: network tab
								s.launch = ["noctalia" "msg" "settings-toggle"]; # Toggle settings panel
								t.launch = ["noctalia" "msg" "theme-mode-toggle"]; # Toggle light/dark theme
								h.launch = ["noctalia" "msg" "panel-toggle" "control-center" "home"]; # Open control center: home tab
								m.launch = ["noctalia" "msg" "panel-toggle" "control-center" "media"]; # Open control center: media tab
								o.launch = ["noctalia" "msg" "panel-toggle" "control-center" "monitor"]; # Open control center: monitor tab
								y.launch = ["noctalia" "msg" "panel-toggle" "control-center" "system"]; # Open control center: system tab
								w.launch = ["noctalia" "msg" "panel-toggle" "control-center" "weather"]; # Open control center: weather tab
								d.launch = ["noctalia" "msg" "panel-toggle" "control-center" "calendar"]; # Open control center: calendar tab
								i.launch = ["noctalia" "msg" "panel-toggle" "control-center" "notifications"]; # Open control center: notifications tab
							};
						};

# Clipboard - Super+C
						super-c.remap.c.launch = ["noctalia" "msg" "panel-toggle" "clipboard"]; # Toggle clipboard history

# Dock/Widgets - Super+D
						super-d = {
							remap = {
								d.launch = ["noctalia" "msg" "dock-toggle"]; # Toggle dock
								h.launch = ["noctalia" "msg" "desktop-widgets-hide"]; # Hide desktop widgets
								s.launch = ["noctalia" "msg" "desktop-widgets-show"]; # Show desktop widgets
								w.launch = ["noctalia" "msg" "desktop-widgets-toggle"]; # Toggle desktop widgets
								e.launch = ["noctalia" "msg" "desktop-widgets-toggle-edit"]; # Toggle desktop widgets edit mode
							};
						};

# Super+S is left to the window manager (the games workspace). Screenshots and
# the window switcher are bound there on Alt+S, Alt+Shift+S and Alt+Tab
# (hyprland.nix, niri.nix).

# Screen Toolkit - Super+I (screen tools, plugin alexander/screen-toolkit)
						super-i = {
							remap = {
								t.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "toggle"]; # Screen toolkit menu (plugin)
								o.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "ocr"]; # Copy text from a screen region (plugin)
								q.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "qr"]; # Scan a QR code on screen (plugin)
								c.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "palette"]; # Pick a colour from the screen (plugin)
								m.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "measure"]; # Measure pixels on screen (plugin)
								a.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "annotate"]; # Annotate the screen (plugin)
								v.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "record"]; # Start a screen recording (plugin)
								x.launch = ["noctalia" "msg" "plugin" "alexander/screen-toolkit:service" "all" "recordStop"]; # Stop the screen recording (plugin)
							};
						};

# Keybind Cheatsheet - Super+/ (the window manager keeps Super+M/V/L/K)
						super-slash.launch = ["bash" "${../../scripts/keybind-cheatsheet.sh}" "${./xremap.nix}" "${../../scripts/parse_xremap.py}"]; # Show keybind cheatsheet
					};
				}
				];
			};
		};
	};
}