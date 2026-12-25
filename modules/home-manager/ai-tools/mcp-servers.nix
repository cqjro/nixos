{ ... }:
let
	openSunsama = import ../../server/_open-sunsama/config.nix;
in
{
	# Shared MCP servers (programs.mcp.servers). Consumers opt in with their own
	# enableMcpIntegration, e.g. programs.claude-code in claude-code.nix.
	flake.modules.homeManager."mcp-servers" = { pkgs, ... }:
	let
		openSunsamaPkgs = pkgs.callPackage ../../server/_open-sunsama/package.nix { };

		# Open Sunsama's stdio MCP server against the self-hosted API
		# (modules/server/open-sunsama.nix). The API key is read from a file at start,
		# so it is never in the Nix store, in this config or in an environment block
		# the agent can see; agents cannot read the file either (`Read` is denied for
		# ~/.config/open-sunsama/** in the managed policy). Create it once, after the
		# first account exists: README, "Open Sunsama". The server also logs the first
		# characters of the key to stderr at start-up, so that line is dropped.
		openSunsamaMcp = pkgs.writeShellScript "open-sunsama-mcp-run" ''
			file="''${XDG_CONFIG_HOME:-$HOME/.config}/open-sunsama/api-key"
			if [ ! -s "$file" ]; then
				echo "open-sunsama MCP: $file is missing or empty (create it from Settings -> API Keys)" >&2
				exit 1
			fi
			OPENSUNSAMA_API_KEY="$(cat "$file")"
			export OPENSUNSAMA_API_KEY
			export OPENSUNSAMA_API_URL=${openSunsama.apiUrl}
			exec ${openSunsamaPkgs.mcp}/bin/open-sunsama-mcp 2> >(${pkgs.gnugrep}/bin/grep --line-buffered -v '^API Key:' >&2)
		'';
	in
	{
		programs.mcp = {
			enable = true;
			servers = {
				# real NixOS / Home Manager / nixpkgs data (packages, options,
				# versions) so agents stop guessing attribute names
				nixos = {
					command = "${pkgs.mcp-nixos}/bin/mcp-nixos";
				};

				# daily planner (tasks, time blocks, ideas, calendar events read-only)
				open-sunsama = {
					command = "${openSunsamaMcp}";
				};
			};
		};
	};
}
