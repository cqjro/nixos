{ ... }:
{
	flake.modules.nixos.tailscale = { config, ... }: {
		services.tailscale.enable = true;

		# keep the CLI on the same build the service runs
		environment.systemPackages = [ config.services.tailscale.package ];
	};
}
