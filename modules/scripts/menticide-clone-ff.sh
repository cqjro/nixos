#!/usr/bin/env bash
# Fast-forward MENTICIDE's t3code clone (the project root of MENTICIDE's T3
# project) to origin/master. Run by the `menticide-clone-ff` timer
# (modules/server/menticide-clone-ff.nix) as the t3code user.
#
# It only ever does `git fetch` of master and `git merge --ff-only`. It never
# resets, checks out, cleans, stashes or forces, and it only looks at the main
# checkout: linked worktrees (~/.t3/worktrees, .claude/worktrees) are separate
# directories this script never opens. It skips (one journal line, exit 0)
# whenever the checkout is not a clean `master`, has a merge/rebase in
# progress or a lock file, or cannot be fast-forwarded. Real errors (fetch or
# merge failed) exit 1 so `systemctl status` shows them.
#
# CLONE_DIR and CLONE_URL exist so the logic can be tested against a throwaway
# clone; the unit sets both, and nothing an agent runs reaches this script.
set -euo pipefail

clone=${CLONE_DIR:-/var/lib/t3code/nixos}
url=${CLONE_URL:-https://github.com/cqjro/nixos.git}
branch=master

log() { echo "menticide-clone-ff: $*"; }
skip() {
	log "skip: $*"
	exit 0
}
fail() {
	log "error: $*"
	exit 1
}

# A clean slate: no user/system git config (an agent can write ~/.gitconfig),
# no credential helper (the repo is public, the fetch is anonymous), no
# prompts, no hooks, no fsmonitor, no background maintenance.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0
gitc=(
	git -C "$clone"
	-c core.hooksPath=/dev/null -c core.fsmonitor=false
	-c protocol.ext.allow=never -c credential.helper=
	-c http.lowSpeedLimit=1000 -c http.lowSpeedTime=30
	-c gc.auto=0 -c maintenance.auto=false
)
git_() { "${gitc[@]}" "$@"; }

gitdir="$clone/.git"
[ -d "$gitdir" ] || skip "$clone has no .git directory"

# Everything that must hold both before the fetch and again right before the
# merge (an agent may start work in the checkout while the fetch runs).
preflight() {
	local f cur
	for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG rebase-merge rebase-apply sequencer; do
		[ -e "$gitdir/$f" ] && skip "a $f operation is in progress"
	done
	# -f: only a real lock file counts, not the empty placeholders the agent
	# sandbox mounts at protected names
	for f in "$gitdir"/*.lock "$gitdir/refs/heads/$branch.lock" "$gitdir/refs/remotes/origin/$branch.lock"; do
		[ -f "$f" ] && skip "lock file ${f#"$gitdir"/} exists"
	done
	cur=$(git_ symbolic-ref --quiet --short HEAD || true)
	[ -n "$cur" ] || skip "HEAD is detached"
	[ "$cur" = "$branch" ] || skip "checkout is on branch '$cur', not $branch"
	f=$(git_ status --porcelain --untracked-files=no | wc -l)
	[ "$f" -eq 0 ] || skip "$f tracked file(s) have uncommitted changes"
}

preflight

timeout 120 "${gitc[@]}" fetch --quiet --no-tags --no-recurse-submodules --no-write-fetch-head \
	"$url" "+refs/heads/$branch:refs/remotes/origin/$branch" || fail "fetch of $branch failed"

preflight

old=$(git_ rev-parse HEAD)
new=$(git_ rev-parse --verify --quiet "refs/remotes/origin/$branch") || fail "origin/$branch missing after fetch"

if [ "$old" = "$new" ]; then
	log "up to date at ${new:0:7}"
elif git_ merge-base --is-ancestor "$old" "$new"; then
	n=$(git_ rev-list --count "$old..$new")
	git_ merge --ff-only --no-autostash --quiet "refs/remotes/origin/$branch" || fail "fast-forward ${old:0:7}..${new:0:7} failed"
	log "fast-forwarded $branch ${old:0:7}..${new:0:7} ($n commits)"
elif git_ merge-base --is-ancestor "$new" "$old"; then
	skip "local $branch (${old:0:7}) is ahead of origin/$branch (${new:0:7})"
else
	skip "local $branch (${old:0:7}) and origin/$branch (${new:0:7}) have diverged"
fi
