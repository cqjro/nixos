{ ... }:
{
	flake.modules.nixos.cloudflared = { config, ... }: {
		services.cloudflared.enable = true;

		# keep the CLI on the same build the service runs
		environment.systemPackages = [ config.services.cloudflared.package ];
	};
}
