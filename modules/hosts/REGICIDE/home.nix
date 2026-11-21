{ ... }:
{
	flake.modules.homeManager.REGICIDE = {
		home.username = "cairo";
		home.homeDirectory = "/home/cairo";

		# This value determines the Home Manager release that your configuration is
		# compatible with. This helps avoid breakage when a new Home Manager release
		# introduces backwards incompatible changes.
		home.stateVersion = "24.11";

		home.file = {};

		# Let Home Manager install and manage itself.
		programs.home-manager.enable = true;

		# get rid of mismatch version error on rebuild
		stylix.enableReleaseChecks = false;

		# Noctalia plugins: the registry in desktop/noctalia-shell.nix lists every
		# one and its default. niri-displays drives `niri msg`, so it only does
		# something in the niri backup session; it is harmless in Hyprland.
		noctalia.plugins."raycursive/niri-displays" = true;
		noctalia.plugins."riversyx/noctaproton-vpn" = true;

		hyprland = {
			monitors = [
				"eDP-1,2560x1600@60,0x0,1.25"
			];
		};

		# the same panel for the niri backup session
		niri.outputs."eDP-1" = {
			mode = "2560x1600@60.000";
			scale = 1.25;
			position = { x = 0; y = 0; };
		};
	};
}