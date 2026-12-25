#!/usr/bin/env bash
# worktree-cleanup-test.sh: runs a patched COPY of worktree-cleanup.sh against throwaway
# repositories (a local bare "origin", a clone as the main checkout, linked worktrees under a
# fake ~/.t3/worktrees/proj) in a private temp dir. Never touches a real worktree. Only three
# lines of the copy differ: the main checkout, the origin URL constant and the home lookup.
# Usage: bash modules/scripts/worktree-cleanup-test.sh   (sandbox-safe; prints "N passed, M failed")
T=$(mktemp -d "${TMPDIR:-/tmp}/wc-test.XXXXXX"); export T; trap 'rm -rf "$T"' EXIT
SRC=$(dirname "$(readlink -f "$0")")/worktree-cleanup.sh
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export TEST_HOME=$T/home
R=$T/home/.t3/worktrees/proj
GC="git -c user.name=t -c user.email=t@t -c commit.gpgsign=false"
M=$T/home/nixos
pass=0; fail=0

fresh() {
	rm -rf "$T/home" "$T/origin" "$T/seed" "$T/other"
	mkdir -p "$R"
	git init -q --bare -b master "$T/origin"
	git clone -q "$T/origin" "$T/seed" 2>/dev/null
	( cd "$T/seed" && echo base > a.txt && git add . && $GC commit -qm base && git push -q origin HEAD:master )
	git clone -q "$T/origin" "$M"
	sed -e "s#@main_checkout@#$M#" -e "s#^ORIGIN_URL=.*#ORIGIN_URL='$T/origin'#" -e 's#^home=\$(getent.*#home=$TEST_HOME#' "$SRC" > "$T/wc.sh.body"; { echo 'set -euo pipefail'; cat "$T/wc.sh.body"; } > "$T/wc.sh"
}
mk() { git -C "$M" fetch -q origin; git -C "$M" worktree add -q -b "$2" "$R/$1" origin/master >/dev/null 2>&1; }
commit() { ( cd "$R/$1" && echo "$3" > "$2" && git add "$2" && $GC commit -qm "edit $2" ); }
push() { ( cd "$R/$1" && git push -q origin "$2" ); }
squash() { ( cd "$T/seed" && git fetch -q origin && git checkout -q -B m origin/master && $GC merge -q --squash "origin/$1" >/dev/null && $GC commit -qm "squash $1" && git push -q origin HEAD:master ); }
delremote() { ( cd "$T/seed" && git push -q origin --delete "$1" ); }
run() { local p=$1 cwd=${2:-$1}; ( cd "$cwd" && bash "$T/wc.sh" "$p" ) 2>&1; }
# expect NAME EXIT OUTPUT-REGEX CMD...
expect() {
	local name=$1 want=$2 re=$3; shift 3
	local out rc
	out=$("$@" 2>&1); rc=$?
	if [[ $rc == "$want" && $out =~ $re ]]; then pass=$((pass+1)); echo "PASS $name (exit $rc)"; else fail=$((fail+1)); echo "FAIL $name: exit $rc (want $want), want /$re/"; echo "$out" | sed 's/^/     | /'; fi
}
gone() { [[ ! -e $1 ]]; }

echo "--- A squash merge, 2 commits, branch deleted on origin, result links, empty placeholders"
fresh; mk a work/a; commit a f1.txt one; commit a f2.txt two; push a work/a
ln -s /nix/store/fake "$R/a/result"; ln -s /nix/store/fake "$R/a/result-foo"; : > "$R/a/.zshrc"; mkdir -p "$R/a/.claude/commands"
mkdir -p "$R/a/.log"; echo x > "$R/a/.log/ignored.txt"; echo ".log/" >> "$M/.git/info/exclude"
squash work/a; delremote work/a
expect "A removes worktree+branch" 0 'removed result link result.*removed worktree .*deleted local branch work/a.*done' run "$R/a"
gone "$R/a" && echo "  worktree dir gone" || { echo "  FAIL dir still there"; fail=$((fail+1)); }
[[ -z $(git -C "$M" branch --list work/a) ]] && echo "  branch gone" || { echo "  FAIL branch left"; fail=$((fail+1)); }
[[ -z $(ls "$M/.git/worktrees" 2>/dev/null) ]] && echo "  admin dir gone" || { echo "  FAIL admin left"; fail=$((fail+1)); }
[[ -n $(git -C "$M" rev-parse --verify -q refs/remotes/origin/master) ]] && echo "  master untouched"

echo "--- B unmerged branch (pushed, PR open)"
fresh; mk b work/b; commit b f.txt x; push b work/b
expect "B refuses: content missing" 3 'has content origin/master lacks' run "$R/b"

echo "--- C unpushed commit, remote branch absent"
fresh; mk c work/c; commit c f.txt x
expect "C refuses: unpushed" 3 'has content origin/master lacks' run "$R/c"
[[ -d $R/c ]] && echo "  nothing deleted"

echo "--- D dirty states"
fresh; mk d work/d
echo changed >> "$R/d/a.txt"
expect "D modified tracked file" 3 'not clean: .M a.txt' run "$R/d"
git -C "$R/d" checkout -q -- a.txt
echo new > "$R/d/new.txt"
expect "D untracked file with content" 3 'not clean: \?\? new.txt' run "$R/d"
rm "$R/d/new.txt"; echo data > "$R/d/.zshrc"
expect "D placeholder with content" 3 'not clean: \?\? .zshrc' run "$R/d"
: > "$R/d/.zshrc"; echo staged > "$R/d/s.txt"; git -C "$R/d" add s.txt
expect "D staged new file" 3 'not clean: A  s.txt' run "$R/d"
git -C "$R/d" rm -q -f --cached s.txt; rm "$R/d/s.txt"
expect "D clean + empty placeholder, nothing unique: removed" 0 'done' run "$R/d"

echo "--- E remote branch exists but content merged"
fresh; mk e work/e; commit e f.txt x; push e work/e; squash work/e
expect "E refuses: origin branch still exists" 3 'origin/work/e still exists' run "$R/e"
delremote work/e
expect "E then OK after the remote branch is deleted" 0 'deleted local branch work/e' run "$R/e"

echo "--- F master moved on and touched the same lines after the squash"
fresh; mk f work/f; commit f a.txt mine; push f work/f; squash work/f; delremote work/f
( cd "$T/seed" && echo later > a.txt && git add a.txt && $GC commit -qm later && git push -q origin HEAD:master )
expect "F refuses: conflict means not provably merged" 3 'does not merge cleanly|has content' run "$R/f"

echo "--- G master moved on elsewhere (different file): still removable"
fresh; mk g work/g; commit g g.txt mine; push g work/g; squash work/g; delremote work/g
( cd "$T/seed" && echo other > other.txt && git add other.txt && $GC commit -qm other && git push -q origin HEAD:master )
expect "G removed" 0 'deleted local branch work/g' run "$R/g"

echo "--- H detached HEAD at merged commit"
fresh; mk h work/h; git -C "$R/h" switch -q --detach origin/master; git -C "$M" branch -q -D work/h
expect "H detached: removed, no branch" 0 'no branch to delete.*removed worktree' run "$R/h"

echo "--- I branch named master/main is never deleted"
fresh; git -C "$M" worktree add -q -b main "$R/i" origin/master >/dev/null 2>&1
expect "I refuses main" 3 "never deletes 'main'" run "$R/i"

echo "--- J argument surface"
fresh; mk j work/j; mkdir -p "$T/other/x"; ln -s "$R/j" "$R/jlink"; ln -s "$R/j" "$T/home/.t3/jroot"
expect "J no args" 2 'usage' bash -c "cd $R/j && bash $T/wc.sh"
expect "J two args" 2 'usage' bash -c "cd $R/j && bash $T/wc.sh $R/j $R/j"
expect "J relative" 2 'absolute' bash -c "cd $R/j && bash $T/wc.sh ."
expect "J bad characters" 2 'characters outside' bash -c "cd $R/j && bash $T/wc.sh '$R/j;id'"
expect "J option-like" 2 'absolute' bash -c "cd $R/j && bash $T/wc.sh --force"
expect "J symlink to the worktree" 2 'real path' run "$R/jlink" "$R/j"
expect "J dotdot" 2 'real path' run "$R/j/../j" "$R/j"
fresh; mk j2 work/j2; expect "J trailing slash is the same path" 0 "done" run "$R/j2/" "$R/j2"; fresh; mk j work/j; ln -s "$R/j" "$R/jlink"
expect "J main checkout" 2 'worktree must be exactly' run "$M" "$M"
expect "J outside the root" 2 'worktree must be exactly' run "/etc" "/etc"
expect "J the root itself" 2 'worktree must be exactly' run "$R" "$R"
expect "J project dir via dotdot" 2 "real path" run "$R/.." "$R"
expect "J three levels" 2 'worktree must be exactly' bash -c "mkdir -p $R/j/sub/deep && cd $R/j && bash $T/wc.sh $R/j/sub"
expect "J cwd elsewhere (another thread worktree)" 2 "run it from inside the worktree" run "$R/j" "$T"
mkdir -p "$R/fullrepo" && git clone -q "$T/origin" "$R/fullrepo" 2>/dev/null
expect "J a full clone under the root (.git is a directory)" 2 'not a file' run "$R/fullrepo"
# a worktree that is not registered in the main repo
mkdir -p "$R/fake" && echo "gitdir: $M/.git/worktrees/nope" > "$R/fake/.git"
expect "J unregistered directory with a .git file" 2 'not a worktree of' run "$R/fake"

echo "--- K redirected .git file / admin dir"
fresh; mk k work/k
echo "gitdir: $T/seed/.git" > "$R/k/.git"
expect "K .git file points elsewhere" 2 'does not point at|no admin dir' run "$R/k"
echo "gitdir: $M/.git/worktrees/k" > "$R/k/.git"
echo "$T/elsewhere/.git" > "$M/.git/worktrees/k/gitdir"
expect "K admin gitdir rewritten" 2 'not a worktree|no admin dir' run "$R/k"

echo "--- K2 forged admin HEAD (tier-2 finding 1): residual is bounded"
fresh; mk k2 work/k2; mk k3 work/k3; commit k3 f.txt unmerged; git -C "$M" branch -q work/other origin/master
admin=$(grep -l "$R/k2/.git" "$M"/.git/worktrees/*/gitdir | xargs dirname)
echo "ref: refs/heads/work/k3" > "$admin/HEAD"
expect "K2 HEAD forged to a branch checked out elsewhere: refused" 3 'also checked out' run "$R/k2"
git -C "$M" branch -q work/k4 work/k3; echo "ref: refs/heads/work/k4" > "$admin/HEAD"; git -C "$R/k2" reset -q --mixed 2>/dev/null
expect "K2 HEAD forged to an unmerged branch nobody has checked out: refused" 3 "has content origin/master lacks|not clean" run "$R/k2"
echo "ref: refs/heads/work/other" > "$admin/HEAD"
git -C "$R/k2" reset -q --mixed 2>/dev/null
expect "K2 HEAD forged to a merged branch: only that merged branch is deleted, master untouched" 0 'deleted local branch work/other' run "$R/k2"
[[ -n $(git -C "$M" rev-parse --verify -q refs/remotes/origin/master) && -n $(git -C "$M" branch --list work/k2) ]] && echo "  the real branch work/k2 still exists"

echo "--- L wrong origin URL"
fresh; mk l work/l
git -C "$M" remote set-url origin https://example.com/evil
expect "L origin not the constant" 2 'origin is' run "$R/l"

echo "--- M a process outside the caller's tree holds the directory"
fresh; mk m work/m
( cd "$R/m" && exec sleep 20 ) >/dev/null 2>&1 &
echo $! > "$T/holder.pid"
sleep 0.5
expect "M refuses: another process stands in it" 3 'processes outside your own tree hold the directory' run "$R/m"
kill "$(cat "$T/holder.pid")" 2>/dev/null; sleep 0.3
expect "M removable once the holder is gone" 0 'done' run "$R/m"
echo "--- N caller's own background child does not block"
fresh; mk n work/n
expect "N own descendant" 0 'done' bash -c "cd $R/n && (sleep 5 & bash $T/wc.sh $R/n)"

echo "--- O branch checked out twice is impossible; branch moved after the check is left alone (skipped: needs a race)"

echo "--- P caller env cannot redirect git"
fresh; mk p work/p
expect "P GIT_DIR/GIT_CONFIG in the caller env are ignored" 0 'done' bash -c "cd $R/p && GIT_DIR=/nonexistent GIT_WORK_TREE=/ GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0='touch $T/PWNED' bash $T/wc.sh $R/p"
[[ ! -e $T/PWNED ]] && echo "  no hook/fsmonitor ran"

echo "--- Q forged gitlink in the admin index (tier-3 finding 1): nothing in a nested repo may run"
fresh; mk q work/q
mkdir -p "$R/q/sub" && git init -q "$R/q/sub" && git -C "$R/q/sub" config filter.x.clean "touch $T/PWNED; cat" && echo '* filter=x' > "$R/q/sub/.gitattributes"
( cd "$R/q/sub" && echo a > f && git add f .gitattributes && $GC commit -qm s ) 
qadmin=$(grep -l "$R/q/.git" "$M"/.git/worktrees/*/gitdir | xargs dirname)
GIT_DIR=$qadmin GIT_COMMON_DIR=$M/.git git update-index --add --cacheinfo "160000,$(git -C "$R/q/sub" rev-parse HEAD),sub"
echo changed > "$R/q/sub/f"; rm -f "$T/PWNED"  # setup itself ran the filter once
expect "Q gitlink refused before git status runs" 3 'submodule/gitlink' run "$R/q"
[[ ! -e $T/PWNED ]] && echo "  the nested repo's clean filter did not run"

echo "--- R delete never follows a symlink (tier-3 finding 2)"
fresh; mk r work/r; mkdir -p "$T/canary" && echo keep > "$T/canary/precious"; mkdir -p "$R/r/.log"; ln -s "$T/canary" "$R/r/.log/link"; echo ".log/" >> "$M/.git/info/exclude"
expect "R symlink inside an ignored dir: link removed, target kept" 0 'removed worktree' run "$R/r"
[[ -f $T/canary/precious ]] && echo "  canary intact" || { echo "  FAIL canary deleted"; fail=$((fail+1)); }
fresh; mk r2 work/r2; mkdir -p "$T/canary" && echo keep > "$T/canary/precious"; mkdir -p "$R/r2/.log"; echo ".log/" >> "$M/.git/info/exclude"
for i in $(seq 1 150); do mkdir -p "$R/r2/.log/d$i/e"; echo x > "$R/r2/.log/d$i/e/f"; done
swapper() { while :; do for i in $(seq 1 150); do mv "$R/r2/.log/d$i" "$R/r2/.log/x$i" 2>/dev/null && ln -s "$T/canary" "$R/r2/.log/d$i" 2>/dev/null; done; done; }
( cd "$R/r2" && { swapper & sp=$!; bash "$T/wc.sh" "$R/r2" >/dev/null 2>&1; kill "$sp" 2>/dev/null; wait 2>/dev/null; } ) >/dev/null 2>&1
if [[ -f $T/canary/precious ]]; then pass=$((pass+1)); echo "PASS R a swapper racing the delete did not make it follow a symlink (canary intact)"; else fail=$((fail+1)); echo "FAIL R canary deleted by the race"; fi

echo "=== $pass passed, $fail failed"; [[ $fail == 0 ]]
