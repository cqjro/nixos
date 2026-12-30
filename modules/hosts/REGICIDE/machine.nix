{ inputs, ... }:
{
	flake.modules.nixos."REGICIDE" = { pkgs, ... }: {
		# T2 Mac Hardware Import: Apple Broadcom Wi-Fi/Bluetooth firmware, proprietary
		# and NOT in git. Pinned by hash; place the files per docs/firmware.md.
		imports = [ inputs.self.modules.nixos."t2-firmware" ];
		# UNVERIFIED: this is the hash of the copy that was committed in the 2025 git
		# history (now only in the private archive repo). If the files on the REGICIDE
		# machine differ, the importer prints the real hash: `nix run .#t2-firmware-import -- REGICIDE`.
		t2-firmware.hash = "sha256-bA/Thojm8PRCMrTwV40FhNZ++Y5pfRmPavgCNHkw+J4=";

		# Home-Manager
		home-manager = {
			extraSpecialArgs = { inherit inputs; };
			users.cairo = { ... }: {
				imports = with inputs.self.modules.homeManager;
					[
						REGICIDE
						REGICIDE-monitors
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
						nom
						terminal-packages
						discord
						discord-theme
						zen-browser
						nemo
						calibre
						inputs.self.modules.homeManager."stirling-pdf"
						apps-packages
						proton-apps
						tubehaus-app
						open-sunsama
						nixdatifier
						inputs.self.modules.homeManager."3d-printing"
						latex
						languages-packages
						xremap
						spicetify
					];
			};
			useUserPackages = true;
			useGlobalPkgs = true;
			backupFileExtension = "backup";
		};

		# Use the systemd-boot EFI boot loader.
		boot.loader.systemd-boot.enable = true;
		boot.loader.efi.canTouchEfiVariables = true;
		boot.extraModprobeConfig = "options hid-appletb-kbd mode=2"; # sets default state of touchbar

		networking.hostName = "REGICIDE"; # Define your hostname.

		# LocalSend (the app and the Noctalia mera/localsend plugin) discovers peers
		# by UDP multicast and receives over HTTPS, both on 53317.
		networking.firewall.allowedTCPPorts = [ 53317 ];
		networking.firewall.allowedUDPPorts = [ 53317 ];

		fonts.packages = with pkgs; [
			nerd-fonts.jetbrains-mono
			nerd-fonts.meslo-lg
			corefonts
			# vista-fonts
			font-awesome
		];

		# List packages installed in system profile.
		environment.systemPackages = with pkgs; [
			wget # pulls data from web servers
			vim # default editor
			kitty # default terminal for hyprland
			tiny-dfr # for macbook touchbar
			wireplumber
		];

		system.stateVersion = "25.05"; # Did you read the comment?
	};
}