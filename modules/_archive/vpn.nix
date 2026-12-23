# Archived from modules/system/vpn.nix
#
# Archived because the only user, the UofT VPN (an imperative NetworkManager
# profile, deleted on THEOCIDE on 2026-12-23), is gone. It was added in
# August 2025 for that VPN: openconnect, openconnect-sso and gpclient, plus a
# system-wide OPENSSL_CONF enabling UnsafeLegacyRenegotiation (which weakened
# TLS renegotiation for every OpenSSL program on the host).
#
# If integrated, this file belongs at modules/system/vpn.nix (auto-imported by
# import-tree) and installs the VPN clients on the hosts that import it.
#
# To reintegrate:
#   1. Move the file back:  git mv modules/_archive/vpn.nix modules/system/vpn.nix
#   2. Uncomment the nixpkgs-openconnect-sso and openconnect-sso inputs in
#      flake.nix and re-lock (nix flake lock).
#   3. Add the fragment to the module list of each target host in
#      modules/hosts/host.nix (it was on THEOCIDE and REGICIDE, after
#      networking):
#        inputs.self.modules.nixos.vpn
#   4. Rebuild the host with ./rebuild.sh (or nixos-rebuild switch --flake ".#<HOST>").
#      The NetworkManager openconnect/openvpn plugins stay in
#      modules/essentials/networking.nix and are not part of this module.
{ inputs, ... }:
let
	openconnectSso = inputs.openconnect-sso.packages.x86_64-linux.openconnect-sso;
in
{
	flake.modules.nixos.vpn = { pkgs, ... }: {
		environment.systemPackages = with pkgs; [
			openconnect
			openconnectSso
			gpclient
		];

		# Create a custom openssl config file
		environment.etc."ssl/openssl_legacy.cnf".text = ''
			openssl_conf = openssl_init

			[openssl_init]
			ssl_conf = ssl_sect

			[ssl_sect]
			system_default = system_default_sect

			[system_default_sect]
			Options = UnsafeLegacyRenegotiation
		'';

		# Set the environment variable to use it
		environment.variables = {
			OPENSSL_CONF = "/etc/ssl/openssl_legacy.cnf";
		};
	};
}