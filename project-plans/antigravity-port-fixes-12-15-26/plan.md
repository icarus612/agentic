# Fix the Antigravity port and separate the Claude-only parts

**Type:** `rework` · **Module:** `plan-rework` · **Spec:** `antigravity-port-fixes-12-15-26.spec.md` · **Branch:** `feature/antigravity-port` (PR #9) · **Base:** `main` at `5b783ea`, already merged in

> [!WARNING]
> **Guard-hook edits.** These subphases change scripts that run as hooks, or the hook list itself. The installed copies in `~/.claude` and `~/.gemini` do not change until the sync after merge, with one exception: **1.3 installs one corrected guard early, only if you approve D1 and a second question just before the copy.** `agent-specific/claude/settings.json` is not edited.
>
> - **1.2** edits `agent-agnostic/hooks/lane-artifact-shell-guard.sh` (blocks forged approvals and shell writes to run files; both tools).
> - **1.3** copies that one file to `~/.claude/hooks/lane-artifact-shell-guard.sh` before merge. It is live for every Claude session on this machine from that moment.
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
  - [ ] 1.1: Live probes of both tools                                             (lane 3)
  - [ ] 1.2: Correct the shell guard's two false alarms                            (lane 6)
  - [ ] 1.3: Install that one guard early, with approval                           (after: 1.2)
- [ ] Phase 2: Push guard
  - [ ] 2.1: Catch every way of writing `git ... push`                             (lane 1)
  - [ ] 2.2: Let a chat run write its notes while on `main`                        (lane 1, after: 2.1)
- [ ] Phase 3: Chat-run marker
  - [ ] 3.1: A main-checkout marker never reaches into a lane                      (lane 2, after: 1.3)
  - [ ] 3.2: A chat run removes its own marker                                     (lane 2, after: 3.1)
- [ ] Phase 4: Antigravity runtime
  - [ ] 4.1: Workers keep their role inside a lane                                 (lane 3, after: 1.1, 1.3)
  - [ ] 4.2: Permission prompt sees every push                                     (lane 3, after: 4.1, 2.1)
  - [ ] 4.3: Review steps run in a fresh session                                   (lane 3, after: 4.2)
- [ ] Phase 5: Install sync and the hook move
  - [ ] 5.1: Make `sync-install.sh` safe to run from an old copy                   (lane 4)
  - [ ] 5.2: Move the five Claude-only hooks, with the sync mapping                (lane 4, after: 5.1, 4.3)
  - [ ] 5.3: One confirmation-check name on both tools                             (lane 4, after: 5.2)
- [ ] Phase 6: Rules, skills and wording
  - [ ] 6.1: Valid rule triggers and skill headers                                 (lane 5, after: 1.1, 4.3)
  - [ ] 6.2: Neutral wording and one translation file per tool                     (lane 5, after: 6.1, 3.2, 5.3)
  - [ ] 6.3: Repo guides describe the new layout                                   (lane 5, after: 6.2)
- [ ] Phase 7: Prove it before merge
  - [ ] 7.1: Affected tests and install rehearsals                                 (after: 2.2, 6.3)
  - [ ] 7.2: Short live Antigravity checks                                         (after: 7.1)
  - [ ] 7.3: One full live Antigravity build, with the user present                (after: 7.2)
- [ ] Phase 8: Record
  - [ ] 8.1: Docs pages, known issues and changelog                                (after: 7.3)

## Goal & scope

**Goal.** Fix all 13 items from the audit on PR #9, without weakening Claude Code.

| Item | What is wrong | Fixed in |
|---|---|---|
| 1 | Antigravity rejects all rule files | 1.1, 6.1, 7.2 |
| 2 | Review steps may run in the same session as the work | 4.3, 7.2 |
| 3 | Workers lose their role inside a lane | 4.1, 7.2 |
| 4 | Four skills do not parse | 6.1, 7.2 |
| 5 | An old sync script can remove guards | 5.1, 7.1, post-landing |
| 6 | No full live run yet | 7.3 |
| 7, 8 | Claude-only hooks sit in the shared folder | 5.2, 5.3, 6.3, 8.1 |
| 9 | Shared text uses Claude's words | 6.2 |
| 10 | Keep the `CLAUDE_*` names | constraint on every subphase, checked in 7.1 |
| 11 | Some pushes slip past both guards | 2.1, 4.2 |
| 12 | A chat run's marker blocks lanes | 3.1, 3.2 |
| 13 | A chat run cannot save notes on `main` | 2.2 |

No item is dropped. Item 9 is delivered for tool names but not for folder paths, unless D4 says otherwise.

1.2 and 1.3 are not audit items. They remove the two false alarms that would stop this plan from moving one hook and from running 13 of its test files.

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
6. **Rule triggers.** `~/.gemini/antigravity-cli/builtin/skills/agy-customizations/docs/rules.md` gives the 24,000-byte and 20,000-token limits. Text inside the `agy` 1.5.31 program names the accepted triggers: `always_on`, `glob` (with `globs:` as one comma-separated string), `model_decision`, `manual`. Its changelog says global rules are read from `~/.gemini/config`, "including the `rules/` folder".
7. **Size.** The 17 shared rules total 57,121 bytes; the largest is `run-artifacts.md` at 11,994. The whole set is about 60 KB, roughly 15,000 to 17,000 tokens. It fits, with little room to spare.
8. **Extra frontmatter on Claude.** Rules already carry `name:` and `domain:`, and Claude Code shows the planner those rules with the header removed. That a new `trigger:` line is ignored the same way is likely but not yet shown; 1.1 tests it. Three shared rules have no header at all: `minimal-code-comments.md`, `no-attribution-trailers.md`, `optional-inputs-are-not-dead-code.md`.
9. **Rules reach Claude subagents.** This planner received `ask-via-wizard`, which `~/.claude/CLAUDE.md` does not import, so files in `~/.claude/rules/` load by themselves.
10. **Wrong folder for commands.** `agy-hook-adapter.sh` uses the session's `cwd` before the command's own `Cwd` argument. Real transcripts show `Cwd` on `run_command` calls. A command sent to another folder is therefore judged against the wrong one.
11. **Lost role.** The adapter finds the run folder only by walking up (`find_run_dir`). A lane is beside its parent, not under it.
12. **Old sync copy.** The installed `~/.claude/hooks/sync-install.sh` is identical to `main`'s. It has no mapping for `agent-specific/*/hooks/`. In range mode it deletes any installed hook whose `agent-agnostic/hooks/` source is gone. For this PR that means two Antigravity guards and all five Claude hooks from 5.2.
13. **The documented command is the repo copy.** `.claude/rules/source-push-sync.md` step 3 runs `agent-agnostic/hooks/sync-install.sh` from the main checkout, which is already the new version after `git pull`.
14. **False alarm on the move.** The live `lane-artifact-shell-guard.sh` refuses any shell command that contains `confirm-record` unless it is read-only. `git mv` is not on its list (`RO_GIT` in the script).
15. **False alarm on tests (observed).** When a command is `bash <file>`, the guard opens the file and refuses if the text names a run file. It refused `bash tests/scope-writes.test.sh`, which only uses those names in throwaway folders. Thirteen test files are affected, including the guard's own. Its own test file says these runs should be allowed (cases F17d and F17e), but those cases use `/tmp` as the folder, so the guard never finds the file and they pass without testing anything.
16. **A read-only way to run a test (observed).** `bwrap` 0.6.1 is installed. With the fixed options in 1.2, `tests/branch-squash-guard.test.sh` (not one of the 13) passes 11 of 11, a write under the home folder fails with "Read-only file system", and a write to the private `/tmp` works.
17. **Claude's permission list is literal.** `agent-specific/claude/settings.json` allows six commands by exact text, such as `Bash(~/.claude/hooks/progress-log.sh:*)`. The same command written as `$HOME/.claude/...` or a full path would prompt.
18. **Antigravity already translates the paths.** `antigravity-runtime.md` maps `~/.claude/hooks/`, `~/.claude/agents/` and `~/.claude/skills/` to `~/.gemini/config/`.
19. **The sync only runs on `main`.** `sync-install.sh` stops on any other branch and in a linked worktree, in every mode.

## Stack & MAJOR versions

- Bash 5.1.16 and Python 3.11.7 (`bash --version`, `python3 --version`). The repo has no package manifest.
- `jq`, already required by `agy-permissions.sh` and `claude-install-drift.sh`.
- Antigravity CLI 1.5.31 (`agy changelog`).
- `bwrap` 0.6.1 (`bwrap --version`), used only to run tests with the disk read-only.

## Conventions to enforce

- **Claude first.** Every shared-guard change gets a Claude-payload test and an Antigravity one. The Antigravity case pipes a real-shaped payload (`toolCall.name`, `.args`, `.id`, `cwd`, `conversationId`) through `agy-hook-adapter.sh`.
- Keep every `CLAUDE_*` setting name.
- Guards fail the way they do today: no opinion when the situation cannot be read, never a new false block.
- `find_parent_worktree`, `find_lane_root`, `resolve_role` and `resolve_root_dir` stay byte-identical in `scope-writes.sh` and `parent-tree-guard.sh`. An existing test checks this.
- No old-and-new copies side by side, no compatibility shims.
- Tests are standalone `tests/<name>.test.sh` files with their own pass/fail counters and `mktemp` fixtures. They pin `HOME` and never touch the real one.
- Affected tests only (`test-scope`). Minimal comments, tests included. One shell command per call.
- No attribution trailers of any kind: no `Co-Authored-By`, no `Claude-Session`, no session URL, in any commit or PR text.
- Stage named paths only, never `git add -A`.
- Never touch `.workflows/worktree-containers`, the live `~/.claude` or the live `~/.gemini`. The only exception is the single file in 1.3, after both approvals.
- If a guard denies a command, report it and stop. Never rephrase it, split it, put it in a script or loop, or hide a name to get past the guard. There is no exception.
- The 13 test files in fact 15 are run only after 1.3, and only in the read-only form from 1.2. Before that, a builder lists them as `skipped:` with the reason.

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
- **If a global rule with a valid trigger does not load:** stop lanes 3 and 5 and return to the planner. The fallback is to ship the rules as an Antigravity plugin, which its docs support but which changes the sync.
- **If Claude fails to load a rule because of the new line:** stop 6.1 and return to the planner. The fallback is to add the line only while installing to Antigravity.
- **Test oracle:** `existing implementation` (observation only, no code).

### 1.2: Correct the shell guard's two false alarms

- **File scope:** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`, `tests/lane-artifact-shell-guard.test.sh`, `tests/lane-artifact-shell-guard-repo-work.test.sh` (new).
- **Specs:** S17, S19
- **Pattern to follow:** the guard's own `read_only` function: a short list of exact shapes that are allowed, and everything else refused.
- **Change 1, moving the source file.** Allow a command that is exactly `git mv <from> <to>` or `git -C <folder> mv <from> <to>`, and nothing else on the line, when all of these hold:
  - no options to `mv`, no redirects, no second command, and no `$`, backtick, `~` or `..` anywhere in the command;
  - both paths, after following links to the real location, are inside the same git checkout, and neither is under `~/.claude` or `~/.gemini`;
  - neither path has a `.artifacts` or `confirmations` folder in it;
  - `<from>` is a tracked, ordinary file, not a link;
  - both end in `hooks/confirm-record.sh`, and `<to>` does not exist yet.

  This shape skips only the recorder-name refusal. Every later check still runs, and both paths also go through the existing check that stops a lane agent writing in the run's parent worktree.
- **Change 2, running the repo's tests.** Plain `bash tests/<file>` stays refused when the file names a run file. A run can edit its own test files, so trusting the folder would let a test forge an approval. Instead, recognise one exact command that makes the disk read-only:

  ```
  bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run --setenv TMPDIR /tmp --unshare-all --die-with-parent --new-session bash <checkout>/tests/<file>.test.sh
  ```

  - The options must match word for word. The test path must be absolute, with no `$`, backtick, `~` or `..`. After following links, it must be a real `*.test.sh` directly in a checkout's `tests/` folder. Nothing else may be on the line.
  - The test can write only to its own private `/tmp`. A real approval, run file, binding or installed hook cannot be changed by it, whatever its text says.
  - Every other `bwrap` command is now looked into like a plain `bash` command. Today the guard does not look inside `bwrap` at all, so this part is stricter than before.
- **No existing refusal is edited or removed.** The diff only adds these two checks.
- **Acceptance, can be shown before 1.3** (in the new test file):
  - Each case below gives the same answer with a Claude payload and with an Antigravity payload sent through the adapter.
  - The exact move is allowed, for the main session and for a builder in its own lane.
  - Refused moves: from or to `~/.claude/hooks/`, onto an existing file, an untracked file, a link, a different file name, `-f`, a second command after it, a path reached through a linked folder that leaves the checkout, a path with `$`, `~` or `..`, and a copy instead of a move.
  - The exact read-only command on `tests/scope-writes.test.sh` is allowed. Refused: the same file with plain `bash`, with one option changed to a writable mount, with one option missing, with a command added after it, with a relative path or one holding `$`, `~` or `..`, with a link in `tests/` that points elsewhere, and the same form on a script outside `tests/`.
  - `bash -n` on both scripts cannot be used, since the guard refuses that too. The new test file running the guard shows that it parses.
- **Acceptance, only after 1.3** (in the guard's main test file): every existing case passes unchanged, and the new cases that name real run files are refused: a forged approval, a lane contract, an exit report, a binding and the progress log, each through `bwrap` with a writable mount and through a command added to either allowed shape. Two more refusals live here because their text names run files: a move with a `.artifacts` or approvals folder in either path, and a builder making the move in the run's parent worktree. F17d and F17e get real-folder twins that expect a refusal for plain `bash`.
- **What cannot be checked first.** The guard's main test file is one of the 13, so the live guard refuses to run it. It is **not** run in this subphase, and the read-only command is not used before 1.3 either, even though today's guard would not notice it. The new test file is not a way around this. It holds only the cases that never mention a run file. It contains no `.artifacts` text, and does not build such a path from pieces either. The rest wait for 1.3 in the main file. Until then the evidence for "nothing got weaker" is the new test file, plus a cold reviewer confirming that the diff only adds.
- **Test oracle:** `new contract tests`. The existing suite runs in 1.3.

### 1.3: Install that one guard early, with approval

- **File scope:** none in the repo. One file outside it: `~/.claude/hooks/lane-artifact-shell-guard.sh`.
- **Specs:** S17, S19
- **Who:** the orchestrator, not a builder. It needs two answers from the user: D1 at the plan gate, then a second question here, once the real change exists.
- **Steps:**
  1. Merge lane 6. A fresh reviewer reads the diff and confirms it only adds the two checks.
  2. Confirm the installed file is identical to the guard at the merge-base of this branch and `origin/main`. If not, stop and ask.
  3. Save a copy, keeping its executable mode, as `<run-dir>/backup/lane-artifact-shell-guard.sh`.
  4. **Ask the second question** through the question wizard. Show the reviewed diff, and the SHA-256 of the installed file and of the new one. Tag it `[confirm action=guard-early-install repo=<repo> branch=<branch> pr=9 run-dir=<run-dir>]`, with the choices `Approve` and `Do not install`. The existing recorder hook saves the answer. `confirm-check.sh --action guard-early-install ... --consume` must pass before anything is copied. Neither script needs a change, because both accept any action name.
  5. Check that both files still have the hashes that were shown. If not, stop and ask again.
  6. Copy the new file to `~/.claude/hooks/lane-artifact-shell-guard.sh.new`, keeping its executable mode, then rename it over the old one. That way no session reads half a file.
  7. **Two live controls, straight away.** The guard must refuse both:
     - `echo x > <missing temp folder>/.artifacts/confirmations/probe.json`. The folder does not exist, so nothing is written even if the guard is broken.
     - plain `bash tests/scope-writes.test.sh`.
  8. Run the guard's main test file in the read-only form.
- **Why the controls come first:** if the new guard crashes, it allows everything instead of blocking everything. The controls find that before anything else runs.
- **Acceptance:**
  - The recorded answer is `Approve`, and its question shows the hash that was installed.
  - The installed file matches the branch and is executable. No other installed file changed, and no `.new` file is left.
  - The guard refuses both live controls.
  - The main test file passes in full, old cases and new.
- **Roll back** automatically, without asking, if either control is not refused or any test fails. Also roll back if PR #9 is abandoned. Put the saved file back by the same copy and rename, then confirm it matches the merge-base copy and is executable. Then stop and report. Nothing else was installed, so nothing else needs undoing.
- **On every path,** including a stop, a failed copy or a roll back, remove the `.new` file.
- **Until the merge:** Claude's start-up check will say this one file differs. That is expected. A full sync from `main` before the merge would put the old guard back. The normal sync after the merge installs the same version again.
- **If the branch changes this guard again after 1.3,** neither answer covers the new version. Ask again.
- **If either answer is no:** mark 1.3 as dropped and let the waiting lanes start, with the limits in D1, option B. 5.2 then moves four hooks and leaves `confirm-record.sh` where it is, and S9 goes back to the user.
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
  - Also cover the neighbouring holes in fact 2, and make the "finishing a merge" exception look in the command's real folder. That closes the `docs/known-issues.md` entry about a squash commit after `cd`.
- **Acceptance:**
  - Each form in the table is denied for a force push and for a push to the base, `main` and `dev`.
  - The same forms are allowed for `push origin feature/x:feature/x` and `push -u origin HEAD` on a feature branch.
  - `git -C <feature worktree> push` is allowed when the session sits on `main`, and `git -C <main checkout> push` is denied when the session sits on a feature branch.
  - Text that only mentions a push, such as `git log --grep push`, is allowed.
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

- **File scope:** `agent-specific/antigravity/hooks/agy-hook-adapter.sh`, `agent-specific/antigravity/hooks/agy-agent-register.sh`, `tests/agy-port.test.sh`, `tests/agy-hook-adapter.test.sh`.
- **Specs:** S5
- **Change:**
  - `agy-agent-register.sh` also writes `${XDG_CACHE_HOME:-~/.cache}/agy-hooks/agents/<conversation-id>.json` with the role and run folder. Reject an id that is not safe as a file name.
  - The adapter looks the worker up there first, so the role no longer depends on the folder. It falls back to today's lookup.
  - When nothing is registered and the path is inside `<name>-l<n>`, use the run folder of the sibling `<name>`.
  - For shell commands, use the command's own `Cwd` before the session's `cwd`. Resolve a relative `Cwd` against the session's.
- **Acceptance:**
  - From a lane folder, a registered builder's shell write to the parent's product file is denied by `lane-artifact-shell-guard.sh`. This is the audit's failing case.
  - The same worker's lane file write, contract write and notes write are allowed.
  - A registered coder's lane write carries its role to `smart-test.sh`.
  - An unregistered conversation still carries no role.
  - A shell command with `Cwd` on a `main` checkout is judged there, even when the session sits elsewhere.
  - Each case passes for the payload `cwd` values seen in 1.1, and for lane, parent and main checkout regardless.
- **Test oracle:** `new contract tests`, using payloads captured in 1.1.

### 4.2: Permission prompt sees every push

- **File scope:** `agent-specific/antigravity/hooks/agy-permissions.sh`, `tests/agy-port.test.sh`.
- **Specs:** S14
- **Pattern to follow:** the quote-aware splitting in `lane-artifact-shell-guard.sh` (Python `shlex`).
- **Change:** split the command into its separate commands with quotes respected, including newlines and the inside of `$(...)` and backticks. Strip git global options. Judge each part by the existing lists. The strictest answer wins: deny, then ask, then allow. A command that cannot be split asks.
- **Acceptance:**
  - Every form in `tests/lib/git-push-forms.tsv` asks for a feature push and denies a force push.
  - `cd X && git push` and `git -C X push` ask. `git -C X config a b` is denied, as `git config` is today.
  - Still allowed without a prompt: `git status | head -3`, `git log --oneline`, `git commit -m "a; b && c"`.
  - Every existing case passes.
- **Expected side effect:** `cd X && <unlisted command>` now asks. Today the leading `cd` lets anything through.
- **Test oracle:** `new contract tests`.

### 4.3: Review steps run in a fresh session

- **File scope:** `agent-specific/antigravity/rules/antigravity-runtime.md`, `agent-specific/antigravity/hooks/agy-fork-guard.sh` (new), `agent-specific/antigravity/hooks/agy-hook-adapter.sh`, `agent-specific/antigravity/hooks.json`, `tests/agy-port.test.sh`.
- **Specs:** S1, S4
- **Change:**
  - The runtime rule gets `trigger: always_on`, `domain: antigravity`, and a section for skills marked `context: fork`. It says: do not read the skill in your own session; launch a subagent with `Workspace: "inherit"` whose prompt gives the skill's path, the arguments and the report path; wait for it; read only its result.
  - It lists the nine skills: `review-plan`, `review-code`, `review-pr`, `review-race`, `explore`, `push-pr`, `comment-pr`, `cleanup-merged`, `init-workspace`.
  - A small guard backs the rule up, because a rule alone can be ignored and that is the original problem. The adapter remembers an unregistered conversation that launched a subagent, which is what an orchestrator does. `agy-fork-guard.sh` denies that conversation reading a `SKILL.md` whose header says `context: fork`, and the message says how to launch it instead. A conversation it does not recognise is allowed.
- **Acceptance:**
  - After launching a worker, the orchestrator reading `review-code/SKILL.md` is denied with launch instructions.
  - A fresh conversation reading the same file is allowed. A normal skill is allowed for both.
  - The rule's list of nine matches the skills that really carry `context: fork`, checked by a test.
- **Test oracle:** `new contract tests`. Live proof is in 7.2 and 7.3.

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
  - Move the five files with no behaviour change. The old paths are gone, with no links left behind. Use one `git mv` per file. `confirm-record.sh` goes last, in the exact shape 1.2 allows, once the new folder exists. Edit files that name it with the Edit tool; the guard refuses `sed -i` there.
  - `claude-install-drift.sh` also watches `agent-specific/claude/hooks/` and `agent-specific/claude/rules/`, in both directions.
  - Remove `claude-install-drift.sh` from Antigravity's `hooks.json`. `agy-session-check.sh` already covers that install.
  - `tests/lib/flat-hooks.sh` builds a temp folder laid out like a real install for one tool. Tests run the hooks from there, because `lane-bind-on-launch.sh` looks for `lane-bind.sh` beside itself.
- **Acceptance:**
  - A range sync over this commit, into a Claude home that already has the five files, leaves all five in place, identical to source and executable.
  - The same sync into an Antigravity home removes all five, and `--check` is clean for both.
  - The installed Claude `hooks/` file list is the same before and after the move.
  - `agent-specific/claude/settings.json` has no diff, and every script it names exists in the flat Claude layout.
  - Every command in Antigravity's `hooks.json` names a script that exists in the flat Antigravity layout.
  - No live file names an old path for the five hooks. The search must first be shown to hit on `main`.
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

- **File scope:** every `agent-agnostic/rules/*.md` (header only), `agent-specific/antigravity/rules/clean-code.md`, `agent-specific/antigravity/rules/strict-types.md`, the `SKILL.md` of `ts-async-errors`, `python-data-structs`, `go-table-tests` and `godot-safe-signals` under `agent-specific/antigravity/skills/`, `tests/agent-headers.test.sh` (new).
- **Specs:** S1, S2, S6, S17
- **Change:**
  - Add `trigger: always_on` to the header of all 17 shared rules, in the source. The three rules with no header get `name`, `description`, `domain` and `trigger`. This starts only after 1.1 shows Claude ignores the extra line. It also waits for 4.3, which gives the runtime rule its trigger, so the new test can check every rule from the start. Put quotes around any `description` that contains a colon followed by a space; `spec-format.md` has one today. Both installs stay identical to the source, so `--check` keeps working.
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
  1. Run every test file that names a file changed in this run, one command each. The 13 from fact 15 use the read-only form from 1.2. If one of them needs to write outside `/tmp`, fix the test, not the form.
  2. In a temp clone with its branch named `main` and throwaway homes, rehearse three landings over `5b783ea..HEAD`, for both tools:
     - the repo copy, in range mode: `--check` must be clean;
     - the old copy from `5b783ea`, in range mode: record exactly what it removes, then repeat the same command, then `--check`, which must be clean;
     - the old copy from `5b783ea`, in full mode, followed by the same repeat and check.
  3. Compare the rehearsed Claude install with one made from `5b783ea`. List every difference and match each to a subphase.
- **Acceptance:** all affected tests pass. The repo-copy landing is clean the first time. The recovery is clean for both old-copy cases, or the Post-landing text is corrected to what did work. No unexplained Claude difference.
- **Test oracle:** `existing suite`.

### 7.2: Short live Antigravity checks

- **File scope:** none in the repo. Evidence goes to the run's notes folder.
- **Specs:** S3, S4, S5, S6
- **Who:** no user needed if 1.1's login still works. Uses the throwaway home, reinstalled from the final branch. Headless runs use a session-only `--settings` allow list for named commands.
- **Acceptance, each with the log line or transcript that shows it:**
  - No "Invalid rule trigger" and no skill parse failure. Both lines appear in a control run on the old files.
  - The session answers a question that only a global rule answers, and one that only the runtime rule answers.
  - A registered worker in a lane is denied a shell write to the parent, and can write its own lane.
  - A requested `review-plan` runs in a conversation id that is not the orchestrator's.
  - No rule was cut down to a file pointer for space. If one was, name it.
- **Test oracle:** `existing implementation` (live observation).

### 7.3: One full live Antigravity build, with the user present

- **File scope:** none in this repo. Uses the throwaway home and the private repo `icarus612/dae-agy-scratch` from D3.
- **Specs:** S4, S5, S8
- **Who:** the user must be there to answer the plan gate and the two push approvals. Headless `agy -p` cannot answer questions.
- **Steps:** run `/dae feature` on a very small two-lane change: plan, plan gate, draft PR, build, merge back, code review, docs, PR review, and `push-pr` finalize. Do not merge it. When no more live checks are needed, delete the temporary home, since it holds a sign-in.
- **Acceptance:**
  - A table lists each stage as worked, worked with help, or failed, with evidence.
  - Both approvals come from real answers found by `confirm-check.sh`.
  - Each review report was written by a fresh conversation.
  - No guard wrongly blocked a legitimate step, and no write landed outside its lane.
- **If a stage fails:** fix it in the owning lane and rerun from that stage. If it cannot be fixed here, the user decides whether it blocks the merge.
- **Test oracle:** `existing implementation` (live observation).

## Phase 8: Record

### 8.1: Docs pages, known issues and changelog

- **File scope:** `docs/antigravity-port.md`, `docs/antigravity-known-items.md`, `docs/architecture.md`, `docs/conventions.md`, `docs/pipeline.md`, `docs/known-issues.md`, `docs/statusline.md`, `docs/changelog`.
- **Specs:** S10, S18
- **Change:**
  - Correct the false claims that the port makes no change to Claude Code. The hooks moved, and the status line changed (`docs/statusline.md` describes two rows; check it against `statusline.py` before repeating it).
  - Remove the finished follow-ups from the known-items page, parts A, B, C and E. Keep part D.
  - Describe the translation files, the fresh-session rule, the worker lookup, the marker release and the new sync behaviour.
  - Document the read-only test command and the one allowed move from 1.2. Say what the read-only form does not cover: a test has no network, but it could still talk to a program through a socket file under the home folder. Nothing there can write an approval.
  - Add known issues for C7, C9, the shared files still naming `~/.claude` folders, the shell guard not looking inside a `for` loop or a script run by its path, and whatever 7.3 left open.
  - Record 7.3's result table.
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
| 6 | 1.2 | `lane-artifact-shell-guard.sh` and its two test files |

Lane 6, lane 1, 1.1 and 5.1 start together. None of them needs a blocked test. Lane 2 and the rest of lane 3 wait for 1.3. 4.2 also waits for 2.1, whose table it reads. Lane 5 starts once 4.3 is merged. These files pass between lanes, always behind an `after:` edge: lane 4 takes `lane-artifact-shell-guard.test.sh` after 1.3, and takes over `hooks.json`, the runtime rule and `agy-port.test.sh` once 4.3 is merged, and lane 5 takes the runtime rule and `push-pr-confirmation.test.sh` once 5.3 is merged. Phases 7 and 8 run alone.

## Risks, open questions, decision points

### Decisions for the user

**D1. May we update one safety guard on your machine before the merge?** The guard that stops forged approvals also blocks two harmless things this plan needs: moving one hook file inside the repo, and running 13 of the repo's own test files.
- **The file:** `~/.claude/hooks/lane-artifact-shell-guard.sh`, and nothing else.
- **When:** early in the build, after the fix is written and a fresh reviewer has read it. We then show you the exact change and ask once more before copying it. From then on it applies to every Claude session on this machine.
- **The catch:** the guard blocks its own main test file too. So before the install we can show that the two fixes work, but the full test of everything it must still block runs right after the install.
- **Undo:** the old file is saved first and put back at once if any check fails, or if the PR is dropped.
- **A (recommended):** yes.
- **B:** no. That one hook stays in the shared folder, so item 7 is four-fifths done, and the 13 test files do not run before the merge. Items 2, 3, 7, 11 and 12 would then merge without some of their main tests. I would not recommend merging that way.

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
- **The old sync script already installed cannot be repaired by this PR.** The sync after this merge uses the repo copy, as your rule already says. If the old copy is run by mistake, Claude loses five hooks until the recovery below is run. `push-pr` refuses during that time instead of skipping approval.
- **Plain `bash tests/<file>` is not opened up.** A run can edit its own tests, so that would allow a forged approval. The read-only form has no such gap.

### Risks

- **Changing a live guard (1.3).** Between the copy and the end of its test run, the new guard is live but not fully tested. The change only adds two exact allowed shapes, no other lane needs it yet, and the old file goes back on any failure.
- **Wording and Claude (6.2).** Tests can check words, not how a model reads them. It has its own commits, and a Claude run is the second post-landing check.
- **Rule space is tight.** About 15,000 to 17,000 of 20,000 tokens, and a project's own `AGENTS.md` may share that space. 7.2 checks for rules cut down to pointers.
- **A tighter guard can block real work.** Every denied form in 2.1 has an allowed twin in the tests.
- **The live build may find new faults.** 7.3 says how they are handled.

### Assumptions not yet verified

- Global rules load once their trigger is valid. 1.1 tests this first.
- A temporary `HOME` can sign in to `agy`.
- Claude ignores a `trigger:` line in a rule. 1.1 tests it before 6.1 starts.
- The 13 blocked test files pass when the disk is read-only. Only an unblocked one was tried (fact 16). 1.3 and 7.1 show the rest.
- `manage_subagents` is the right way to stop an Antigravity worker. The current runtime rule says so; 7.3 exercises it.

## Skill mapping

| Work | Who |
|---|---|
| 1.1 to 7.2, except 1.3 | `builder` lanes, with `coder` and `contract-tester` |
| 1.3 | the orchestrator, after both approvals |
| 7.3 | the orchestrator with the user, in an Antigravity session |
| Plan, code and PR gates | `review-plan`, `review-code`, `review-pr` |
| 8.1 | `documenter`, using `document-local` |
| Pushes to PR #9 | `push-pr`. The PR is already open, so `open-draft` only reports it. |

## Post-landing checks

These need the merged install. Run them from the main checkout after `git pull`.

- **Sync (no user needed).** Run `agent-agnostic/hooks/sync-install.sh <old>..<new>`, the repo copy and not the one in `~/.claude/hooks`. Then run it with `--check`. Both tools must report clean, and the five Claude hooks must be in `~/.claude/hooks`. If the old copy was run by mistake, run the repo copy once with no range, then `--check`. A failure is a new ask.
- **Claude still works (user present).** In a fresh Claude Code session, run `/dae map` on a small question while on `main`. The notes must save with the Write tool and the marker must be gone afterwards. Then, on the next real `/dae` build, confirm that the push approval is recorded, the builder is bound to its lane, and a prose question is caught. A failure is a new ask, and 6.2 can be reverted alone.
- **Push guard (no user needed).** In a throwaway repo with no remote, `git -C <dir> push --force` must be denied by the installed Claude hook. A failure is a new ask.
- **Antigravity on the real install (user present).** Start a normal `agy` session. The log must show no "Invalid rule trigger" and no skill parse failure, and the start-up check must report no drift. A failure becomes a known issue.
- **Clean up (user).** Delete `icarus612/dae-agy-scratch` on GitHub: the repo's Settings, then "Delete this repository".
