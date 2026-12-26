{ inputs, ... }:
let
	system = "x86_64-linux";
	pkgs = inputs.nixpkgs.legacyPackages.${system};

	# Thin CalDAV MCP server (modules/scripts/caldav-mcp.py): one file on nixpkgs'
	# own mcp/caldav/icalendar libraries instead of an unpackaged third-party
	# server (every candidate had 0-6 stars and would hold the calendar password).
	# It reads its credentials at runtime from ~/.config/caldav-mcp/credentials
	# (the human creates it, see README "Calendar and contacts"); nothing secret is in the store.
	caldav-mcp = pkgs.writers.writePython3Bin "caldav-mcp" {
		libraries = with pkgs.python3Packages; [ mcp caldav icalendar ];
		doCheck = false; # flake8 objects to the repo's tab indentation
	} (builtins.readFile ../../scripts/caldav-mcp.py);
in
{
	flake.packages.${system}.caldav-mcp = caldav-mcp;

	# Shared MCP servers (programs.mcp.servers). Consumers opt in with their own
	# enableMcpIntegration, e.g. programs.claude-code in claude-code.nix.
	flake.modules.homeManager."mcp-servers" = { pkgs, ... }: {
		programs.mcp = {
			enable = true;
			servers = {
				# real NixOS / Home Manager / nixpkgs data (packages, options,
				# versions) so agents stop guessing attribute names
				nixos = {
					command = "${pkgs.mcp-nixos}/bin/mcp-nixos";
				};
				# the self-hosted calendar on MENTICIDE (modules/server/calendar.nix).
				# Registered as plugin_hm_caldav; the read tools are allow-listed in
				# claude-code.nix, create/update prompt, delete is not registered
				# unless ALLOW_DELETE=1 is set in the credentials file.
				caldav = {
					command = "${caldav-mcp}/bin/caldav-mcp";
				};
			};
		};
	};
}
