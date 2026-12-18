{ ... }:
{
	flake.modules.nixos.ios-sideloading = { pkgs, ... }: {
		services.usbmuxd.enable = true;

		environment.systemPackages = with pkgs; [
			iloader
			usbmuxd
		];
	};
}