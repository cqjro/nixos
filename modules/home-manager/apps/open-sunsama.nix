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
			desktop = open-sunsama.desktop;
		in {
			home.packages = [
				# GTK3 on Wayland always draws its own title bar (GTK_CSD=0 is only
				# honoured under X11), so run the app through XWayland, where the
				# compositor draws the decoration and Hyprland/niri draw none (same as
				# stirling-pdf.nix). A look preference, not a registry workaround: use
				# `desktop` directly if XWayland rendering gets worse or the title bar
				# becomes acceptable. The wrapper only adds two variables; the Rust
				# build is untouched.
				(pkgs.symlinkJoin {
					name = "open-sunsama-desktop-no-csd";
					paths = [ desktop ];
					nativeBuildInputs = [ pkgs.makeWrapper ];
					postBuild = ''
						for b in $out/bin/*; do
							wrapProgram "$b" --set GDK_BACKEND x11 --set GTK_CSD 0
						done
						# Desktop entries are symlinks into the unwrapped package; copy them
						# and point Exec at the wrapper so the app menu launches it too.
						for f in $out/share/applications/*.desktop; do
							[ -e "$f" ] || continue
							cp --remove-destination "$(readlink -f "$f")" "$f"
							sed -i "s|${desktop}|$out|g" "$f"
						done
					'';
					inherit (desktop) meta;
				})
			];
		};
}
