{ inputs, ... }:
let
	system = "x86_64-linux";
	pkgs = inputs.nixpkgs.legacyPackages.${system};

	host = "cal.cqjro.ca";
	# nginx is the single front door on 8096 (static web UI + /radicale/ proxy);
	# Radicale itself only listens on loopback 5232 behind it.
	port = 8096;
	radicalePort = 5232;
	# Open Sunsama's CalDAV connect form validates the login as an email address
	# (z.email), so the human's Radicale login is email-shaped. It is only a login
	# name: nothing is ever sent to it.
	humanUser = "cairo@cal.cqjro.ca";
	agentUser = "agent";
	re = pkgs.lib.escapeRegex;

	# Calino (Ivan-Malinovski/calino) is a static React/Vite CalDAV web client
	# (month/week/day/agenda, drag and drop, natural-language input, tasks, PWA).
	# Not in nixpkgs, so the source is pinned by rev (the 0.46.0 release commit),
	# like ReactFlux (modules/server/reactflux.nix). It is served from the same
	# origin as Radicale, so it needs no CORS and the browser never sees another
	# host. Bump it by changing `calinoRev`, then both hashes (build once with
	# `lib.fakeHash` and copy the hash Nix reports).
	calinoRev = "4ae58b0d5a7e4677bd290213492b4de3305031c4";
	calinoVersion = "0.46.0";
	calinoSrc = pkgs.fetchFromGitHub {
		owner = "Ivan-Malinovski";
		repo = "calino";
		rev = calinoRev;
		hash = "sha256-OQVz/XJy5I++F5xnYF2lxLzsuYp6/inkmxq8ignjUeA=";
	};
	nodejs = pkgs.nodejs_22;
	pnpm = pkgs.pnpm_10.override { nodejs-slim = pkgs.nodejs-slim_22; };
	calinoPnpmDeps = pkgs.fetchPnpmDeps {
		pname = "calino";
		version = calinoVersion;
		src = calinoSrc;
		inherit pnpm;
		fetcherVersion = 3;
		hash = "sha256-Zbd+pX9oZZ9hWJQavZTf+cTjIaCm4URngIAI1qREgn8=";
	};
	calino = pkgs.stdenv.mkDerivation {
		pname = "calino";
		version = calinoVersion;
		src = calinoSrc;
		pnpmDeps = calinoPnpmDeps;
		nativeBuildInputs = [ nodejs pnpm pkgs.pnpmConfigHook ];
		# What upstream's Dockerfile sets for a self-hosted image. SELF_HOSTED
		# only lifts the https-only guard and the hosted-site chrome; the browser
		# still talks to /radicale/ on its own https origin.
		env = {
			CALINO_SELF_HOSTED = "true";
			CALINO_BASE_PATH = "/";
			CALINO_ENABLE_SW = "false";
			VITE_SITE_URL = "https://${host}";
		};
		buildPhase = ''
			runHook preBuild
			# upstream's image bundles with vite only; typechecking is its release gate
			pnpm exec vite build
			runHook postBuild
		'';
		installPhase = ''
			runHook preInstall
			cp -r dist "$out"
			runHook postInstall
		'';
	};

	# Address books are collections next to the calendars (`<user>/<id>`; Radicale
	# cannot tell them apart by path), so the rights below separate them by id:
	# the address book every principal starts with is `contacts` (predefined
	# below) and ids starting with `contacts` are treated as address books.
	# Contacts made by a client with a random id (DAVx5 "create address book")
	# are not covered by that exclusion.
	contactsId = "contacts";

	# Radicale rights (first matching section wins; the generated INI sorts
	# sections by name, hence the numeric prefixes).
	#  - the human owns their principal, calendars and address books (D = may
	#    delete one, O = may overwrite one with a bulk import; both are off for
	#    everyone else by the two `permit_*_collection = false` settings);
	#  - `agent` (the MCP server, modules/home-manager/ai-tools/mcp-servers.nix)
	#    owns only its own principal and can READ the human's calendars, never
	#    their address books unless `calendar.agentMayReadContacts` (read only,
	#    even then). Whether it may WRITE the calendars is
	#    `calendar.agentMayWriteHuman` (default off).
	#  - everyone else is denied.
	rights = { agentMayWriteHuman, agentMayReadContacts }: {
		"1-root" = { user = ".+"; collection = ""; permissions = "R"; };
		"2-human-principal" = { user = re humanUser; collection = "{user}"; permissions = "RW"; };
		"3-human-collections" = { user = re humanUser; collection = "{user}/[^/]+"; permissions = "rwDO"; };
		"4-agent-principal" = { user = re agentUser; collection = "{user}"; permissions = "RW"; };
		"5-agent-collections" = { user = re agentUser; collection = "{user}/[^/]+"; permissions = "rw"; };
		"6-agent-reads-human-principal" = { user = re agentUser; collection = re humanUser; permissions = "R"; };
	} // pkgs.lib.optionalAttrs agentMayReadContacts {
		"7-agent-human-contacts" = {
			user = re agentUser;
			collection = "${re humanUser}/${contactsId}[^/]*";
			permissions = "r";
		};
	} // {
		# a negative lookahead keeps address books out of this rule
		"8-agent-human-calendars" = {
			user = re agentUser;
			collection = "${re humanUser}/(?!${contactsId})[^/]+";
			permissions = if agentMayWriteHuman then "rw" else "r";
		};
	};
in
{
	flake.packages.${system} = {
		calino = calino;
		calino-pnpm-deps = calinoPnpmDeps;
	};

	flake.modules.nixos.calendar = { config, lib, pkgs, ... }: {
		options.calendar = {
			agentMayWriteHuman = lib.mkOption {
				type = lib.types.bool;
				default = false;
				description = ''
					Whether the `agent` Radicale account (used by the caldav MCP server)
					may also create and change events in the human's calendars. Off by
					default: it then reads them and writes only its own calendars.
				'';
			};
			agentMayReadContacts = lib.mkOption {
				type = lib.types.bool;
				default = false;
				description = ''
					Whether the `agent` account may read (never write) the human's
					address books. Off by default: contacts are more sensitive than the
					calendar and the caldav MCP server does not use them.
				'';
			};
		};

		config = {
			# Radicale's own module creates the `radicale` system user and group;
			# give it the conventional home so /var/lib/radicale (the users file and
			# the collections) is its own, like the other server modules.
			users.users.radicale = {
				home = "/var/lib/radicale";
				createHome = true;
			};

			services.radicale = {
				enable = true;
				settings = {
					server = {
						hosts = [ "127.0.0.1:${toString radicalePort}" ];
						max_connections = 8;
						# calendars hold small text items; nothing needs the 100 MB default
						max_content_length = 20000000;
						max_resource_size = 10000000;
						timeout = 30;
					};
					auth = {
						type = "htpasswd";
						# bcrypt hashes, created by the human (README, Calendar); the
						# file never goes through the store.
						htpasswd_filename = "/var/lib/radicale/users";
						htpasswd_encryption = "bcrypt";
						# Wrong passwords cost the attacker 0.5-3 s each (padded), and
						# successful logins are cached for 15 s so a sync burst does not
						# run bcrypt on every request (2 slow cores).
						delay = 1;
						failed_auth_delay_min = 0.5;
						failed_auth_delay_max = 3.0;
						cache_logins = true;
						concurrency_limit_enabled = true;
						concurrency_total_limit = 6;
						concurrency_active_limit = 2;
						concurrency_per_user_limit = 2;
						concurrency_wait_timeout = 5.0;
					};
					rights = {
						# nobody can drop a whole calendar or address book unless a rule
						# says `D`, or replace its contents with one PUT (a bulk .vcf/.ics
						# import) unless a rule says `O`; only the human has both
						permit_delete_collection = false;
						permit_overwrite_collection = false;
					};
					storage = {
						filesystem_folder = "/var/lib/radicale/collections";
						# CardDAV: every user's first login creates an empty address book
						# `contacts` next to the (client-created) calendars. Calendars and
						# address books share one storage, git history and backup.
						predefined_collections = builtins.toJSON {
							${contactsId} = {
								"D:displayname" = "Contacts";
								tag = "VADDRESSBOOK";
							};
						};
						# every change is a git commit: the undo for a bad agent write
						# (see ExecStartPre below, and the README "Calendar and contacts" backup note)
						hook = ''git add -A && (git diff --cached --quiet || git commit -q -m "Changes by \"%(user)s\"")'';
					};
					web.type = "internal";
				};
				rights = rights { inherit (config.calendar) agentMayWriteHuman agentMayReadContacts; };
			};

			systemd.services.radicale = {
				# the storage hook runs git; HOME-less, so identity is set in the repo
				path = [ pkgs.git ];
				serviceConfig = {
					# Limits for a 7.6 GiB box shared with t3code (~3.9 GiB). Radicale
					# idles around 20-40 MB; a hard cap stops a runaway sync.
					MemoryHigh = "160M";
					MemoryMax = "256M";
					CPUWeight = 50;
					TasksMax = 64;
					# idempotent: turn the collections folder into a git repo once
					ExecStartPre = pkgs.writeShellScript "radicale-git-init" ''
						set -eu
						cd /var/lib/radicale/collections
						if [ ! -d .git ]; then
							${pkgs.git}/bin/git init -q
							${pkgs.git}/bin/git config user.name radicale
							${pkgs.git}/bin/git config user.email radicale@menticide
							printf '.Radicale.cache\n.Radicale.lock\n.Radicale.tmp-*\n' > .gitignore
						fi
					'';
				};
			};

			# One front door on loopback: the Calino web UI at / and Radicale at
			# /radicale/. CalDAV discovery (/.well-known/{caldav,carddav}) is answered
			# here with a relative 301 to /radicale/, which is what iOS, DAVx5 and
			# Thunderbird follow. Open Sunsama on this machine can use
			# http://127.0.0.1:${toString port}/radicale/ directly.
			services.nginx = {
				enable = true;
				# The real client address behind cloudflared is the CF-Connecting-IP
				# header (nginx only listens on loopback, so only cloudflared sends it).
				appendHttpConfig = ''
					map $http_cf_connecting_ip $calendar_client {
						default $http_cf_connecting_ip;
						"" $remote_addr;
					}
					limit_req_zone $calendar_client zone=calendar:2m rate=30r/s;
				'';
				virtualHosts.${host} = {
					listen = [{ addr = "127.0.0.1"; inherit port; }];
					root = calino;
					extraConfig = ''
						absolute_redirect off;
						add_header X-Content-Type-Options nosniff always;
						add_header Referrer-Policy no-referrer always;
						add_header X-Frame-Options DENY always;
					'';
					# SPA: unknown paths (client-side routes) go to index.html
					locations."/".tryFiles = "$uri $uri/ /index.html";
					locations."= /.well-known/caldav".return = "301 /radicale/";
					locations."= /.well-known/carddav".return = "301 /radicale/";
					locations."/radicale/" = {
						proxyPass = "http://127.0.0.1:${toString radicalePort}/";
						recommendedProxySettings = true;
						extraConfig = ''
							proxy_set_header X-Script-Name /radicale;
							# 30 req/s per client address, 100 queued; the password check
							# itself is slowed down inside Radicale
							limit_req zone=calendar burst=100 nodelay;
							client_max_body_size 20m;
							proxy_read_timeout 60s;
						'';
					};
				};
			};
			# shared with reactflux; bound so a stuck worker cannot starve the box
			systemd.services.nginx.serviceConfig = {
				MemoryMax = lib.mkDefault "192M";
				CPUWeight = lib.mkDefault 50;
			};

			services.cloudflared = {
				tunnels."00000000-0000-4000-8000-000000000096" = {
					# TODO: replace with your tunnel UUID (cloudflared tunnel create calendar)
					credentialsFile = "/var/lib/cloudflared/calendar.json";
					default = "http_status:404";
					ingress = {
						# Cloudflare Access must NOT front this hostname: native
						# CalDAV clients (iOS, DAVx5, Thunderbird) cannot do its login.
						# Protection is the password + Radicale's failed-login delay +
						# the nginx rate limit above.
						${host} = "http://localhost:${toString port}";
					};
				};
			};
			# While the placeholder UUID is in place there are no credentials yet:
			# skip the tunnel unit instead of failing every switch.
			systemd.services."cloudflared-tunnel-00000000-0000-4000-8000-000000000096".unitConfig.ConditionPathExists =
				"/var/lib/cloudflared/calendar.json";
		};
	};
}
