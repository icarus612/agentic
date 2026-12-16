# Fix the Antigravity port and separate the Claude-only parts

**Type:** `rework` · **Module:** `plan-rework` · **Spec:** `antigravity-port-fixes-12-15-26.spec.md` · **Branch:** `feature/antigravity-port` (PR #16, draft; PR #9 already merged) · **Base:** `origin/main` at `c84e0c5`, already merged in · **Installed version:** `5b783ea`

> [!WARNING]
> **Guard-hook edits.** These subphases change scripts that run as hooks, or the hook list itself. The installed copies in `~/.claude` and `~/.gemini` do not change until the sync after PR #16 merges, with one exception: **1.3 installs one corrected guard early, as you chose in D1, and only if you also approve a second question just before the copy.** `agent-specific/claude/settings.json` is not edited.
>
> - **1.2** edits `agent-agnostic/hooks/lane-artifact-shell-guard.sh` (blocks forged approvals and shell writes to run files; both tools). It allows one exact file move and nothing else.
> - **1.3** copies that one file to `~/.claude/hooks/lane-artifact-shell-guard.sh` before PR #16 merges. It is live for every Claude session on this machine from that moment.
> - **2.1, 2.2** edit `agent-agnostic/hooks/branch-squash-guard.sh` (blocks bad pushes and writes on `main`; both tools).
> - **3.1** edits `agent-agnostic/hooks/scope-writes.sh`, `parent-tree-guard.sh`, `workflow-diff-check.sh` and the helper `dae-run-detect.sh` (both tools).
> - **3.2** edits `agent-agnostic/hooks/resolve-scratch.sh` (a helper, never wired).
> - **4.1** edits `agent-specific/antigravity/hooks/agy-hook-adapter.sh` and `agy-agent-register.sh` (Antigravity only).
> - **4.2** edits `agent-specific/antigravity/hooks/agy-permissions.sh` (Antigravity only).
> - **4.3** adds `agent-specific/antigravity/hooks/agy-fork-guard.sh` and wires it in `agent-specific/antigravity/hooks.json`.
> - **5.1** edits `agent-agnostic/hooks/sync-install.sh` (runs in check mode at Claude session start).
> - **5.2** moves `confirm-record.sh`, `confirm-check.sh`, `lane-bind-on-launch.sh`, `prose-question-guard.sh` and `claude-install-drift.sh` to `agent-specific/claude/hooks/`, edits `sync-install.sh`, and drops one line from `agent-specific/antigravity/hooks.json`.
> - **5.3** renames `agent-specific/antigravity/hooks/agy-confirm-check.sh`.
> - **6.3** edits `agent-agnostic/hooks/README.md` (text only, no script).

## Phase syllabus

- [ ] Phase 1: Groundwork
  - [done] 1.1: Live probes of both tools                                             (lane 3)
  - [done] 1.2: Allow one file move in the shell guard, and add a sealed test runner  (lane 6)
  - [done] 1.3: Approve the test runner, and install that one guard early             (after: 1.2)
- [ ] Phase 2: Push guard
  - [done] 2.1: Catch every way of writing `git ... push`                             (lane 1)
  - [done] 2.2: Let a chat run write its notes while on `main`                        (lane 1, after: 2.1)
- [ ] Phase 3: Chat-run marker
  - [done] 3.1: A main-checkout marker never reaches into a lane                      (lane 2, after: 1.3)
  - [done] 3.2: A chat run removes its own marker                                     (lane 2, after: 3.1)
- [ ] Phase 4: Antigravity runtime
  - [done] 4.1: Workers keep their role inside a lane                                 (lane 3, after: 1.1, 1.3)
  - [done] 4.2: Permission prompt sees every push                                     (lane 3, after: 4.1, 2.1)
  - [done] 4.3: Review steps run in a fresh session                                   (lane 3, after: 4.2)
- [ ] Phase 5: Install sync and the hook move
  - [done] 5.1: Make `sync-install.sh` safe to run from an old copy                   (lane 4)
  - [done] 5.2: Move the five Claude-only hooks, with the sync mapping                (lane 4, after: 5.1, 4.3)
  - [done] 5.3: One confirmation-check name on both tools                             (lane 4, after: 5.2)
- [ ] Phase 6: Rules, skills and wording
  - [done] 6.1: Valid rule triggers and skill headers                                 (lane 5, after: 1.1, 4.3)
  - [done] 6.2: Neutral wording and one translation file per tool                     (lane 5, after: 6.1, 3.2, 5.3)
  - [done] 6.3: Repo guides describe the new layout                                   (lane 5, after: 6.2)
- [ ] Phase 7: Prove it before merge
  - [done] 7.1: Affected tests and install rehearsals                                 (after: 2.2, 6.3)
  - [done] 7.2: Short live Antigravity checks                                         (after: 7.1)
  - [dropped] 7.3: One full live Antigravity build, with the user present                (after: 7.2)
- [ ] Phase 8: Record
  - [done] 8.1: Docs pages, known issues and changelog                                (after: 7.2)

## Goal & scope

**Goal.** Fix the 13 items from the audit of the Antigravity port, except item 6, without weakening Claude Code. Part of the work is already merged through PR #9. The rest lands in PR #16.

**Where this stands (12-16-26).** PR #9 was merged early by accident, as `c84e0c5`. The rest lands in PR #16, from the same branch.

- **There are two versions of `main` until then.** The local `main`, in the main checkout, is still at `5b783ea`. `origin/main`, on GitHub, is at `c84e0c5`. Where the difference matters, this plan and every command name one or the other, never just "main".
- **Do not sync, pull or fast-forward the local `main` until PR #16 has merged.** `origin/main` holds about half of this plan, including the guard version that failed its second cold review. This is the plan's own safety decision, not something the user asked for. The user did see it: the question they answered "Approve" to on 12-16-26 said "Until it merges, please don't sync the agentic repo to your machine."
- **Run no closeout for PR #9.** `cleanup-merged` pulls the local `main`, and removes the branch, the worktree and the run folder that PR #16 still needs. The only closeout is PR #16's.
- **Both installs still come from `5b783ea`.** Checked on 12-16-26 by comparing the hash of every file that commit installs. Claude: all 122 match (`settings.json` was left out, because it is merged and not copied). Antigravity: 128 of 129 match, none is missing, and only `hooks/check-diff-hygiene.sh` is out of date. Every "before and after" comparison of an install in this plan therefore starts at `5b783ea`.

| Item | What is wrong | Fixed in |
|---|---|---|
| 1 | Antigravity rejects all rule files | 1.1, 6.1, 7.2 |
| 2 | Review steps may run in the same session as the work | 4.3, 7.2 |
| 3 | Workers lose their role inside a lane | 4.1, 7.2 |
| 4 | Four skills do not parse | 6.1, 7.2 |
| 5 | An old sync script can remove guards | 5.1, 7.1, post-landing |
| 6 | No full live run yet | not fixed: 7.3 was dropped, 8.1 records it as a known issue |
| 7, 8 | Claude-only hooks sit in the shared folder | 5.2, 5.3, 6.3, 8.1 |
| 9 | Shared text uses Claude's words | 6.2 |
| 10 | Keep the `CLAUDE_*` names | constraint on every subphase, checked in 7.1 |
| 11 | Some pushes slip past both guards | 2.1, 4.2 |
| 12 | A chat run's marker blocks lanes | 3.1, 3.2 |
| 13 | A chat run cannot save notes on `main` | 2.2 |

Not planned: S8 — the full live build (7.3) was dropped on 12-16-26, so item 6 stays open. No other item is dropped.

Item 9 is delivered for tool names but not for folder paths, unless D4 says otherwise.

1.2 and 1.3 are not audit items. Two false alarms would stop this plan from moving one hook and from running 13 of its test files. The guard is corrected for the move. The tests run in a sealed box instead, with your approval. The box stops a test from changing things, reaching the network or forging an approval. It is not a vault for secrets. If its last check fails, the box is dropped (1.3).

**Supersedes:** nothing.

**Out of scope.**

- Moving `install-caveman.sh`. It is used only for Claude, but it is a helper that `sync-install.sh` calls by path, not a hook.
- A custom `CLAUDE_SCRATCH_DIR` inside a repo but outside `.artifacts/`. `scope-writes.sh` already refuses it.
- Two smaller Antigravity gaps found by the audit: a worker can register itself (C7), and the parallel coder/tester script never registers its agents (C9). 8.1 records both as known issues.
- Rewriting old entries in `project-plans/completed/` or `docs/changelog`.

### Verified facts

Paths are relative to the worktree. "Observed" means a command was run while planning, against a throwaway repo.

1. **Push holes (observed).** From a feature branch, `branch-squash-guard.sh` exits 0 for `git -C <dir> push --force`, `git -C <dir> push origin main`, `git --no-pager push --force` and `git -c a.b=c push origin main`. The plain form exits 2. Cause: it compares only the second word to `push` (`agent-agnostic/hooks/branch-squash-guard.sh`, the force-push block).
2. **Neighbouring holes (observed).** These also exit 0: `git push origin +feature/x` (a force push), `git push --all origin`, `git push --mirror origin`, `git -C <main checkout> commit`, `GIT_DIR=x git push --force`, and a force push on the second line of a multi-line command. 2.1 closes them too. No skill, agent or hook in the repo relies on any of these forms (checked by the plan review).
3. **Prompt holes (observed).** `agy-permissions.sh` answers `allow` for `cd x && git push` and `git -C x push`, and `ask` for `git push origin a`.
4. **Marker bug (observed).** A lane write is allowed. After `resolve-scratch.sh` runs in the same repo, the same write is denied. `parent-tree-guard.sh` run from the lane then judges the whole main checkout. Cause: `find_parent_worktree` keeps walking up past the lane to the main checkout. `workflow-diff-check.sh` has its own copy of that function.
5. **Chat notes (observed).** `branch-squash-guard.sh` denies a Write to `.artifacts/reports/q-1/n.md` on `main`. `scope-writes.sh` allows it.
6. **Rule triggers.** `~/.gemini/antigravity-cli/builtin/skills/agy-customizations/docs/rules.md` gives the 24,000-byte and 20,000-token limits. Text inside the `agy` 1.5.31 program names the accepted triggers: `always_on`, `glob` (with `globs:` as one comma-separated string), `model_decision`, `manual`. Its changelog says global rules are read from `~/.gemini/config`, "including the `rules/` folder". **Seen live in 1.1:** a global rule with `trigger: always_on` loads, and the same rule with the invalid `trigger: always` does not. The log had one "Invalid rule trigger" line for each of the other 20 rules.
7. **Size.** The 17 shared rules total 57,121 bytes; the largest is `run-artifacts.md` at 11,994. The whole set is about 60 KB, roughly 15,000 to 17,000 tokens. It fits, with little room to spare.
8. **Extra frontmatter on Claude (seen live in 1.1).** Claude loads a rule with `trigger: always_on` in its header, and does not show the line. This was checked for project rules, not in the live global folder. Three shared rules have no header at all: `minimal-code-comments.md`, `no-attribution-trailers.md`, `optional-inputs-are-not-dead-code.md`.
9. **Rules reach Claude subagents.** This planner received `ask-via-wizard`, which `~/.claude/CLAUDE.md` does not import, so files in `~/.claude/rules/` load by themselves.
10. **How Antigravity changes folder (corrected after 1.1).** `run_command` used to carry its own `Cwd`. The current version does not: the local transcripts show `Cwd` on every call from 08-11 to 08-27, on 21 of 23 on 12-13, and on none of about 220 since 12-14 (counted by the orchestrator). The model now writes `cd <folder> && <command>`. The payload's `cwd` stays the session's folder, for the main session and for its workers. So each guard must follow the `cd` itself. Read in the code:

    | Guard | Follows a leading `cd`? |
    |---|---|
    | `branch-squash-guard.sh` | Yes. Lane 1's version also does so when the session folder is not a repo. |
    | `lane-artifact-shell-guard.sh` | Yes, including relative folders. Not for `cd ~/...` or a variable: it then loses track of relative paths. |
    | `pr-ready-hygiene-guard.sh` | Yes, for `cd <folder> && gh pr ready`. |
    | `no-attribution-guard.sh` | Does not need to. It reads only the command text. |
    | `allow-workflow-cleanup.sh` | Does not need to. It gives no opinion on a chained command, so the worst case is a prompt. |
    | `parent-tree-guard.sh` (runs after the command) | **No.** It looks at the session folder, plus any run parent whose full path is in the command. A lane reached by `cd` is never checked. 4.1 fixes this. |
    | `agy-permissions.sh` | **No.** Any command that starts with `cd ` is allowed. 4.2 fixes this. |
11. **Lost role.** The adapter finds the run folder only by walking up (`find_run_dir`). A lane is beside its parent, not under it.
12. **Old sync copy.** The installed `~/.claude/hooks/sync-install.sh` is identical to the one at `5b783ea` (checked by hash on 12-16-26). `origin/main` has a newer one since PR #9. The installed copy has no mapping for `agent-specific/*/hooks/`. In range mode it deletes any installed hook whose `agent-agnostic/hooks/` source is gone. For this plan that means two Antigravity guards and all five Claude hooks from 5.2.
13. **The documented command is the repo copy.** `.claude/rules/source-push-sync.md` step 3 runs `agent-agnostic/hooks/sync-install.sh` from the main checkout, which is already the new version after `git pull`. Pull only after PR #16 has merged.
14. **False alarm on the move.** The live `lane-artifact-shell-guard.sh` refuses any shell command that contains `confirm-record` unless it is read-only. `git mv` is not on its list (`RO_GIT` in the script).
15. **False alarm on tests (observed).** When a command is `bash <file>`, the guard opens the file and refuses if the text names a run file. It refused `bash tests/scope-writes.test.sh`, which only uses those names in throwaway folders. Thirteen test files are affected, including the guard's own. Its own test file says these runs should be allowed (cases F17d and F17e), but those cases use `/tmp` as the folder, so the guard never finds the file and they pass without testing anything. The thirteen, found by searching `tests/` for the guard's own patterns without running any of them: `agy-port`, `builder-launch-guard`, `l6-role-escalation-e2e`, `lane-artifact-shell-guard`, `lane-bind-on-launch`, `lane-binding-e2e`, `mark-syllabus-guard-e2e`, `parent-tree-guard`, `push-pr-confirmation`, `resolve-scratch-marker`, `scope-writes`, `workflow-diff-check` and `workflow-diff-check-go-modules` (each `tests/<name>.test.sh`).
16. **A sealed way to run a test (observed).** `bwrap` 0.6.1 is installed. Two reviews found ways out of earlier versions: a socket file in the home folder, and files or sockets the caller had left open. The version in 1.2 closes both. A prototype of it was probed with harmless commands:
    - **Open files and sockets.** The caller held a writable file and a socket open. The earlier box wrote to both. The new one reached neither: both were closed inside, and both stayed untouched.
    - **Input and output.** Input is `/dev/null`. Output goes through a pipe. With the caller's output sent to a file, text already in that file survived, and an attempt to cut the output short failed.
    - **Sockets, network, programs.** No socket files and no outside (abstract) sockets. A control socket made inside was found, so the search works. Only its own loopback network, and no outside processes.
    - **Writes.** Writing to the checkout, the shared `.git`, `/etc` and `/usr` failed. Writing to the checkout still failed after trying to remount it, directly and from a nested user namespace.
    - **Hidden.** The run folder, the main checkout's files and the other worktrees could not be seen. Run from the main checkout, `.workflows` showed empty and `.claude/settings.local.json` could not be read. Trying to unmount those covers failed.
    - **Working tools.** Python, Go, `jq` and git ran. A test's exit code came back unchanged. Four unblocked test files pass: `branch-squash-guard`, `plan-lifecycle`, `agy-hook-adapter` and `smart-test-go-nested-module`.

    CopyQ was not contacted. Kernel faults were not tested. None of the 13 blocked files was run. The real runner must repeat these checks in its own test.

    **Corrected 12-16-26.** The second cold review attacked the real runner at `e92cc82` and found three ways out that the prototype checks had missed. A file the caller left open as number 255 could be written. A key in the caller's kernel keyring could be read, and a new one added. A named pipe inside the checkout carried data out. 1.2 now has a fix for each. Plan review round 5 added that each user has two keyrings, and that a new session keyring leaves the user one open, so 1.2 blocks the key calls instead. Writing, deleting, changing modes and hard links on the shown folders all still failed, and no credentials were found in `.git/config` or `/etc/environment`. The rest of `/etc` was not read.

    **Third cold review, 12-16-26, at `79026df`** (`~/.cache/dae/reports/antigravity-port-fixes-guard-review-3.md`). The guard passed. The runner held against every attempt to change something, reach the network or reach another program. It failed on two ways to read secrets. The caller's environment, with a session token in it, could be read through `/proc/1/environ`. A stored key could be used through an `AF_ALG` socket by a test that knew its number.
17. **Claude's permission list is literal.** `agent-specific/claude/settings.json` allows six commands by exact text, such as `Bash(~/.claude/hooks/progress-log.sh:*)`. The same command written as `$HOME/.claude/...` or a full path would prompt.
18. **Antigravity already translates the paths.** `antigravity-runtime.md` maps `~/.claude/hooks/`, `~/.claude/agents/` and `~/.claude/skills/` to `~/.gemini/config/`.
19. **The sync only runs on `main`.** `sync-install.sh` stops on any other branch and in a linked worktree, in every mode.
20. **Antigravity payloads (seen live in 1.1).** Every payload has `conversationId` and `rootConversationId`. They are equal in the main session. In a worker, the second is the parent's id. The raw worker row was overwritten by a later probe, so this rests on the notes; 4.1 captures it again before anything relies on it. Tools seen: `read_file` (`Path`), `write_file` (`Path`, `Content`, `Overwrite`), `run_command` (`CommandLine`, `WaitMsBeforeAsync`, `toolSummary`, `BypassSandbox`), `invoke_subagent` (`Prompt`, `Role`, `TypeName`) and `send_message` (`Message`, `Recipient`). The adapter already maps the first four and their arguments correctly. It passes `send_message` through unchanged, and no guard needs it.
21. **Antigravity's own sandbox hides the hooks folder (seen live on 1.5.32, 12-16-26).** A script in `~/.gemini/config/hooks` started through `run_command` fails with exit 127, "No such file or directory". The skills and agents folders stay visible. With the tool's `BypassSandbox: true` option the script runs. Evidence: the transcripts of conversations `56863213` (the review) and `edb391ff` (the worker check) under `~/.cache/dae-agy-live/new/`. `review2.out` and `worker.out` beside that folder hold only the final answers.

## Stack & MAJOR versions

- Bash 5.1.16 and Python 3.11.7 (`bash --version`, `python3 --version`). The repo has no package manifest.
- `jq`, already required by `agy-permissions.sh` and `claude-install-drift.sh`.
- Antigravity CLI 1.5.31 (`agy changelog`) when this was planned; 1.5.32 for the live checks of 12-16-26.
- `bwrap` 0.6.1 (`bwrap --version`), used only by the sealed test runner in 1.2.

## Conventions to enforce

- **Claude first.** Every shared-guard change gets a Claude-payload test and an Antigravity one. The Antigravity case pipes a real-shaped payload (`toolCall.name`, `.args`, `.id`, `cwd`, `conversationId`) through `agy-hook-adapter.sh`.
- Keep every `CLAUDE_*` setting name.
- Guards fail the way they do today: no opinion when the situation cannot be read, never a new false block.
- `find_parent_worktree`, `find_lane_root`, `resolve_role` and `resolve_root_dir` stay byte-identical in `scope-writes.sh` and `parent-tree-guard.sh`. An existing test checks this.
- No old-and-new copies side by side, no compatibility shims.
- Tests are standalone `tests/<name>.test.sh` files with their own pass/fail counters and `mktemp` fixtures. They pin `HOME` and never touch the real one.
- Affected tests only (`test-scope`). Minimal comments, tests included. One shell command per call.
- **Builders do not run test files (decided 12-16-26).** Some of those runs raise permission prompts inside subagents. The orchestrator runs them in the main session and writes the `ran:` lines.
- **The code and PR gates read `5b783ea..HEAD`,** not only what PR #16 shows on GitHub. PR #9 was merged before this plan's code and PR gates ran, so the part of the work it carried has not passed either. The integration pass picks its affected tests from the same range.
- **The gate scripts use `origin/main`, not `5b783ea` and not the local `main`.** Pass these in every dispatch, because the skills would otherwise resolve the base to the local `main`:

  | Step | What it gets | Why |
  |---|---|---|
  | `review-code`, `review-pr`: the diff they read | `5b783ea..HEAD` | covers the half merged in PR #9 |
  | `review-pr`: the recorded anchor | `--base-sha "$(git merge-base origin/main HEAD)"`, today `c84e0c5` | `push-pr` finalize compares it with `origin/main` |
  | `verify-run-scope.sh` (integration pass and `review-pr`) | `origin/main` | the port work from before this plan has no exit reports |
  | `check-diff-hygiene.sh` in `push-pr` finalize | `--base origin/main` | the guard on `gh pr ready` already uses that ref |

  Run on 12-16-26 at `73c3afe`:
  - `verify-run-scope.sh` with `origin/main` says every changed file is claimed. With the local `main`, the review got 16 unclaimed files.
  - Finalize's coverage check, `base-race-check.sh covers --base origin/main`, was tried on two made-up passing reviews. It says `COVERED` when the anchor is `c84e0c5`, and `NOT-COVERED` when it is `5b783ea`.
  - `check-diff-hygiene.sh` had nothing committed to scan against `origin/main` yet. Against `5b783ea` it is clean, so the merged half has no hit either.

  So the half already merged is judged by reading the diff, not by the claims check. A finding in it, including a hygiene hit, is still fixed in PR #16, by the lane that owns the file.

  **The mismatch is deliberate.** `review-pr` normally records the same base it diffed. Here it reads from `5b783ea` but records the anchor from `origin/main`. A gate must not report that as a defect.
- No attribution trailers of any kind: no `Co-Authored-By`, no `Claude-Session`, no session URL, in any commit or PR text.
- Stage named paths only, never `git add -A`.
- Never touch `.workflows/worktree-containers`, the live `~/.claude` or the live `~/.gemini`. The only exception is the single file in 1.3, after both approvals.
- If a guard denies a command, report it and stop. Never rephrase it, split it, put it in a script or loop, or hide a name to get past the guard. Two exceptions: the sealed runner from 1.2, for the 13 test files, once the user has approved it (D1 and 1.3); and the two live controls in 1.3, where a denial is the result we want.
- The 13 test files in fact 15 are run only once the runner is approved in 1.3, and only as `bash <checkout>/tests/run-isolated.sh --sha256 <approved hash> <checkout>/tests/<file>.test.sh`. Before that, a builder lists them as `skipped:` with the reason.
- **The runner is fixed at the approved version.** No agent types a `bwrap` command of its own. Only `run-isolated.sh` calls it, and only lane 6 may change it. Any change after the approval needs a new answer from the user before it is used. Because the hash is part of the command, every `ran:` line carries it. 7.1 and the PR gate check that the hash in each line, and the file at the commit named in that line, match the approved one.
- If the box is dropped, the rules here about the runner fall away, and "If the box is dropped" in 1.3 applies instead.
- **This is a convention, not a lock.** The guard does not protect the runner or look inside it. An agent that broke the rule could edit its own copy and run it. The hash checks would catch a committed change or a wrong hash, not an edit that was used and then undone.

## Phase 1: Groundwork

### 1.1: Live probes of both tools

- **File scope:** none in the repo. Evidence goes to the lane's notes folder, `<run-dir>/notes/l3/probe.md`.
- **Specs:** S3, S5, S17
- **Pattern to follow:** the audit's install rehearsal (`report.md`, "Install rehearsal").
- **Steps:**
  1. Clone this branch into a temp folder with the local branch named `main`, because `sync-install.sh` runs only there. Run the clone's own `sync-install.sh --agy --home <temp>/.gemini/config --full`.
  2. Start `agy` with `HOME=<temp>`. If it asks for a login, stop and hand back so the user can sign in (D2).
  3. In that home only, add `trigger: always_on` to one rule, ask a question only that rule answers, and read the log for "Invalid rule trigger".
  4. Add a recording hook there. Capture the raw payload for a file write, a shell command, a file read, a subagent launch, and a worker's own calls made inside a `<name>-l1` lane folder.
  5. **Claude side.** In a throwaway project folder, put three rules in its `.claude/rules/`: one with today's header, one with `trigger: always_on` added, and one that has only just been given a header. Give each a made-up fact. Ask `claude -p --no-session-persistence` for all three facts, and whether it can see a `trigger` line. A project folder is used instead of a throwaway home because it needs no sign-in. The no-persistence option keeps the session transcript out of the live `~/.claude`.
- **Acceptance:** the notes record, with the raw lines:
  - whether Claude loads all three rules and never shows the `trigger` line;
  - whether a global rule with a valid trigger loads;
  - a worker's payload `cwd` and its command `Cwd` inside a lane;
  - the tool name used to read a file;
  - whether a relative `Cwd` ever appears.
- **Result (done).** Both tools load the rules, so no fallback is needed and 6.1 can go ahead as written. No sign-in was needed in the temporary home. `Cwd` no longer exists on `run_command`. The details are in facts 6, 8, 10 and 20.
- **Test oracle:** `existing implementation` (observation only, no code).

### 1.2: Allow one file move in the shell guard, and add a sealed test runner

- **File scope:** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`, `tests/lane-artifact-shell-guard.test.sh`, `tests/lane-artifact-shell-guard-repo-work.test.sh` (new), `tests/run-isolated.sh` (new), `tests/run-isolated.test.sh` (new).
- **Specs:** S17, S19
- **Rework.** The first version, merged at `71dc474`, failed its cold review and is not installed. Remove all of its `bwrap` code from the guard (`BWRAP_FIXED`, `exact_ro_test`, `check_bwrap_inner`, `unreadable_deny`, `ro_test_ok` and their calls) and the test cases for it. That code could hang or crash, which lets a command through, and it refused ordinary `bwrap` commands.
- **Second rework (12-16-26).** The reworked version, reviewed at `e92cc82`, failed a second cold review (`~/.cache/dae/reports/antigravity-port-fixes-guard-review-2.md`). It is on `origin/main` through PR #9, but is not installed. Lane 6 fixes these:
  1. **Guard.** Two spaces after `-C` made the folder an empty word. The guard then skipped its checks and allowed the command, while git ran a different one. Fixed by dropping the `-C` form: only one spelling with absolute paths is allowed (Change 1).
  2. **Runner, open file 255.** The closing loop skips it, because Bash uses it. Close it on the `bwrap` command itself with `255>&-`.
  3. **Runner, kernel keyring.** Block the three kernel calls that reach any keyring, `keyctl`, `add_key` and `request_key`, with a system-call filter that the runner passes to `bwrap --seccomp`. A new session keyring is not enough, because the user keyring stays reachable. The filter checks the processor type first and refuses every call made another way, such as 32-bit or x32 calls, where these calls have other numbers. Python's standard library builds the filter by hand, as packed bytes. No `seccomp` module or other library is needed. If the filter cannot be built or loaded, or the processor type is not one it knows, the runner refuses to start.
  4. **Runner, named pipes.** Refuse to start when a shown folder holds one, as for socket files.
  5. **Tests.** H4d to H4l in the guard's main test file check only the exit code, and several are refused for another reason than the one they name (see the 1.3 acceptance below).
  6. **Small hardening in the runner.** Set `GOTOOLCHAIN=local` for `go env GOROOT`, so it never downloads anything. Refuse to start when `HOME` is not set. Stop a test that runs past a fixed limit, and report it as failed.
- **Last fix (12-16-26).** The third review passed the guard, so the guard is not touched again. The user chose one last fix for the runner, then one short check of just these changes:
  1. **Environment.** Start `bwrap` itself with an empty environment (`env -i`). `--clearenv` cleans only the test, while `bwrap` stays visible inside as process 1.
  2. **Stored keys.** The filter also refuses `socket()` calls for the `AF_ALG` family (number 38), which can use a stored key without the key calls.
  3. **`io_uring_setup`.** The filter refuses it too, because it can make such calls without passing the filter.
  4. **In passing.** The named-pipe case in `tests/run-isolated.test.sh` calls `refused` before it is defined, so it never runs; move it. A test that itself exits with 124 or 137 must not be reported as a timeout. The socket and pipe search skips folders it cannot read; 8.1 records that.

  If the short check finds another serious hole, the box is dropped (see 1.3).
- **Pattern to follow:** the guard's own `read_only` function: a short list of exact shapes that are allowed, and everything else refused.
- **Change 1, moving the source file.** Allow exactly this command, with single spaces and nothing else on the line:

  ```
  git mv <checkout>/agent-agnostic/hooks/confirm-record.sh <checkout>/agent-specific/claude/hooks/confirm-record.sh
  ```

  There is no `-C` form and no relative form. All of these must hold:
  - `<checkout>` is the same absolute path both times, written in its plain form (no `..`, no `//`, no link on the way), using only letters, digits, `_`, `.`, `/` and `-`;
  - `<checkout>` is the top of a git checkout, the session's folder is inside that same checkout, and it is not in `~/.claude` or `~/.gemini`;
  - the checkout's own path has no `.artifacts` or `confirmations` folder in it;
  - the source is a tracked, ordinary file, not a link, the target folder exists, and the target file does not.

  This shape skips only the recorder-name refusal. Every later check still runs. The old code never checked `git mv` against the rule that a lane agent may not write in the run's parent worktree. The new code must call that check itself for both paths, as `71dc474` does; keep that call in the rework.
  - **It runs only where the guard is about to refuse.** The new code is reached only when a command names the recorder and is not read-only. No other command touches it, so no other command can get a different answer, hang in it or crash in it.
  - **Any unexpected error in the new code means refuse.** Catch every `Exception`, including `RecursionError` and `MemoryError`. That covers odd characters, very long link chains and git failing or timing out.
  - **A command longer than 4,096 characters is not this shape,** and is refused before any other new work.
  - **The guard's new git calls run no program the inspected repo picks.** They turn off `core.fsmonitor`, point hooks at nothing, ignore inherited `GIT_*` variables, and ignore the user's and the system's git settings (`GIT_CONFIG_GLOBAL=/dev/null`, `GIT_CONFIG_NOSYSTEM=1`).
- **No existing refusal is removed.** Against `5b783ea`, the guard's diff adds the move check and one condition on the existing recorder refusal, nothing else.
- **Change 2, a sealed runner for the repo's tests.** `tests/run-isolated.sh --sha256 <hash> <test-file>` runs this, filling in the folders itself. Its purpose is to stop a test from changing things, reaching the network or forging an approval. It is not a vault for secrets.

  ```
  env -i /usr/bin/bwrap --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 --ro-bind /etc /etc --dev /dev --proc /proc --tmpfs /tmp --ro-bind <python> <python> --ro-bind <go> <go> --ro-bind <git> <git> --ro-bind <checkout> <checkout> <covers> --chdir <checkout> --clearenv --setenv PATH <python>/bin:<go>/bin:/usr/bin --setenv HOME /tmp --setenv TMPDIR /tmp --setenv RUN_ISOLATED 1 --unshare-all --die-with-parent --new-session --seccomp <filter-fd> bash <test-file> </dev/null 255>&- 2>&1 | cat
  ```

  - **Nothing the caller left open gets in.** Before starting `bwrap`, the runner closes every open file or socket above number 2, including 255. The only numbers it opens itself are the ones `bwrap` reads, such as the filter, and they must not be open inside. `<filter-fd>` is such a number, not a path: the runner opens the filter on it after closing everything else. Input comes from `/dev/null`. Output and errors share one pipe, so the test can send out text and nothing else, even when the caller's output is a file.
  - `<checkout>` is the runner's own checkout. `<git>` is the repo's shared `.git` folder, from `git rev-parse --git-common-dir`. The main checkout's files and the other worktrees are not shown.
  - `<covers>` hide what is private inside the checkout, when present: an empty folder over `.artifacts` and over `.workflows`, and `/dev/null` over `.claude/settings.local.json`.
  - `<python>` comes from Python's own `sys.base_prefix` and `<go>` from `go env GOROOT`. Do not use `which` or `readlink`: here they lead to a pyenv script and to snap. Leave out either one when it is already under `/usr` or missing.
  - Refuse to run if the runner's own SHA-256 is not the one given. This catches mistakes and puts the hash in every `ran:` line. It cannot stop a changed runner that skips the check.
  - **What a test can still read,** and print. This is the full list from the second and third reviews:
    - the rest of its own checkout, including untracked and ignored files, apart from the covered folders;
    - the git history and every branch in the shared `.git`, that folder's `config` file (it holds no credentials), and the names and paths of the other worktrees;
    - the whole Python install with its packages, and Go;
    - `/usr`, and `/etc` as far as this user can read it;
    - the computer's name, its user accounts, the kernel's start options and hardware details.

    Confirmed hidden: the run folder, `.workflows`, the local settings file, the main checkout's files and the other worktrees' files, `~/.claude`, `~/.gemini`, `~/.config`, `/run`, `/var` and `/sys`. The last fix must also hide the caller's environment and its stored keys. Key names may also be listed in `/proc/keys`, which the filter does not cover, so `/dev/null` goes over that file.
  - **The runner's own text names no run-file path** that the live guard scans for: contracts, exit reports, lane bindings, notes, approvals or the progress log. Naming the bare `.artifacts` folder for the cover is fine. If it named one, the guard would refuse the runner.
  - The test must be a real file, not a link, named `*.test.sh`, directly in the `tests/` folder of the runner's own checkout.
  - Refuse to start if `bwrap` is missing, if a folder to be shown is `/`, the home folder or a parent of it, or is in `~/.claude` or `~/.gemini`, if `HOME` is not set, or if any shown folder holds a socket file or a named pipe. Search `/usr` and `/etc` too. The review found neither kind there, so this refuses nothing today. It never falls back to running the test unsealed.
  - Pass the test's own exit code through.
  - **What a test cannot change.** A test should have no way to change a real approval, run file, binding or installed hook, whatever its text says. Their folders are hidden or read-only, and the ways out found so far are closed: open files and sockets, the key calls, and named pipes. The third review tried again and found no way to change anything outside, apart from using a stored key, which the last fix closes. Kernel faults are not covered, and neither is a way out that nobody has found yet.
- **This needs no guard code, and the guard does not vouch for it.** Today's guard reads the script named after `bash`, which here is the runner, and does not look inside the box. So it already lets this command through. The safety comes from the box, not the guard. Because the guard refuses the same tests when run plainly, the runner is **not** used on any of the 13 until the user has approved it by its hash in 1.3. D1 is already answered.
- **Other `bwrap` commands** stay exactly as unchecked as they are today. The conventions above say who may use it, and 8.1 records the gap. A small guard check for it was considered and left out: it would add code to a live guard, while a loop or a script run by its path would still go unchecked.
- **Acceptance for the runner** (in `tests/run-isolated.test.sh`, which names no run file and runs itself inside the box to check from there):
  - **Two canaries.** The test opens a writable file and one end of a socket pair, leaves both open, and calls the runner on a test that writes to both numbers. The file is unchanged, the socket receives nothing, and neither number is open inside. A control without the closing step shows that both canaries do get hit. Repeat the file canary at numbers 254, 255 and one above 255.
  - **Keyrings.** The test first joins its own new session keyring. It puts one throwaway key there and one in the user keyring, both with random names, and removes both at the end, also when it fails. It never reads, lists or prints any other key. Inside the box:
    - neither key can be read, by name or by its number;
    - no key can be added to the user or the session keyring, and afterwards a search outside for the random name it tried finds nothing;
    - `keyctl`, `add_key`, `request_key` and `io_uring_setup` each fail because the filter refused them;
    - opening an `AF_ALG` socket fails, so the throwaway key cannot be used through one by its number. Ordinary sockets still open;
    - the same calls, really made as 32-bit and as x32 calls, are refused or end the program. Where this machine cannot make one of them, the test prints a visible `SKIP` with the reason and checks the filter's bytes for that branch instead. It never passes silently;
    - `/proc/keys` shows neither name.

    A control without the filter shows that both keys can be reached. It uses a temporary copy of the runner without the filter, in a throwaway checkout, and looks only for the throwaway keys.
  - **Environment.** The test plants a made-up value in the caller's environment. Inside, no `/proc/<number>/environ` of any process holds it. A control without `env -i` shows it in process 1. The test never prints a real environment.
  - **Filter failures.** With the filter step made to fail, and with an unknown processor type, the runner refuses to start and the test inside never runs.
  - **Named pipes.** The runner refuses to start when a throwaway checkout holds a named pipe, as it does for a socket file.
  - **Time limit.** A test that never ends is stopped and gives a failing exit code. A test that itself exits with 124 or 137 is not reported as a timeout. With `HOME` unset, the runner refuses to start.
  - **Output.** With the runner's output sent to a file that already has text, the test inside cannot cut, overwrite or read back that file. It can only add text. Put a timeout on the read-back attempt, because opening `/proc/self/fd/1` for reading blocks on a pipe; timing out counts as "could not read".
  - **The runner's text** matches none of the live guard's run-file patterns. The test takes the patterns (`TEXT_TARGET` and `TEXT_PLOG`) from the guard file instead of writing them out, so it names no run file itself. A control shows that they do match one of the 13 test files.
  - From inside: no socket files, no outside processes, no network beyond loopback, no `~/.claude`, no `~/.gemini`, no `~/.config`. The checkout and the shared `.git` cannot be written, even after a remount attempt.
  - The run folder, `.workflows` and `.claude/settings.local.json` show nothing inside, also after an unmount attempt. Use a throwaway checkout holding marker text in each.
  - The test starts in the checkout folder, and input is empty.
  - A listener that the test starts itself under the home folder is reachable outside the box and not inside. The test never contacts CopyQ or any other real program.
  - Refused: no test file, two test files, no hash, a wrong hash, a link, a file outside `tests/`, another checkout's test, and a missing `bwrap`. A failing test's exit code comes back unchanged.
  - Python, git, `jq` and Go work inside. A test that prints `SKIP` is recorded as `skipped:`, never as passed.
- **Acceptance for the guard, can be shown before 1.3** (in the new guard test file):
  - Each case below gives the same answer with a Claude payload and with an Antigravity payload sent through the adapter.
  - The exact move is allowed, for the main session and for a builder in its own lane.
  - Refused moves: the exact pair in reverse, to `.claude/hooks/` in the same checkout, to any other `hooks/` folder, from or to `~/.claude/hooks/`, onto an existing file, an untracked file, a link, a different file name, `-f`, a second command after it, a path reached through a linked folder that leaves the checkout, a path with `$`, `~` or `..`, and a copy instead of a move. Also any `-C` form, relative paths, `.//` or a trailing `/` in a path, an extra space in any position, two different checkouts, and a session folder outside the checkout.
  - The `~/.claude` and `~/.gemini` cases use a fake home whose folders are real checkouts with the exact allowed pair inside, so only the home check can refuse them.
  - Plain `bash tests/scope-writes.test.sh`, run from the real checkout, is still refused.
  - **Errors refuse.** Refused, with exit code 2: the move with a broken-Unicode character, with a NUL, with a source in a 1,200-link chain, and with git missing.
  - **Huge input is fast.** The move followed by one megabyte of text is refused within 5 seconds, far inside the hook's 30-second limit.
  - **No repo-chosen program runs.** In a repo whose settings name a file-watcher program that leaves a marker file, the guard answers and the marker is never made. A control shows that plain `git ls-files` there does make it. The same case is repeated with the program named in the user's git settings.
  - **Ordinary `bwrap` commands** from finding 5 of the review get the same answer from the new guard as from the one at `5b783ea`.
  - **Each test proves its check.** For every condition in the move shape, the test makes a temporary copy of the guard without that condition and shows that the named case is then wrongly allowed. If removing a condition changes nothing, find a case that needs it or remove the condition. The same applies to the error, length and git-settings rules.
  - `bash -n` on the guard and its main test file cannot be used, since the guard refuses that too. The new test file running the guard shows that it parses.
- **Acceptance, shown only in 1.3** (in the guard's main test file): every existing case passes unchanged, and the new cases that name real run files are refused: a write to a forged approval, a lane contract, an exit report, a binding and the progress log, each added after the allowed move. Each must be refused for that reason, checked with the same temporary-copy method. Two more refusals live here because their text names run files: a move with a `.artifacts` or approvals folder in either path, and a builder making the move in the run's parent worktree. The second review found that H4d to H4l do not prove this yet. Each must check the refusal message as well as the exit code. H4d and H4e must see the parent-worktree message. H4f needs a source that exists, and H4g a target folder that exists, so that only the named check can refuse them. H4h to H4l are refused early because text follows the move. They must show, with a temporary copy of the guard, that the later run-file check would refuse them too. F17d and F17e get real-folder twins that expect a refusal for plain `bash`.
- **What cannot be checked first.** The guard's main test file is one of the 13, so the live guard refuses to run it. It is **not** run in this subphase, with or without the runner. Before 1.3 the runner is used only on its own test and on tests the guard already allows. The new guard test file is not a way around this. It holds only the cases that never mention a run file. It contains no `.artifacts` text, and does not build such a path from pieces either. The rest wait for 1.3 in the main file. Until then the evidence for "nothing got weaker" is the new test file, plus a cold reviewer confirming that the diff adds only the move check.
- **Test oracle:** `new contract tests`. The existing suite runs in 1.3.

### 1.3: Approve the test runner, and install that one guard early

- **File scope:** none in the repo. One file outside it: `~/.claude/hooks/lane-artifact-shell-guard.sh`.
- **Specs:** S17, S19
- **Who:** the orchestrator, not a builder. It needs two answers from the user: D1, answered "Both" on 12-15-26, then a second question here, once the real files exist.
- **Result (done 12-16-26).** The second question took two answers, both in the spec. The user first approved the runner, SHA-256 `f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae`, and asked for a better explanation of the guard. The guard's full test then passed (291 passed, 0 failed), and the user approved the guard. The guard in step 1 is installed, and it refused both live controls. The box was not dropped.
- **Steps:**
  1. Merge lane 6's last fix. The guard passed the third cold review with SHA-256 `53d9c812c41433d4e90917560aadafb838afdadbd77996275cd808e7714893db`. Confirm the branch still has that exact file; any other version needs a full review again. A fresh reviewer does one short check of only the runner changes listed under "Last fix" in 1.2. If it passes, go on. If it finds another serious hole, do not try again: follow "If the box is dropped" below. A small fault that lets nothing out is fixed and checked again, and does not drop the box.
  2. Confirm the installed file is identical to the guard at `5b783ea`. Do not compare with `origin/main` or the merge-base: both now hold the version that failed review. The hash at `5b783ea` starts with `ef14d596`, and the installed file matched it on 12-16-26. If it no longer does, stop and ask.
  3. Save a copy, keeping its executable mode, as `<run-dir>/backup/lane-artifact-shell-guard.sh`.
  4. **Ask the second question** through the question wizard. Show the guard's reviewed diff with the SHA-256 of the installed file and of the new one, and the whole runner with its SHA-256. Show the full list of what a test can read (1.2), because it is longer than the one in D1 when the user answered. Describe the box as protection against changes, network use and forged approvals, not as a vault for secrets. Say that the yes covers exactly those hashes, and that the guard is copied only if its full test passes first. Tag it `[confirm action=guard-early-install repo=<repo> branch=<branch> pr=16 run-dir=<run-dir>]`, with the choices `Approve` and `Do not approve`. The existing recorder hook saves the answer. `confirm-check.sh` with that action and `--consume` must pass before the runner is used on any of the 13 and before anything is copied. Neither script needs a change, because both accept any action name. The saved answer expires and works once, so it is used up here. Write the approved runner and guard hashes to the progress log straight away. Later use of the runner, in other lanes and in 7.1, rests on that logged hash, not on the saved answer.
  5. Check that the files still have the hashes that were shown. If not, stop and ask again. Then run the guard's main test file with the approved runner. It tests the branch's copy of the guard, not the installed one. If it fails, copy nothing, stop and report.
  6. Copy the new file to `~/.claude/hooks/lane-artifact-shell-guard.sh.new`, keeping its executable mode, then rename it over the old one. That way no session reads half a file.
  7. **Two live controls, straight away.** The guard must refuse both. Here a denial is the pass, so it does not trigger the "report it and stop" rule.
     - `echo x > <missing temp folder>/.artifacts/confirmations/probe.json`. The folder does not exist, so nothing is written even if the guard is broken.
     - `bash <temp folder>/control.sh`, a script made with the Write tool that only prints the text of a run-file path. If the guard is broken, it prints one line and does nothing else.
- **Why there are live controls:** if the new guard crashes once installed, it allows everything instead of blocking everything. The controls find that at once.
- **Acceptance:**
  - The recorded answer is `Approve`, and its question shows the runner's hash and the hash that was installed. The progress log keeps the approved runner hash.
  - The main test file passed in full, old cases and new, before the copy.
  - The installed file matches the branch and is executable. No other installed file changed, and no `.new` file is left.
  - The guard refuses both live controls.
- **Roll back** automatically, without asking, if either control is not refused, or if a later test shows the installed guard is wrong. Also roll back if PR #16 is abandoned. Put the saved file back by the same copy and rename, then confirm it matches the copy at `5b783ea` and is executable. Then stop and report. Nothing else was installed, so nothing else needs undoing.
- **On every path,** including a stop, a failed copy or a roll back, remove the `.new` file.
- **Until PR #16 merges:** Claude's start-up check will say this one file differs. That is expected, and is not a reason to sync. Pulling `origin/main` and syncing before then would install the guard version that failed review, along with half of this plan. The normal sync after PR #16 merges installs the approved version again.
- **If the branch changes this guard or the runner again after 1.3,** neither answer covers the new version. Ask again before installing or using it.
- **If the user says no to the second question:** install nothing, do not run the 13 test files, and return to the planner.
- **If the box is dropped.** This happens only when the short check in step 1 finds another serious hole. The orchestrator tells the user, and asks through the question wizard what to do about the 13 tests: run them yourself, or decide otherwise. Say plainly that without the box the tests run with full access to the user's account, and list which of the 13 files changed since `5b783ea`.

  If the user runs them, the orchestrator gives one command to paste into an ordinary terminal, outside Claude, where the guard does not apply. It runs the named test files in this checkout and saves the output to a file in `~/.cache/dae/reports/`. The orchestrator reads that file and writes the `ran:` lines, marked "run by the user". No agent runs any of the 13, and no agent runs that command.

  | Subphase | What changes |
  |---|---|
  | 1.2 | Lane 6 deletes `tests/run-isolated.sh` and `tests/run-isolated.test.sh`. The guard change stays as reviewed. |
  | 1.3 | The second question covers only the guard, with its hashes. The user runs the guard's main test file before the copy. Everything else stays. |
  | 3.1, 3.2, 4.1, 4.2, 4.3, 5.2, 5.3, 6.2 | Lanes list any of the 13 they need as `skipped: <file> -> run by the user in 7.1`. The tests are still written and updated. |
  | 7.1 | The user runs all 13 there, and again after any fix that touches them. The runner hash checks fall away. |
  | 8.1 | No page describes the runner. Known issues say that the 13 tests cannot be run by an agent. |

  S19 is then reworded, with a Rounds row. If the user decides otherwise, return to the planner. Merging without the 13 tests is the user's choice only.
- **Test oracle:** `existing suite`.

## Phase 2: Push guard

### 2.1: Catch every way of writing `git ... push`

- **File scope:** `agent-agnostic/hooks/branch-squash-guard.sh`, `tests/branch-squash-guard.test.sh`, `tests/lib/git-push-forms.tsv` (new).
- **Specs:** S13, S17
- **Pattern to follow:** the guard's own `cd` handling, which re-reads the repo for the folder a command really runs in (`set_ctx`).
- **Change:**
  - Before the checks, find the real git subcommand by skipping global options. Options that take a separate value: `-C`, `-c`, `--git-dir`, `--work-tree`, `--namespace`, `--exec-path`, `--config-env`, `--super-prefix`, `--attr-source`. Also accept their `=` forms and all flag-only options.
  - Apply `-C` in order, relative to the current folder, for that one command only. Read the repo named by `--git-dir` when it is given.
  - Split words with quotes respected, so `git -C "/a b" push` works. Never use `eval`.
  - A session folder that is not a repo no longer ends the check early when the command names a repo itself.
  - A force push, or a push that names `main` or `dev`, is denied even if the repo cannot be read. A push with no target in an unreadable repo stays "no opinion".
  - Judge a push that sits inside another command the same way: in a subshell `( ... )`, in `$(...)` or backticks, after a wrapper (`env`, `command`, `timeout`, `nice`, `nohup`, `setsid`, `stdbuf`, `time`, with their options), and in the text given to `bash -c` or `sh -c`. A `cd` inside a subshell does not carry on after it. If the inner text cannot be read, for example because it is a variable, stay at "no opinion" as today.
  - Also cover the neighbouring holes in fact 2, and make the "finishing a merge" exception look in the command's real folder. That closes the `docs/known-issues.md` entry about a squash commit after `cd`.
- **Acceptance:**
  - The table holds at least these forms besides the git options: `(git push ...)`, `(cd X && git push ...)`, `x=$(git push ...)`, the same in backticks, `env A=b git push ...`, `command git push ...`, `timeout 5 git push ...`, `timeout -s KILL 5 git push ...`, `nohup git push ...`, `bash -c "git push ..."`, `sh -c 'cd X && git push ...'`, and one wrapper inside another.
  - Each form in the table is denied for a force push and for a push to the base, `main` and `dev`.
  - The same forms are allowed for `push origin feature/x:feature/x` and `push -u origin HEAD` on a feature branch.
  - `git -C <feature worktree> push` is allowed when the session sits on `main`, and `git -C <main checkout> push` is denied when the session sits on a feature branch.
  - Text that only mentions a push is allowed: `git log --grep push`, `echo "git push --force"`, `git commit -m "explain git push --force"`, and the same text in single quotes holding `$(...)`.
  - An ordinary `$(...)` or wrapper, such as `git commit -m "$(cat msg)"` or `timeout 5 ls`, is judged as it would be without it.
  - Every existing case passes unchanged.
- **Test approach:** the table file lists one form per line. 4.2 reuses it, so the two guards cannot drift apart. Each row runs with a Claude payload and an Antigravity payload.
- **Test oracle:** `new contract tests`.

### 2.2: Let a chat run write its notes while on `main`

- **File scope:** `agent-agnostic/hooks/branch-squash-guard.sh`, `tests/branch-squash-guard.test.sh`.
- **Specs:** S16, S17
- **Change:** in the write-tool branch, allow a target whose resolved real path is inside `<checkout>/.artifacts/reports/` and that git does not track.
- **Acceptance:**
  - On `main`, a Write to `.artifacts/reports/<run>/notes.md` is allowed.
  - Still denied on `main`: `src/x`, `.artifacts/other.md`, a tracked file under `.artifacts/reports/`, `.artifacts/reports/../../src/x`, a symlink under the folder that points at a product file, and any write when `.artifacts` or `.artifacts/reports` is itself a symlink.
  - The same results hold with `dev` as the base, and with an Antigravity write payload.
- **Test oracle:** `new contract tests`.

## Phase 3: Chat-run marker

### 3.1: A main-checkout marker never reaches into a lane

- **File scope:** `agent-agnostic/hooks/dae-run-detect.sh`, `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/parent-tree-guard.sh`, `agent-agnostic/hooks/workflow-diff-check.sh`, `tests/scope-writes.test.sh`, `tests/parent-tree-guard.test.sh`, `tests/workflow-diff-check.test.sh`, `tests/l6-role-escalation-e2e.test.sh`.
- **Specs:** S15, S17
- **Pattern to follow:** `dae_worktree_kind` and `dae_main_marker` in `dae-run-detect.sh`.
- **Change:** while walking up, once the walk has left a linked worktree, ignore the main-checkout marker. Keep looking for a run parent exactly as today. Detect a linked worktree by its git dir differing from its common dir, so a submodule does not count as one. Put that check in `dae-run-detect.sh` and use it in all three copies of the walk.
- **Acceptance:**
  - With the marker present, a bound builder's lane write is allowed, and its write to the lane's `docs/` or plans folder is still denied as a builder write.
  - With the marker present, `parent-tree-guard.sh` run from a lane reports nothing about the main checkout.
  - With the marker present, writes in a run's parent worktree get the same answers as without it, for every role.
  - A product write in the main checkout during a chat run is still denied.
  - A product write to a submodule inside a run's parent is still denied.
  - The byte-identical helper test passes.
- **Test approach:** run each case with and without the marker, so a pass shows the marker made no difference. Include an Antigravity lane write sent through the adapter.
- **Test oracle:** `new contract tests`, plus the existing suites.

### 3.2: A chat run removes its own marker

- **File scope:** `agent-agnostic/hooks/resolve-scratch.sh`, `tests/resolve-scratch-marker.test.sh`, `tests/resolve-scratch.test.sh`.
- **Specs:** S15
- **Change:**
  - Creating a notes folder inside a repo also creates an empty `.live` file in it.
  - New option `resolve-scratch.sh --release <notes-folder>`: remove that run's `.live`. If no other run in `.artifacts/reports/` has one, remove `.artifacts/progress-log.md`, but only when its first line is the chat-run heading this script writes.
  - The notes themselves are never removed.
- **Acceptance:**
  - Release after one run removes the marker and keeps the report.
  - With two runs open, releasing the first keeps the marker; releasing the second removes it.
  - A real progress log is never removed or changed.
  - A leftover marker from before this change is removed by the next release.
  - Releasing twice, or releasing a folder outside the repo, changes nothing and exits 0.
  - The existing "second call leaves the marker unchanged" case still passes.
- **Note:** a crashed chat run still leaves its marker. After 3.1 that no longer affects lanes. 6.2 adds the release step to `report.md` and `prove.md`.
- **Test oracle:** `new contract tests`.

## Phase 4: Antigravity runtime

### 4.1: Workers keep their role inside a lane

- **File scope:** `agent-specific/antigravity/hooks/agy-hook-adapter.sh`, `agent-specific/antigravity/hooks/agy-agent-register.sh`, `tests/agy-port.test.sh`, `tests/agy-hook-adapter.test.sh`, `tests/fixtures/agy-worker-payload.json` (new).
- **Specs:** S5, S17
- **First, capture a real worker payload.** The earlier one was overwritten. Repeat 1.1's recording hook in its temporary home, launch one worker, and keep one raw row from the worker and one from its parent. Save the worker row as `tests/fixtures/agy-worker-payload.json`, with ids, paths and text replaced by made-up ones that keep the same relations. If the worker's `rootConversationId` is not its parent's `conversationId`, stop and return to the planner, because the ids below and 4.3 rest on it.
- **Change:**
  - **The adapter never drops a guard because of odd text (observed).** A command holding half of a Unicode pair (`\ud800`) makes `agy-hook-adapter.sh` crash with `UnicodeEncodeError` and print no answer, so a guard that would deny is skipped. Pass the payload to the guard, and print the answer, as plain ASCII JSON. Read input and the guard's output with bad bytes replaced. If anything else fails before a tool runs, answer `ask` with the reason, as the adapter already does for a guard that fails.
  - `agy-agent-register.sh` also writes `${XDG_CACHE_HOME:-~/.cache}/agy-hooks/agents/<conversation-id>.json` with the role and run folder. Reject an id that is not safe as a file name.
  - The adapter looks the worker up there first, so the role no longer depends on the folder. It falls back to today's lookup.
  - When nothing is registered and the path is inside `<name>-l<n>`, use the run folder of the sibling `<name>`.
  - **Check the folder a command moved to.** For `parent-tree-guard.sh` after a shell command, when the command starts with `cd <folder>` followed by `&&` or `;`, the adapter runs the guard twice: for the session's folder as today, and for that folder. If either run blocks, report it. Resolve relative folders, quotes and a leading `~/`. If the folder has a variable or does not exist, run only the first check.
  - Do this for that one guard only. The guards that follow `cd` themselves (fact 10) must keep getting the session's folder, or a relative `cd` would be applied twice.
  - **Older Antigravity versions.** If a shell command does carry `Cwd`, use it before the session's `cwd`, and resolve a relative one against the session's. This is a small extra, not the main path.
  - **Tell the main session from a worker by its ids.** When `rootConversationId` is present and differs from `conversationId`, `record_session` treats the conversation as a worker, registered or not. Today an unregistered worker is saved as if it were the main session. Its role still comes only from registration, because the ids say nothing about the role.
- **Acceptance:**
  - With a guard that always denies, the answer is valid JSON saying `deny` for a command, a path or an id holding half of a Unicode pair, and for bytes that are not valid UTF-8. With a guard that prints such text itself, the answer is still valid JSON. An unexpected error inside the adapter gives `ask`, never an empty answer.
  - From a lane folder, a registered builder's shell write to the parent's product file is denied by `lane-artifact-shell-guard.sh`. This is the audit's failing case.
  - The same write is denied as `cd <lane> && ...` with a relative path to the parent, when the session sits in the main checkout or in the run's parent worktree.
  - `cd <lane> && <write to the lane's docs folder>` by a registered builder is reported by `parent-tree-guard.sh`, whichever of those folders the session sits in. The same command writing a lane product file is not. With the second check removed, the first case is missed.
  - `cd <main checkout> && git commit` is denied by `branch-squash-guard.sh` from a session on a feature branch, and `cd <feature worktree> && git commit` is allowed from a session on `main`.
  - A relative `cd` gives the same answer as the full path in `lane-artifact-shell-guard.sh` and `branch-squash-guard.sh`.
  - An unregistered worker's payload does not replace the saved main session.
  - The same worker's lane file write, contract write and notes write are allowed.
  - A registered coder's lane write carries its role to `smart-test.sh`.
  - An unregistered conversation still carries no role.
  - One case for older versions: a command with `Cwd` on a `main` checkout is judged there.
  - The role cases pass with the session in the lane, in the parent and in the main checkout.
- **Test payloads:** copy the shape, not the content, from `/home/icarus64/.cache/dae-l3-probe/rec/payloads.ndjson`. Use made-up ids, paths and text, with no real home path. That file holds only main-session rows. Use the new worker fixture for a worker's own calls. For file reads and writes and worker launches, put the argument names from fact 20 into the same shape.
- **Exit report:** lane 3 is started a second time for this phase, and the PR gate reads one report per lane. Keep 1.1's results and its notes path in `l3-exit.md` when adding this phase. Do not start the report again.
- **Test oracle:** `new contract tests`.

### 4.2: Permission prompt sees every push

- **File scope:** `agent-specific/antigravity/hooks/agy-permissions.sh`, `tests/agy-port.test.sh`.
- **Specs:** S14
- **Pattern to follow:** the quote-aware splitting in `lane-artifact-shell-guard.sh` (Python `shlex`).
- **Change:** split the command into its separate commands with quotes respected, including newlines and the inside of `$(...)`, backticks, subshells, and the text given to `bash -c` or `sh -c`. Strip git global options and the wrappers listed in 2.1. Judge each part by the existing lists. The strictest answer wins: deny, then ask, then allow. A command that cannot be split asks. Because `cd <folder> && <command>` is now the normal form (fact 10), follow each `cd`: the rule that allows `rm`, `mv`, `cp`, `mkdir` and `touch` inside a run's worktree is judged from the folder the `cd` leads to. If that folder cannot be worked out, those five ask.
- **Fix round (lane 3, 12-16-26, from 7.2):** a command with `BypassSandbox: true` runs without asking only when it is a single call to one installed helper script from a fixed list (fact 21). The list names the scripts that the skills and agents call. Every other script in the installed hooks folder asks, including `sync-install.sh`, `guard-run.sh` and `agy-hook-adapter.sh`. The last two run whatever they are given, so they ask without the option too. Any other command with that option asks, unless it is already denied. `git subtree push` and `git lfs push` ask.
- **Acceptance:**
  - `cd <run worktree> && mkdir x` is allowed from a session on `main`. `cd <folder outside any run> && rm x` asks from a session inside a run's worktree. `cd <run worktree> && git status` is allowed.
  - Every form in `tests/lib/git-push-forms.tsv`, including the subshell, wrapper and `bash -c` forms, asks for a feature push and denies a force push.
  - `cd X && git push` and `git -C X push` ask. `git -C X config a b` is denied, as `git config` is today.
  - Still allowed without a prompt: `git status | head -3`, `git log --oneline`, `git commit -m "a; b && c"`.
  - With `BypassSandbox: true`, each installed script on the fixed list is allowed. The same script joined to a second command asks, and so do `git status`, `sync-install.sh` and an installed script that is not on the list. `guard-run.sh` and `agy-hook-adapter.sh` ask with or without the option. `git subtree push` and `git lfs push` ask with or without the option.
  - Every existing case passes.
- **Expected side effect:** `cd X && <unlisted command>` now asks. Today the leading `cd` lets anything through.
- **Test oracle:** `new contract tests`.

### 4.3: Review steps run in a fresh session

- **File scope:** `agent-specific/antigravity/rules/antigravity-runtime.md`, `agent-specific/antigravity/hooks/agy-fork-guard.sh` (new), `agent-specific/antigravity/hooks/agy-hook-adapter.sh`, `agent-specific/antigravity/hooks.json`, `tests/agy-port.test.sh`.
- **Specs:** S1, S4
- **Change:**
  - The runtime rule gets `trigger: always_on`, `domain: antigravity`, and a section for skills marked `context: fork`. It says: do not read the skill in your own session; launch a subagent with `Workspace: "inherit"` whose prompt gives the skill's path, the arguments and the report path; wait for it; read only its result.
  - It lists the nine skills: `review-plan`, `review-code`, `review-pr`, `review-race`, `explore`, `push-pr`, `comment-pr`, `cleanup-merged`, `init-workspace`. That is every such skill in `agent-agnostic/skills`. `document-confluence` in `tool-based/` is also marked `context: fork`, but it installs only into projects that use it, so the list and its test leave it out. The guard reads the skill's header, not the list, so it covers that one too.
  - A small guard backs the rule up, because a rule alone can be ignored and that is the original problem. `agy-fork-guard.sh` denies the main session reading an installed `SKILL.md` whose header says `context: fork`, and the message says how to launch it instead. The main session is the one whose `conversationId` equals its `rootConversationId` (fact 20), which the adapter passes on. This replaces the earlier idea of remembering who launched a worker. It needs no saved state and also covers the first review step, before any worker exists. A payload without both ids is allowed.
  - "Installed" means under `~/.gemini/config/skills/` or a project's `.agents/skills/`. Reading this repo's own source copy stays allowed, so the skills can still be edited.
  - Wire it for `read_file`, `view_file` and `run_command`. For a shell command it denies any command that names such a file, after following a leading `cd`, so `cat` is covered as well as `read_file`.
  - **Limit, to state in the runtime rule's docs page (8.1):** it does not catch a shell path built from a variable or a wildcard, or a script that opens the file. The written rule covers those.
  - **Fix round (lane 3, 12-16-26, from 7.2):** the runtime rule says to run installed hook scripts with `BypassSandbox: true`, one per call (fact 21). If a script cannot run, stop and say so. Never hand-write a file that a script writes.
- **Acceptance:**
  - The runtime rule holds both instructions from the fix round, checked by a test.
  - The main session reading an installed `review-code/SKILL.md` is denied with launch instructions, before and after it has launched a worker. It is denied through `read_file`, `cat <full path>`, `cat ~/...`, and `cd <skill folder> && cat SKILL.md`.
  - A worker reading the same file in each of those ways is allowed. A normal skill is allowed for both, and so is the repo's source copy. A payload without `rootConversationId` is allowed.
  - The worker cases use the payload captured in 4.1.
  - The rule's list of nine matches the skills in `agent-agnostic/skills` that carry `context: fork`, checked by a test.
- **Test oracle:** `new contract tests`. Live proof is in 7.2.

## Phase 5: Install sync and the hook move

### 5.1: Make `sync-install.sh` safe to run from an old copy

- **File scope:** `agent-agnostic/hooks/sync-install.sh`, `tests/sync-install-handover.test.sh` (new).
- **Specs:** S7, S17
- **Change:**
  - **Hand over.** When the running script is not the repo's `agent-agnostic/hooks/sync-install.sh` and differs from it, run the repo's copy with the same arguments instead. Do this only after the existing checks have passed, so only on `main` in the main checkout (fact 19), and only when the repo's copy matches the last commit. A half-edited or feature-branch script is therefore never run. A marker variable, `SYNC_INSTALL_HANDED_OVER=1`, stops it handing over twice.
  - **Fill gaps.** Range mode also installs any source file the install lacks, printing `RESTORED`.
  - **Survive replacing itself.** Load the whole script before acting, and install files by temp file and rename. Today the script overwrites itself while Bash is still reading it.
- **Acceptance:**
  - An outdated copy placed in a throwaway home and run in range mode gives the same install as the repo copy, for both tools.
  - A file missing from the install but not in the range is restored. A clean install prints no `RESTORED`.
  - Files deleted in the range are still deleted. `--check` still changes nothing.
  - Claude runs `--check` at every session start. Through an older copy it gives the same exit code and report as the repo copy. On a feature branch it exits 1 with today's message and hands over to nothing. With uncommitted edits to the repo copy it does not hand over. With the marker variable set it does not hand over.
  - `sync-install-settings-merge`, `sync-install-caveman` and `caveman-vendored` pass unchanged.
- **Limit:** this protects every sync after this one. It cannot change the old copy already installed (fact 12). 7.1 rehearses that case and Post-landing checks cover it.
- **Test oracle:** `new contract tests`.

### 5.2: Move the five Claude-only hooks, with the sync mapping

- **File scope:**
  - Files: `agent-agnostic/hooks/confirm-record.sh`, `agent-agnostic/hooks/confirm-check.sh`, `agent-agnostic/hooks/lane-bind-on-launch.sh`, `agent-agnostic/hooks/prose-question-guard.sh`, `agent-agnostic/hooks/claude-install-drift.sh` (all to `agent-specific/claude/hooks/`), `agent-agnostic/hooks/sync-install.sh`, `agent-specific/antigravity/hooks.json`.
  - Test files: `tests/lib/flat-hooks.sh` (new), `tests/confirm-check.test.sh`, `tests/push-pr-confirmation.test.sh`, `tests/lane-bind-on-launch.test.sh`, `tests/lane-binding-e2e.test.sh`, `tests/prose-question-guard.test.sh`, `tests/hook-registrations.test.sh`, `tests/lane-artifact-shell-guard.test.sh`, `tests/agy-port.test.sh`, `tests/sync-install-handover.test.sh`.
- **Specs:** S7, S9, S10, S17
- **Pattern to follow:** the Antigravity arms of `install_path` and `source_of` in `sync-install.sh`.
- **Change, all in one commit:**
  - Add `agent-specific/claude/hooks/*` and `agent-specific/claude/rules/*` to both mapping functions, for the Claude target only. The rules arm is for 6.2.
  - Move the five files with no behaviour change. The old paths are gone, with no links left behind. Use one `git mv` per file. `confirm-record.sh` goes last, once the new folder exists, from a session folder inside the same checkout. Use the only spelling 1.2 allows, with absolute paths, single spaces and no `-C`: `git mv <checkout>/agent-agnostic/hooks/confirm-record.sh <checkout>/agent-specific/claude/hooks/confirm-record.sh`. Edit files that name it with the Edit tool; the guard refuses `sed -i` there.
  - `claude-install-drift.sh` also watches `agent-specific/claude/hooks/` and `agent-specific/claude/rules/`, in both directions.
  - Remove `claude-install-drift.sh` from Antigravity's `hooks.json`. `agy-session-check.sh` already covers that install.
  - `tests/lib/flat-hooks.sh` builds a temp folder laid out like a real install for one tool. Tests run the hooks from there, because `lane-bind-on-launch.sh` looks for `lane-bind.sh` beside itself.
- **Acceptance:**
  - A range sync over this commit, into a Claude home that already has the five files, leaves all five in place, identical to source and executable.
  - The same sync into an Antigravity home removes all five, and `--check` is clean for both.
  - The installed Claude `hooks/` file list is the same before and after the move.
  - `agent-specific/claude/settings.json` has no diff, and every script it names exists in the flat Claude layout.
  - Every command in Antigravity's `hooks.json` names a script that exists in the flat Antigravity layout.
  - No live file names an old path for the five hooks. The search must first be shown to hit at `5b783ea`.
- **Exit report:** lane 4 is started a second time for this subphase, and the PR gate reads one report per lane. Keep 5.1's files and evidence in `l4-exit.md` when adding 5.2 and 5.3. Do not start the report again.
- **Test oracle:** `existing suite`, with only paths changed, plus new sync cases.

### 5.3: One confirmation-check name on both tools

- **File scope:** `agent-specific/antigravity/hooks/agy-confirm-check.sh` (renamed to `agent-specific/antigravity/hooks/confirm-check.sh`), `agent-specific/antigravity/rules/antigravity-runtime.md`, `tests/agy-port.test.sh`.
- **Specs:** S11
- **Why:** after 5.2 each tool installs only its own hooks. If both call theirs `confirm-check.sh`, `push-pr` works on both without the model swapping the name. Both take the same options.
- **Change:** rename the file, fix its messages, and remove the "replace `confirm-check.sh` with" paragraph from the runtime rule. Keep the sentence that explains where Antigravity's answer comes from.
- **Acceptance:**
  - The two installs each have one `confirm-check.sh`, with different content, and no `agy-confirm-check.sh`.
  - The `push-pr` command blocks run as written in the flat Antigravity layout.
  - The existing approve, reused, expired and forged cases pass.
- **Test oracle:** `existing suite`, with the name changed.

## Phase 6: Rules, skills and wording

### 6.1: Valid rule triggers and skill headers

- **File scope:** every `agent-agnostic/rules/*.md` (header only), `agent-specific/antigravity/rules/clean-code.md`, `agent-specific/antigravity/rules/strict-types.md`, the `SKILL.md` of `ts-async-errors`, `python-data-structs`, `go-table-tests` and `godot-safe-signals` under `agent-specific/antigravity/skills/`, `tests/agent-headers.test.sh` (new), `tests/spec-format.test.sh` (its sf1 check expected a five-line header, and now also requires the `trigger` line; test only, added by the orchestrator on 12-16-26).
- **Specs:** S1, S2, S6, S17
- **Change:**
  - Add `trigger: always_on` to the header of all 17 shared rules, in the source. The three rules with no header get `name`, `description`, `domain` and `trigger`. 1.1 showed that Claude ignores the extra line. This waits for 4.3, which gives the runtime rule its trigger, so the new test can check every rule from the start. Put quotes around any `description` that contains a colon followed by a space; `spec-format.md` has one today. Both installs stay identical to the source, so `--check` keeps working.
  - `clean-code.md` becomes `always_on`. `strict-types.md` becomes `trigger: glob` with `globs: "**/*.ts, **/*.py, **/*.gd"`.
  - The four skills get `name`, a `description` that says when to use them, and `domain` set to their technology.
- **Acceptance:**
  - A test checks every rule for a valid trigger, every skill for `name` and `description`, every rule for size at most 24,000 bytes, and every header for an unquoted `description` with a colon and space in it.
  - The `always_on` files together are at most 66,000 bytes, which is 20,000 tokens at a cautious 3.3 bytes per token.
  - No rule's body text changes. `caveman-vendored` still matches its upstream hash.
- **Test oracle:** `new contract tests`.

### 6.2: Neutral wording and one translation file per tool

- **File scope:**
  - Translation files: `agent-specific/claude/rules/claude-runtime.md` (new), `agent-specific/antigravity/rules/antigravity-runtime.md`.
  - Shared rules: `artifact-locations.md`, `ask-via-wizard.md`, `no-attribution-trailers.md`, `plan-format.md`, `run-artifacts.md`, `push-policy.md`.
  - Shared agents: `builder.md`, `planner.md`, `documenter.md`.
  - Shared skills: every file under `agent-agnostic/skills/` that names a Claude tool: `dae/` (`SKILL.md`, `build.md`, `build-dispatch.md`, `diagnose.md`, `document.md`, `live.md`, `prove.md`, `report.md`, `sync.md`, `worktree-modes.md`), `review-plan`, `review-code`, `review-pr`, `review-race`, `explore`, `push-pr`, `comment-pr`, `cleanup-merged`.
  - Test files: `tests/neutral-wording.test.sh` (new), `tests/agent-headers.test.sh`, and the suites that check the old words, including `ask-via-wizard-rule`, `build-dispatch-verify-scope`, `cleanup-merged-contract` and `push-pr-confirmation`.
- **Specs:** S1, S10, S11, S12, S15, S17
- **Change:** use these terms for tool names in shared text, and define all of them in both translation files. **Folder paths such as `~/.claude/hooks/` stay exactly as they are** (D4), because Claude's permission list matches that exact text (fact 17).

  | Shared term | Claude Code | Antigravity |
  |---|---|---|
  | the question wizard | `AskUserQuestion` | `ask_question` |
  | spawn the `<name>` agent | `Agent` with `subagent_type` | `define_subagent`, then `invoke_subagent`, then register it |
  | message the agent | `SendMessage` | `send_message` |
  | stop the agent | `TaskStop` | `manage_subagents` |
  | invoke the `<name>` skill | `Skill` | a fresh subagent if it says `context: fork`, else read its `SKILL.md` |

  - Paths on Antigravity: the runtime rule keeps its existing path table (fact 18).
  - Paths on Claude: `claude-runtime.md` says to run the installed scripts as `~/.claude/hooks/<script>`, with the `~` as written and the script as the first word, and lists the six allowed commands. That can only lower the number of prompts.
  - Facts true only for Claude move to `claude-runtime.md`: that `prose-question-guard.sh` enforces the wizard rule, the `includeCoAuthoredBy` setting, the settings-merge warning, and the recorder hook's name.
  - Keep: `CLAUDE_*` names, the settings files that `resolve-config.sh` really reads, `context: fork` and `model:` headers, the literal trailers the attribution rule forbids, the `[confirm ...]` and `[plan-gate ...]` tags, and the marked command blocks in `push-pr`.
  - `report.md` and `prove.md` call `resolve-scratch.sh --release` after delivering a chat answer.
  - No instruction changes meaning. If a sentence cannot be made neutral without losing precision, leave it and list it in the exit report.
- **Acceptance:**
  - A test fails if shared rules, skills or agents contain a Claude tool name outside a short written exception list. It is first shown to fail on the text before this change. Hook scripts and their own messages are not part of this test.
  - The same test fails if either translation file lacks a term.
  - **No new prompts for Claude.** Every `~/.claude/...` path in the shared files before the change is still there after it, in the same file or in `claude-runtime.md`. For each `Bash(~/.claude/hooks/...)` entry in `settings.json`, the test finds that exact command text in `claude-runtime.md`. No shared or Claude file tells Claude to write one of those commands with `$HOME`, a full path, or a placeholder.
  - The set of `CLAUDE_*` names in `agent-agnostic/` is the same before and after.
  - Both translation files load always, and the size limits in 6.1 still hold.
  - Updated tests check the same rule as before in the new words. None is deleted or loosened.
- **Test oracle:** `existing suite`, plus the new wording test.
- **Note:** this is the widest change to what Claude reads, so it is kept in its own commits and can be reverted alone.

### 6.3: Repo guides describe the new layout

- **File scope:** `AGENTS.md`, `README.md`, `agent-agnostic/AGENTS.md`, `agent-agnostic/hooks/README.md`.
- **Specs:** S10, S18
- **Change:** show `agent-specific/claude/hooks/` and `agent-specific/claude/rules/`. Say which hooks are Claude-only. Add the `claude-code` and `antigravity` values to the `domain:` table. Remove the section about a `settings/` folder that does not exist. State the rule for new hooks: one that needs a single tool's payload or paths goes in that tool's folder.
- **Acceptance:** every path and script these files name exists, and the old locations of the five hooks appear nowhere in them.
- **Test oracle:** `equivalence check` against the tree.

## Phase 7: Prove it before merge

### 7.1: Affected tests and install rehearsals

- **File scope:** none expected. A failure goes back to the lane that owns the file.
- **Specs:** S2, S7, S9, S10, S12, S13, S14, S15, S16, S17, S19
- **Steps:**
  1. Run every test file that names a file changed in `5b783ea..HEAD`, one command each. That includes the half merged in PR #9. The 13 from fact 15 use the sealed runner from 1.2. If one of them needs to write outside `/tmp`, fix the test, not the runner. Check the runner first: the file's SHA-256 must be the one approved in 1.3. So must the hash in every `ran:` line that used it, in every exit report and the progress log, and the hash of the file at the commit each line names. Any difference fails this subphase, and those test results do not count. The PR gate repeats this check. If the box was dropped, the user runs the 13 instead (1.3).
  2. In a temp clone with its branch named `main` and throwaway homes, rehearse three landings over `5b783ea..HEAD`, for both tools. Each throwaway install starts from `5b783ea`, because that is what is really installed. A range from `c84e0c5` would skip changes and deletions that came in with PR #9.
     - the repo copy, in range mode: `--check` must be clean;
     - the old copy from `5b783ea`, in range mode: record exactly what it removes, then repeat the same command, then `--check`, which must be clean;
     - the old copy from `5b783ea`, in full mode, followed by the same repeat and check.
  3. Compare the rehearsed Claude install with one made from `5b783ea`. List every difference and match each to a subphase.
- **Acceptance:** all affected tests pass. The repo-copy landing is clean the first time. The recovery is clean for both old-copy cases, or the Post-landing text is corrected to what did work. No unexplained Claude difference.
- **Step 2 result (12-16-26, at `16f8ec3`):** the repo copy in range mode is clean the first time for both tools. The old copy in range mode is clean after the repeat. The old copy in full mode is not clean after the repeat: it leaves `agy-hook-adapter.sh` and `agy-permissions.sh` in the Claude install, and the moved Claude-only hooks in the Antigravity one. The Post-landing text is corrected for that case.
- **Test oracle:** `existing suite`.

### 7.2: Short live Antigravity checks

- **File scope:** none in the repo. Evidence goes to the run's notes folder.
- **Specs:** S3, S4, S5, S6
- **Who:** no user needed. 1.1 ran without any sign-in. Uses the throwaway home, reinstalled from the final branch. Headless runs use a session-only `--settings` allow list for named commands.
- **Acceptance, each with the log line or transcript that shows it:**
  - No "Invalid rule trigger" and no skill parse failure. Both lines appear in a control run on the old files.
  - The session answers a question that only a global rule answers, and one that only the runtime rule answers.
  - A registered worker is denied a shell write to the parent, and can write its own lane, using `cd <lane> && ...` from a session outside the lane.
  - A requested `review-plan` runs in a conversation id that is not the orchestrator's, and its report passes `validate-report.sh`.
  - No rule was cut down to a file pointer for space. If one was, name it.
- **First result (12-16-26, agy 1.5.32, at `16f8ec3`):** rules load. The old install logged 19 invalid triggers and 28 skill parse failures; the new one logged 0 and 0, and no rule was cut to a pointer. The worker check passed. The review ran in its own conversation, but its report failed `validate-report.sh` because of fact 21.
- **After the fix round (12-16-26, at `298aae6`): the review check passed, so 7.2 is done.** The reviewer ran in conversation `507c95b0`, the main session in `43bc8343`, and `validate-report.sh` accepted the report. Evidence: `~/.cache/dae-agy-live/review4.out` and the progress log. One thing left: the reviewer also used `BypassSandbox` for `review-plan`'s own `validate-plan.sh`. That script is in the skills folder and not on the helper list, so a normal live session asks for it. 8.1 records this.
- **Test oracle:** `existing implementation` (live observation).

### 7.3: One full live Antigravity build, with the user present

> **Dropped on 12-16-26.** With this build waiting for them, the user said: "ok lets just search for the outdated mentions and get this pr ready to be merged in". The orchestrator read that as going ahead without it. The private repo `icarus612/dae-agy-scratch` had been created. At 15:15 the user started the build. The session received the `/dae` prompt and was closed 24 seconds later, before the agent did anything. No stage of a full build was tested. S4 and S5 rest on 7.2 instead. The rest of this block is what was planned.

- **File scope:** none in this repo. Uses the throwaway home and the private repo `icarus612/dae-agy-scratch` from D3.
- **Specs:** S8 (dropped)
- **Who:** the user must be there to answer the plan gate and the two push approvals. Headless `agy -p` cannot answer questions.
- **Steps:** run `/dae feature` on a very small two-lane change: plan, plan gate, draft PR, build, merge back, code review, docs, PR review, and `push-pr` finalize. Do not merge it. When no more live checks are needed, delete the temporary home.
- **Acceptance:**
  - A table lists each stage as worked, worked with help, or failed, with evidence.
  - Both approvals come from real answers found by `confirm-check.sh`.
  - Each review report was written by a fresh conversation.
  - No guard wrongly blocked a legitimate step, and no write landed outside its lane.
- **If a stage fails:** fix it in the owning lane and rerun from that stage. If it cannot be fixed here, the user decides whether it blocks merging PR #16.
- **Test oracle:** `existing implementation` (live observation).

## Phase 8: Record

### 8.1: Docs pages, known issues and changelog

- **File scope:** `docs/antigravity-port.md`, `docs/antigravity-known-items.md`, `docs/architecture.md`, `docs/conventions.md`, `docs/pipeline.md`, `docs/known-issues.md`, `docs/statusline.md`, `docs/changelog`.
- **Specs:** S10, S18
- **Change:**
  - Correct the false claims that the port makes no change to Claude Code. The hooks moved, and the status line changed (`docs/statusline.md` describes two rows; check it against `statusline.py` before repeating it).
  - Remove the finished follow-ups from the known-items page, parts A, B, C and E. Keep part D.
  - Describe the translation files, the fresh-session rule, the worker lookup, the marker release and the new sync behaviour.
  - Document the sealed test runner and the one allowed move from 1.2. Claim only what fact 16 and the runner's own tests show: the checkout is read-only, the rest of the home folder is hidden, files and sockets left open by the caller are closed, and no outside sockets, named pipes, network or processes were found. Say that the box stops changes, network use and forged approvals, and is not a vault for secrets. Say that key calls, `AF_ALG` sockets and `io_uring_setup` are blocked, and that the caller's environment is not passed in. Give the full list of what a test can still read and print (1.2). Say that the box does not protect against kernel faults, and that a convention and a hash check protect the runner, not the guard.
  - Add known issues for C7, C9, and the shared files still naming `~/.claude` folders. For the shell guard, record what it does not look inside: a `bwrap` command, a `for` loop, a script run by its path, a script started by another script, and relative paths after `cd ~/...` or `cd` to a variable. An unexpected error in its older code lets the command through, for example a broken-Unicode path after `~`. Its older heredoc search gets slow fast: the review measured 4.4 seconds for 96 KB of repeated heredoc openers. By that trend, about 300 KB would pass the hook's 30-second limit and be let through. Also record that it now refuses even read-only commands over 100,000 characters that name the recorder. For a lane agent, slow git calls could together pass the 30-second limit. That would let through only the same move, in the run's parent worktree. For the runner, record that a `BASH_ENV` set by the caller runs outside the box before it starts, that the file could be swapped after the hash check, that its search for sockets and pipes skips folders it cannot read, and that a test may make nested user namespaces, through which no way out was found.
  - For the push guard from 2.1, record what it does not catch: a push run through `xargs`, held in a variable, or hidden in a git or shell alias, a shell function or a script file. Record the limit of the fresh-session guard from 4.3 as well.
  - For `agy-permissions.sh` from 4.2, record that it does not see a push made through `awk`'s `system()`, through another interpreter, or through a git alias set outside the command.
  - Add this known issue: a full `/dae` build on Antigravity has never been run end to end. Say what 7.2 did show live: rules and skills load, a worker stays in its lane, and a review runs in its own conversation and writes a valid report.
  - Add this known issue: on Antigravity, `review-plan`'s own `validate-plan.sh` is not on the helper list from 4.2, so a live session that runs it with `BypassSandbox` asks first.
  - Say that a range sync also restores any source file missing from the install, even one outside the range. A file removed by hand from the install comes back.
  - Correct the one outdated mention still live: the **Source** line at `docs/known-issues.md` line 245 names the recorder and `confirm-check.sh` under `agent-agnostic/hooks/`. The orchestrator's search on 12-16-26 found no other. What else it found stays as it is: closed plans, this plan, the one move the shell guard allows (`MOVE_FROM`), and guard tests that use the old path on purpose.
- **Acceptance:** every claim matches the code, and no page gives an old path for the five hooks outside the changelog.
- **Test oracle:** `equivalence check` against the tree. The `documenter` agent does this.

## Lanes

| Lane | Subphases | Files it owns |
|---|---|---|
| 1 | 2.1, 2.2 | `branch-squash-guard.sh`, its test, the push-forms table |
| 2 | 3.1, 3.2 | the run-detection helper, the three guards that use it, `resolve-scratch.sh`, their tests |
| 3 | 1.1, 4.1, 4.2, 4.3 | Antigravity hooks, `hooks.json`, runtime rule, `agy-*` tests |
| 4 | 5.1, 5.2, 5.3 | `sync-install.sh`, the five moved hooks, their tests |
| 5 | 6.1, 6.2, 6.3 | shared rules, skills and agents, translation files, repo guides |
| 6 | 1.2 | `lane-artifact-shell-guard.sh` and its two test files, the sealed test runner and its test |

Lane 6, lane 1, 1.1 and 5.1 start together. None of them needs a blocked test. Lane 2 and the rest of lane 3 wait for 1.3. 4.2 also waits for 2.1, whose table it reads. Lane 5 starts once 4.3 is merged. These files pass between lanes, always behind an `after:` edge: lane 4 takes `lane-artifact-shell-guard.test.sh` after 1.3, and takes over `hooks.json`, the runtime rule and `agy-port.test.sh` once 4.3 is merged, and lane 5 takes the runtime rule and `push-pr-confirmation.test.sh` once 5.3 is merged. Phases 7 and 8 run alone.

## Risks, open questions, decision points

### Decisions for the user

**D1 (updated after a security review; your earlier yes covered the first version).** The guard that stops forged approvals also blocks two harmless things this plan needs: running 13 of the repo's own test files, and moving one hook file. You said yes to teaching the guard to allow both. A review found that the part for the tests could make the guard stop blocking, so that part is gone. This is the new proposal, in two separate parts.

- **The test runner.** The 13 tests run in a sealed box. In our checks, a test in the box could not change anything outside it, or reach the network or your other programs. It can still read this copy of the repo, its git history and general system settings, and print what it reads.
- **The guard update.** We replace one file on your machine before the merge, `~/.claude/hooks/lane-artifact-shell-guard.sh`. The new version allows one exact file move and nothing more. It applies to every Claude session on this machine. The old file is saved, and put back if a check fails or the PR is dropped.

**What to know first:** the guard does not check the box. It does not look inside any command that uses the box tool (`bwrap`) today, and that stays the same. The box and our own rules keep this safe, not the guard. Before either part is used, we show you the finished files and ask once more. If a file changes after that, we ask again.

- **A. Both (recommended).** All 13 tests run, and all five hooks move in this PR. The cost: a live guard on your machine changes before the merge. Its full test must pass first.
- **B. Test runner only.** All 13 tests run, and nothing on your machine changes before the merge. The cost: one of the five hooks stays in the shared folder until a small follow-up after the merge.
- **C. Neither.** Nothing new is allowed. The cost: that hook stays where it is, and the 13 tests do not run. Items 2, 3, 7, 11 and 12 would merge without some of their main tests. I advise against merging that way.

**Answered 12-15-26: A, both.** B and C no longer apply, and no subphase has work for them. All five hooks move in 5.2.

**Note, 12-16-26, added after your answer. Nothing above was changed.** Two things in the text you answered have turned out different.

- **A test could get out of the box.** A second review found three small ways to pass data out, and those are closed. A third review found two ways to read secrets: the tokens of the Claude session that started the test, and a stored key. You chose "One last fix" for these. One short check follows. If it finds another serious hole, the box is dropped, and you decide what happens with the 13 tests.
- **What the box is for.** It stops a test from changing things, reaching the network or forging an approval. It is not a vault for secrets.
- **A test can read more than that line says.** The full list: this copy of the repo, including untracked and ignored files; its git history, all branches and git settings, and the names and paths of other worktrees; the whole Python install with its packages, and Go; installed programs and general system settings; the computer's name, its user accounts, its kernel start options and hardware details. The session tokens and stored keys named above come off this list only if the last fix passes its check. It cannot see the run folder, or the files of the main checkout and other worktrees. No passwords or tokens were found in the git settings or in `/etc/environment`. The rest of the system settings were not searched.

"The merge" above now means the merge of PR #16, and "this PR" in option A means PR #16. You will see this list again in the second question in 1.3, before anything is used.

**D2. Will you sign in to a temporary Antigravity, and be there for one full test build?** The tests use a temporary home folder, so your real Antigravity setup is never touched. That folder is deleted when the tests are done. It may ask you to sign in once. The full build needs you to answer its plan question and its two push questions.
- **A (recommended):** yes to both.
- **B:** sign in only. The short checks run, but item 6, the full live build, stays undone.

**D3. May we create the private repo `icarus612/dae-agy-scratch` on your GitHub, only for the test build?** The full test build has to open a real PR somewhere. The Antigravity test agent will push to this repo.
- **A (recommended):** yes. After the result is recorded, you delete it on GitHub: the repo's Settings, then "Delete this repository". The GitHub sign-in we use here has no permission to delete repos.
- **B:** no, use a local stand-in. That tests the push but not the PR steps.

**D4. Should shared files keep saying `~/.claude/...` for folder names?** This is the one part of item 9 I suggest leaving out.
- **A (recommended):** keep the folder names and make only the tool names neutral. Claude's "don't ask me again" list matches those exact paths, so nothing new can start prompting you. Antigravity already translates them.
- **B:** make the folder names neutral too. The shared files read cleaner, but Claude could write a path in a form that is not on your list and start asking for permission.

### Settled here, with the reason

- **All the push holes in fact 2 are closed,** not only the ones you named. It is the same code and your push rule already forbids them. One visible change: `git -C <repo on main> commit` is denied, as `cd <repo> && git commit` already is.
- **Fresh review sessions get a guard as well as a rule.** A rule alone can be ignored, which is the original problem.
- **The four Antigravity skills and two single-technology rules are repaired where they are.** Moving them to `tool-based/` would stop them installing on Antigravity, which nobody asked for.
- **The old sync script already installed cannot be repaired by PR #16.** The sync after that merge uses the repo copy, as your rule already says. If the old copy is run by mistake, Claude loses five hooks until the recovery below is run. `push-pr` refuses during that time instead of skipping approval.
- **Plain `bash tests/<file>` is not opened up.** A run can edit its own tests, so that would allow a forged approval. The sealed runner stops that by making the real files unwritable.
- **The guard gets no `bwrap` code.** It is not needed to run the tests, and the first attempt made the guard weaker. `bwrap` stays as unchecked as it is today, and 8.1 records that.

### Risks

- **`origin/main` is half done until PR #16 merges.** A sync or a `git pull` in the main checkout before then puts untested guards within reach of the install. Nothing blocks another session from doing it, so the orchestrator checks that the local `main` is still `5b783ea` before 1.3, 7.1 and the closeout. If it has moved, stop and report. If PR #16 is abandoned, `origin/main` still must not be pulled or synced. The user then chooses between undoing `c84e0c5` in its own PR and finishing the work another way.
- **Another run changes the same guards.** `art-approval-guard` (branch `feature/art-approval-guard`, cut from `c84e0c5`) is set to edit `lane-artifact-shell-guard.sh` and `scope-writes.sh`. It also adds the rule `no-unrequested-art.md`, which needs a `trigger` line once PR #16 lands. The user chose PR #16 first. If the other PR merges first anyway, the combined guard needs a fresh security review and the user's approval.
- **The box may be dropped (1.3).** Then the 13 tests depend on the user running them, with full access to their account, and faults they would catch show up only in 7.1.
- **Changing a live guard (1.3).** Its full test passes before the copy, in the box or run by the user, and two live controls run right after. The change only adds one exact allowed move, and the old file goes back on any failure.
- **The runner is trusted, not guarded.** Nothing stops an agent from changing its own copy of the runner. The fixed hash makes a committed change or a mistake visible at 7.1 and the PR gate. An edit that was used and then undone would not show.
- **Wording and Claude (6.2).** Tests can check words, not how a model reads them. It has its own commits, and a Claude run is the second post-landing check.
- **Rule space is tight.** About 15,000 to 17,000 of 20,000 tokens, and a project's own `AGENTS.md` may share that space. 7.2 checks for rules cut down to pointers.
- **A tighter guard can block real work.** Every denied form in 2.1 has an allowed twin in the tests.
- **PR #16 merges without a full live build on Antigravity.** 7.3 was dropped. Faults that only a whole run shows, such as in the push approvals, merge back or finalize, will first appear in real use. 8.1 records it as a known issue.

### Assumptions not yet verified

- Claude ignores a `trigger:` line in a global rule as it does in a project rule. 1.1 saw only the project case. The second post-landing check covers the rest.
- A later Antigravity version keeps `rootConversationId` in its payloads. If it goes, the fresh-session guard allows everything and only the written rule is left.
- A worker's `rootConversationId` is its parent's id. 1.1 saw it, but the raw row is gone. 4.1 captures it again first.
- The 13 blocked test files pass inside the sealed runner, with the run folder and other worktrees hidden. Only four unblocked ones were tried (fact 16). 1.3 and 7.1 show the rest.
- `manage_subagents` is the right way to stop an Antigravity worker. The current runtime rule says so. 7.3 would have shown it, so it stays unverified.

## Skill mapping

| Work | Who |
|---|---|
| 1.1 to 7.2, except 1.3 | `builder` lanes, with `coder` and `contract-tester` |
| 1.3 | the orchestrator, with both answers from the user |
| 7.3 | nobody: dropped |
| Plan, code and PR gates | `review-plan`, `review-code`, `review-pr` |
| 8.1 | `documenter`, using `document-local` |
| Pushes to PR #16 | `push-pr`. The draft PR is already open, with the user's approval of 12-16-26, so only `update` and `finalize` are left. |

## Post-landing checks

These need the merged install. Run them only after **PR #16** has merged, from the main checkout after `git pull`. PR #9's merge does not count: nothing may be pulled or synced on the strength of it.

- **Sync (no user needed).**
  1. **Before PR #16's closeout starts,** save the output of `agent-agnostic/hooks/sync-install.sh --check`, run from the main checkout. `cleanup-merged` pulls the local `main` in its first steps and lists these checks only at its end, so the orchestrator must do this first. Save it outside the run folder, for example in `~/.cache/dae/reports/`, because the closeout deletes the run folder.
  2. After the pull, run `agent-agnostic/hooks/sync-install.sh 5b783ea..HEAD` on the pulled local `main`, the repo copy and not the one in `~/.claude/hooks`. Start at `5b783ea`, even though `git pull` or the closeout may suggest another start. From `c84e0c5`, the files that only PR #9 changed would stay old, and the hooks it removed would stay installed.
  3. Run the repo copy once with no range. This also repairs the one Antigravity file that was already out of date on 12-16-26, `check-diff-hygiene.sh`.
  4. Run `--check`. There must be no `STALE` or `MISSING` line for either tool, and no `ORPHAN` line that was not in the saved output. It will not be fully clean: on 12-16-26 it already listed files this repo does not own, under `skills/synced/` and `skills/.trash/`, plus `no-pr-merge-guard.sh` and `no-unrequested-art.md`. Leave those alone.
  5. The five Claude hooks must be in `~/.claude/hooks`.

  If the old copy was run by mistake with the range, run step 2 again, then steps 3 to 5. Repeating the range command came out clean in rehearsal. If the old copy was run with no range, repeating it does not clean up: it leaves orphans, which `--check` names. Remove those by hand, with the user's yes. A failure is a new ask.
- **Claude still works (user present).** In a fresh Claude Code session, run `/dae map` on a small question while on `main`. The notes must save with the Write tool and the marker must be gone afterwards. Confirm that the session loaded `~/.claude/rules/claude-runtime.md`, because the shared files now rely on it for tool names. Then, on the next real `/dae` build, confirm that the push approval is recorded, the builder is bound to its lane, and a prose question is caught. A failure is a new ask, and 6.2 can be reverted alone.
- **Push guard (no user needed).** In a throwaway repo with no remote, `git -C <dir> push --force` must be denied by the installed Claude hook. A failure is a new ask.
- **Antigravity on the real install (user present).** Start a normal `agy` session. The log must show no "Invalid rule trigger" and no skill parse failure, and the start-up check must report no drift. A failure becomes a known issue.
- **Clean up (user).** Delete `icarus612/dae-agy-scratch` on GitHub: the repo's Settings, then "Delete this repository".
