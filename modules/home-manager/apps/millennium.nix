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
			#
			# Sidebar game rows: the theme fills them with colour-4 at rest and
			# colour-2 on hover. With our palette that is a light pill that goes
			# darker on hover, so swap it: darker than the collection box at rest
			# (colour-2 = base00), lighter on hover (colour-4 = base03).
			#
			# Library background: Steam's own grey-blue gradient, appended override below.
			#
			# The appended blocks use <<-'EOF': Nix leaves our tab indentation in the
			# script, and only <<- strips leading tabs, so a plain <<'EOF' never saw
			# its terminator and swallowed the rest of the script.
			#
			# This is a local customisation, not a workaround for an upstream bug: the
			# theme works as designed and we recolour it, so there is no registry row.
			# The hashed Steam class names break silently on a client update; if the
			# grey-blue background or the pill colours come back, look the elements up
			# again with DevTools (steam -cef-enable-debugging, http://localhost:8080).
			theme = pkgs.millenniumThemes.space.overrideAttrs (old: {
				postInstall = (old.postInstall or "") + ''
					chmod -R u+w $out
					substituteInPlace $out/src/css/steam/libHome.css \
						--replace-fail 'rgba(1, 169, 234)' 'rgb(var(--st-blue))'
					substituteInPlace $out/src/css/steam/sidebar.css \
						--replace-fail 'background-color: rgb(var(--st-color-4));' 'background-color: rgb(var(--st-color-2));'
					cat >> $out/src/css/steam/sidebar.css <<-'EOF'

					/* nixos: game rows are darker at rest, lighter on hover */
					._3x1HklzyDs4TEjACrRO2tB ._2-O4ZG0KrnSrzISHBKctFQ:hover {
						background-color: rgb(var(--st-color-4));
					}
					EOF
					cat >> $out/src/css/steam/libHome.css <<-'EOF'

					/* nixos: the library content area sits on Steam's own grey-blue gradient
					   (rgb(45,51,60) to rgb(23,29,37)), which the theme never restyles and which
					   shows below the shelves; fill it with the theme background instead.
					   Hashed class names, found with DevTools on 2026-12-17: recheck after a
					   Steam client update if the grey-blue comes back. */
					.CejrUD0B-k8-._4jbG0oe2QO4- {
						background-image: none !important;
						background-color: rgb(var(--st-background)) !important;
					}
					EOF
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
				# colour-4 is the sidebar game-row hover (see the theme patch above) and
				# fills some library buttons: base03 is a subtle lift over base01;
				# base02 made them a light lavender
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
