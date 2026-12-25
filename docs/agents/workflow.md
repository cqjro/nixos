# Change workflow: branches, PRs, testing, merging, generations

The rules are summarised in [AGENTS.md](../../AGENTS.md#change-workflow); this is
the full procedure. GitHub (`cqjro/nixos`, default branch `master`) is the hub
between machines: every unit of work is a branch and a PR, and only merged
`master` is switched into a recorded generation.

## Machines and what each may do

Each machine runs its own T3 server and its own checkout. Pick the machine by
picking the T3 environment in the client.

| Thread runs on | Edit config for | `eval` | `build` | `test` / `dry` | `switch` |
| --- | --- | --- | --- | --- | --- |
| THEOCIDE (home, fast) | any host | any host | THEOCIDE, MENTICIDE, CHRONOCIDE (REGICIDE only once its firmware is imported here) | THEOCIDE locally (card in a Supervised thread plus the askpass dialog at the desk, or the human in a terminal incl. T3's); MENTICIDE only by the human from a terminal (`--target`) | THEOCIDE, from merged `master`, human-approved (same routes) |
| MENTICIDE (away, always on) | any host | any host — **eval-only for THEOCIDE** | MENTICIDE only (**never another host**: the disk fills; `rebuild.sh build` refuses); other hosts by [delegating to a THEOCIDE thread](#delegating-a-theocide-build-from-another-machine) | human, over SSH | human, over SSH |

- **Only THEOCIDE builds other hosts; every other machine builds only itself.** A
  THEOCIDE build there filled the disk. Use `./rebuild.sh eval HOST`; the build
  runs on THEOCIDE. `rebuild.sh` enforces this for `build`/`switch` (`build_host`),
  but a raw `nix build` is not guarded.
- MENTICIDE agents run as the `t3code` system user and cannot sudo, so every
  activation on MENTICIDE is the human's (`ssh menticide`, then `./rebuild.sh test|switch MENTICIDE`).
- MENTICIDE has its own clone of the repo, owned by `t3code` in its home
  (`/var/lib/t3code`), and a `./rebuild.sh build MENTICIDE` was tested there. A
  MENTICIDE thread is therefore a full repo thread: edit, `check`, `eval`, build
  MENTICIDE and commit/push like on THEOCIDE (a THEOCIDE build is delegated,
  see below).
  Building MENTICIDE needs its firmware imported into MENTICIDE's store once
  (`nix run .#t2-firmware-import -- MENTICIDE`; see `docs/firmware.md`). That
  clone is agent-writable, so it must never be the source of a privileged
  switch: the human switches from their own `master` checkout.
- A MENTICIDE build done on THEOCIDE can be shipped instead of rebuilt:
  `nix copy --no-check-sigs --to ssh-ng://menticide <toplevel path>` (run on
  THEOCIDE from a clean `master` build, so the path matches what MENTICIDE
  computes), then the switch on MENTICIDE is a cache hit. `--no-check-sigs` is
  needed because locally built paths are unsigned; it works because `cairo` is a
  trusted Nix user on MENTICIDE (`modules/hosts/MENTICIDE/machine.nix`). Run by the
  human (it uses SSH keys agents cannot reach). Use it when MENTICIDE cannot
  rebuild a fixed-output derivation itself (this is how generation 38 was
  switched on 2026-11-06, before the pnpm FODs were made reproducible, see
  gotchas.md); the `dry`/`switch` on MENTICIDE then never builds it.

### One project, either machine

The repo is one T3 project (T3 identifies it by its git remote,
`github.com/cqjro/nixos`) that exists on both servers; pick the machine by
picking the environment when you start a thread.

- **T3 does not move code between machines.** Each machine has its own
  clone, and GitHub is the hub. A thread is bound to the server that runs it
  (its agent process, worktree and filesystem live there), so "switching
  machine" means pushing the branch and starting or forking a thread on the
  other environment, not moving a running thread.
- **A branch lives on one machine at a time.** Hand off by pushing, then
  `git fetch` and check the branch out on the other machine; do not commit to
  it in both places.
- **Verified 2026-11-07** (master `0949eb1`, then a throwaway branch each way):
  both servers list the repo as a project with the same
  `repositoryIdentity.canonicalKey` (`github.com/cqjro/nixos`; MENTICIDE's root is
  `/var/lib/t3code/nixos`); `check` and `build MENTICIDE` pass on both machines
  and yield the **identical** MENTICIDE toplevel from the same commit and
  `flake.lock`; `eval THEOCIDE` passes on MENTICIDE (no RAM/disk problem); a
  branch pushed with `./rebuild.sh push` on either machine is fetched and
  built/checked on the other (`git fetch origin`, `git switch --detach
  origin/<branch>`) with the same toplevel path. Auto threads on both machines
  push over HTTPS without a card. A docs-only commit still changes the toplevel
  (the `git-<sha>` label), so compare paths only for the same commit.
- Prefer MENTICIDE for edits, evals and MENTICIDE builds when THEOCIDE is off;
  prefer THEOCIDE for anything that builds THEOCIDE. Both draw on the same
  Pro quota, so a second machine adds availability, not throughput.

### Activating a system (switch, test, dry, revert)

Agents cannot run these on their own: `sudo` has no passwordless rule
(deliberately: an agent that can get code merged and switched owns root), and
`claude-guard` refuses the commands in **Auto** and Full access, where no
person would see a card ([security.md](security.md#t3-runtime-modes)).

- **From a thread that needs a switch to continue** (Auto, or any mode):
  launch a **Supervised child thread** for just that step with
  `t3_thread_launch` (`runtimeMode: "approval-required"`; confirm in the launch
  result that it really is Supervised). Its `ask` card is the approval. On
  THEOCIDE the sudo password is typed in the desktop's GUI askpass dialog, so
  that route only completes when someone is at the machine. Otherwise hand the
  human the exact command and wait.
- **THEOCIDE from your phone:** open the THEOCIDE environment's terminal in
  T3 (tested 2026-11-06: a real tty, `sudo -v` takes the password) and run it
  from the main checkout as a plain command: `cd ~/.nixos && ./rebuild.sh
  switch THEOCIDE` (worked on 2026-11-06). Do not wrap it in `systemd-run
  --user --wait` without `--pty` and `--working-directory`: it then has no tty
  (so `rebuild.sh` falls back to the GUI password dialog), no visible output
  and runs in `$HOME`. Keep terminal scope off phone pairing tokens unless you
  need it: a token with terminal scope is as powerful as the server's user
  (revoke it if the phone is lost).
- **MENTICIDE:** `ssh menticide` (from the phone too), then `./rebuild.sh switch
  MENTICIDE` in the human's checkout. Agents never switch MENTICIDE and there is no
  privileged switch service.
- A MENTICIDE thread cannot activate THEOCIDE (`rebuild.sh` refuses a host that
  is not the local machine, and a remote activation needs a terminal).
  THEOCIDE is told about merged changes by the unswitched-changes notifier,
  and switches when you do; nothing pulls or switches automatically.

### Delegating a THEOCIDE build from another machine

When a step needs something only THEOCIDE may run (a `build` or closure diff
of a host other than the one you are on) and this thread is on MENTICIDE or
REGICIDE, **do it yourself through the linked environment; do not hand the
human the command and do not list it as a **You** step.** The only things
that still go to the human are activation/sudo
([above](#activating-a-system-switch-test-dry-revert)) and the push card where
one appears.

**Confirmed 2026-12-25** (first real delegation, the TubeHaus bump, PR #151):
Auto on MENTICIDE reaches THEOCIDE through the linked environment with no
approval card and no `capability_denied`. Everything below ran that way:
`t3_environment_links`, `t3_project_list`, `orchestrator_capabilities`,
`t3_thread_launch`, `t3_thread_wait`, `t3_thread_read` and `t3_thread_organize`
with THEOCIDE's `environmentId`.

1. **Push first.** `./rebuild.sh push` the branch (T3 does not move code; the
   THEOCIDE thread fetches from GitHub). Note the pushed commit SHA. Do not
   commit to the branch on THEOCIDE: the build thread only builds and reports.
2. **Is THEOCIDE up?** `t3_environment_links`: the THEOCIDE entry must be
   `reachable`. If it says expired, that is a hard blocker (linking needs the
   UI); report it with the exact status. If it is not reachable, go to
   [Queueing](#queueing-while-theocide-is-offline).
3. **Launch the build thread.** `t3_project_list` with THEOCIDE's
   `environmentId` and take the project whose
   `repositoryIdentity.canonicalKey` is `github.com/cqjro/nixos` (the read works
   from MENTICIDE). Then `t3_thread_launch` with `environmentId` (THEOCIDE's),
   `projectId` (that project's), `runtimeMode: "auto"` (never `full-access`), a
   `title` such as `THEOCIDE build check: <branch>`, a `clientRequestId` built
   from the branch and short SHA (a lost reply is retried with the same id, so
   it never starts a second thread), `workspaceStrategy: {type: "worktree",
   baseRef: "origin/master", branch: "<unique name>", startFromOrigin: true}`
   and the task below as `message`. The worktree is only a clean checkout: pick
   a throwaway branch name (for example `t3/build-<slug>-<shortsha>`), never the
   pushed branch's own name, and the task checks out the pushed SHA detached.

   Do not use `delegate_task` for this. With a linked `environmentId` it refuses
   `isolation: "worktree"` (observed 2026-12-25): "A task in a linked
   environment runs in that project's checkout; isolation "worktree" is not
   supported there. Omit isolation, or use t3_thread_launch with environmentId
   and a worktree workspaceStrategy." Omitting `isolation` is not an option
   either: the build would run in THEOCIDE's main `~/.nixos` checkout, which
   must stay clean and would collect the `result` links. Nothing simpler is
   accepted, so this is the route.

   The task (`message`) is self-contained, because the thread starts without
   this one's history, and free of secrets:

   > Build check for branch `<branch>` at commit `<sha>`. In your worktree run
   > `git fetch origin && git switch --detach <sha>`, then `./rebuild.sh check
   > <hosts>` and `./rebuild.sh build <host>` for each of `<hosts>`. Run `gh`
   > and `./rebuild.sh` as plain commands (not chained or piped). Make no
   > commits, push nothing, never run `switch|test|dry|revert` or `sudo`. Reply
   > with PASS or FAIL per host, the toplevel store path, the closure-diff
   > summary, the path of your worktree, and for a failure the exact error
   > lines. If a T2 host's firmware is missing, report the host and stop on it;
   > do not read or list firmware directories.
   >
   > When you have replied with the result, and nothing is needed from the
   > human, settle this thread with `t3_thread_organize` (`action: settle`, no
   > `threadId`; load the tool with ToolSearch first). If a human action is
   > needed (for example missing firmware), do not settle; say what is needed.

   Add any change-specific check the build alone does not prove (the TubeHaus
   trial asked for the unpacked `.deb` layout) as one more sentence. `rebuild.sh`
   prints a closure diff only for the host it runs on, so for the other hosts
   expect PASS and the toplevel path, not a diff.
4. **Wait, once.** A thread started with `t3_thread_launch` is a top-level
   thread, not a delegated task: **its completion does not wake this thread**
   (a `delegate_task` completion does; observed 2026-12-25). Do not poll with
   `t3_thread_read`, `sleep` or a loop. Either make a single `t3_thread_wait`
   with its `threadId`, THEOCIDE's `environmentId`, `untilDelegatedWorkSettled:
   true` and a generous `timeoutMs` (the TubeHaus build, three hosts, took
   under three minutes; a cold build takes longer), or, when the result is not
   needed yet, end the turn and list the thread under **Waiting on**. Nothing
   resumes an ended turn: say so, and read the child on the next turn.
5. **Collect and tidy.** `t3_thread_read` the child with a small `limit` for
   its final reply. On FAIL, fix it here, push, and launch a new build thread
   (not a message to the old one). On PASS, continue the lifecycle. If the
   child is still unsettled (it settles itself only when no human action is
   needed), settle it: `t3_thread_organize` with its `threadId`, THEOCIDE's
   `environmentId` and `action: settle`. The thread's worktree and its `result`
   links stay on THEOCIDE until the human removes them ([AGENTS.md
   gotcha](../../AGENTS.md#gotchas), build `result` links pin whole closures):
   give the path the child reported in the final `Path to close`, as a
   **You** step.

#### Queueing while THEOCIDE is offline

T3 has no durable cross-machine job queue, and a message queued in a thread
(`t3_queue`) is not a job for another machine. MENTICIDE is always on, so it
polls for THEOCIDE:

1. After step 1 above, `schedule_task` with `schedule: {type: "interval",
   everyMs: 1800000}` (30 min), `bindToCurrentThread: true` (the result lands
   back in this thread), `title: "Queued THEOCIDE build: <branch>"`, and a
   prompt that is the whole job, since each run starts without this turn's
   context: the branch, the pinned commit SHA, the hosts, the step 3 task text
   and launch shape (with a fixed `clientRequestId`, so a run that is cut off
   and repeated cannot start a second build thread), and these rules:
   - Call `t3_environment_links` first. If THEOCIDE is not `reachable`, answer
     with one line ("THEOCIDE still offline") and stop; do nothing else.
   - If it is reachable, do steps 3-5 above (launch, one `t3_thread_wait`,
     collect and settle the child), then delete this scheduled task
     (`delete_scheduled_task`) so it never fires again.
   - If the task has existed for 48 hours (compare its creation time),
     delete it and tell the human THEOCIDE never came up.
2. End the turn with the job under **Waiting on**: "THEOCIDE coming online
   (scheduled task `<id>`)", never as a **You** step. Starting THEOCIDE is not
   something to ask for; it will happen when the human next uses it.
3. If the branch changes before THEOCIDE returns, update the task's prompt
   with the new SHA (`schedule_task` with `scheduledTaskId`), or delete it and
   queue again. A queued job always builds the commit it names.
4. The polls spend the shared Pro quota, so keep the prompt short, do not
   shorten the interval below 30 minutes, and queue one task per branch, not
   per host.

The scheduled-task variant is still untested end to end (the 2026-12-25 trial
found THEOCIDE reachable, so nothing was queued). On first use confirm that a
run can call `t3_thread_launch` and `t3_thread_wait` against THEOCIDE, that the
result posts into the bound thread, then record the date here.

## Checkouts

- `~/.nixos` (main checkout) stays on `master` and clean. It is where the
  human switches from. Nothing pulls it automatically: `./rebuild.sh switch`
  fetches and fast-forwards `master` itself, and agents never touch it.
- **MENTICIDE's clone (`/var/lib/t3code/nixos`, the project root) is kept
  current by a timer.** Threads and skills read AGENTS.md, `rebuild.sh` and the
  docs from it, and a clone left 39 commits behind (2026-12-24) kept sending the
  human to run builds by hand after the fix was merged. `menticide-clone-ff`
  (`modules/server/menticide-clone-ff.nix`, script
  `modules/scripts/menticide-clone-ff.sh`) runs as `t3code` every 15 minutes and
  at boot: an anonymous `git fetch` of `master` (the repo is public; no
  credential is used) then `git merge --ff-only`. It never resets, checks out,
  cleans, stashes or forces, and never touches linked worktrees. It **skips**,
  logging one line (`journalctl -u menticide-clone-ff`), when the checkout is not
  on `master`, has uncommitted changes to tracked files (untracked files are
  fine), is mid-merge/rebase, has a git lock file, or has diverged from
  `origin/master`; a failed fetch or merge fails the unit. So keep the root clean
  on `master` (work in worktrees) and a skip means someone left it dirty. It
  would stop working if the repo went private (it carries no token).
  `systemctl start menticide-clone-ff` forces a run.
- Work happens in T3 worktrees (`~/.t3/worktrees/.nixos/<branch>`), one per
  branch. `./rebuild.sh` operates on the checkout it lives in, so run it from
  the worktree. Uncommitted edits are not copied into new worktrees; push
  before launching a thread that depends on local-only commits.
- Never have the same branch checked out and committed to on two machines at
  once. Hand off by pushing, then fetching on the other machine.

## Lifecycle of a change

1. **Branch.** One TODO item = one thread = one worktree = one branch:
   `todo/<slug>` (TODO.md items), `fix/<slug>` (ad-hoc fixes),
   `auto/<slug>` (opened from a scheduled-thread finding),
   `workflow/<slug>` (agent tooling and docs). Base it on `origin/master`.
   From another thread: `t3_thread_launch` with
   `workspaceStrategy: {type: "worktree", baseRef: "master", branch: "todo/<slug>", startFromOrigin: true}`.
2. **Implement.** Follow AGENTS.md conventions; check options and packages
   with mcp-nixos before using them. Update README/AGENTS/docs and remove the
   TODO.md item in the same branch.
3. **Commit** on the branch (allowed; a commit on `master` asks). Plain descriptive subjects, no
   generation metadata. Several commits are fine; the merge squashes them.
4. **Verify** (agent, no root): `./rebuild.sh check HOST...` (tier 0), then
   `./rebuild.sh build HOST` for every affected host this machine may build.
   Affected hosts = the hosts whose module lists in `modules/hosts/host.nix`
   or `machine.nix` imports reference a changed fragment. Empty output with
   exit 0 from `build` is success; the log is `.log/nixos-build.log`.
5. **Test-activate** (optional, human-approved): `./rebuild.sh test HOST`
   activates the branch build without a boot entry or generation; `./rebuild.sh
   revert` (or a reboot) returns to the recorded generation. `./rebuild.sh dry
   HOST` lists what a switch would restart without changing anything — prefer it
   on MENTICIDE for network/SSH/Tailscale/boot/cloudflared changes, where a bad
   activation on a headless box needs physical access.
6. **Review** — see [review.md](review.md) for the tiers.
7. **Push** the branch: `./rebuild.sh push` (pushes the current branch, never
   forced; refuses `master` without a terminal).
8. **Open the PR** (allowed for this repo; `--repo` elsewhere asks): `gh pr create --base master --head <branch>
   --title "<what changed>" --body-file <filled template>` using
   [`.github/pull_request_template.md`](../../.github/pull_request_template.md).
   Then call T3's `link_pull_request` with the PR URL. If asked to babysit it,
   `watch_pull_request` and end the turn (T3 wakes the thread); call
   `unwatch_pull_request` when handing back.
9. **Keep it current.** If `master` moved, `gh pr update-branch <N>` (merges
   master into the branch on GitHub; no force-push) or `git merge origin/master`
   locally, then re-run step 4. Conflict hotspots: README.md, AGENTS.md,
   TODO.md, `modules/hosts/host.nix` — keep edits there small.
10. **Merge.** Only when the human asks. The agent runs
    `gh pr merge <N> --squash --delete-branch`; approving that permission card
    in T3 **is** the approval (PRs are authored with the human's own token, so
    GitHub's self-approval is unavailable). The squash commit's subject is the
    PR title plus `(#N)`. Once the PR is MERGED, the merging thread cleans up
    without asking, including its own worktree through `worktree-cleanup`
    ([After a merge](#after-a-merge-clean-up-your-own-worktree)).
11. **Switch** the affected hosts from merged master (human-approved):
    on the host, in `~/.nixos`: `./rebuild.sh switch HOST` (it fetches and
    fast-forwards `master` first, and refuses if `master` has diverged or the
    tree is dirty while behind). Optionally note the result on the PR
    (`gh pr comment <N> --body "THEOCIDE: generation 231"`).

`switch` refuses to run off `master`, so unmerged work can only ever be
test-activated. The human can still bypass this for an emergency with plain
`sudo nixos-rebuild switch --flake .#HOST`; that generation is then
stamped with the branch commit (or `-dirty`).

## Generation tracking

`modules/essentials/config-revision.nix` (in every host's module list) sets

- `system.configurationRevision` = the flake's git commit (`<sha>-dirty` if
  built from a tree with uncommitted changes) — the "Configuration Revision"
  column of `nixos-rebuild list-generations` and `nixos-version --json`;
- `system.nixos.tags = [ "git-<shortsha>" ]` — the short hash in the boot menu
  entry and the system path name.

`./rebuild.sh generations [--target USER@IP]` prints each generation with the
subject of the commit it was built from (for squash merges: PR title + `#N`).
Generations from before this module fall back to the subject of the old
`HOST: <gen> … || message` metadata commit. The flake metadata only carries the
hash, so the message is looked up in git at listing time; on a clone that lacks
the commit it says so (`git fetch`).

There is no post-switch commit any more: the commit exists before the switch,
and the generation records it. The interactive `./rebuild.sh` on `master`
therefore runs build → commit → switch → push.

## Model and effort per task

TODO.md items carry a 1–10 effort score. One provider (Claude, Pro plan) means
every thread draws from the same quota, so more threads is not more throughput
— keep about three build-heavy threads in flight.

| Work | Model | Effort |
| --- | --- | --- |
| Triage, scheduled checks, tier-1 reviews | Haiku | low |
| Effort 1–3 | Sonnet | medium |
| Effort 4–6 | Sonnet | high |
| Effort 7–10 | Opus to plan (plan mode, no edits), then Sonnet (high) to implement | — |
| Review escalation (tier 3) | Opus | high |

Avoid `ultra` reviews (billed) and T3's heaviest multi-agent effort for routine
config work. The `start-todo` skill applies this table when launching a thread.

## Path to close

A thread exists to finish one piece of work, so every reply to the human ends
by showing the way to finishing it. Use this block, after the answer itself:

```markdown
### Path to close
1. **Agent** — re-run `check` and `build` for THEOCIDE and MENTICIDE.
2. **You** — approve the push card.
3. **Agent** — open the PR and link it to this thread.
4. **You** — say "merge it", then `./rebuild.sh switch MENTICIDE`. *(closes the thread)*

**Delegated:** scheduled drift check → [Scheduled threads](t3-thread://v1/<threadId>)
**Waiting on:** firmware PR merging first
```

- **One ordered list, both perspectives.** Tag each step **Agent** (what this
  thread will do next, only when it cannot yet because a **You** step or an
  outside event comes first; otherwise do it now, see
  [AGENTS.md "Keep going"](../../AGENTS.md#keep-going-do-not-hand-back-what-you-can-run))
  or **You** (decisions, approvals, commands only the
  human can run, such as `switch`, sudo or anything on another machine).
  Order the steps by dependency, so the first one is always the next thing to
  happen, and mark the last one *(closes the thread)*.
- **Concrete steps.** Each step names a command, file, PR or decision, not
  "follow up". Questions the human must answer are **You** steps.
- **Delegated** lists work handed to another thread, subagent or scheduled
  task, linked as `t3-thread://v1/<threadId>` or by task id. Delegated work
  does not keep this thread open; the receiving thread owns it.
- **Waiting on** lists outside events (another PR, a reboot, an upstream fix)
  that gate a step. Omit empty sections.
- Keep it short and update it every reply. Drop finished steps, and do not
  repeat what the answer above already explained.

### Settling

When the list is empty, or every remaining step is delegated, replace it with a
recommendation to settle, after checking:

- commits are pushed (or deliberately local, and the human knows why);
- every PR from this thread is linked (`list_thread_pull_requests`), merged or
  handed off, and `unwatch_pull_request` has been called;
- delegated work has a named owner thread or task;
- the worktree has no uncommitted changes (`git status`), and docs, TODO.md
  and memory are updated.

Then recommend one of:

- **Settle** — done. T3's `t3_thread_organize` `settle`, only after the human
  agrees; it takes effect when the turn ends.
- **Snooze until <event>** — the only thing left is waiting, e.g. for a PR
  merge or a reboot.
- **Archive** — the work was abandoned or superseded (say by what).

### After a merge: clean up your own worktree

Cleanup is not an optional prompt: the thread that ran `gh pr merge
--delete-branch` does it without asking, as soon as the PR is MERGED, in this
order:

1. `gh pr view <N> --json state,headRefOid`: `state` is `MERGED`, and
   `git status` shows no changes (ignore the sandbox `/dev/null`
   placeholders, which are never staged).
2. `unwatch_pull_request`, and say what is left. **Write the final reply and
   its `Path to close` now, before step 3**: step 3 deletes the directory your
   shell stands in, so **it is the last tool call of the thread**; after it only
   non-shell tools, such as T3's, still work, and its own call may report exit 1
   with a `getcwd` error after `done` (the shell's cwd is gone; not a failure).
3. Run the helper, as a plain command with your worktree's absolute path as the
   only argument (the path is your `pwd`, `~/.t3/worktrees/<project>/<name>`):

   ```bash
   /run/current-system/sw/bin/worktree-cleanup <absolute path of your worktree>
   ```

   It prints one line per check and per action: `checked: …`, `removed result
   link …`, `removed worktree …`, `deleted local branch …`, `done` (exit 0).
   On `refused: …` (exit 3) nothing was changed: read the reason, fix it if you
   can (a dirty tree, a branch still on `origin`, a process of yours that is not
   a child of the shell) and run it again; otherwise use the fallback below.
   Exit 2 is a bad argument or environment, exit 1 a failure part-way (the output says what was and was not deleted; the branch is only deleted
   after the directory is gone).

**What the helper decides** (`modules/scripts/worktree-cleanup.sh`, rationale
and attack surface in [security.md](security.md#worktree-cleanup-runs-unsandboxed)).
It acts only on the worktree you are working in (your cwd must be inside it)
and refuses unless all of these hold, failing closed on any doubt:

- the path is exactly `~/.t3/worktrees/<project>/<name>`, already a real path (no
  symlink, no `..`), owned by you, a linked worktree (`.git` is a file) that
  the main checkout lists in `git worktree list`; never the main checkout;
- the tree is clean and has no submodule (a gitlink refuses): `git status` shows nothing except the sandbox's empty
  placeholder entries and `result*` links; **an untracked file with content
  refuses** (the force removal would delete it). Ignored files (`.log/`,
  `result*`) go with the worktree;
- **everything on `HEAD` is already in `origin/master`**, tested after a `git
  fetch --prune origin` as: merging `HEAD` into `origin/master`
  (`git merge-tree --write-tree`) is clean and gives exactly `origin/master`'s tree.
  That holds after a squash merge, where `merge-base --is-ancestor` and `git
  cherry` say "unmerged", and it refuses on a commit that was never pushed or
  merged. A conflict (master changed the same lines since) also refuses: the
  helper cannot prove it, so you or the human decide;
- the worktree's branch no longer exists on `origin` (`gh pr merge
  --delete-branch` deletes it). A detached `HEAD` has no branch to check;
- no process outside your own process tree (the agent and its children) has the
  directory as cwd, root, exe or an open file (a terminal the human left in it,
  an editor, another agent). Retried for two seconds, because T3 itself may run a
  transient `git status` there.

It then removes the top-level `result*` links (they are GC roots), the worktree
directory and its `.git/worktrees` entry (GNU `rm -rf --one-file-system`, which cannot be
raced into following a symlink), and `git branch -D` of the branch that was checked out there,
only if it still points at the commit it checked. It never deletes another
branch, `master`/`main`, a branch checked out elsewhere, a tag or anything on the
remote, and it never touches another thread's worktree.

**Why the helper exists. Verified 2026-12-25, after #152 merged: a sandboxed
thread cannot remove its own worktree.** From inside its sandbox, `git worktree
remove --force <path>` fails with `error: failed to delete '<worktree>': Device
or resource busy` (and the same for the entry under `<common .git>/worktrees/`):
the protected paths in the worktree are read-only bind mounts and the thread is
standing in the directory. Nothing was deleted. `git branch -D <branch>` before
leaving it gives `cannot delete branch '<branch>' used by worktree at '<path>'`.
The same sandbox blocks `git worktree add`, `remove` and `prune` for other
paths, and T3 has no remove tool (`t3_worktree_*` only list, status and hand
off). The helper runs outside the sandbox, in the host's mount namespace, where
those bind mounts do not exist.

**Exercised on a live thread** (2026-12-25, MENTICIDE, smoke step 44 in a
Supervised thread and again in an Auto thread; evidence in security.md): no card and no classifier refusal,
and the process scan found only the thread's own processes, so T3 does not hold
the directory. The sandbox placeholders did not make the tree "not clean". The
last call reported exit 1 with a `getcwd` error after `done`, which is the
deleted cwd and not a failure: judge the run by the `done` line and the path
being gone, never by the exit code. Both runs passed with the same output.
If the helper does refuse, say so in the reply and use the fallback.

**Fallback (the human, from the main checkout)** when the helper refuses and the
reason is not yours to fix, or before the helper is switched:

```bash
git worktree remove --force <path>
```

Only the thread's own worktree and branch, never another thread's; do not get
around a refusal with `rm -rf`, a wrapper or a copy of the script. A THEOCIDE
build thread's worktree is on another machine, on a throwaway branch and
detached at the pushed commit, and it is finished long before the PR merges: its
parent settles it and reports the path ([step 5
above](#delegating-a-theocide-build-from-another-machine)), and the human
removes it with the fallback, or runs the helper themselves from inside it.
