{ inputs, ... }:
{
	flake.modules.nixos."THEOCIDE" = { pkgs, ... }: {
		# Home-Manager
		home-manager = {
			extraSpecialArgs = { inherit inputs; };
			users.cairo = { ... }: {
				imports = with inputs.self.modules.homeManager;
					[
						THEOCIDE
						THEOCIDE-monitors
						environment
						hyprland
						niri
						mpv
						sioyek
						zathura
						gtk
						xdg-desktop-entries
						walker
						noctalia-shell
						desktop-packages
						zsh
						ghostty
						git
						nvim
						ncspot
						starship
						yazi
						zoxide
						bat
						btop
						opencode
						dwsim
						nom
						rss-sync
						terminal-packages
						discord
						inputs.self.modules.homeManager."mcp-servers"
						inputs.self.modules.homeManager."claude-code"
						inputs.self.modules.homeManager."github-cli"
						inputs.self.modules.homeManager."t3code"
					zen-browser
					nemo
					github-web-styling
					google-web-styling
					brave-web-styling
					youtube-web-styling
					reddit-web-styling
					instagram-web-styling
						nixpkgs-web-styling
						wikipedia-web-styling
						# claude-web-styling  # disabled until the Claude styling is fixed (see TODO.md); the fragment is kept
						calibre
						inputs.self.modules.homeManager."stirling-pdf"
					apps-packages
					proton-apps
					tubehaus-app
					open-sunsama
					xodus-nexus
					learnharness
					keyring
					nixdatifier
					inputs.self.modules.homeManager."3d-printing"
					latex
					languages-packages
					xremap
					spicetify
					millennium
				];
			};
			useUserPackages = true;
			useGlobalPkgs = true;
			backupFileExtension = "backup";
			# Plasma sessions (Bigscreen, Plasma) rewrite ~/.gtkrc-2.0 and similar
			# files over Home Manager's links; without this a stale .backup from an
			# earlier session makes the next activation fail.
			overwriteBackup = true;
		};

		services.seatd = {
			enable = true; # required for steam boot?
		};

		# millennium-themed steam client; set to false for an untouched client
		manifest.enableMillennium = true;
		# spicetify-patched spotify client; set to false for an untouched client
		manifest.enableSpicetify = true;

		# Boot Loader
		boot.loader.efi.canTouchEfiVariables = true;
		boot.loader.grub = {
			enable = true;
			devices = [ "nodev" ];
			efiSupport = true;
			useOSProber = true;
			gfxmodeEfi = "2560x1440";
			fontSize = 50;
		};

		# Use latest kernel
		boot.kernelPackages = pkgs.linuxPackages_latest;

		networking.hostName = "THEOCIDE"; # Define your hostname.
		networking.nftables.enable = true;

		# LocalSend (the app and the Noctalia mera/localsend plugin) discovers peers
		# by UDP multicast and receives over HTTPS, both on 53317.
		networking.firewall.allowedTCPPorts = [ 53317 ];
		networking.firewall.allowedUDPPorts = [ 53317 ];

		# The Noctalia tailscale panel (rylos/tailnet) runs `tailscale up|down|set`
		# as the desktop user, which needs operator rights on the daemon. Applied by
		# tailscaled-set when the daemon starts.
		services.tailscale.extraSetFlags = [ "--operator=cairo" ];

		services.resolved.enable = true; # apparently this fixes slow steam downloads

		# Select Internationalisation properties
		i18n.defaultLocale = "en_CA.UTF-8";

		nix.settings.auto-optimise-store = true; # if this takes too long then switch to periodic
		# nix.optimise.automatic = true;
		# nix.optimise.dates = [ "03:45" ];

		# Automatic Garbage Collection
		# nix.gc = {
		# 	automatic = true;
		# 	dates = "weekly";
		# 	options = "--delete-older-than 30d";
		# };

		environment.sessionVariables = {
			GTK_CSD = "0";
		};

		services.udisks2.enable = true;
		services.gvfs.enable = true; # for automatic usb mounting

		services.udev.packages = with pkgs; [ mtkclient ];

		# TODO-remove: nixpkgs' fastmcp 3.4.7 (used by mcp-nixos, home-manager/ai-tools/
		# mcp-servers.nix) fails its own test suite on the 2026-12-28 nixpkgs
		# (test_oauth_proxy_storage::test_storage_data_structure), so skip its tests.
		# A system overlay, because home-manager uses the global pkgs.
		# See docs/agents/upstream-registry.md row 22.
		nixpkgs.overlays = [
			(final: prev: {
				pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
					(pyfinal: pyprev: {
						fastmcp = pyprev.fastmcp.overridePythonAttrs { doCheck = false; };
					})
				];
			})
		];

		fonts.packages = with pkgs; [
			nerd-fonts.jetbrains-mono
			nerd-fonts.meslo-lg
			corefonts
			vista-fonts
			font-awesome
		];

		# List packages installed in system profile.
		environment.systemPackages = with pkgs; [
			wget # pulls data from web servers
			vim # default editor
			kitty # default terminal for hyprland
			wireplumber
			# Parsec client (unfree, allowed in essentials/nixpkgs.nix). Registry row 19.
			# TODO-remove: nixpkgs fetches the .deb from a web.archive.org snapshot, which
			# answers HTTP 429 and fails every THEOCIDE build; fetch from the vendor instead.
			# The vendor URL is a rolling file (nixpkgs pinned 150_97c; 2026-12-30 it
			# serves 150-104a): when Parsec ships a new build the pinned `hash` fails the
			# build and must be bumped together with `version`.
			(parsec-bin.overrideAttrs (_: {
				version = "150_104a";
				src = fetchurl {
					url = "https://builds.parsec.app/package/parsec-linux.deb";
					hash = "sha256-yKRAdxPXLcscWfCCl36B4bno/9Z50GZogs3kyKCCHdI=";
				};
			}))
		];

		system.stateVersion = "25.05"; # Did you read the comment?
	};
}
