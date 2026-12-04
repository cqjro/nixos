{ ... }:
{
	flake.modules.nixos.ios-sideloading = { pkgs, inputs, ... }: {
		services.usbmuxd.enable = true;

		environment.systemPackages = with pkgs; [
			# TODO-remove: iloader from the pinned flake input (registry row 20);
			# replace with `iloader` from nixpkgs once it ships the Apple sign-in fix.
			# The fork's flake lacks `aws-lc` in buildInputs, which the nixpkgs
			# recipe has: without it `aws-lc-sys` is told to use a system AWS-LC
			# and panics (AWS_LC_SYS_USE_SYSTEM=1 ... none was found).
			(inputs.iloader.packages.${pkgs.stdenv.hostPlatform.system}.iloader.overrideAttrs (old: {
				buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.aws-lc ];
			}))
			usbmuxd
		];
	};
}