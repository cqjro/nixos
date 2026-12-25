{ ... }:
{
	# `worktree-cleanup` packaged into the system profile and run as
	# /run/current-system/sw/bin/worktree-cleanup: an absolute path an agent cannot edit
	# (root-owned symlink into the store), which the managed policy excludes from the
	# sandbox and allow-lists (claude-code.nix, same shape as theme-shots). A merged
	# thread uses it to remove its own worktree, `result*` links and local branch, which
	# its sandbox cannot do. The script validates its one path argument and refuses
	# unless everything is already in origin/master; the rules, the argument surface and
	# the smoke-test steps are in docs/agents/security.md ("worktree-cleanup runs
	# unsandboxed") and docs/agents/workflow.md ("After a merge"). Import it on every host
	# that imports claude-code-policy and set worktree-cleanup.mainCheckout there.
	flake.modules.nixos."worktree-cleanup" = { config, lib, pkgs, ... }:
	let
		worktree-cleanup = pkgs.writeShellApplication {
			name = "worktree-cleanup";
			# the whole PATH: the script rebuilds the environment of every git it runs
			inheritPath = false;
			runtimeInputs = [ pkgs.coreutils pkgs.getent pkgs.git ];
			text = builtins.replaceStrings [ "@main_checkout@" ] [ config.worktree-cleanup.mainCheckout ] (builtins.readFile ../../scripts/worktree-cleanup.sh);
		};
	in {
		options.worktree-cleanup.mainCheckout = lib.mkOption {
			type = lib.types.strMatching "/[A-Za-z0-9._/+@-]+";
			example = "/home/cairo/.nixos";
			description = ''
				Absolute path of this host's main checkout of the repository (the one
				that owns .git/worktrees). It is a build-time constant: the script never
				reads it from its caller or from a worktree, so a worktree can not name
				another repository.
			'';
		};

		config.environment.systemPackages = [ worktree-cleanup ];
	};
}
