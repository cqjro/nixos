# Archived from modules/home-manager/apps/packages.nix (the `remmina # remote
# desktop on linux` line of the `apps-packages` bag, now its own fragment).
#
# Archived because it is no longer used and its tray applet showed up in the
# Noctalia bar.
#
# If integrated, this file belongs at modules/home-manager/apps/remmina.nix
# (auto-imported by import-tree) and installs the Remmina remote desktop client
# for the user.
#
# To reintegrate:
#   1. Move the file back:  git mv modules/_archive/remmina.nix modules/home-manager/apps/remmina.nix
#   2. Add `remmina` to the home-manager `imports` list (`with
#      inputs.self.modules.homeManager`) in each target host's machine.nix; it
#      was on THEOCIDE (modules/hosts/THEOCIDE/machine.nix) and REGICIDE
#      (modules/hosts/REGICIDE/machine.nix) through `apps-packages`.
#      Or, for a single host, put `remmina` straight into its home.packages.
#   3. Rebuild the host with ./rebuild.sh (or nixos-rebuild switch --flake ".#<HOST>").
#      Its saved connections live in ~/.local/share/remmina and
#      ~/.config/remmina, outside the repo, and are untouched by archiving.
{ ... }:
{
	flake.modules.homeManager.remmina = { pkgs, ... }: {
		home.packages = with pkgs; [
			remmina # remote desktop on linux
		];
	};
}
