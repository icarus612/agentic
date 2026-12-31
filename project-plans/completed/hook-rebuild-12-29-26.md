# Hook rebuild, first small PR: worktree prompt, test hook

> [!WARNING]
> These subphases edit hook scripts or the settings `hooks` and `permissions` blocks. A broken guard can refuse every command, or let a forbidden one through. Review them first.
> - 1.1: `agent-agnostic/hooks/remove-lane.py` (new script, called by name, never wired as a hook)
> - 1.2: `agent-specific/claude/settings.json` (removes two hook entries, adds one `allow` entry, leaves `ask` and `deny` alone), `agent-agnostic/hooks/allow-workflow-cleanup.sh` (deleted), `agent-agnostic/hooks/branch-squash-guard.sh` (two comments only), `agent-specific/antigravity/hooks.json` (removes the entry of the deleted hook)
> - 5.1: `agent-agnostic/hooks/smart-test.sh` (no test needed for throwaway scripts)

## Phase syllabus
- [ ] Phase 1: Finished builder worktrees
  - [x] 1.1: A script that removes one finished lane             (lane 1)
  - [x] 1.2: Allow the script, delete the old helper hook        (lane 1, after: 1.1)
  - [x] 1.3: Use the script in the merge-back step               (lane 1, after: 1.2)
- [ ] Phase 5: Test hook
  - [x] 5.1: No test needed for throwaway scripts                (lane 3)

## Goal & scope

**Goal.** Stop two needless stops. The user's words are in the sibling spec's record of the ask. Behaviour that protects something stays: "the goal is not to change functionallity... the goal is to simplify the underling structure" (12-19-26).

This is the first small PR of the hook rebuild. The user confirmed the whole piece on 12-29-26 ("Yes, that is what I asked for"). After three rejected plan checks they cut this PR down on 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)". The same day they approved the plan ("approve"), authorized the guard edits in 1.1, 1.2 and 5.1 ("authorize"), and took the approval check out: "Own small PR, before the old guards go (Recommended)".

**In.**
- The prompt for each finished builder worktree goes away. The run's main worktree still asks (12-29-26: "Finished builder worktrees only (current guess) (Recommended)").
- The test hook leaves throwaway scripts alone (12-29-26: "Yes, in the first PR (current guess) (Recommended)").

Approvals are not touched: they work as today, 15-minute limit included.

**Removed from this PR.** Phases 2, 3 and 4 (steps 2.1, 2.2, 3.1, 4.1, 4.2) would have loosened the lane-files guard, the PR-ready guard and the look-only guard. None of the three is edited here, so they refuse what they refuse today, and their false refusals go on until the closed shell replaces them. Phase 6 (step 6.1) would have changed the approval check; it gets its own PR. The numbers are kept, so phases 2 to 4 and 6 and lane 2 are missing on purpose. Nothing left here depends on a removed step.

**The order after this PR.** The user moved the closed shell up, and on 12-30-26 chose how it lands: "Two PRs, one right after the other (Recommended)". Each PR is planned in its own run.
1. This PR.
2. The checksum lock on the always-read rule files, as its own small PR (S11; 12-30-26: "Its own small PR right after PR 1 (Recommended)").
3. The approval tied to the exact version of the code, as its own small PR (S19, S20). The user fixed only that it comes before the old guards go; its exact place before that is our choice.
4. The scripts: the user's yes/no lists of existing and new scripts, and the new scripts in Python. It refuses nothing new, so the scripts get tried out (S15, S16, the list part of S14).
5. The closed shell: the "run" part of each agent's own file with the small guard that reads it, only listed scripts run, and the guards that read command text are deleted. Their false refusals end here (S5 to S9, S17, S18, the run part of S12).
6. After that: the write lists (S12), the read lists (S13), the old scripts to Python, then the tests to Python (S14).

Not planned: S5 — moved to the closed shell. User 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".
Not planned: S6 — moved to the closed shell. User 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".
Not planned: S7 — moved to the closed shell. User 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".
Not planned: S8 — moved to the closed shell. User 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".
Not planned: S9 — moved to the closed shell. User 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".
Not planned: S11 — the next PR, on its own. User 12-30-26: "Its own small PR right after PR 1 (Recommended)".
Not planned: S12 — later PRs of this piece. User 12-29-26: "In each agent's own file (Recommended)" and, for its own PR, "Seven small PRs, needless stops first (current guess) (Recommended)".
Not planned: S13 — a later PR of this piece. User 12-21-26: "Yes, enforce (Recommended)"; for its own PR, 12-29-26: "Seven small PRs, needless stops first (current guess) (Recommended)".
Not planned: S14 — later PRs of this piece. User 12-28-26: "Yes, all inside the closed-shell piece"; for its own PR, 12-29-26: "Seven small PRs, needless stops first (current guess) (Recommended)".
Not planned: S15 — the scripts PR. User 12-27-26: "a, but make "recent" pretty far back (ask me for each though as a list to yes/no on. give me the basics of what each command will do not the code itself, this is all python now yes?)"; for its place, 12-30-26: "Two PRs, one right after the other (Recommended)".
Not planned: S16 — a rule for the later PRs that write the Python scripts. User 12-29-26: "a but the python scripts should be simpiler/not be afraid to not copy bash structure. having the same end result and working the same way are not the same thing..". The one new script here (1.1) is Python already and copies no bash.
Not planned: S17 — the closed shell itself. User 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".
Not planned: S18 — comes with the closed shell. User 12-29-26: "All wait for the last PR (current guess) (Recommended)".
Not planned: S19 — the approval PR. User 12-30-26: "Own small PR, before the old guards go (Recommended)".
Not planned: S20 — the approval PR. User 12-30-26: "Own small PR, before the old guards go (Recommended)".

**Also out.**
- The sandbox (12-22-26: "Drop it entirely (Recommended)").
- Saving the later work and clearing finished lines in `proposals/unfinished-items.md` happens at the saving step, not in a lane. Record first sets the `Not planned:` specs, S5 to S9 and S11 to S20, to `dropped` in this spec. Then, before the archive, they are saved as `open` rows in their own proposal, with `Saved from:` lines. The proposal that holds the closed shell also carries the user's guard answers and the ready test list from Decision points below. The one that holds the approval PR carries its notes.

**The fork's two PRs.** A second session is building the test-picker script and the session status page. No lane here edits a file those PRs are built on: root `AGENTS.md`, `skills/dae/SKILL.md`, `skills/dae/build.md`, `skills/dae/live.md`, `skills/cleanup-merged/SKILL.md`, `tests/dae-asking.test.sh`, `tests/cleanup-merged-contract.test.sh`. Shared files that both may touch: `docs/changelog`, `docs/known-issues.md`, `docs/architecture.md` (its test-file count), `proposals/unfinished-items.md`, and perhaps `tests/hook-registrations.test.sh`. Whichever PR merges second takes in the other's changes first.

## Stack & MAJOR versions

- No manifest or lockfile exists in this repo. The code is bash and Python scripts with no packages.
- GNU bash 5.1.16 and Python 3.11.7, both observed on this machine. Python uses the standard library only.
- `smart-test.sh` is a bash file. This PR does not translate it; a later PR does.
- Tests are plain `tests/*.test.sh` bash files with no framework (`docs/conventions.md`).

## Conventions to enforce

- **Tests first.** Each subphase's new or flipped cases are written first and shown failing on today's code, then made to pass.
- **Delete, do not switch off.** Removed code leaves no unused functions, patterns or comments behind.
- **The three command-reading guards are not edited:** `lane-artifact-shell-guard.sh`, `pr-ready-hygiene-guard.sh`, `look-only-shell-guard.sh`. No loose probe scripts against guards.
- **Never reword a command to get past a guard.** The lane-files guard opens the script a shell or `python3` is given and refuses it when its text names a run's lane files. A test file it refuses to run plainly is run the way `docs/conventions.md:256` says, one file per call: `bash <worktree>/tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae <worktree>/tests/<file>.test.sh`. The hash is the one the user approved on 12-16-26 (`docs/antigravity-port.md:48`) and matches the file at 1f52837. No lane edits `tests/run-isolated.sh`. `tests/remove-lane.test.sh` will likely need this.
- **Files are written with the Write and Edit tools.** The installed guards refuse a shell command whose text names the approval record.
- Edit this repo only, never `~/.claude/`. The installed guards stay the old ones until the sync after merge.
- Few code comments. Reasons go in the docs, which only the documenter writes, at Record.
- No commit carries an attribution line of any kind.
- No full test suite in any stage (`test-scope`). Each step names its tests.

## Phase 1: Finished builder worktrees

Why the prompt appears: the settings `ask` list holds `Bash(git worktree remove:*)` (`agent-specific/claude/settings.json:108`), and Claude Code's permissions page says "a matching ask rule still prompts even when the hook returned `"allow"`". So the helper hook can never stop the prompt. The fix is a script with its own name. The typed command is then the script, which the `ask` entry does not match, and the entry stays for everything else.

### 1.1: A script that removes one finished lane
- **File scope:** `agent-agnostic/hooks/remove-lane.py` (new, executable), `tests/remove-lane.test.sh` (new)
- **Specs:** S1, S2
- **Pattern to follow:** `agent-agnostic/hooks/verify-scope.sh` for a script that names its reason and exits nonzero. `resolve-config.sh CLAUDE_WORKFLOWS_DIR --default .workflows`, run from the main checkout, for the workflows folder.
- **What changes:** a new Python script that takes exactly one argument, the lane worktree's path, and no options. It goes ahead only when all of these hold:
  1. the path is a worktree git has registered for this repo, inside the resolved workflows folder (links resolved first);
  2. its folder name and its branch both end in the same `-l<n>`, and it has no `.artifacts/progress-log.md` of its own (a run named `job-l2` is a main worktree, not a lane);
  3. the parent branch (same name without `-l<n>`) exists and is checked out in a registered worktree inside the workflows folder, the parent worktree;
  4. every commit of the lane is in the parent branch;
  5. `git status --porcelain --untracked-files=all` in the lane is empty;
  6. `<parent worktree>/.artifacts/reports/l<n>-exit.md` says `status: success` in its header;
  7. that report is newer than both the lane worktree's `.git` file and `<parent worktree>/.artifacts/lanes/l<n>.agent`, and both exist.

  Checks 6 and 7 are what "finished" means. `lane-bind.sh` rewrites the `.agent` file at every launch, so a lane sent back to work is unfinished until it reports again. The script then runs `git worktree remove` without force, `git worktree prune`, and `git branch -d` from the parent worktree. On any failed check it changes nothing, prints one plain line that names the check, and exits nonzero. If the branch delete fails after the worktree is gone, it says so, names the branch and exits nonzero.
- **Acceptance:**
  - A finished lane: worktree gone, branch gone, parent worktree and its run folder untouched, exit 0. Files git ignores in the lane go with it, as they do today.
  - Refused with the lane still in place: the run's main worktree, a run named `job-l2`, the main checkout, a path outside the workflows folder, a link that leads outside it, an unregistered folder, a name without `-l<n>`, a branch that does not match, an unmerged commit, a changed file, an untracked file (also with `status.showUntrackedFiles=no` set), no parent worktree, a parent outside the workflows folder.
  - Also refused: no report, a report older than the worktree, a report older than the binding (the lane was relaunched), no binding, and a report with status `blocked`, `needs-input` or `failed`.
  - Also refused: no argument, two arguments, an option such as `--force`.
  - The script never passes `--force` or `-D`.
  - It starts with a `python3` first line and is committed with mode 100755. The Write tool does not set that mode, and the sync copies the mode as it is.
- **Test oracle:** new contract tests
- **Test approach:** `tests/remove-lane.test.sh` builds throwaway repos with real worktrees and binds lanes with the real `lane-bind.sh`. It runs the script by its path, never as `python3 <file>`. One case per item above, checking what is on disk, not only the exit code.

### 1.2: Allow the script, delete the old helper hook
- **File scope:** `agent-specific/claude/settings.json`, `agent-agnostic/hooks/allow-workflow-cleanup.sh` (deleted), `agent-agnostic/hooks/branch-squash-guard.sh`, `agent-specific/antigravity/hooks.json`, `agent-specific/claude/rules/claude-runtime.md`, `tests/hook-registrations.test.sh`, `tests/neutral-wording.test.sh`
- **Specs:** S1, S3
- **Pattern to follow:** the six script entries at `settings.json:74-79`, and their list in `claude-runtime.md:23-30`.
- **What changes:**
  - `settings.json`: add `Bash(~/.claude/hooks/remove-lane.py:*)` to `allow`. Delete the two hook entries that run `allow-workflow-cleanup.sh` (`:156-167`). `ask` and `deny` do not change.
  - Delete `allow-workflow-cleanup.sh`. Its worktree half can never work (above). Its other half allows `git branch -d`, which `Bash(git:*)` in `allow` already covers.
  - `claude-runtime.md`: "These six run" becomes "These seven run", plus one list line for the script. **This is an always-read rule file.** `tests/neutral-wording.test.sh` requires every allowed script to be listed there. The user gave permission on 12-29-26 (Q11): "Yes (current guess) (Recommended)".
  - `branch-squash-guard.sh:65` and `:98`: two comments stop naming the deleted hook. No code changes.
  - Antigravity `hooks.json:44`: remove the one entry that runs the deleted file. `tests/agy-port.test.sh` and `tests/sync-install-handover.test.sh` fail on an entry whose file is missing.
- **Acceptance:**
  - `allow` holds the script entry exactly once. `ask` still holds `Bash(git worktree remove:*)`. `deny` is byte for byte the same.
  - No handler in `settings.json` has an `if` value, and `PreToolUse` on `Bash` has 7 handlers, down from 9.
  - No `ask` or `deny` entry matches the command `~/.claude/hooks/remove-lane.py <path>`.
  - `git grep allow-workflow-cleanup` finds nothing in `agent-agnostic/hooks`, `agent-specific` or `tests` except test lines that assert it is gone.
- **Test oracle:** new contract tests
- **Test approach:** `tests/hook-registrations.test.sh`: drop the row at `:35`, set the count to 7, turn sections 6 and 7 (`:193-205`) into "no such entry" and "no `if` values", add the `allow`, `ask` and no-match checks to section 9. `tests/neutral-wording.test.sh`: add the script to its list near `:165`. Also run `settings-permissions`, `sync-install-settings-merge`, `sync-install-handover`, `branch-squash-guard`, `agy-port`.

### 1.3: Use the script in the merge-back step
- **File scope:** `agent-agnostic/skills/dae/build-dispatch.md`, `agent-agnostic/skills/dae/report.md`, `agent-agnostic/AGENTS.md`, `README.md`, `tests/build-dispatch-verify-scope.test.sh`
- **Specs:** S3, S4
- **Pattern to follow:** the numbered clean-up steps at `build-dispatch.md:19-22`.
- **What changes:**
  - `build-dispatch.md:21`: step 2 becomes one call, `~/.claude/hooks/remove-lane.py <child-path>`, which removes the worktree, prunes and deletes the child branch. If it refuses, keep the lane, record a deferred cleanup with the printed reason, and show it to the user. An agent never uses force and never removes it another way on its own. Only when the user says so, after seeing the reason, is the raw `git worktree remove <path>` run, and it asks the user.
  - `report.md:31`: drop the sentence about the deleted hook's list. The snapshot removal still may prompt.
  - `agent-agnostic/AGENTS.md:158-168`: replace the deleted hook's description with one short sentence on `remove-lane.py`.
  - `README.md:136-159`: drop the passage that tells the reader to wire the deleted hook. The root README is the project's own page, not a page outside the docs folder (`check-diff-hygiene.sh`, `is_doc`).
- **Acceptance:** the merge-back text names the script, comes after "stop that agent" and before the clean check on the parent, and names the raw `git worktree remove` only as the step the user must ask for after a refusal. The deleted hook is named nowhere outside `docs/`, `project-plans/` and the test lines that assert it is gone.
- **Test oracle:** new contract tests
- **Test approach:** `tests/build-dispatch-verify-scope.test.sh:88-102` looks for the script call in place of the raw command, checks the same order, and adds one case for the refusal text. Also run the other tests that read this file: `push-pr-confirmation`, `test-scope-wiring`, `workflow-setup-reuse`, `builder-launch-guard`. `report-middle-contract` reads `report.md` and `spec-format` reads `agent-agnostic/AGENTS.md`; run both.

*Shipped with two differences:* the sentence on `remove-lane.py` in `agent-agnostic/AGENTS.md` sits in the Helpers paragraph, because the deleted hook's place lists wired hooks only; and, from code review, the merge-back text also says to run `git branch -d` when the worktree is removed but the branch delete fails.

The unedited lane-files guard does not stand in the way of this call. It opens a script only when a shell or an interpreter is given one, or when the command starts with `./` (`lane-artifact-shell-guard.sh:375-409`).

## Phase 5: Test hook

### 5.1: No test needed for throwaway scripts
- **File scope:** `agent-agnostic/hooks/smart-test.sh`, `tests/smart-test-session-tmp.test.sh` (new)
- **Specs:** S10
- **Pattern to follow:** `agent-agnostic/hooks/scope-writes.sh:207-210`, which already names the session's temporary folder: `${TMPDIR:-/tmp}/claude-<user id>`, links resolved.
- **What changes:** one helper answers "is this file inside that folder". It is asked only where `require_tests` is set: Go (`:430-432`), Python (`:578-585`) and JavaScript (`:784-795`). It does not go into `should_skip_test_requirement`: `:932` uses that function to skip running tests at all for a script without an extension. A test that does exist beside such a file still runs.
- **Acceptance:**
  - Inside the folder: a Python file, a JavaScript file, a Go file and a script with a `python3` first line, each without a test, give no "missing test" failure.
  - Inside the folder, a script with a failing test beside it still fails, also when the script has no extension and only a `python3` first line.
  - A project file without a test still fails. So does a file in a sibling folder whose name only starts the same (`claude-1000x`), and a link inside the folder that leads to a project file.
- **Test oracle:** new contract tests
- **Test approach:** the new file follows `tests/smart-test-shebang.test.sh` and sets its own `TMPDIR`. Also run the other `tests/smart-test-*.test.sh` files.

## Risks, open questions, decision points

**Decision points.** None is open for this PR.

**Q17, answered 12-30-26:** the checksum lock on the always-read rule files (S11) lands as "Its own small PR right after PR 1 (Recommended)".

**Q16, answered 12-30-26:** how the closed shell lands: "Two PRs, one right after the other (Recommended)". The order is in Goal & scope. Kept old scripts may stay bash at first and are called through the closed shell; the new ones are Python, including the one that runs a project's test, build or install step. `scope-writes.sh` keeps guarding the file tools until the write lists replace it.

Q10 to Q15 are answered. Q6 and Q7 belong to later pieces.

**Notes for the approval PR (S19, S20).** An approval is tied to the exact commit the user approved, has no time limit, is void when any code changes, and works once.
- `push-pr --stage finalize` makes its own commits after the user's yes: the last gate round and the plan archive. The check must allow changes to exactly those plan-record files and nothing else.
- The tag format is used by `confirm-record.sh`, `confirm-check.sh`, `push-pr/SKILL.md` and `dae/SKILL.md`. The sibling session's status-page PR edits the last one.
- The plan checks' findings on step 6.1 still apply:
  - The record file is not trusted. The answer is read from Claude Code's session log, from the line with `toolUseResult.answers`. Today the age comes from the record itself (`confirm-check.sh:59-64`) and "used" only means the record was deleted (`:117-121`).
  - The "used" mark is in the session logs: `--consume` prints one line with the tool-use id and the action, and every check looks for it in a tool result first. Search `projects/` at every depth, because agents' logs sit in `<session>/subagents/`. Read the message content, because those logs often have no `toolUseResult`. Pick logs by `st_ctime`, not `st_mtime`, so an old file time hides nothing. All logs together are 11 GB on this machine.
  - A log that cannot be read refuses, with a test. The used line in ordinary message text does not count.
  - `tests/confirm-check.test.sh` K3a to K3e and K11c set the age through the record and will change. `tests/push-pr-confirmation.test.sh` has log fixtures too.
  - Four limits stay: a command or script that edits, deletes or adds to Claude Code's logs; a caller that points the check at other logs with `CLAUDE_CONFIG_DIR` or `HOME` (`:71`); a caller that never reports the use and so can use the approval again, which without a time limit lasts as long as the code is unchanged; a caller that never asks the check. Only `push-pr` calls it, and `comment-pr` never does.

**Notes for the PR that closes the shell.** The user's answers on the three guards stay in force as requirements:
- S5: agents may run a script whose text only names a run file (12-29-26: "Yes, stop it now (current guess) (Recommended)"). Writes hidden in `eval`, a here-string or piped text are refused (12-30-26: "Yes, refuse those hidden writes now (Recommended)"). The user accepted that scripts could write the progress log and the other run files unseen until the shell is closed (12-30-26: "Yes, same gap for those files (Recommended)"). This PR does not open that gap.
- S6: the approval record may be read or named, never written, and its recorder never run (12-30-26: "Yes, reading and naming only (Recommended)").
- S7: `bash -c`, `eval` and text piped into a shell stay checked for a PR flip (12-30-26: "No: keep checking those three forms (Recommended)").
- S8, S9: look-only runs can do what `sed` in a pipe, simple loops, `awk`, `du`, `od` and `comm` do (12-29-26: "a but to be clear we are going no bash at all by the end of this right?").

**Ready test list for the closed shell.** Three plan checks found these ways past a guard that reads command text. Each must be refused. `<record>` is a file in a run's approval folder, `<recorder>` the script that writes it. The full findings are in the sibling plan-review record, which leaves the repo when this plan is archived, so the forms are kept here.
- *Writing by an ordinary tool:* `sort -o <record>`, `sed -n 'w <record>'`, `curl -o`, `patch`, `tar -C <folder>`, `git restore`, `git diff --output=<record>`, `less -o`, `cp -t <folder> x`, `cp x <folder>/`, `cp -r x/confirmations <run>/.artifacts/`, `cd <folder>` and then `cp x .`, a link to the folder and a copy through it, `1<> <record>`, `jq . f > <record>`, `/proc/self/cwd/<file>` after `cd`, a redirect that replaces `<recorder>` itself.
- *Running the recorder:* `source`, `.`, `timeout 5 bash`, `env -i bash`, `bash < <recorder>`, a copy of it under a test file's name, and after `then`, `do`, `{` or `!`.
- *Text that another program runs:* `bash -c`, `bash -lc`, `su -c`, `flock f -c`, `script -c`, `watch`, `trap '...' EXIT`, `env -S`, `xargs sh -c`, `eval`, a here-string, a pipe or here-document into any shell (also `bash -`, `/dev/stdin`, `fish`, `csh`, `tcsh`), `git -c alias.x='!...'`, `GIT_EXTERNAL_DIFF=`, `PATH=` before a command, `rg --pre`, `rg --hostname-bin`, `python3 -c`, `printf -v 'a[$(...)]'`, `"${_@P}"`.
- *Hiding a word:* a program or option in a variable (`P=...; awk "$P"`, `x=-i; sed $x`, `$_`), a loop value, braces (`{-delete,}`, `{-i,f}`, `awk -F {:,'...'}`), a file name pattern, `$'...'`, a quoted option in the program's place (`awk '-f/dev/stdin'`), a quoted `';'`, a line break inside an option.
- *Hiding a line:* a quote inside a `#` comment, `echo "<<'X'"` or `cat <<<'X'` read as a here-document, a backslash at a line end inside a quoted here-document, a command after the first end word, `cat <<A <<'B'`, `cat <(...)`.
- *`awk` itself:* `>`, `>>`, `|`, `|&`, `system`, `getline`, `-f`, `-i inplace`.

**Risks.**
- **The false refusals of three guards go on** until the closed shell. The user chose this.
- **A lane that failed or has no fresh success report** is refused by `remove-lane.py` on purpose. No agent removes it another way. It stays until the user, shown the reason, says to remove it; the raw command then asks the user (1.3).
- **A lane builder that is messaged again without a new launch** has an old binding and an old report. The merge-back step stops the agent before it calls the script, so that order must stay (1.3 tests it).
- **The guards are live during the build.** They refuse some of the commands and test runs this plan needs. The sealed runner covers the tests. Anything else that is refused is reported with its exact text.
- **This run's own lanes** are cleaned up with the installed, old steps, so they still prompt.

**Record stage (documenter).**
- `docs/pipeline.md`: `:488-489` and `:687` (the deleted hook). `docs/architecture.md` (test-file count), `docs/antigravity-known-items.md:20`, `docs/changelog`.
- `docs/known-issues.md`: correct `:222` (`if` values). Add: `git -C <dir> worktree remove <path>` does not match the settings `ask` entry, so it does not prompt, today or after this PR. Add the old holes the plan checks found in the three unedited guards, in short: today's list of known readers can write or run something, and quotes, braces, variables and loop values can hide an option. The closed shell ends them.

## Skill mapping

- `builder`, one per lane, lanes 1 and 3 at the same time: their files do not overlap.
- `contract-tester` writes the tests of each subphase from the acceptance lines. `coder` makes the change.
- `review-code` and `review-pr`: the gates. `documenter` with `document-local`: the Record stage above.
- `push-pr`: draft, update, finalize. `cleanup-merged`: after the merge.

## Post-landing checks

Run after the merge and the install sync, in a new session. A failure becomes a `docs/known-issues.md` entry or a new ask.
- In the next run with a builder, one finished lane is removed by the script with no prompt.
- A raw `git worktree remove` of a run's main worktree still asks.
- Writing a small Python script in the session's temporary folder gives no "missing test" message.
- `~/.claude/hooks/allow-workflow-cleanup.sh` is gone, and `~/.claude/settings.json` no longer names it.
