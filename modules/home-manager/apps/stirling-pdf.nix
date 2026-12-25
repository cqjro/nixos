{ ... }:
{
	# Stirling-PDF as a desktop app (Tauri shell around a bundled jlink JRE), not
	# the `stirling-pdf` web server: these hosts only need it as a local tool and
	# nothing here should listen on a port. nixpkgs builds it from source, so
	# build it on THEOCIDE (docs/agents/workflow.md).
	flake.modules.homeManager."stirling-pdf" = { pkgs, ... }: {
		home.packages = [ pkgs.stirling-pdf-desktop ];
	};
}
