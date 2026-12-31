{ ... }:
{
	# Open Sunsama desktop app (Tauri 2: the web app in a WebKitGTK window),
	# built from source with the self-hosted API address baked in
	# (modules/server/open-sunsama.nix serves it at tasks-api.cqjro.ca). Upstream's
	# release builds can only talk to opensunsama.com, because the address is a
	# build-time setting and the app's HTTP capability and updater name that host.
	# modules/server/_open-sunsama/desktop.nix rewrites all three.
	#
	# Log in with the account registered on the server. The window is a full
	# WebKitGTK instance (~300-500 MB resident): on CHRONOCIDE (4 GB) close it when
	# idle, or use https://tasks.cqjro.ca in the browser instead.
	flake.modules.homeManager."open-sunsama" = { pkgs, ... }:
		let
			open-sunsama = pkgs.callPackage ../../server/_open-sunsama/package.nix { };
		in {
			home.packages = [ open-sunsama.desktop ];
		};
}
