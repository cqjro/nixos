{ ... }:
{
	flake.modules.homeManager."apps-packages" = { pkgs, inputs, ... }: {
		home.packages = with pkgs; [
			# media viewers
			vlc
			mpv
			# spotify # spicetify provides the patched client (modules/home-manager/apps/spicetify.nix)
			zathura # pdf viewer
			sioyek # pdf viewer for academic documents

			# image viewers (TODO delete like all of these when settled on one in particular)
			ristretto # image viewer
			# TODO-remove: nixpkgs' vimiv-qt 0.9.0 fails pythonMetadataCheckPhase
			# ("No package metadata was found for vimiv-qt": the dist-info is named
			# "vimiv"), so skip that one check. See docs/agents/upstream-registry.md row 18.
			(vimiv-qt.overrideAttrs { dontCheckPythonMetadata = true; }) # image viewer
			gthumb # Image viewer/editor
			shotwell # Image viewer/editor

			# productivity & utilities
			obsidian
			# Proton Mail / VPN / Pass: see proton-apps (apps/proton.nix)
			obs-studio
			localsend # airdrop replacement
			# remmina: archived to modules/_archive/remmina.nix (its tray applet cluttered the Noctalia bar)
			onlyoffice-desktopeditors # microsoft suite replacement
			lunatask # end to end crypted task app

			# browsers
			inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default
			firefox
			brave
			ungoogled-chromium

			# other
			newsflash # RSS reader/news app
		];
	};
}
