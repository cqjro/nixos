{ inputs, ... }:
{
	flake.modules.homeManager."millennium" = { config, lib, pkgs, ... }: {
		# re1n0/nixos-millennium's home-manager module (stylix submodule excluded:
		# it expects base10-base16 colours our scheme does not define)
		imports = [ "${inputs.nixos-millennium}/home-modules/steam.nix" ];

		programs.steam = {
			# The Space theme hardcodes Steam's stock blue, rgba(1, 169, 234), for the
			# achievements and event-date badges in the library home (libHome.css),
			# which no --st-* variable reaches. Point it at our blue. --replace-fail
			# makes the build stop if a theme update changes or drops that line.
			theme = pkgs.millenniumThemes.space.overrideAttrs (old: {
				postInstall = (old.postInstall or "") + ''
					chmod -R u+w $out
					substituteInPlace $out/src/css/steam/libHome.css \
						--replace-fail 'rgba(1, 169, 234)' 'rgb(var(--st-blue))'
				'';
			});

			# map our base16 palette onto the Space theme's --st-* variables
			millenniumConfig.themes.themeColors."space-theme-steam" = let
				hexToRGB = hex: let
					r = lib.fromHexString (builtins.substring 0 2 hex);
					g = lib.fromHexString (builtins.substring 2 2 hex);
					b = lib.fromHexString (builtins.substring 4 2 hex);
				in "${toString r}, ${toString g}, ${toString b}";
				c = config.lib.stylix.colors;
			in {
				"--st-background" = hexToRGB c.base00;

				"--st-accent-1" = hexToRGB c.base0D;
				"--st-accent-2" = hexToRGB c.base0E;

				"--st-color-1" = hexToRGB c.base01;
				"--st-color-2" = hexToRGB c.base00;
				"--st-color-3" = hexToRGB c.base01;
				# the theme (2026-11-26 onwards) fills every sidebar game row with colour-4
				# (stock 24,24,24 on a 17,17,17 collection box): base03 is the closest
				# subtle lift over base01; base02 made the pills a light lavender
				"--st-color-4" = hexToRGB c.base03;
				"--st-color-5" = hexToRGB c.base03;

				"--st-blue" = hexToRGB c.base0D;
				"--st-blue-hover" = hexToRGB c.base03;

				"--st-green" = hexToRGB c.base0B;
				"--st-green-hover" = hexToRGB c.base03;

				"--st-red" = hexToRGB c.base08;
				"--st-red-hover" = hexToRGB c.base09;

				"--st-yellow" = hexToRGB c.base0A;
				"--st-yellow-hover" = hexToRGB c.base09;
			};
		};
	};
}
