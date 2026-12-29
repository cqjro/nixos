{ ... }:
{
	flake.modules.nixos.ios-sideloading = { pkgs, ... }: let
		# TODO-remove: nixpkgs still ships iloader 2.4.4 (nixos-unstable 2.4.5), too old
		# for the SideStore pairing/anisette fixes in 2.4.6 to 2.4.8. Rebuild the
		# package from the v2.4.8 tag (same recipe, new src and hashes).
		# See docs/agents/upstream-registry.md row 18.
		iloader = pkgs.iloader.overrideAttrs (old: rec {
			version = "2.4.8";
			src = pkgs.fetchFromGitHub {
				owner = "nab138";
				repo = "iloader";
				rev = "v${version}";
				hash = "sha256-1Uzfmy5ot+/l/XF940VZ6Xi2GWTNXIQF4avuC74/UM0=";
			};
			nodeModules = old.nodeModules.overrideAttrs {
				outputHash = "sha256-Y1EIr9RL3kMe2TQyPgZVyeod466fQ3Df2rklAb9LaGU=";
			};
			cargoHash = "sha256-ipnlrzP4jBBCO+0aObs4uI2Fdof6sJc1hIj+b/BCqkY=";
		});
	in {
		services.usbmuxd.enable = true;

		environment.systemPackages = [
			iloader
			pkgs.usbmuxd
		];
	};
}
