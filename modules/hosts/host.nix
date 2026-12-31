{ inputs, ... }:
{
	flake.nixosConfigurations = let
		system = "x86_64-linux";
		overlays = [];
	in {
		THEOCIDE = inputs.nixpkgs.lib.nixosSystem {
			inherit system;
			specialArgs = { inherit inputs; };
			modules = [
				inputs.self.modules.nixos.zsh
				inputs.self.modules.nixos.hyprland
				inputs.self.modules.nixos.niri
				inputs.self.modules.nixos.nixpkgs
				inputs.self.modules.nixos.time
				inputs.self.modules.nixos.experimental-features
				inputs.self.modules.nixos."nix-gc"
				inputs.self.modules.nixos.environment
				inputs.self.modules.nixos.users
				inputs.self.modules.nixos.printing
				inputs.self.modules.nixos.dbus
				inputs.self.modules.nixos.bluetooth
				inputs.self.modules.nixos.ssh
				inputs.self.modules.nixos.networking
				inputs.self.modules.nixos.stylix
				inputs.self.modules.nixos.nvidia
inputs.self.modules.nixos.games
                       inputs.self.modules.nixos.manifest
			inputs.self.modules.nixos.openrgb
				inputs.self.modules.nixos.rss-sources
				# inputs.self.modules.nixos.android
				inputs.self.modules.nixos.waydroid
				inputs.self.modules.nixos.bigscreen
				inputs.self.modules.nixos.audio
				inputs.self.modules.nixos.ios-sideloading
				inputs.self.modules.nixos.tether
				inputs.self.modules.nixos.minecraft
				inputs.self.modules.nixos.noctalia-greeter
				inputs.self.modules.nixos.doodads
				inputs.self.modules.nixos.tailscale
				inputs.self.modules.nixos.keyring
				inputs.self.modules.nixos.claude-code-policy
				inputs.self.modules.nixos."theme-shots"
				inputs.self.modules.nixos."worktree-cleanup"
				{ worktree-cleanup.mainCheckout = "/home/cairo/.nixos"; }
				inputs.self.modules.nixos."secret-guard"
				inputs.self.modules.nixos."agent-notifications"
				{ agent-notifications.desktop = true; }
				inputs.self.modules.nixos.config-revision
				inputs.self.modules.nixos."THEOCIDE"
				inputs.self.modules.nixos."THEOCIDE-hardware"
				inputs.self.modules.nixos."THEOCIDE-monitors"
				inputs.home-manager.nixosModules.default
				inputs.stylix.nixosModules.stylix
				{ nixpkgs.overlays = overlays; }
			];
		};

		REGICIDE = inputs.nixpkgs.lib.nixosSystem {
			inherit system;
			specialArgs = { inherit inputs; };
			modules = [
				inputs.self.modules.nixos.zsh
				inputs.self.modules.nixos.hyprland
				inputs.self.modules.nixos.niri
				inputs.self.modules.nixos.nixpkgs
				inputs.self.modules.nixos.time
				inputs.self.modules.nixos.experimental-features
				inputs.self.modules.nixos."nix-gc"
				inputs.self.modules.nixos.environment
				inputs.self.modules.nixos.users
				inputs.self.modules.nixos.printing
				inputs.self.modules.nixos.dbus
				inputs.self.modules.nixos.bluetooth
				inputs.self.modules.nixos.ssh
				inputs.self.modules.nixos.networking
				inputs.self.modules.nixos.stylix
				inputs.self.modules.nixos.power-profiles
				# inputs.self.modules.nixos.android
				inputs.self.modules.nixos.audio
				inputs.self.modules.nixos.ios-sideloading
				inputs.self.modules.nixos.tether
				inputs.self.modules.nixos.keyring
			inputs.self.modules.nixos.manifest
				inputs.self.modules.nixos.rss-sources
				inputs.self.modules.nixos.noctalia-greeter
				inputs.self.modules.nixos.config-revision
				inputs.self.modules.nixos."REGICIDE"
				inputs.self.modules.nixos."REGICIDE-hardware"
				inputs.self.modules.nixos."REGICIDE-monitors"
				inputs.nixos-hardware.nixosModules.apple-t2
				inputs.home-manager.nixosModules.default
				inputs.stylix.nixosModules.stylix
				{ nixpkgs.overlays = overlays; }
			];
		};

		# MacBook Air early 2015 (4 GB): niri + Noctalia only, no Hyprland. See
		# docs/hosts/CHRONOCIDE.md.
		CHRONOCIDE = inputs.nixpkgs.lib.nixosSystem {
			inherit system;
			specialArgs = { inherit inputs; };
			modules = [
				inputs.self.modules.nixos.zsh
				inputs.self.modules.nixos.niri
				inputs.self.modules.nixos.nixpkgs
				inputs.self.modules.nixos.time
				inputs.self.modules.nixos.experimental-features
				inputs.self.modules.nixos."nix-gc"
				inputs.self.modules.nixos.environment
				inputs.self.modules.nixos.users
				inputs.self.modules.nixos.dbus
				inputs.self.modules.nixos.bluetooth
				inputs.self.modules.nixos.ssh
				inputs.self.modules.nixos.networking
				inputs.self.modules.nixos.stylix
				inputs.self.modules.nixos.power-profiles
				inputs.self.modules.nixos.manifest # spicetify reads osConfig.manifest
				inputs.self.modules.nixos.rss-sources
				inputs.self.modules.nixos.keyring
				inputs.self.modules.nixos.noctalia-greeter
				inputs.self.modules.nixos.config-revision
				inputs.self.modules.nixos."CHRONOCIDE"
				inputs.self.modules.nixos."CHRONOCIDE-hardware"
				inputs.home-manager.nixosModules.default
				inputs.stylix.nixosModules.stylix
				{ nixpkgs.overlays = overlays; }
			];
		};

		MENTICIDE = inputs.nixpkgs.lib.nixosSystem {
			inherit system;
			specialArgs = { inherit inputs; };
			modules = [
				inputs.self.modules.nixos.zsh
				inputs.self.modules.nixos.nixpkgs
				inputs.self.modules.nixos.time
				inputs.self.modules.nixos.experimental-features
				inputs.self.modules.nixos."nix-gc"
				inputs.self.modules.nixos.config-revision
				inputs.self.modules.nixos."MENTICIDE"
				inputs.self.modules.nixos."MENTICIDE-hardware"
				inputs.self.modules.nixos.tailscale
				inputs.self.modules.nixos.actual-budget
				# ABT sidecar: set services.abt-sidecar.enable = false to
				# revert budget.cqjro.ca to a direct Actual connection, or
				# services.abt-sidecar.stylixTheme = false to keep the sidecar
				# but leave Actual on its stock theme (no Stylix palette).
				inputs.self.modules.nixos.actual-budget-tweaks
				{
					services.abt-sidecar.enable = true;
					services.abt-sidecar.stylixTheme = true;
				}
				inputs.self.modules.nixos.linkwarden
				inputs.self.modules.nixos.paperless
				inputs.self.modules.nixos.beszel
				inputs.self.modules.nixos.glance
				inputs.self.modules.nixos.rss-sources
				inputs.self.modules.nixos.homepage
				inputs.self.modules.nixos.cloudflared
				inputs.self.modules.nixos.miniflux
				inputs.self.modules.nixos."miniflux-rss-sync"
				inputs.self.modules.nixos.reactflux
				inputs.self.modules.nixos.calendar
				# What the `agent` Radicale login may do (README, Calendar and
				# contacts). Flip a value and switch MENTICIDE to change it:
				# agentMayWriteHuman = false makes the agent read-only on your
				# calendars again; agentMayReadContacts = true gives it read-only
				# access to your address books (keep false for cloud agents).
				{
					calendar.agentMayWriteHuman = true;
					calendar.agentMayReadContacts = false;
				}
				inputs.self.modules.nixos.tubehaus
				inputs.self.modules.nixos."open-sunsama"
				inputs.self.modules.nixos.t3code
				inputs.self.modules.nixos."menticide-clone-ff"
				inputs.self.modules.nixos."schedule-precheck"
				inputs.self.modules.nixos."worktree-cleanup"
				{ worktree-cleanup.mainCheckout = "/var/lib/t3code/nixos"; }
				inputs.self.modules.nixos.claude-code-policy
				inputs.self.modules.nixos."secret-guard"
				inputs.self.modules.nixos."agent-notifications"
				inputs.self.modules.nixos.youtube
				inputs.self.modules.nixos.stylix
				inputs.stylix.nixosModules.stylix
				inputs.nixos-hardware.nixosModules.apple-t2
				inputs.home-manager.nixosModules.default
				{ nixpkgs.overlays = overlays; }
			];
		};
	};
}
