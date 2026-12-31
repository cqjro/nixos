{ ... }:
let
	# ---- tunables ------------------------------------------------------------
	# Open Sunsama (https://github.com/kaijiabo/open-sunsama), a daily planner and
	# time-blocking task manager with a REST API, an MCP server and calendar sync.
	# Custom non-commercial license: personal use is fine. Built from source (no
	# published image): see ./_open-sunsama/package.nix. Version, hostnames and ports
	# are shared with the desktop client and the MCP registration through
	# ./_open-sunsama/config.nix.
	cfg = import ./_open-sunsama/config.nix;

	appUser = "open-sunsama";
	dbName = "opensunsama"; # database and role (no hyphen: it would need quoting everywhere)
	dataDir = "/var/lib/open-sunsama"; # holds the three credential files below; the human creates them root:root 0600 (systemd LoadCredential reads them as root)

	# The tunnel UUID from `cloudflared tunnel create open-sunsama` (an identifier, not
	# a secret: the credentials JSON is). The DNS routes for both hostnames are in the
	# README ("Open Sunsama"). Until the credentials JSON exists the tunnel unit is
	# skipped (see the condition below).
	tunnelId = "60fa646d-01f8-4da3-bc56-bcd096035d86";
	tunnelCredentials = "/var/lib/cloudflared/open-sunsama.json";
in
{
	flake.modules.nixos."open-sunsama" = { pkgs, lib, config, ... }:
	let
		os = pkgs.callPackage ./_open-sunsama/package.nix { };

		# Browser origins the API answers with credentials: the web app, and the
		# desktop client's webview (tauri://localhost on Linux and macOS,
		# http://tauri.localhost on Windows). /mcp, /oauth and /.well-known answer
		# every origin by design (upstream), and authenticate every request.
		corsOrigins = lib.concatStringsSep "," [ cfg.webUrl "tauri://localhost" "http://tauri.localhost" ];

		# The three secrets arrive as systemd credentials (copies readable only by
		# this unit) and are put into the process environment here, never into the
		# store, a command line or an Environment= line. JWT_SECRET must not be empty:
		# upstream falls back to a published development secret when it is unset.
		start = pkgs.writeShellScript "open-sunsama-api-start" ''
			set -eu
			d="$CREDENTIALS_DIRECTORY"
			JWT_SECRET="$(cat "$d/jwt-secret")"
			CALENDAR_ENCRYPTION_KEY="$(cat "$d/calendar-key")"
			db_password="$(cat "$d/db-password")"
			if [ -z "$JWT_SECRET" ] || [ -z "$CALENDAR_ENCRYPTION_KEY" ] || [ -z "$db_password" ]; then
				echo "open-sunsama: a credential file in ${dataDir} is empty" >&2
				exit 1
			fi
			# The password goes in PGPASSWORD, not in the URL: pg-boss logs the first 50
			# characters of DATABASE_URL, which would put the start of it in the journal.
			# Both of upstream's Postgres clients (postgres.js and pg) read PGPASSWORD.
			export JWT_SECRET CALENDAR_ENCRYPTION_KEY
			export PGPASSWORD="$db_password"
			export DATABASE_URL="postgresql://${dbName}@127.0.0.1:${toString config.services.postgresql.settings.port}/${dbName}"
			exec ${os.api}/bin/open-sunsama-api
		'';
	in
	{
		# ---- database ----------------------------------------------------------
		# The shared PostgreSQL (MENTICIDE already runs one for linkwarden, miniflux and
		# paperless): a dedicated database and role. Upstream's own compose file
		# ships a second Postgres container; a dedicated database costs a few MB, not
		# a container and a second set of backups. The role signs in over loopback TCP with
		# a password: the unix socket would need no password, but upstream's postgres.js
		# client cannot parse a socket path out of DATABASE_URL.
		services.postgresql = {
			enable = true;
			ensureDatabases = [ dbName ];
			ensureUsers = [{ name = dbName; ensureDBOwnership = true; }];
		};

		# Sets the role's password from the credential file (the value never goes
		# through a command line: psql reads it from the environment). Runs on every
		# boot, so replacing the file and restarting both units rotates it.
		systemd.services.open-sunsama-db-password = {
			description = "Set the Open Sunsama database role's password";
			wantedBy = [ "multi-user.target" ];
			after = [ "postgresql-setup.service" ];
			requires = [ "postgresql-setup.service" ];
			before = [ "open-sunsama-api.service" ];
			unitConfig.ConditionPathExists = "${dataDir}/db-password";
			path = [ config.services.postgresql.finalPackage ];
			environment.PGPORT = toString config.services.postgresql.settings.port;
			serviceConfig = {
				Type = "oneshot";
				RemainAfterExit = true;
				User = "postgres";
				Group = "postgres";
				LoadCredential = "db-password:${dataDir}/db-password";
			};
			script = ''
				set -eu
				OS_DB_PASSWORD="$(cat "$CREDENTIALS_DIRECTORY/db-password")"
				[ -n "$OS_DB_PASSWORD" ] || { echo "open-sunsama: db-password is empty" >&2; exit 1; }
				export OS_DB_PASSWORD
				# no heredoc: a Nix indented string keeps these tabs, so a terminator
				# would not sit at column 0
				printf '%s\n' '\getenv pw OS_DB_PASSWORD' "ALTER ROLE ${dbName} PASSWORD :'pw';" \
					| psql -d postgres -v ON_ERROR_STOP=1
			'';
		};

		# ---- the API -----------------------------------------------------------
		users.users.${appUser} = {
			isSystemUser = true;
			group = appUser;
			home = dataDir;
			createHome = true;
		};
		users.groups.${appUser} = {};

		systemd.services.open-sunsama-api = {
			description = "Open Sunsama API (tasks, calendar sync, MCP)";
			wantedBy = [ "multi-user.target" ];
			after = [ "network-online.target" "postgresql-setup.service" "open-sunsama-db-password.service" ];
			wants = [ "network-online.target" ];
			requires = [ "postgresql-setup.service" "open-sunsama-db-password.service" ];
			# Skipped (not failed) until the human has created the three files.
			unitConfig.ConditionPathExists = [
				"${dataDir}/jwt-secret"
				"${dataDir}/calendar-key"
				"${dataDir}/db-password"
			];
			environment = {
				NODE_ENV = "production";
				PORT = toString cfg.apiPort;
				LISTEN_HOST = "127.0.0.1"; # patched in; upstream listens on every interface
				# Public URLs: the OAuth issuer and resource (what MCP clients compare
				# byte for byte), email links, CORS and the consent screen use them.
				API_URL = cfg.apiUrl;
				WEB_APP_URL = cfg.webUrl;
				FRONTEND_URL = cfg.webUrl;
				CORS_ORIGIN = corsOrigins;
				# Applies the SQL migrations in the package on every start.
				MIGRATE_ON_START = "true";
				MIGRATIONS_DIR = "${os.api}/lib/open-sunsama/drizzle";
				# Closes /auth/register once the first account exists (patched in).
				SINGLE_USER = "true";
				# Redis (WebSocket fan-out between replicas) is optional: with REDIS_URL
				# unset events are broadcast directly, which is right for one process.
				# Email needs a Resend key, so it stays off; so does password reset by email.
				EMAIL_WORKERS_ENABLED = "false";
				NODE_OPTIONS = "--max-old-space-size=384";
			};
			serviceConfig = {
				ExecStart = start;
				User = appUser;
				Group = appUser;
				LoadCredential = [
					"jwt-secret:${dataDir}/jwt-secret"
					"calendar-key:${dataDir}/calendar-key"
					"db-password:${dataDir}/db-password"
				];
				Restart = "on-failure";
				RestartSec = "10s";

				# MENTICIDE has 7.6 GiB shared with T3 Code (~3.9 GiB): idle this is
				# ~330 MB resident, so cap it well above that and below a runaway.
				MemoryHigh = "576M";
				MemoryMax = "768M";
				CPUWeight = 50;
				TasksMax = 256;

				# Hardening. It needs the network (Google/Outlook/iCloud/CalDAV, the
				# database on loopback) and V8 needs writable+executable memory.
				ProtectSystem = "strict";
				ProtectHome = true;
				PrivateTmp = true;
				PrivateDevices = true;
				NoNewPrivileges = true;
				CapabilityBoundingSet = "";
				ProtectKernelTunables = true;
				ProtectKernelModules = true;
				ProtectKernelLogs = true;
				ProtectControlGroups = true;
				ProtectClock = true;
				ProtectHostname = true;
				RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
				RestrictNamespaces = true;
				RestrictRealtime = true;
				RestrictSUIDSGID = true;
				LockPersonality = true;
				SystemCallArchitectures = "native";
				SystemCallFilter = [ "@system-service" "~@privileged" ];
				UMask = "0077";
			};
		};

		# ---- the web app ---------------------------------------------------------
		# Static files: nginx (its own hardened user) serves the immutable store path.
		# add_header in a location replaces every inherited one (the NixOS gixy check
		# rejects that), so each block repeats the shared set.
		services.nginx = {
			enable = true;
			virtualHosts.${cfg.webHost} =
			let
				headers = ''
					add_header X-Content-Type-Options "nosniff" always;
					add_header X-Frame-Options "DENY" always;
					add_header Referrer-Policy "same-origin" always;
				'';
			in
			{
				listen = [{ addr = "127.0.0.1"; port = cfg.webPort; }];
				root = os.web;
				extraConfig = headers;
				# TODO-remove: phones (iOS above all) use this web app as an installed PWA
				# because upstream has no native app that can talk to a self-hosted server
				# (docs/agents/upstream-registry.md, row 18; README, "PWA on phones"). If a
				# usable iOS app appears, the PWA subsection changes; the cache rules below
				# stay, they are right for the browser too.
				# SPA: unknown paths are client-side routes (the PWA's start_url, /app,
				# is one). Everything not matched below (the web manifest, icons) is
				# revalidated on every load: store files carry a 1970 Last-Modified, which
				# lets a browser keep a heuristic copy of an old icon or manifest for years.
				locations."/" = {
					tryFiles = "$uri $uri/ /index.html";
					extraConfig = headers + ''
						add_header Cache-Control "no-cache";
					'';
				};
				# Hashed build output never changes; the entry points do.
				locations."/assets/".extraConfig = headers + ''
					add_header Cache-Control "public, max-age=31536000, immutable";
				'';
				locations."= /index.html".extraConfig = headers + ''
					add_header Cache-Control "no-cache";
				'';
				locations."= /sw.js".extraConfig = headers + ''
					add_header Cache-Control "no-cache";
				'';
			};
		};

		# ---- public hostnames ----------------------------------------------------
		# Both go through one tunnel. The API host carries /mcp, /oauth and the
		# WebSocket: every request there is authenticated by the API itself (JWT, API
		# key or OAuth token), /auth/register is closed after the first account
		# (SINGLE_USER), and only the unauthenticated discovery and login endpoints
		# answer anonymous callers. Put Cloudflare Access in front of the web host
		# only if you also keep this host reachable for agents.
		services.cloudflared.tunnels.${tunnelId} = {
			credentialsFile = tunnelCredentials;
			default = "http_status:404";
			ingress = {
				${cfg.webHost} = "http://127.0.0.1:${toString cfg.webPort}";
				${cfg.apiHost} = "http://127.0.0.1:${toString cfg.apiPort}";
			};
		};
		# The tunnel unit only makes sense once the credentials JSON exists.
		systemd.services."cloudflared-tunnel-${tunnelId}".unitConfig.ConditionPathExists = tunnelCredentials;
	};
}
