{ ... }:
{
	# Keeps MENTICIDE's t3code clone (the project root of MENTICIDE's T3 project)
	# on the newest origin/master. Threads and skills read AGENTS.md, rebuild.sh
	# and docs/ from it, and nothing else pulls it: a clone 39 commits behind
	# (2026-12-24) kept telling the human to run builds by hand long after the
	# fix was merged. The script (modules/scripts/menticide-clone-ff.sh) only
	# fetches master and fast-forwards; it skips, with one journal line, when the
	# checkout is not a clean `master`, mid-merge, locked or diverged. See
	# docs/agents/workflow.md ("Checkouts").
	flake.modules.nixos."menticide-clone-ff" = { config, pkgs, ... }:
		let
			appUser = "t3code";
			script = pkgs.writeShellApplication {
				name = "menticide-clone-ff";
				runtimeInputs = [ pkgs.git pkgs.coreutils ];
				text = builtins.readFile ../scripts/menticide-clone-ff.sh;
			};
			clone = "${config.users.users.${appUser}.home}/nixos";
		in {
		systemd.services.menticide-clone-ff = {
			description = "Fast-forward the t3code clone to origin/master";
			# The fetch needs the network, but nothing orders against this unit
			# and it is only pulled in by its timer: a failure cannot hold up
			# boot, SSH or Tailscale.
			wants = [ "network-online.target" ];
			after = [ "network-online.target" ];

			environment = {
				CLONE_DIR = clone;
				CLONE_URL = "https://github.com/cqjro/nixos.git";
				HOME = config.users.users.${appUser}.home;
				GIT_SSL_CAINFO = config.security.pki.caBundle;
			};

			serviceConfig = {
				Type = "oneshot";
				User = appUser;
				Group = appUser;
				ExecStart = "${script}/bin/menticide-clone-ff";
				TimeoutStartSec = "3min";
				# stay out of the way of builds and the agents
				Nice = 19;
				IOSchedulingClass = "idle";
				IOWeight = 10;

				# Write access is the clone only (`-`: no error while it does not
				# exist yet). This is not the agents' sandbox, so the merge may
				# write .claude/agents and .claude/skills; nothing here loosens
				# anything for them.
				ProtectSystem = "strict";
				ReadWritePaths = [ "-${clone}" ];
				ProtectHome = true;
				PrivateTmp = true;
				PrivateDevices = true;
				NoNewPrivileges = true;
				CapabilityBoundingSet = "";
				ProtectKernelTunables = true;
				ProtectKernelModules = true;
				ProtectKernelLogs = true;
				ProtectControlGroups = true;
				RestrictSUIDSGID = true;
				RestrictNamespaces = true;
				LockPersonality = true;
				RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
			};
		};

		systemd.timers.menticide-clone-ff = {
			description = "Fast-forward the t3code clone every 15 minutes and at boot";
			wantedBy = [ "timers.target" ];
			timerConfig = {
				OnCalendar = "*:0/15";
				OnBootSec = "3min";
				# catch up a run missed while the machine was off
				Persistent = true;
				RandomizedDelaySec = "60";
				AccuracySec = "1min";
			};
		};
	};
}
