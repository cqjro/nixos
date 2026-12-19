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
		"jamesfeeder/special-workspaces".default = true; # Hyprland only: `games` special workspace in the bar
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
	in {
		imports = [ noctaliaHm ];

		options.noctalia.plugins = lib.mapAttrs (id: p: lib.mkOption {
			type = lib.types.bool;
			default = p.default;
			description = "Run the Noctalia plugin ${id} on this host (also installs its dependencies).";
		}) registry;

		config = {
			# The unit follows graphical-session.target, which Plasma / Plasma
			# Bigscreen also reach; keep Noctalia's bar and wallpaper out of KDE
			# sessions. Negated so Hyprland still starts it if the variable is missing.
			systemd.user.services.noctalia.Unit.ConditionEnvironment = "!XDG_CURRENT_DESKTOP=KDE";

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

					# wallpapers = [
					# 	"/home/cairo/.nixos/modules/desktop/wallpapers/blend-in.jpeg"
					# ];

					colorSchemes.useWallpaperColors = false;
					# Global clock widget config - applies to all monitors
					widget.clock.format = "{:%-I:%M:%S %p}";
				};
			};
		};
	};
}
