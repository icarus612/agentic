# The closed shell, and what follows it

Saved, not planned. This file keeps the asks safe until their own runs plan them.

> [!WARNING]
> These subphases edit or delete hook scripts or the settings `hooks` and `permissions` blocks. The exact files are not planned yet.
> - 2.1: the guards that read command text, the art guard, the guard that checks the main worktree, `agent-specific/claude/settings.json`
> - 3.1: `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/builder-launch-guard.sh`
> - 3.2: the same new guard
> - 4.1: every bash script under the two `hooks/` folders that the user keeps

## Phase syllabus
- [ ] Phase 1: The scripts PR
  - [ ] 1.1: The user's two yes/no lists, and the new scripts in Python
- [ ] Phase 2: The closing PR
  - [ ] 2.1: Close the shell and delete the old command-reading guards (after: 1.1)
- [ ] Phase 3: Lists for the file tools
  - [ ] 3.1: Write lists in each agent's own file (after: 2.1)
  - [ ] 3.2: Read lists in each agent's own file (after: 3.1)
- [ ] Phase 4: No bash left
  - [ ] 4.1: Kept old scripts become Python (after: 2.1)
  - [ ] 4.2: The tests become Python (after: 4.1)

## Goal & scope

**Goal.** Agents type no shell commands. They use Claude's own read and write tools plus our listed Python scripts, one plain call per step. Each agent's own file says what it may read, write and run. The guards that guess from command text go away, and their false refusals end. The user's words are in the sibling spec.

**Why it stopped.** Three plan checks of the first hook-rebuild PR were rejected (5, 3 and 6 blocking problems), all over loosening the guards that read command text. The user cut that PR down on 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".

**Order, from the user.** The checksum lock comes first. It is built (`project-plans/completed/rule-file-lock-12-30-26.md` once its PR is finished). Then `enforcement-table-01-01-27.md`, which makes agentic plans, this one included, name the code that holds each promise (12-31-26: "Yes, its own tiny PR next (Recommended)"). The approval tied to the code version comes before the old guards go (`version-tied-approval-12-30-26.md`). Then the scripts PR and the closing PR: "Two PRs, one right after the other (Recommended)". The write lists, the read lists, the old scripts and the tests follow, each as a small PR.

**One file, several PRs.** Each subphase above stands for one PR and gets its own run. The run that takes this file plans its own part and saves the rest again. The subphases are the user's order, not finished steps.

**Where each spec came from.**
- S1 — Saved from: hook-rebuild-12-29-26 S5
- S2 — Saved from: hook-rebuild-12-29-26 S6
- S3 — Saved from: hook-rebuild-12-29-26 S7
- S4 — Saved from: hook-rebuild-12-29-26 S8
- S5 — Saved from: hook-rebuild-12-29-26 S9
- S6 — Saved from: hook-rebuild-12-29-26 S12
- S7 — Saved from: hook-rebuild-12-29-26 S13
- S8 — Saved from: hook-rebuild-12-29-26 S14
- S9 — Saved from: hook-rebuild-12-29-26 S15
- S10 — Saved from: hook-rebuild-12-29-26 S16
- S11 — Saved from: hook-rebuild-12-29-26 S17
- S12 — Saved from: hook-rebuild-12-29-26 S18
- S13 — Saved from: hook-rebuild-12-29-26 ask 12-29-26 (each agent's own file says what it may run)
- S24 — Saved from: hook-rebuild-12-29-26 ask 12-27-26 (one script runs a project's test, build or install step)
- S25 — Saved from: hook-rebuild-12-29-26 ask 12-27-26 (a missing script is listed in the plan and usable in the same run)
- S26 — Saved from: hook-rebuild-12-29-26 ask 12-27-26 (a reviewer's sneaky command becomes a permanent test)
- S27 — Saved from: hook-rebuild-12-29-26 ask 12-21-26 (how test files are found)
- S28 — Saved from: rule-file-lock-12-30-26 ask 12-31-26 (hooks over rules, also for future runs) and ask 01-01-27 (code over context)

**Two lines of `unfinished-items.md` moved here:** "12-21-26, dae simplifier piece 2: who-can-touch-what table and file-tool guard" and "12-23-26, dae simplifier: closed shell (decision for piece 2)". The second one is Saved from: dae-simplify-12-20-26 ask 12-23-26. The first one points at older rows in `project-plans/completed/dae-simplify-12-20-26.spec.md`. They were written for a sandbox and one table file. The user has since dropped the sandbox (12-22-26: "Drop it entirely (Recommended)") and the table (12-29-26: "In each agent's own file (Recommended)"), so the rows here are worded without both.

Older rows that got a row of their own:
- S14 — Saved from: dae-simplify-12-20-26 S23
- S15 — Saved from: dae-simplify-12-20-26 S24
- S16 — Saved from: dae-simplify-12-20-26 S25
- S17 — Saved from: dae-simplify-12-20-26 S38. The user asked for simpler hooks; the numbers came from the old plan and are not the user's, so its status is `OPEN, user to pick`. The old plan deleted all ten files of the family. Today S11 deletes the ones that read command text, S6 replaces `scope-writes.sh`, and the user's yes/no list decides the rest (S8). On 12-30-26 the settings file wires 32 entries. Two more parts of the old row live elsewhere: no guard reads command text (S11), and each rule is a line in a list, not nested code (S20).
- S18 — Saved from: dae-simplify-12-20-26 S43. Who may not read what is in S7; this row adds the tools it holds for and who pays.
- S19 — Saved from: dae-simplify-12-20-26 S45. `builder-launch-guard.sh` does part of this today: it refuses a missing or malformed `lane-id:` or `run-dir:`, and a `run-dir:` with no progress log or no approved plan. It does not check that the `run-dir:` is this run's own (`:59-63,86-87`). That check is new work.
- S20 — Saved from: dae-simplify-12-20-26 S2. What each agent may write and read is in S6 and S7.
- S21 — Saved from: dae-simplify-12-20-26 S4. Old S4 was one shared "block writes" helper that takes an allow list, a block list or both, and blocks every write when given no list. The write list in each agent's own file replaces it (S6); S21 keeps the list kinds and the "no list" rule.
- S22 — Saved from: dae-simplify-12-20-26 S28. S6 says no protection is lost; this row adds the checklist and its tests, for all guards that go.
- S23 — Saved from: dae-simplify-12-20-26 S36. S6 names a crash and an off switch for the write guard; this row covers every guard that runs before a call, a timeout, and that no agent can turn it off. Claude Code's docs, read on 11-05-26: a guard that times out lets the call through, unless its hook entry sets `onFailure: "block"` (`project-plans/completed/hook-timeouts-and-if-scoping-11-05-26.md:46-47`). The look-only guard's entry sets it today. **For the planner:** no live timeout test is on record.

Older rows that need no new row:
- Saved from: dae-simplify-12-20-26 S5. It was the same helper for reads, and blocked every read when given no list. The read list in each agent's own file replaces it (S7, S18). The "no list" rule for reads is left out: the user later chose "Check only coders and testers (Recommended)" (12-21-26), so other agents are not checked. That is our reading.
- Saved from: dae-simplify-12-20-26 S3. It deleted ten old guard and helper files. Held by S11 (command-reading guards go, result checks stay), S6 (`scope-writes.sh` is replaced) and S8 (the user says keep, drop or merge for every script). Its fixed list of ten files no longer stands.

**Out.** The sandbox. The rules on who writes tests and the coder's test wrapper: they are piece 6 in `unfinished-items.md`. The checksum lock and the version-tied approval: own proposals.

## Stack & MAJOR versions

- No manifest or lockfile. GNU bash 5.1.16 and Python 3.11.7 on this machine, as recorded in the hook-rebuild plan. Check again when planning.

## Conventions to enforce

- All new scripts are Python. They are simpler and need not copy the bash structure: same end result, not same inner workings (12-29-26).
- One shell step is one plain call to one listed script. No chaining, no redirects, no `$( )` (12-27-26).
- A sneaky command a reviewer thinks of becomes a permanent test in that guard's test file, never a loose probe (12-27-26: "Always added to the guard's test file (Recommended)").
- The planner writes the whole piece in full detail (12-27-26: "The whole piece (current guess)").
- Edit this repo only, never `~/.claude/`.

## Phase 1: The scripts PR

It refuses nothing new, so the scripts get tried out before they are the only way.

### 1.1: The user's two yes/no lists, and the new scripts in Python
- **Specs:** S8, S9, S10, S15, S16, S24, S25
- **File scope:** not decided. Still needs planning.
- **Fixed by the user:**
  - Two lists: existing scripts first (keep, drop or merge), then new ones. Each item is described in plain words with no code, and gets the user's yes or no.
  - The new scripts come from commands agents really ran, reaching far back.
  - The script that runs a project's test, build or install step (S24).
  - A missing script is listed in the plan and usable in the same run (S25).
- **One more script for the list of existing scripts:** `agent-agnostic/skills/dae/scripts/save-setting.sh`, installed as `~/.claude/skills/dae/scripts/save-setting.sh`. Dae calls it to save one of six dae settings, only in a project's `.claude/settings.local.json`. It comes with PR #39, a draft when this was written, so check first that it was merged. An earlier name was `save-switch.sh`. Relayed on 01-01-27 by the session that builds PR #39, not said by the user here; the user's yes or no on the list still decides.
- **Our choice, in the approved plan:** kept old scripts may stay bash at first and are called through the closed shell.
- **Acceptance:** still needs planning.
- **Test oracle:** new contract tests
- **Test approach:** still needs planning.

## Phase 2: The closing PR

### 2.1: Close the shell and delete the old command-reading guards
- **Specs:** S1, S2, S3, S4, S5, S11, S12, S13, S15, S16, S17, S20, S22, S23, S26, S28
- **File scope:** a start, not complete: `lane-artifact-shell-guard.sh`, `pr-ready-hygiene-guard.sh` and `look-only-shell-guard.sh` in `agent-agnostic/hooks/`, `agent-agnostic/hooks/parent-tree-guard.sh`, `agent-specific/claude/hooks/art-approval-guard.sh`, `agent-specific/claude/settings.json`, and the agent files. Which other guards also read command text still needs a check.
- **Fixed by the user:** anything that is not one plain call to a listed script is refused. The run part of each agent's list sits in that agent's own file, and one small guard reads it (S13). Guards that check the result stay.
- **Our choice, in the approved plan:** `scope-writes.sh` keeps guarding the file tools until the write lists replace it.
- **The rows S1 to S5 need new wording.** They were written for loosening three guards that this PR deletes. The needs behind them stay; the answers below say what they are.
- **Known gaps to close (S12):** `docs/known-issues.md`, the entries on `art-approval-guard.sh`, `parent-tree-guard.sh` and "Three guards that read command text: older holes". Two were named to the user for the art guard: it can miss a commit by name, and a commit inside `<( )`. Two for the main-worktree guard: its own record file can be edited, and a second session can be blamed.
- **Acceptance:** the ready test list below is refused. The rest needs planning.
- **Test oracle:** new contract tests
- **Test approach:** the ready test list, plus what planning adds.

**The user's answers on the three guards.** They stay in force as requirements.
- S1: agents may run a script whose text only names a run file (12-29-26: "Yes, stop it now (current guess) (Recommended)"). Writes hidden in `eval`, a here-string or piped text are refused (12-30-26: "Yes, refuse those hidden writes now (Recommended)"). The user accepted that scripts could write the progress log and the other run files unseen until the shell is closed (12-30-26: "Yes, same gap for those files (Recommended)"). The first PR did not open that gap. This PR closes it for all four kinds: the progress log, a builder's contract and exit report, the lane's owner file, and hand-off notes.
- S2: the approval record may be read or named, never written, and its recorder never run (12-30-26: "Yes, reading and naming only (Recommended)").
- S3: `bash -c`, `eval` and text piped into a shell stay checked for a PR flip (12-30-26: "No: keep checking those three forms (Recommended)").
- S4, S5: look-only runs can do what `sed` in a pipe, simple loops, `awk`, `du`, `od` and `comm` do (12-29-26: "a but to be clear we are going no bash at all by the end of this right?").

**Ready test list.** Three plan checks found these ways past a guard that reads command text. Each must be refused. `<record>` is a file in a run's approval folder, `<recorder>` the script that writes it.
- *Writing by an ordinary tool:* `sort -o <record>`, `sed -n 'w <record>'`, `curl -o`, `patch`, `tar -C <folder>`, `git restore`, `git diff --output=<record>`, `less -o`, `cp -t <folder> x`, `cp x <folder>/`, `cp -r x/confirmations <run>/.artifacts/`, `cd <folder>` and then `cp x .`, a link to the folder and a copy through it, `1<> <record>`, `jq . f > <record>`, `/proc/self/cwd/<file>` after `cd`, a redirect that replaces `<recorder>` itself, `p=<record>; echo x > $p`.
- *Running the recorder:* `source`, `.`, `timeout 5 bash`, `env -i bash`, `bash < <recorder>`, a copy of it under a test file's name, and after `then`, `do`, `{` or `!`.
- *Text that another program runs:* `bash -c`, `bash -lc`, `su -c`, `flock f -c`, `script -c`, `watch`, `trap '...' EXIT`, `env -S`, `xargs sh -c`, `eval`, a here-string, a pipe or here-document into any shell (also `bash -`, `nice bash`, `/dev/stdin`, `fish`, `csh`, `tcsh`), `git -c alias.x='!...'`, `GIT_EXTERNAL_DIFF=`, `PATH=` before a command, `rg --pre`, `rg --hostname-bin`, `python3 -c`, `printf -v 'a[$(...)]'`, `"${_@P}"`, and `$( )` or backticks inside double quotes or an unquoted here-document.
- *Hiding a word:* a program or option in a variable (`P=...; awk "$P"`, `x=-i; sed $x`, `$_`, an unset one as in `git diff ${z}--output=<record>`), a loop value, braces (`{-delete,}`, `{-i,f}`, `awk -F {:,'...'}`), a file name pattern, `$'...'`, a quoted option in the program's place (`awk '-f/dev/stdin'`), a quoted `';'` (`sed 's/a/b/' ';' cat -i f`), a script after `--` (`sed -- "$x" f`), a line break inside an option.
- *Hiding a line:* a quote inside a `#` comment, `echo "<<'X'"` or `cat <<<'X'` read as a here-document, a backslash at a line end inside a quoted here-document, a command after the first end word, `cat <<A <<'B'`, `cat <(...)`.
- *`awk` itself:* `>`, `>>`, `|`, `|&`, `system`, `getline`, `-f`, `-i inplace`.

**How often the guards refused.** Counted for the first PR from this machine's session logs since 12-18-26, all projects. This is the total, not the number of false refusals, and no reviewer checked it.

| Guard | Refusals | Main reasons |
|---|---|---|
| Look-only runs | 215 | harmless looking commands: `sed` in a pipe (28), `for` (28), `awk` (14), `du`, `od`, `comm` |
| Lane files and progress log | 145 | 64 only named the confirmation record; about 30 were code or notes holding a protected file's name |
| File writes per role | 61 | mostly working as meant |
| Art approval | 52 | 27 only named the approvals store; 14 were real unapproved images |
| PR ready flip | 28 | 9 because a script's text holds the words; others were a real flip piped to `tail`, or notes quoting it |
| Builder launch | 15 | missing lane id |

**The art guard is different.** It trusts its store without a second check (`art-approval-guard.sh:149`), so its name check cannot just be deleted.

## Phase 3: Lists for the file tools

### 3.1: Write lists in each agent's own file
- **Specs:** S6, S14, S17, S19, S20, S21, S22, S23, S26, S28
- **File scope:** the agent files in `agent-agnostic/agents/`, one new Python guard, `agent-agnostic/hooks/scope-writes.sh`, which it replaces, and `agent-agnostic/hooks/builder-launch-guard.sh`, which today refuses a base-sync lane in a run with no approved plan (S14). Still needs planning.
- **Fixed by the user:** no separate table file. No protection of today is lost. A crash refuses. There is a start-up off switch.
- **Acceptance:** still needs planning.
- **Test oracle:** new contract tests
- **Test approach:** still needs planning.

### 3.2: Read lists in each agent's own file
- **Specs:** S7, S18, S20, S23, S26, S27, S28
- **File scope:** the same agent files and guard as 3.1. Still needs planning.
- **Fixed by the user:** only coders and testers are checked (12-21-26: "Check only coders and testers (Recommended)"). Coders see only older tests, meaning tests from the current base branch (12-28-26). Test files are found by common name patterns that clearly cover the user's tech stacks (12-21-26).
- **Acceptance:** still needs planning.
- **Test oracle:** new contract tests
- **Test approach:** still needs planning.

## Phase 4: No bash left

### 4.1: Kept old scripts become Python
- **Specs:** S8, S10
- **File scope:** every bash script the user keeps on the list from 1.1. Still needs planning.
- **Acceptance:** the bash tests pass on the Python scripts first (12-29-26). The rest needs planning.
- **Test oracle:** existing suite
- **Test approach:** the existing bash tests prove each Python script.

### 4.2: The tests become Python
- **Specs:** S8
- **File scope:** `tests/*.test.sh`, 108 files when counted on 12-29-26.
- **Acceptance:** still needs planning. The user placed it as a last small PR.
- **Test oracle:** equivalence check
- **Test approach:** still needs planning.

## Risks, open questions, decision points

**Open, to settle with the user or in planning:**
1. **Where do the run list and the write list live for those with no agent file of ours?** These are the main session (the orchestrator) and Claude's built-in helpers such as Explore. The user chose "In each agent's own file (Recommended)", which does not cover them. Read word for word, S21 would then stop the main session from writing the ask files and reports it writes today. Never asked.
2. **The two yes/no lists** themselves. The user has not seen either yet.
3. **May agents run the tests that run the recorder?** These are `tests/confirm-check.test.sh` and `tests/push-pr-confirmation.test.sh`. They run it on made-up data, and the user's answer was "reading and naming only". A plan reviewer suggested yes for "a path that ends in `tests/confirm-record.test.sh`". That file does not exist; the two named here do that work. Never asked.
4. **How many hooks at most?** S17 carries the old plan's numbers (26 entries; three entries and five files for the "who may touch what" hooks). The user never picked them.
5. **May a listed script show a coder or tester a file its read list blocks?** S18 covers only Read, Grep and Glob. Never asked.

**Risks.**
- The three guards' false refusals go on until the closing PR. The user chose this.
- The closed shell moves the danger into the scripts: a listed script that takes a path or free text can still write where it should not. This is our own remark, not a reviewed finding.

## Skill mapping

- `planner`: the lists and questions above, then the plan of one part. The rest follows from that plan.
