{ ... }:
let
	# ---- tunables ----------------------------------------------------------
	# https://github.com/biolend83/tubehaus (AGPL-3.0, one maintainer, beta).
	# The server and web images are released together and must stay on the same
	# version. YouTube changes often, so when videos stop playing the first fix
	# is a bump: check the release notes, change `version`, rebuild, switch.
	version = "2.10.0";
	serverImage = "ghcr.io/biolend83/tubehaus:${version}";
	webImage = "ghcr.io/biolend83/tubehaus-web:${version}";
	# PO-token provider for yt-dlp (live streams only). Upstream does not publish
	# versioned tags that track the server, so this follows `latest` like its compose file.
	bgutilImage = "docker.io/brainicism/bgutil-ytdlp-pot-provider:latest";

	hostname = "tube.cqjro.ca";
	port = 8092; # free: glance 8081, homepage 8082, linkwarden 8083, miniflux 8084, reactflux 8085, abt 8086, t3code 8088, ntfy 8089, beszel 8090, paperless 8091
	dataDir = "/var/lib/tubehaus"; # data/ (library, accounts, config) and warp/ (WARP registration)

	# ---- what the tunnel may carry -----------------------------------------
	# The tunnel exists to sync the library with the TubeHaus apps (a few KB of
	# JSON), never to carry video: Cloudflare's CDN terms restrict serving video
	# that is not hosted on a Cloudflare service, and whether Tunnel counts is
	# unsettled (README, "TubeHaus"). So cloudflared forwards only the exact
	# endpoints the apps call to sync (ServerSync.kt / RecSync.kt upstream) and
	# answers 404 to the rest: the web app, /api/v1/*, /companion/*, /api/p/hls,
	# /api/p/dash, /api/p/live, /vi, /yt/dl, /yt/saved/file and /yt/cast. This is
	# a Go (RE2) regex over the request path, so it is anchored and has no
	# lookahead. If a new app version needs another endpoint, sync reports an
	# error and this list is where to add it.
	syncPath = "^/api/p/(health|auth/me|yt/(export|import|hist/del|list|mstate|pos|sub|watched|block|rec|rec/(merge|reset|sig)|pl/(new|del|move|rename)))/?$";

	# ---- playlist sync (modules/scripts/tubehaus_sync.py) ------------------
	syncUser = "tubehaus-sync";
	syncDir = "/var/lib/tubehaus-sync"; # holds `password` (the TubeHaus account's password), 0600
	# The TubeHaus account the sync signs in as: the one made on first start
	# (README: "TubeHaus first start"). 3-24 characters of a-z, 0-9 and _.
	syncAccount = "cqjro";
	# One job = one TubeHaus playlist plus the rule that fills it. Add another
	# entry for another playlist; see the header of tubehaus_sync.py for every field.
	syncJobs = [
		{
			name = "subscriptions-queue";
			playlist = "Subscriptions Queue";
			source = "subscriptions";
			lookback_hours = 24;
			exclude_shorts = true;
			exclude_live = true;
			newest_first = true;
		}
	];
in
{
	flake.modules.nixos.tubehaus = { pkgs, lib, ... }:
	let
		syncConfig = pkgs.writeText "tubehaus-sync.json" (builtins.toJSON {
			url = "http://127.0.0.1:${toString port}";
			username = syncAccount;
			jobs = syncJobs;
		});
	in
	{
		# ---- containers ----------------------------------------------------
		# TubeHaus is a Python server plus the Cloudflare WARP client (proprietary,
		# needs CAP_NET_ADMIN), yt-dlp + deno and whisper.cpp, shipped as one image;
		# it is not packaged in nixpkgs, so it runs from upstream's images (rootful
		# podman: WARP needs root inside the container; its routing changes stay in
		# the container's own network namespace, never the host's).
		#
		# Three containers share ONE network namespace (like upstream's compose file):
		#   tubehaus        server on :3010 + WARP proxy on :40000   (publishes the port)
		#   tubehaus-web    Caddy + the web app on :8080, routes to 127.0.0.1:3010
		#   tubehaus-bgutil PO-token provider on :4416, found by yt-dlp on 127.0.0.1
		# Only 127.0.0.1:${toString port} is published on the host; cloudflared reaches it there.
		#
		# DO NOT set TUBEHAUS_AUTH or any server-setting variable here (HT_NAME,
		# HT_ACCOUNTS, HT_MAX_ACCOUNTS, HT_GUESTS, HT_PUBLIC_MODE, HT_SAVED_MAX_GB,
		# HT_SUB_LANG, HT_OIDC_*, ...): any of them makes the server skip its
		# first-start setup code and settings page, and a fixed TUBEHAUS_AUTH=accounts
		# lets the first stranger to open the address make the owner account. The
		# choices are made once on the first-start page and live in /data/config.json.
		virtualisation.podman = {
			enable = true;
			autoPrune = {
				enable = true;
				flags = [ "--all" ]; # old version tags after a bump
			};
		};
		virtualisation.oci-containers.backend = "podman";

		virtualisation.oci-containers.containers = {
			tubehaus = {
				image = serverImage;
				ports = [ "127.0.0.1:${toString port}:8080" ];
				environment = {
					HT_PUBLIC_URL = "https://${hostname}"; # must be exactly what the browser opens
					HT_VID_PREFETCH = "4";
				};
				volumes = [
					"${dataDir}/data:/data"
					"${dataDir}/warp:/var/lib/cloudflare-warp"
				];
				extraOptions = [
					"--cap-add=NET_ADMIN" # WARP sets up its own routing (inside this container only)
					"--init" # reaps yt-dlp/ffmpeg helper processes
					"--health-cmd=curl -fsS -m 5 http://127.0.0.1:3010/api/p/health"
					"--health-interval=30s"
					"--health-timeout=10s"
					"--health-start-period=90s"
					"--health-retries=3"
				];
			};

			tubehaus-web = {
				image = webImage;
				dependsOn = [ "tubehaus" ];
				environment = {
					TUBEHAUS_SITE = ":8080"; # plain HTTP: TLS is Cloudflare's
					TUBEHAUS_SERVER = "127.0.0.1:3010"; # same network namespace as the server
					# TUBEHAUS_AUTH stays at the image default "auto": the server decides
					# (accounts once set up), and Caddy asks it about every request.
				};
				extraOptions = [ "--network=container:tubehaus" ];
			};

			tubehaus-bgutil = {
				image = bgutilImage;
				dependsOn = [ "tubehaus" ];
				extraOptions = [ "--network=container:tubehaus" ];
			};
		};

		# Containers that borrow tubehaus's network namespace lose it when it is
		# restarted, so restart them with it. First start pulls ~2 GB of images.
		# nixpkgs' oci-containers module sets TimeoutStartSec = 0 (no limit) on
		# every container unit, so a plain value here is a conflicting definition
		# (the MENTICIDE eval fails); mkForce keeps a bounded wait instead of a
		# switch that can hang forever on an unreachable registry.
		systemd.services = {
			"podman-tubehaus".serviceConfig.TimeoutStartSec = lib.mkForce "20min";
			"podman-tubehaus-web" = {
				partOf = [ "podman-tubehaus.service" ];
				serviceConfig.TimeoutStartSec = lib.mkForce "20min";
			};
			"podman-tubehaus-bgutil" = {
				partOf = [ "podman-tubehaus.service" ];
				serviceConfig.TimeoutStartSec = lib.mkForce "20min";
			};
		};

		systemd.tmpfiles.rules = [
			"d ${dataDir} 0700 root root -"
			"d ${dataDir}/data 0700 root root -"
			"d ${dataDir}/warp 0700 root root -"
			"d ${syncDir} 0700 ${syncUser} ${syncUser} -"
		];

		# ---- public hostname -----------------------------------------------
		services.cloudflared.tunnels."17734bc8-6f77-4b81-813f-3d3b94233170" = {
			credentialsFile = "/var/lib/cloudflared/tubehaus.json";
			default = "http_status:404";
			# Only the library-sync API goes through the tunnel (see `syncPath`):
			# everything else, including every route that carries video, gets
			# the 404 above. The web UI stays on 127.0.0.1:${toString port}.
			ingress = {
				"${hostname}" = {
					service = "http://127.0.0.1:${toString port}";
					path = syncPath;
				};
			};
		};

		# ---- playlist sync -------------------------------------------------
		# Counterpart of the `youtube` module's sync_playlist.py, but for TubeHaus
		# playlists: reads TubeHaus's own Subscriptions feed (no Google OAuth, no
		# Data API quota) and edits playlists through its personal API on the
		# loopback port, signed in as the owner account. It skips quietly until
		# the password file exists.
		users.users.${syncUser} = {
			isSystemUser = true;
			group = syncUser;
			home = syncDir;
			createHome = true;
		};
		users.groups.${syncUser} = {};

		systemd.services.tubehaus-playlist-sync = {
			description = "Fill TubeHaus playlists from their rules (tubehaus_sync.py)";
			after = [ "podman-tubehaus-web.service" ];
			unitConfig.ConditionPathExists = "${syncDir}/password";
			serviceConfig = {
				Type = "oneshot";
				User = syncUser;
				Group = syncUser;
				# Script and job list are Nix-managed; only the password lives on disk.
				LoadCredential = "password:${syncDir}/password";
				ExecStart = "${pkgs.python3}/bin/python3 ${../scripts/tubehaus_sync.py} --config ${syncConfig} --password-file %d/password";

				# Hardening: it only talks to the loopback port and writes nothing.
				ProtectSystem = "strict";
				ProtectHome = true;
				PrivateTmp = true;
				PrivateDevices = true;
				NoNewPrivileges = true;
				CapabilityBoundingSet = "";
				RestrictAddressFamilies = [ "AF_INET" "AF_INET6" ];
				# 127.0.0.1:${toString port} is a podman port mapping: the kernel rewrites
				# the destination to the container's address on podman's default bridge
				# (10.88.0.0/16) before this filter sees the packet, so "localhost" alone
				# blocks every request (it times out). Allow that bridge too.
				IPAddressDeny = "any";
				IPAddressAllow = [ "localhost" "10.88.0.0/16" ];
			};
		};

		systemd.timers.tubehaus-playlist-sync = {
			description = "Run tubehaus-playlist-sync periodically";
			wantedBy = [ "timers.target" ];
			timerConfig = {
				# TubeHaus refreshes its feed when it is older than 15 minutes, so this
				# only costs a few local requests: no quota to ration.
				OnBootSec = "10m";
				OnUnitActiveSec = "30m";
				Persistent = true;
			};
		};
	};
}
