{ ... }:
let
	# ---- tunables ----------------------------------------------------------
	# https://github.com/linuxserver/docker-obsidian (GPL-3.0; LinuxServer.io
	# rebuilds it weekly; x86-64 and arm64). It streams Obsidian's real desktop
	# app (an Electron AppImage in a Selkies/Wayland session) to the browser, so
	# Obsidian's own vault switcher works. Pinned by digest: the manifest-list
	# digest of v1.15.1-ls158 (published 2026-12-20). To bump: pick a release on
	# https://github.com/linuxserver/docker-obsidian/pkgs/container/obsidian, copy
	# its tag and the digest of the tag's manifest list, rebuild, switch.
	#
	# Not used: ghcr.io/sytone/obsidian-remote. It documents /vaults, but its
	# ghcr.io image was last published in 2022 (the 2025 builds went to Docker
	# Hub only) and its Dockerfile pins Obsidian 1.8.10.
	image = "ghcr.io/linuxserver/obsidian:v1.15.1-ls158@sha256:c7a5103a72a16119bf3fd96278cbd8d0dd121e572d7b56523be589f5646977a5";

	port = 8093; # free: glance 8081 .. tubehaus 8092 (see docs/agents/module-recipes.md)
	dataDir = "/var/lib/obsidian";
	vaultsDir = "${dataDir}/vaults"; # one directory per vault, mounted at /vaults
	configDir = "${dataDir}/config"; # the container's $HOME: Obsidian's app config and vault list
	passwordFile = "${dataDir}/password"; # basic-auth password, created by hand (README), 0600

	# Fixed so the container's PUID/PGID can name the same owner as the files on
	# disk (a system user's uid is otherwise only assigned at activation, too
	# late for an eval-time value). Above the dynamic system range (400-999) and
	# below nothing else on the host.
	uid = 3001;
	user = "obsidian";

	# ---- resource caps -----------------------------------------------------
	# MENTICIDE is a 7.6 GiB, 2-core box that t3code already fills, so the
	# desktop is capped twice: by an `obsidian.slice` (the unit and the
	# container both sit in it, so the image pull is covered too) and by podman's own flags on the
	# container (still enforced if the slice is ever not the parent). Estimates
	# (not measured, no podman where this was written): ~0.4 GiB idle, 0.6-1 GiB
	# with a vault open, a few percent of one core when the screen is still and
	# up to ~1 core while it is being drawn and encoded in software.
	memHigh = "1G";
	memMax = "1536M";
	memSwapMax = "512M";
	cpuQuota = "150%"; # of 400% (2 cores, 4 threads); CPUWeight keeps t3code first under contention
in
{
	flake.modules.nixos.obsidian = { config, lib, pkgs, ... }: {
		# ---- user and data -------------------------------------------------
		users.users.${user} = {
			isSystemUser = true;
			inherit uid;
			group = user;
			home = dataDir;
			createHome = true;
		};
		users.groups.${user}.gid = uid;

		systemd.tmpfiles.rules = [
			"d ${vaultsDir} 0700 ${user} ${user} -"
			"d ${configDir} 0700 ${user} ${user} -"
		];

		# ---- container -----------------------------------------------------
		virtualisation.podman.enable = true;
		virtualisation.oci-containers.backend = "podman";

		virtualisation.oci-containers.containers.obsidian = {
			inherit image;
			autoStart = false; # on demand: sudo systemctl start podman-obsidian (README)
			# Loopback only, and the container's HTTPS port: this image requires a
			# secure context (WebCodecs), so plain HTTP (3000) is not published.
			# The certificate is self-signed; `tailscale serve` talks to it with
			# https+insecure and presents the real tailnet certificate (README).
			ports = [ "127.0.0.1:${toString port}:3001" ];
			environment = {
				PUID = toString uid;
				PGID = toString uid;
				TZ = if config.time.timeZone == null then "Etc/UTC" else config.time.timeZone;
				TITLE = "Obsidian";
				# HTTP basic auth on the whole UI. Without PASSWORD the image has NO
				# auth, and its web UI has a terminal with passwordless sudo, so the
				# password is mandatory here: it is read from the mounted file by the
				# image's FILE__ convention, never from the Nix store or `Environment=`.
				CUSTOM_USER = "obsidian";
				FILE__PASSWORD = "/run/secrets/obsidian-password";
			};
			volumes = [
				"${vaultsDir}:/vaults"
				"${configDir}:/config"
				"${passwordFile}:/run/secrets/obsidian-password:ro"
			];
			extraOptions = [
				"--shm-size=1g" # Electron needs it; it is a ceiling, charged to the caps below
				"--cgroup-parent=obsidian.slice"
				"--memory=${memMax}"
				"--memory-swap=2048m" # memory + swap = memMax + memSwapMax
				"--cpus=1.5"
				"--oom-score-adj=500" # if the host runs dry, this dies before t3code does
			];
		};

		systemd.slices.obsidian = {
			description = "Obsidian browser desktop (resource cap)";
			sliceConfig = {
				MemoryHigh = memHigh;
				MemoryMax = memMax;
				MemorySwapMax = memSwapMax;
				CPUWeight = 20; # default 100: t3code (system.slice) wins every contention
				CPUQuota = cpuQuota;
				TasksMax = 1024;
			};
		};

		systemd.services."podman-obsidian" = {
			serviceConfig = {
				# First start pulls ~2 GB; oci-containers sets no limit (see tubehaus.nix
				# for why mkForce), keep a bounded wait instead.
				TimeoutStartSec = lib.mkForce "20min";
				# The service itself lives in the slice too, so the image pull on a
				# first start (or after the weekly prune) is capped like the container.
				Slice = "obsidian.slice";
				# A forgotten session must not hold ~1 GiB for good: stop after 12 h.
				# A timeout counts as a failure for Restart=on-failure, so no restart.
				RuntimeMaxSec = "12h";
				Restart = lib.mkForce "no";
				# Fail with a readable message, not a podman mount error, when the
				# password file has not been created yet.
				ExecStartPre = lib.mkBefore [
					"${pkgs.runtimeShell} -c '${pkgs.gnugrep}/bin/grep -qs \"[^[:space:]]\" ${passwordFile} || { echo \"obsidian: ${passwordFile} is missing or blank; create it first (README, Obsidian)\" >&2; exit 1; }'"
				];
			};
		};
	};
}
