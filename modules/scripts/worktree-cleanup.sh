# worktree-cleanup WORKTREE
#
# Removes the calling thread's OWN, fully merged T3 worktree: its `result*` links, the
# linked worktree and its local branch. A sandboxed thread cannot do this itself
# (`git worktree remove` fails with "Device or resource busy" on the sandbox's read-only
# bind mounts, and `~/.t3/worktrees` is hidden from it), so the policy runs this script
# outside the sandbox (docs/agents/security.md, "worktree-cleanup runs unsandboxed";
# packaged by modules/home-manager/ai-tools/worktree-cleanup.nix). Rules and refusals:
# docs/agents/workflow.md, "After a merge: clean up your own worktree".
#
# Exactly ONE argument, the worktree path. It is validated, never trusted:
#   - absolute, [A-Za-z0-9._/+@-] only, already the real path (a symlink anywhere in it
#     is refused), exactly ~/.t3/worktrees/<project>/<name>, a real directory owned by
#     the user, holding a `.git` FILE (a linked worktree, not a repository);
#   - the CALLER'S cwd is inside it (a thread can only clean up the worktree it works
#     in, like theme-shots), and it is not the main checkout, which is a build-time
#     constant, never read from the caller or from the worktree;
#   - it is registered in the main checkout's `git worktree list` and its admin dir
#     (.git/worktrees/<n>) and the worktree's `.git` file point at each other.
# Nothing the caller supplies chooses a command, a remote, a branch or a path. No git
# command runs against the worktree's own `.git` (the agent can rewrite that file): the
# main repo is addressed by constant path, and the worktree is read through
# GIT_DIR=<admin dir> GIT_COMMON_DIR=<main>/.git, so every config is the protected
# main `.git/config`. Every git child gets a rebuilt environment (no GIT_*, no global or
# system config, no fsmonitor, no hooks). The origin URL must be the constant below.
# No `sudo`, no secret read (the repository is public: the fetch is anonymous), no
# network except one `git fetch --prune origin`.
#
# It refuses (exit 3, nothing changed) unless ALL hold, and fails closed on any doubt:
#   1. the tree is clean and has no submodule/gitlink (the index is agent-writable): `git status --porcelain` lists nothing but the sandbox's empty
#      placeholder entries (empty file, empty dir or /dev/null at a fixed list of
#      names); an untracked file with content refuses (it would be lost). `result*`
#      links and anything .gitignore'd (`.log/`) are deleted with the worktree;
#   2. everything on HEAD is already in origin/master: after the fetch, a merge of HEAD
#      into origin/master (`git merge-tree --write-tree`) is clean and yields exactly
#      origin/master's tree, i.e. HEAD adds nothing master lacks. That holds after a
#      squash merge (where `merge-base --is-ancestor` and `git cherry` do not) and
#      refuses on unpushed work, an unmerged branch or a conflict;
#   3. its branch's remote branch is gone (`origin/<branch>` does not exist after
#      the prune; a merge with --delete-branch leaves none). A detached HEAD has no
#      branch to check;
#   4. no process outside the caller's own process tree holds the directory (cwd, root,
#      exe or an open file; checked for the user's processes, retried for a second).
#
# Actions, one line each: delete the top-level `result*` symlinks, the worktree directory
# and its admin entry (see below), and `git branch -D` of the branch checked out there (only if it
# still points at the commit checked in 2). It NEVER deletes any other branch and never
# touches `master`/`main`, a branch checked out in another worktree, the main checkout,
# a remote or a tag. The directory is deleted with GNU `rm -rf --one-file-system` (race-safe: openat,
# no symlink following), then its `.git/worktrees/<n>` entry; if that fails it stops and
# keeps the entry and the branch.
#
# Exit: 0 done, 2 bad argument or environment, 3 refused (state is reported), 1 failure.

# the main checkout and the home are filled in by the Nix package
MAIN='@main_checkout@'
ORIGIN_URL='https://github.com/cqjro/nixos'

# empty entries the Bash sandbox leaves in a worktree (bind mounts of /dev/null and
# empty directories at these names); git lists them as untracked
PLACEHOLDERS=(
	.bash_profile .bashrc .gitconfig .gitmodules .idea .mcp.json .profile .ripgreprc
	.vscode .zprofile .zshenv .zshrc
	.claude/.cc-writes .claude/commands .claude/hooks .claude/launch.json .claude/loop.md
	.claude/output-styles .claude/routines .claude/scheduled_tasks.json
	.claude/settings.json .claude/settings.local.json .claude/workflows
)

say() { echo "worktree-cleanup: $*"; }
die() {
	echo "worktree-cleanup: $*" >&2
	exit 2
}
refuse() {
	echo "worktree-cleanup: refused: $*" >&2
	echo "worktree-cleanup: nothing was changed; fallback for the human, from the main checkout: git worktree remove --force <path>" >&2
	exit 3
}

[[ $# -eq 1 ]] || die "usage: worktree-cleanup WORKTREE (exactly one argument)"
wt_arg=$1

safe_re='^[A-Za-z0-9._/+@-]+$'
[[ $wt_arg =~ $safe_re ]] || die "worktree path has characters outside [A-Za-z0-9._/+@-]"
[[ $wt_arg == /* ]] || die "worktree must be an absolute path"

uid=$(id -u)
user=$(id -un)
home=$(getent passwd "$uid" | cut -d: -f6)
[[ $home == /?* ]] || die "cannot determine the passwd home"
root=$home/.t3/worktrees

wt=$(realpath -e -- "$wt_arg") || die "no such worktree: $wt_arg"
[[ $wt =~ $safe_re ]] || die "resolved worktree path has characters outside [A-Za-z0-9._/+@-]"
[[ $wt == "${wt_arg%/}" ]] || die "worktree path must already be the real path (a symlink or '..' is refused): $wt_arg is $wt"
[[ $wt == "$root"/* ]] || die "worktree must be exactly $root/<project>/<name>"
rel=${wt#"$root"/}
[[ $rel =~ ^[^/]+/[^/]+$ ]] || die "worktree must be exactly $root/<project>/<name>"
[[ -d $wt && ! -L $wt ]] || die "$wt is not a directory"
[[ -f $wt/.git && ! -L $wt/.git ]] || die "$wt/.git is not a file: not a linked worktree (a directory there is a full repository)"
[[ $(stat -c %u -- "$wt") == "$uid" ]] || die "$wt is not owned by $user"
[[ $(stat -c %u -- "$root/${rel%%/*}") == "$uid" ]] || die "$root/${rel%%/*} is not owned by $user"

# the caller's real directory (kernel view): only the worktree you are working in
caller=$(pwd -P)
[[ $caller == "$wt" || $caller == "$wt"/* ]] || die "run it from inside the worktree (cwd is $caller)"

[[ $MAIN == /?* && $MAIN =~ $safe_re ]] || die "main checkout is not configured"
main_real=$(realpath -e -- "$MAIN") || die "main checkout $MAIN does not exist"
[[ $main_real == "$MAIN" ]] || die "main checkout $MAIN is not a real path"
[[ $wt != "$MAIN" && $wt != "$MAIN"/* && $MAIN != "$wt"/* ]] || die "$wt is the main checkout or inside it"
[[ -d $MAIN/.git && ! -L $MAIN/.git ]] || die "$MAIN/.git is not a directory"
[[ $(stat -c %u -- "$MAIN/.git") == "$uid" ]] || die "$MAIN/.git is not owned by $user"

# every git runs with a rebuilt environment: no caller GIT_*/config, no global or system
# config, no fsmonitor or hooks, no prompts. Only the main repo's own config applies.
genv=(env -i "PATH=$PATH" "HOME=$home" LC_ALL=C GIT_TERMINAL_PROMPT=0 GIT_NO_REPLACE_OBJECTS=1
	GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
	GIT_CONFIG_COUNT=9
	GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0=false
	GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null
	GIT_CONFIG_KEY_2=protocol.ext.allow GIT_CONFIG_VALUE_2=never
	GIT_CONFIG_KEY_3=diff.ignoreSubmodules GIT_CONFIG_VALUE_3=all
	GIT_CONFIG_KEY_4=status.submoduleSummary GIT_CONFIG_VALUE_4=false
	GIT_CONFIG_KEY_5=submodule.recurse GIT_CONFIG_VALUE_5=false
	GIT_CONFIG_KEY_6=fetch.recurseSubmodules GIT_CONFIG_VALUE_6=false
	GIT_CONFIG_KEY_7=gc.auto GIT_CONFIG_VALUE_7=0
	GIT_CONFIG_KEY_8=maintenance.auto GIT_CONFIG_VALUE_8=false)
g() { "${genv[@]}" git -C "$MAIN" "$@"; }

# the origin must be the one constant URL (insteadOf rewrites are applied by get-url)
origin_url=$(g ls-remote --get-url origin) || die "main checkout has no origin"
[[ $origin_url == "$ORIGIN_URL" || $origin_url == "$ORIGIN_URL.git" ]] || die "origin is $origin_url, not $ORIGIN_URL"

# registration: listed by `git worktree list` of the main repo, not the main one, not locked
registered=0
locked=0
declare -A branch_at=()
cur=
first=
while IFS= read -r line; do
	case $line in
	"worktree "*)
		cur=${line#worktree }
		[[ -n $first ]] || first=$cur
		;;
	"branch "*) branch_at[$cur]=${line#branch refs/heads/} ;;
	locked*) [[ $cur == "$wt" ]] && locked=1 ;;
	esac
	[[ $line == "worktree $wt" ]] && registered=1
done < <(g worktree list --porcelain)
[[ $registered == 1 ]] || die "$wt is not a worktree of $MAIN (git worktree list)"
[[ $locked == 0 ]] || refuse "the worktree is locked"
[[ $first != "$wt" ]] || die "$wt is the main checkout"

# the admin dir: exactly one .git/worktrees/<n>/gitdir names this worktree's .git, and the
# worktree's own `.git` file names that admin dir back (so neither side can be redirected)
admin=
shopt -s nullglob
for d in "$MAIN"/.git/worktrees/*/; do
	d=${d%/}
	[[ -d $d && ! -L $d && -f $d/gitdir ]] || continue
	[[ $(<"$d/gitdir") == "$wt/.git" ]] || continue
	[[ -z $admin ]] || die "two admin dirs claim $wt"
	admin=$d
done
shopt -u nullglob
[[ -n $admin ]] || die "no admin dir under $MAIN/.git/worktrees names $wt"
[[ $(<"$wt/.git") == "gitdir: $admin" ]] || die "$wt/.git does not point at $admin"

gw() { "${genv[@]}" "GIT_DIR=$admin" "GIT_COMMON_DIR=$MAIN/.git" "GIT_WORK_TREE=$wt" git "$@"; }

# the branch checked out here (none when detached); never master/main, never one in use elsewhere
branch=
if sym=$(gw symbolic-ref -q HEAD); then
	branch=${sym#refs/heads/}
	[[ $sym == refs/heads/* && $branch =~ $safe_re && $branch != -* ]] || refuse "branch name '$sym' is not a plain branch"
	g check-ref-format --branch "$branch" >/dev/null 2>&1 || refuse "'$branch' is not a valid branch name"
	case $branch in master | main | HEAD) refuse "never deletes '$branch'" ;; esac
	for p in "${!branch_at[@]}"; do
		[[ $p == "$wt" ]] || [[ ${branch_at[$p]} != "$branch" ]] || refuse "branch '$branch' is also checked out at $p"
	done
fi
head_oid=$(gw rev-parse --verify -q 'HEAD^{commit}') || refuse "HEAD is not a commit"

# 1. tree clean (apart from the sandbox's empty placeholders). The admin index is
# agent-writable, so a forged gitlink (mode 160000) could make `git status` enter a
# nested repository whose own config (a clean filter) would then run unsandboxed: the
# repository has no submodules, so any gitlink in the index or in HEAD refuses.
tracked=$(gw ls-files -s; gw ls-tree -r HEAD)
[[ $'\n'$tracked != *$'\n160000 '* ]] || refuse "a submodule/gitlink is in the index or HEAD (this repository has none; refusing to let git status enter a nested repository)"
dirty=()
while IFS= read -r line; do
	[[ -n $line ]] || continue
	if [[ $line == "?? "* ]]; then
		p=${line#"?? "}
		ok=0
		# a top-level `result`/`result-*` symlink (.gitignore normally hides them)
		if [[ ($p == result || $p == result-*) && $p != */* && -L $wt/$p ]]; then
			continue
		fi
		for ph in "${PLACEHOLDERS[@]}"; do [[ $p == "$ph" ]] && ok=1; done
		if [[ $ok == 1 ]]; then
			f=$wt/$p
			if [[ -L $f ]]; then
				ok=0
			elif [[ -f $f ]]; then
				[[ ! -s $f ]] || ok=0
			elif [[ -c $f ]]; then
				[[ $(stat -c %t:%T -- "$f") == 1:3 ]] || ok=0
			elif [[ -d $f ]]; then
				shopt -s nullglob dotglob
				entries=("$f"/*)
				shopt -u nullglob dotglob
				[[ ${#entries[@]} -eq 0 ]] || ok=0
			else
				ok=0
			fi
		fi
		[[ $ok == 1 ]] && continue
	fi
	dirty+=("$line")
done < <(gw -c core.quotePath=false --no-optional-locks status --porcelain=v1 --ignore-submodules=all --untracked-files=normal)
if [[ ${#dirty[@]} -gt 0 ]]; then
	printf 'worktree-cleanup: not clean: %s\n' "${dirty[@]:0:20}" >&2
	refuse "the tree has changes or untracked files that would be lost (listed above)"
fi

# the one network step: current origin refs; a branch deleted on GitHub is pruned here
g fetch --prune --no-tags --recurse-submodules=no --quiet origin || refuse "git fetch origin failed (offline, or the repository is no longer public)"
master_oid=$(g rev-parse --verify -q 'refs/remotes/origin/master^{commit}') || refuse "origin/master is missing"

# 2. HEAD adds nothing to origin/master (also true after a squash merge)
if ! merged=$(g merge-tree --write-tree --no-messages "$master_oid" "$head_oid" 2>/dev/null); then
	refuse "HEAD ${head_oid:0:9} does not merge cleanly into origin/master: it is not merged, or master changed the same lines since"
fi
[[ ${merged%%$'\n'*} == "$(g rev-parse --verify -q "$master_oid^{tree}")" ]] ||
	refuse "HEAD ${head_oid:0:9} has content origin/master lacks (unmerged or unpushed commits)"
say "checked: tree clean; HEAD ${head_oid:0:9} adds nothing to origin/master ${master_oid:0:9}"

# 3. the branch is gone from origin
if [[ -n $branch ]]; then
	if g show-ref --verify --quiet "refs/remotes/origin/$branch"; then
		refuse "origin/$branch still exists: the PR is not merged with --delete-branch (delete the branch on GitHub first)"
	fi
	say "checked: origin/$branch no longer exists"
else
	say "checked: detached HEAD, no branch to delete"
fi

# 4. nobody but the caller's own process tree holds the directory
declare -A ppid_of=()
for d in /proc/[0-9]*; do
	pid=${d#/proc/}
	stat=$(<"$d/stat") 2>/dev/null || continue
	read -r _ pp _ <<<"${stat##*) }"
	ppid_of[$pid]=$pp
done
inside() {
	local t
	t=$(readlink -- "$1" 2>/dev/null) || return 1
	[[ $t == "$wt" || $t == "$wt"/* ]]
}
top=
p=$$
while [[ -n ${p:-} && $p -gt 1 ]]; do
	inside "/proc/$p/cwd" && top=$p
	p=${ppid_of[$p]:-}
done
[[ -n $top ]] || die "none of your processes stands in $wt"
declare -A mine=()
mine[$top]=1
changed=1
while [[ $changed == 1 ]]; do
	changed=0
	for pid in "${!ppid_of[@]}"; do
		if [[ -z ${mine[$pid]:-} && -n ${mine[${ppid_of[$pid]}]:-} ]]; then
			mine[$pid]=1
			changed=1
		fi
	done
done
holders() {
	local pid l
	for pid in "${!ppid_of[@]}"; do
		[[ -z ${mine[$pid]:-} ]] || continue
		for l in cwd root exe /proc/"$pid"/fd/*; do
			case $l in /proc/*) ;; *) l=/proc/$pid/$l ;; esac
			if inside "$l"; then
				echo "$pid ($(<"/proc/$pid/comm"))"
				break
			fi
		done 2>/dev/null
	done
}
for attempt in 1 2 3; do
	mapfile -t held < <(holders)
	[[ ${#held[@]} -eq 0 ]] && break
	[[ $attempt == 3 ]] || sleep 1
done
[[ ${#held[@]} -eq 0 ]] || refuse "processes outside your own tree hold the directory: ${held[*]}"
say "checked: only your own processes use $wt"

# ---- actions (all checks passed) ----
cd "$MAIN"
shopt -s nullglob
for r in "$wt"/result "$wt"/result-*; do
	if [[ -L $r ]]; then
		rm -f -- "$r"
		say "removed result link ${r#"$wt"/}"
	fi
done
shopt -u nullglob

# git's own recursive delete works by path (lstat, then opendir) and can be raced into following
# a symlink swapped in by a process of the caller's own tree; GNU rm walks with openat and
# O_NOFOLLOW and checks device/inode, so it is used for the contents. It stays on one
# filesystem and never follows a symlink (a symlink at the top is removed, not entered).
rm -rf --one-file-system -- "$wt" || {
	echo "worktree-cleanup: could not delete everything in $wt; the admin entry and the branch were kept" >&2
	exit 1
}
[[ ! -e $wt ]] || {
	echo "worktree-cleanup: $wt still exists after the delete" >&2
	exit 1
}
# the admin entry: still the directory that named this worktree, then gone with it
[[ -d $admin && ! -L $admin && $admin == "$MAIN"/.git/worktrees/?* && $(<"$admin/gitdir") == "$wt/.git" ]] || {
	echo "worktree-cleanup: $admin changed during the run; left in place (git worktree prune cleans it)" >&2
	exit 1
}
rm -rf --one-file-system -- "$admin"
say "removed worktree $wt"

if [[ -n $branch ]]; then
	now=$(g rev-parse --verify -q "refs/heads/$branch^{commit}" || true)
	if [[ $now == "$head_oid" ]]; then
		g branch -D -- "$branch" >/dev/null
		say "deleted local branch $branch (was ${head_oid:0:9})"
	elif [[ -z $now ]]; then
		say "local branch $branch was already gone"
	else
		say "left local branch $branch: it moved to ${now:0:9} since it was checked"
	fi
fi
say "done"
