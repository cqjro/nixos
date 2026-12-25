---
name: merge-pr
description: Merge an approved PR for this NixOS flake (squash) and hand the human the switch steps. Use only when the human explicitly asks to merge a PR.
---

# Merge a PR

1. `gh pr view <N> --json state,mergeable,mergeStateStatus,headRefName,title,body`
   and `gh pr checks <N>` (if any). Confirm the PR body's Verification and
   Review sections are filled and passing; if not, run the ship-pr skill first.
2. If `mergeStateStatus` is `BEHIND` or conflicted: `gh pr update-branch <N>`
   (or merge `origin/master` into the branch locally and push — never force),
   then re-run tier 0 for the affected hosts.
3. `gh pr merge <N> --squash --delete-branch`. The human approving this
   permission card is the approval; never retry a denied merge.
4. Tell the human how to roll it out, per affected host, from the host itself:
   `cd ~/.nixos && ./rebuild.sh switch HOST` (it fetches and fast-forwards master first)
   (MENTICIDE: over SSH; lockout-surface changes: `./rebuild.sh dry MENTICIDE` first
   and keep console access). Afterwards `./rebuild.sh generations` shows the
   new generation next to the PR title.
5. Clean up without asking, once the PR is MERGED (workflow.md, "After a
   merge"): `unwatch_pull_request`, then, as the thread's last shell command,
   run `/run/current-system/sw/bin/worktree-cleanup <absolute path of your
   worktree>` as a plain command. **Write the final reply first**: the helper
   deletes the shell's own directory, so no shell command works after it, and
   the call may report exit 1 with a `getcwd` error after `done`; success is the
   `done` line and the path being gone, not the exit code. It refuses unless the tree is clean and
   everything is in `origin/master`, then removes the `result*` links, the
   worktree and the local branch, one line each. On `refused: …` fix what it
   names and run it again; if the reason is not yours to fix (or the helper is
   not switched yet; the sandbox cannot do it itself, verified 2026-12-25:
   `Device or resource busy`), give the human the path and `git worktree remove
   --force <path>` as one **You** step. Never touch another thread's worktree
   or branch.
