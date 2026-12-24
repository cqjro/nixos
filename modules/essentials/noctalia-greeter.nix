{ inputs, ... }:
{
	flake.modules.nixos.noctalia-greeter = { pkgs, config, lib, ... }: let
		c = config.lib.stylix.colors.withHashtag;

		# The greeter's own compositor does not read Hyprland's config, so the
		# [output] table is derived from the same hyprland.monitors strings the
		# session uses ("NAME,WxH@R,XxY,SCALE"), keeping size, refresh rate,
		# position and scale identical. A "desc:" name is exactly the identifier
		# the greeter matches (the output description without its connector, as
		# both compositors build it from wlroots), so it keeps working when
		# connector numbers change. Entries Hyprland would auto-place
		# (",preferred,auto,auto") carry nothing to copy and are skipped, as are
		# hosts without the Hyprland home-manager fragment (CHRONOCIDE).
		hyprlandMonitors = config.home-manager.users.cairo.hyprland.monitors or [ ];

		parseMonitor = s: let
			p = map lib.strings.trim (lib.splitString "," s);
			mode = builtins.match "([0-9]+)x([0-9]+)(@([0-9.]+))?" (builtins.elemAt p 1);
			pos = builtins.match "(-?[0-9]+)x(-?[0-9]+)" (builtins.elemAt p 2);
			scale = builtins.elemAt p 3;
			name = lib.removePrefix "desc:" (builtins.elemAt p 0);
		in
			if builtins.length p >= 4 && name != "" && mode != null && pos != null
				&& builtins.match "[0-9]+(\\.[0-9]+)?" scale != null
			then {
				inherit name scale;
				w = lib.toInt (builtins.elemAt mode 0);
				h = lib.toInt (builtins.elemAt mode 1);
				hz = builtins.elemAt mode 3;
				x = builtins.elemAt pos 0;
				y = builtins.elemAt pos 1;
			}
			else null;

		monitors = lib.filter (m: m != null) (map parseMonitor hyprlandMonitors);
		# A trailing ";" keeps the greeter from splitting a one-entry list (and the
		# spaces in its description) on whitespace.
		joinEntries = f: ms: (lib.concatMapStringsSep "; " f ms) + ";";
		withHz = lib.filter (m: m.hz != null) monitors;
		# [output].width/height is one size for every output; only set it when
		# all monitors agree (THEOCIDE: both 3840x2160).
		sameSize = monitors != [ ] && lib.all (m: m.w == (builtins.head monitors).w && m.h == (builtins.head monitors).h) monitors;
	in
	{
		imports = [
			inputs.noctalia-greeter.nixosModules.default
		];

		services.displayManager.noctalia-greeter = {
			enable = true;

			# Default session: the uwsm-managed Hyprland (programs.hyprland.withUWSM
			# installs it next to the plain one; "hyprland" would pick the
			# unmanaged entry). A host without Hyprland overrides it (CHRONOCIDE: niri).
			greeter-args = lib.mkDefault "--session hyprland-uwsm";

			settings = {
				cursor = {
					theme = "rose-pine-cursor";
					size = 27;
					path = "${pkgs.rose-pine-cursor}/share/icons";
				};	

				keyboard = {
					layout = "us";
				};

				# 12-hour clock, the same format as the Noctalia bar clock
				# (home-manager/desktop/noctalia-shell.nix).
				clock.time_format = "{:%-I:%M:%S %p}";

				output = lib.optionalAttrs (monitors != [ ]) ({
					layout = joinEntries (m: "${m.name}:${m.x},${m.y}") monitors;
					scales = joinEntries (m: "${m.name}:${m.scale}") monitors;
				}
				// lib.optionalAttrs sameSize {
					width = (builtins.head monitors).w;
					height = (builtins.head monitors).h;
				}
				// lib.optionalAttrs (withHz != [ ]) {
					refresh_rate = joinEntries (m: "${m.name}:${m.hz}") withHz;
				});

				appearance = {
					scheme = "Synched";
					theme_mode = "dark";
					palette = {
         			primary            = c.base0D; # blue/accent
         			on_primary         = c.base00; # bg
         			secondary          = c.base0C; # cyan
         			on_secondary       = c.base00;
         			tertiary           = c.base0B; # green
         			on_tertiary        = c.base00;
         			error              = c.base08; # red
         			on_error           = c.base00;
         			surface            = c.base00; # bg
         			on_surface         = c.base05; # fg
         			surface_variant    = c.base01; # bg1
         			on_surface_variant = c.base04; # fg dim
         			outline            = c.base03;
         			shadow             = c.base00;
         			hover              = c.base0B;
         			on_hover           = c.base00;
       			};
				};

			};

		};
		
	};
}