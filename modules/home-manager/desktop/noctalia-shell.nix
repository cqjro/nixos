{ inputs, ... }:
let
	noctaliaHm = inputs.noctalia.homeModules.default;

	# Noctalia plugin registry: every plugin this repo knows how to run.
	#
	# Each id becomes a bool option `noctalia.plugins."<id>"`; a host picks what
	# runs on it in `hosts/<HOST>/home.nix` (the 4 GB CHRONOCIDE turns the heavy
	# ones off). `default` is what a host gets without saying anything.
	#
	# Noctalia 5.4.0 (the locked input) supports plugin_api 3..43. A plugin that
	# needs a newer API is skipped by the shell with a warning, so do not list it
	# until the noctalia input is bumped (noctalia/screen_recorder needs 56).
	registry = {
		"nightwatch75/file-search".default = true; # Super+R F
		"dmopp/settings-to-nix".default = true; # exports GUI-made settings as a Nix file
		"mindnbytes/nix-status".default = true; # generations, closure diff, flake updates
		"alexander/screen-toolkit".default = true; # Super+I chain: ocr, qr, colour, measure, record
		"knyrps/nix-search".default = true; # launcher /nix
		"srounce/systemd".default = true; # launcher /svc
		"jamesfeeder/special-workspaces".default = true; # Hyprland only: the games special workspace in the bar
		"mera/localsend".default = true; # needs TCP+UDP 53317 open (THEOCIDE/REGICIDE machine.nix)
		"tmelik/system-monitor".default = true;
		"liamwh/emoji-picker".default = true;
		"samuelskovbakke/calculator-plus".default = true;
		"rxtsel/portctl".default = true;
		# Off unless a host asks: needs the tailscale daemon (THEOCIDE only).
		"rylos/tailnet".default = false;
		# Off unless a host asks: connect/disconnect, status and kill switch through
		# `protonvpn` + NetworkManager. Split tunnelling needs Proton's root daemon
		# (proton.VPN.service), which nixpkgs does not package, so it is unavailable.
		"riversyx/noctaproton-vpn".default = false;
		# Off unless a host asks: drives `niri msg`, so it is dead weight in a
		# Hyprland session (laptops that run niri turn it on).
		"raycursive/niri-displays".default = false;
	};

	# The bar widget each plugin ships (the `id` of its `[[widget]]` entry in
	# plugin.toml), so the plugin shows up in the bar and is not forgotten.
	# `status` marks a live indicator (a count, a state); the rest are buttons
	# that open something. A host that sets `noctalia.barWidgets = "status"`
	# gets only the indicators (the 4 GB CHRONOCIDE).
	# No bar widget: nightwatch75/file-search (already placed in the GUI),
	# dmopp/settings-to-nix (control-center shortcut only), knyrps/nix-search
	# (launcher only; a plain button is added below), srounce/systemd (its widget
	# watches one unit and shows an empty "no unit set" circle until it is given
	# one; the launcher /svc is the useful part).
	barWidgets = {
		"mindnbytes/nix-status" = { entry = "status"; status = true; };
		"alexander/screen-toolkit" = { entry = "widget"; status = false; };
		"jamesfeeder/special-workspaces" = { entry = "special-workspaces"; status = false; start = true; };
		"mera/localsend" = { entry = "widget"; status = false; };
		# Left group, next to the workspaces: the right group is the crowded one.
		"tmelik/system-monitor" = { entry = "summary"; status = true; start = true; };
		"liamwh/emoji-picker" = { entry = "widget"; status = false; };
		"samuelskovbakke/calculator-plus" = { entry = "widget"; status = false; };
		"rxtsel/portctl" = { entry = "indicator"; status = true; };
		"rylos/tailnet" = { entry = "bar"; status = true; };
		"riversyx/noctaproton-vpn" = { entry = "bar"; status = true; };
		"raycursive/niri-displays" = { entry = "bar"; status = false; };
	};

	# Left to right on the bar: live indicators first, then the buttons that open
	# something. A plugin with `start = true` goes after the workspaces instead,
	# keeping its relative order here (special-workspaces first, so it sits right
	# against the workspace numbers). Must list every key of barWidgets (asserted
	# below).
	barOrder = [
		"rylos/tailnet"
		"riversyx/noctaproton-vpn"
		"rxtsel/portctl"
		"mindnbytes/nix-status"
		"alexander/screen-toolkit"
		"liamwh/emoji-picker"
		"samuelskovbakke/calculator-plus"
		"mera/localsend"
		"raycursive/niri-displays"
		"jamesfeeder/special-workspaces"
		"tmelik/system-monitor"
	];

	# Per-widget settings (declared under `[[widget.setting]]` in the plugin's
	# manifest), written into that plugin's `[widget.plugin-<name>]` table.
	widgetSettings = {
		# The games workspace is named with a Nerd Font glyph (hyprland.nix); the
		# plugin's default font size (11) draws a glyph smaller than the digits in
		# the workspaces widget (16 was too small and 22 slightly small on the live bar), so it
		# is larger here. The chip itself is a fixed 16 px tall; if a bigger value
		# clips, lower it. Tune by eye.
		"jamesfeeder/special-workspaces".font_size = 25;
	};

	# Noctalia's own defaults for `[bar.*] start` and `end` (src/config/config_types.h
	# at the locked rev). Setting either replaces the list, so they are restated
	# here with the plugin widgets inserted: after `workspaces` (system-monitor,
	# special-workspaces), and after the tray (the rest). center stays default.
	defaultStart = [ "launcher" "wallpaper" "workspaces" ];
	defaultEndBefore = [ "media" "tray" ];
	defaultEndAfter = [
		"notifications" "clipboard" "network" "bluetooth" "volume" "brightness"
		"battery" "control-center" "session"
	];

	# Binaries each plugin shells out to, installed with the plugin so a host
	# that disables it does not carry them. The plugin manifests list these.
	packagesFor = pkgs: with pkgs; {
		"nightwatch75/file-search" = [ ];
		"dmopp/settings-to-nix" = [ ];
		"mindnbytes/nix-status" = [ ];
		"alexander/screen-toolkit" = [
			slurp
			hyprpicker
			tesseract
			imagemagick
			zbar
			qrencode
			curl
			jq
			translate-shell
			ffmpeg
			gpu-screen-recorder
			wf-recorder
			wl-clipboard
			procps
			pulseaudio # pactl, to pick the recording audio source
			xdg-utils
		];
		"knyrps/nix-search" = [ nix-search-tv fzf ];
		"srounce/systemd" = [ ];
		"jamesfeeder/special-workspaces" = [ socat ];
		"mera/localsend" = [ python3 openssl zenity ];
		"tmelik/system-monitor" = [ ];
		"liamwh/emoji-picker" = [ wl-clipboard ];
		"samuelskovbakke/calculator-plus" = [ libqalculate ];
		"rxtsel/portctl" = [ iproute2 ];
		"rylos/tailnet" = [ openssh xdg-user-dirs glib xdg-utils ];
		"riversyx/noctaproton-vpn" = [
			proton-vpn-cli # provides `protonvpn`, which the plugin runs
			networkmanager # nmcli
			python3
			# The manifest names its dependency `proton-vpn-cli`; nixpkgs ships the
			# binary as `protonvpn`. A local naming shim, not an upstream bug: nothing to
			# track, so no TODO-remove row.
			(runCommand "proton-vpn-cli-shim" { } ''
				mkdir -p $out/bin
				ln -s ${proton-vpn-cli}/bin/protonvpn $out/bin/proton-vpn-cli
			'')
		];
		"raycursive/niri-displays" = [ ];
	};
in
{
	flake.modules.homeManager."noctalia-shell" = { config, lib, pkgs, osConfig ? null, ... }:
	let
		cfg = config.noctalia.plugins;
		enabledIds = lib.filter (id: cfg.${id}) (lib.attrNames registry);

		# Per-plugin settings (`[plugin_settings."<id>"]` in config.toml); only
		# written for plugins that are enabled on this host.
		pluginSettings = {
			# Read-only view of this flake: which host to diff, where it lives.
			"mindnbytes/nix-status" = {
				flake_dir = "${config.home.homeDirectory}/.nixos";
			} // lib.optionalAttrs (osConfig != null) {
				nixos_configuration = osConfig.networking.hostName;
			};
		};
		activeSettings = lib.filterAttrs (id: _: cfg.${id} or false) pluginSettings;

		# Bar widgets: one named `[widget.plugin-<name>]` instance per enabled
		# plugin that has one, then listed in the bar's `end`.
		mode = config.noctalia.barWidgets;
		shown = id: cfg.${id} && (mode == "all" || (mode == "status" && barWidgets.${id}.status));
		barIds = lib.filter shown barOrder;
		startIds = lib.filter (id: barWidgets.${id}.start or false) barIds;
		endIds = lib.filter (id: !(barWidgets.${id}.start or false)) barIds;
		nameOf = id: "plugin-" + lib.last (lib.splitString "/" id);
		# nix-search is launcher-only, so give it a plain button that opens the
		# launcher on `/nix ` (the same call the Super+R X bind makes).
		nixSearchButton = cfg."knyrps/nix-search" && mode == "all";
		startNames = map nameOf startIds;
		endNames = (map nameOf endIds) ++ lib.optional nixSearchButton "plugin-nix-search";
		widgetDefs =
			lib.listToAttrs (map (id: lib.nameValuePair (nameOf id) ({
				type = "${id}:${barWidgets.${id}.entry}";
			} // (widgetSettings.${id} or { }))) barIds)
			// lib.optionalAttrs nixSearchButton {
				plugin-nix-search = {
					type = "custom_button";
					glyph = "search";
					tooltip = "Search nixpkgs, NixOS and Home Manager options";
					actions.left = "exec noctalia msg panel-toggle launcher '/nix '";
				};
			};
	in {
		imports = [ noctaliaHm ];

		options.noctalia.plugins = lib.mapAttrs (id: p: lib.mkOption {
			type = lib.types.bool;
			default = p.default;
			description = "Run the Noctalia plugin ${id} on this host (also installs its dependencies).";
		}) registry;

		options.noctalia.barWidgets = lib.mkOption {
			type = lib.types.enum [ "all" "status" "none" ];
			default = "all";
			description = ''
				Which enabled plugins get a Noctalia bar widget on this host: `all`,
				`status` (only live indicators: tailnet, VPN, ports, nix-status,
				system-monitor) or `none`. Only takes effect while Noctalia's
				GUI has no saved bar layout of its own (see docs/hosts/noctalia-plugins.md).
			'';
		};

		config = {
			# The unit follows graphical-session.target, which Plasma / Plasma
			# Bigscreen also reach; keep Noctalia's bar and wallpaper out of KDE
			# sessions. Negated so Hyprland still starts it if the variable is missing.
			systemd.user.services.noctalia.Unit.ConditionEnvironment = "!XDG_CURRENT_DESKTOP=KDE";

			assertions = [{
				assertion = lib.sort (a: b: a < b) barOrder == lib.attrNames barWidgets;
				message = "noctalia-shell.nix: barOrder must list exactly the keys of barWidgets.";
			}];

			home.packages = lib.concatMap (id: (packagesFor pkgs).${id}) enabledIds;

			programs.noctalia = {
				enable = true;
				systemd = {
					enable = true;
				};
				settings = {
					# Noctalia exports each enabled id from its git sources at startup.
					plugins.enabled = enabledIds;
					plugin_settings = lib.mkIf (activeSettings != { }) activeSettings;
					# Per-monitor scale overrides (others inherit from bar.default)
					bar.default.monitor."DP-3" = {
						scale = 1.3;
					};
					# Plugin widgets: after the workspaces and after the tray (see barWidgets above).
					bar.default.start = lib.mkIf (startNames != [ ]) (defaultStart ++ startNames);
					bar.default.end = lib.mkIf (endNames != [ ])
						(defaultEndBefore ++ endNames ++ defaultEndAfter);
					widget = widgetDefs // {
						# Global clock widget config - applies to all monitors
						clock.format = "{:%-I:%M:%S %p}";
					};

					# wallpapers = [
					# 	"/home/cairo/.nixos/modules/desktop/wallpapers/blend-in.jpeg"
					# ];

					colorSchemes.useWallpaperColors = false;
				};
			};
		};
	};
}
