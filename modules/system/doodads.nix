{ ... }:
{
	flake.modules.nixos.doodads = { pkgs, ... }: {
		# TODO-remove: nixpkgs' mtkclient 2.1.4.1 fails pythonMetadataCheckPhase
		# (".dist-info/METADATA specifies version '2.1.4'"), so skip that one check. An
		# overlay, because the udev rules in hosts/THEOCIDE/machine.nix use the package
		# too. See docs/agents/upstream-registry.md row 21.
		nixpkgs.overlays = [
			(final: prev: {
				mtkclient = prev.mtkclient.overrideAttrs { dontCheckPythonMetadata = true; };
			})
		];

		environment.systemPackages = with pkgs; [
			mtkclient # installing firmware, like the innioasis Y1
			rockbox-utility # open source firmware for digital audio players
			slsk-batchdl # batch installer for soulseek
			nicotine-plus # GUI for soulseek
		];
	};
}