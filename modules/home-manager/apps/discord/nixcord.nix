{ inputs, ... }:
{
	flake.modules.homeManager."discord" = {
		imports = [
			inputs.nixcord.homeModules.nixcord
			inputs.self.modules.homeManager.discord-theme
		];

		programs.nixcord = {
			enable = true;
			discord.electron.enable = true;
			# WATCH: Vesktop is Electron-based and will stop working when Discord
			# moves to its native ("Phoenix") client; nixcord already has
			# discord.phoenix.* (clientMod = "sunbird" | "equicord"). See TODO.md.
			vesktop = {
				enable = true;
				settings = {
					# Canary left Vesktop on a blank white window with the managed
					# settings linked in (2026-11-05); stable renders normally.
					discordBranch = "stable";
					staticTitle = false;
					splashTheming = true;
					# splashColor = "rgb(186, 194, 222)";
					# splashBackground = "rgb(30, 30, 46)";
					arRPC = false;
					minimizeToTray = false;
					tray = false;
				};
			};

			config = {
				useQuickCss = true;
				# frameless = true;
				plugins = {
					youtubeAdblock.enable = true;
				};
			};
		};
	};
}