{ ... }:
{
	# Stirling-PDF as a desktop app (Tauri shell around a bundled jlink JRE), not
	# the `stirling-pdf` web server: these hosts only need it as a local tool and
	# nothing here should listen on a port. nixpkgs builds it from source, so
	# build it on THEOCIDE (docs/agents/workflow.md).
	flake.modules.homeManager."stirling-pdf" = { pkgs, ... }: {
		home.packages = [
			# GTK3 on Wayland always draws its own title bar (GTK_CSD=0 is only
			# honoured under X11), so run the app through XWayland, where the
			# compositor draws the decoration and Hyprland/niri draw none.
			# A look preference, not a registry workaround: drop the wrapper (use
			# pkgs.stirling-pdf-desktop directly) if XWayland rendering gets worse or
			# the title bar becomes acceptable.
			(pkgs.symlinkJoin {
				name = "stirling-pdf-desktop-no-csd";
				paths = [ pkgs.stirling-pdf-desktop ];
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
						sed -i "s|${pkgs.stirling-pdf-desktop}|$out|g" "$f"
					done
				'';
				inherit (pkgs.stirling-pdf-desktop) meta;
			})
		];
	};
}
