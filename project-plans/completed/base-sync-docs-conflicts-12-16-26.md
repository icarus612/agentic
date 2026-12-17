# Let a base-sync lane resolve a docs conflict

**Type:** `bugfix` · **Planner module:** `plan-bugfix` · **Spec:** `base-sync-docs-conflicts-12-16-26.spec.md` (sibling; holds the ask of record and S1-S10).

**Supersedes:** nothing.

> [!WARNING]
> **Guard-hook edits. They loosen two safety guards and need the user's yes at the plan gate (S10).**
>
> - **1.2** edits `agent-agnostic/hooks/dae-run-detect.sh` (sourced by three guards), `agent-agnostic/hooks/scope-writes.sh` and the page `agent-agnostic/hooks/README.md`.
> - **1.3** edits `agent-agnostic/hooks/parent-tree-guard.sh`.
>
> Not edited: `agent-agnostic/hooks/lane-artifact-shell-guard.sh` and `tests/run-isolated.sh` (the approved hash stays valid), `verify-scope.sh`, the Antigravity adapter, and both tools' hook registrations.

## Phase syllabus

- [ ] Phase 1: Guards
  - [x] 1.1: Failing contract tests with a real conflicting merge
  - [x] 1.2: `scope-writes.sh` allows a conflicted docs file during a base merge (after: 1.1)
  - [x] 1.3: `parent-tree-guard.sh` agrees in every step of that merge (after: 1.2)
- [ ] Phase 2: Instructions
  - [x] 2.1: Base-sync wording in `dae/SKILL.md` and `build-dispatch.md`
- [ ] Phase 3: Verify
  - [x] 3.1: Affected-only verification (after: 1.3, 2.1)
- [ ] Phase 4: Record
  - [x] 4.1: Docs pages and changelog (after: 3.1)

One lane. 1.1 to 1.3 depend on each other, and 2.1 is too small to be worth a second lane.

## Goal & scope

**Root cause.** The dae instructions send a base-sync builder into a lane to resolve every conflict (`agent-agnostic/skills/dae/SKILL.md:137`, `build-dispatch.md:32`). The guards deny every lane write under the docs root and have no exception for a merge (`scope-writes.sh:187-197`, `parent-tree-guard.sh:160-163`). So a conflict in `docs/changelog` has no permitted writer.

**A second half of the bug.** `parent-tree-guard.sh` checks `git status`. During a conflicting merge, git also stages every file the base brings in. The guard blames the lane for all of them, under docs and under plans. Fixing only `scope-writes.sh` would leave the lane blocked.

**In scope:** the two guards, their shared helper, contract tests, the base-sync instructions, docs.

**Out of scope:**

- Conflicts under the plans root stay blocked (S9). See D3.
- The `workflow-setup.sh` message. See D4.
- The existing hole where one shell command both writes and commits a docs file. See "What a builder could still fake".
- Lines in `docs/` that a merge makes stale without a conflict: not opened for the lane. 2.1 says who fixes them.

### Verified facts

Checked at `86a8812`, with the real guards run in throwaway repositories holding a real conflicting merge.

**Today, step by step, in a lane:**

| Step | `scope-writes.sh` on the conflict file | `parent-tree-guard.sh` flags |
|---|---|---|
| Conflict | denied | the conflict files, plus every incoming docs and plans file |
| After the edit | denied | the same list |
| After `git add` / `git rm` | denied | the same list |
| After the merge commit | denied | nothing |

**What git records (git 2.34.1, the installed version):**

- `git ls-files -u` lists a path while it is in conflict. After `git add` or `git rm` the path moves to `git ls-files --resolve-undo`. `git checkout -m -- <file>` reopens it.
- The resolve-undo list survives the merge commit, so it means nothing without a running merge. Starting the next merge clears it.
- `MERGE_HEAD` exists until the merge commit.
- `AUTO_MERGE` names the tree git itself produced for the merge, conflict markers included. The default `ort` strategy writes it for a conflicted merge and for a clean `--no-commit` merge. `recursive` and `resolve` did not write it in a clean `--no-commit` merge. It also goes at the merge commit. A file equal to `AUTO_MERGE` in both the index and the working tree was brought by the merge and changed by nobody.
- `git diff AUTO_MERGE` does not list untracked files, so a `??` path needs its own rule.
- `git merge-tree --write-tree` needs git 2.38, so it is not usable here.

**Other guards and checks:**

- `lane-artifact-shell-guard.sh` and `branch-squash-guard.sh` both allow a builder's `git add`, `git rm`, `git checkout -m`, `git merge` and `git commit` for this merge. A control (a builder writing into the parent) was denied. No change needed.
- `verify-scope.sh` compares the exit report with everything the lane adds to the parent. After a base merge that includes every incoming file. A report naming only the conflict files fails with `UNREPORTED:` for the rest. The script is right; the instructions never say it, so 2.1 does. The race variant uses `base-race-check.sh lane-merge` instead and claims only the changelog.
- `documenter`, `planner`, `committee` and unknown agents resolve to the builder rule at a lane root (`scope-writes.sh:80-96`). The write exception in `scope-writes.sh` must therefore check `agent_type`, not the resolved role.
- A coder is the only writer of implementation a builder has (`agent-agnostic/agents/builder.md`, Invariants).
- The Antigravity adapter passes `agent_type` through and runs the same two scripts (`agent-specific/antigravity/hooks.json:92,144,163,198`). A prototype gave the right answers through it for both guards.
- `project-plans/proposals/.gitattributes` already gives `unfinished-items.md` a union merge, so that file does not conflict in this repo.
- The prototype of the design below gave the expected result in every step in the table, for a content conflict and a modify/delete conflict. Two later changes were not prototyped: the conflict-file pass in `parent-tree-guard.sh` for every role, and the fallback that reads settings from the main checkout. 1.1 tests both.
- Baseline on this branch: `scope-writes` 311 passed, `parent-tree-guard` 109 passed (both through the sealed runner), `agy-hook-adapter` 40, `test-scope-wiring` 96, `build-dispatch-verify-scope` 9, `neutral-wording` 69. No failures.

### Design

The three questions below go in `dae-run-detect.sh`, once, because both guards already source it.

1. **Is a base merge running here?** Yes when all of these hold:
   - The lane's `MERGE_HEAD` file has exactly one line.
   - `git rev-parse --verify` finds `refs/remotes/origin/<base>`.
   - `git merge-base --is-ancestor <MERGE_HEAD commit> refs/remotes/origin/<base>` exits 0. This is "contained in", not "equal to": main may have moved on since the merge began, as in the stuck PR.

   `<base>` is the `- Base:` line in the header of the parent run's progress log, read only above its first `## ` heading. The header matters because a run may have been started with an explicit `--base`. If it is missing, use `resolve-config.sh CLAUDE_BASE_BRANCH --base-branch-default --root <main checkout>`. The main checkout is the parent folder of `git rev-parse --path-format=absolute --git-common-dir`. Never pass the lane root: a builder can edit the settings file there.
2. **Is this path a conflict file of that merge?** Yes when the path is in `git ls-files -u` or `git ls-files --resolve-undo`.
3. **Is this path untouched since the merge?** Yes when it is not untracked, and index and working tree both equal `AUTO_MERGE`.

Rules, at a lane root only:

- `scope-writes.sh`: a path under the docs root is allowed when 1 and 2 hold and `agent_type` is `builder` or `coder` (D1). It closes at the merge commit, not at `git add` (D2).
- `parent-tree-guard.sh`: a path the role rule rejects passes when 1 and 3 hold, under docs or plans. A path under the docs root also passes when 1 and 2 hold. Both look only at the state of the file, never at the role. This guard judges whoever runs the next shell command, so a role check here would blame a tester or documenter for the builder's finished work.
- The three helpers fail closed. If a git call fails, a ref is missing or the base name cannot be found, the answer is no and today's denial stands. A missing `AUTO_MERGE` makes the answer to 3 no. Do not copy the pattern of `resolve_root_dir`, which falls back to a default on error.

**What the file-only check loosens.** While the base merge runs, a shell command from any role at that lane root can change that one conflict file, and `parent-tree-guard.sh` will not catch it. `scope-writes.sh` still refuses the Edit and Write tools to every role except `builder` and `coder`.

### What a builder could still fake

- Merging a branch it made: refused, because that commit is not in `origin/<base>`.
- `git update-index` conflict entries with no merge running: refused.
- **Not closed: any docs file can be opened by forging git's state.** No real conflict is needed. A clean `git merge --no-commit origin/<base>` gives a genuine `MERGE_HEAD` whenever lane and base have diverged. `git update-index --index-info` can then add a conflict entry for any docs file, and both guards accept it (observed with the prototype).
- The same state can be written directly. No guard refuses `git update-index` or `git update-ref`, and `scope-writes.sh` has no opinion on paths outside a run worktree, so the Write tool can reach the lane's git folder (`MERGE_HEAD`, `AUTO_MERGE`).

It gives no new power. Today one shell command that writes and commits a docs file already passes both guards, because the tree is clean when the second guard looks (observed). What catches both is later: `verify-scope.sh` reports the file as `UNREPORTED:` unless the exit report names it (observed), and the review gates read the whole diff. `check-diff-hygiene.sh` checks comments and attribution only, so it does not help here.

## Stack & MAJOR versions

| Component | Version | Verified from |
|---|---|---|
| Bash hooks and contract tests | `set -uo pipefail` style, no framework | `agent-agnostic/hooks/scope-writes.sh:24`, `tests/scope-writes.test.sh:18` |
| git | 2.34.1 | `git --version` |

The repo has no manifest or lockfile.

## Conventions to enforce

- Shared helpers are defined once in `dae-run-detect.sh`. The four helpers copied between the two guards stay byte-identical (`tests/parent-tree-guard.test.sh`, case 19), so do not edit those four.
- Paths go to git as literal pathspecs, and lists are read NUL-separated where a name could be odd. Pattern: `base-race-check.sh`.
- Comments: one or two lines, only for what the code cannot say (`minimal-code-comments`).
- Nothing under `agent-agnostic/` names this repo's layout in skill or rule text.
- Test repositories use `git init -b main` in a temp folder, with identity passed by `-c`. No `git config`.
- No attribution trailers of any kind. No private project or session names.
- A guard denial stops the step and is reported. Never reword a command around it.

## Phase 1: Guards

### 1.1: Failing contract tests with a real conflicting merge

- **File scope:** `tests/base-sync-docs-conflict.test.sh` (new)
- **Specs:** S1, S2, S3, S4, S5, S6, S7, S9
- **Pattern:** fixtures and the adapter calls in `tests/scope-writes.test.sh` (`new_run`, `chk`, `case_marker` M6); `new_lane_root_pair` in `tests/parent-tree-guard.test.sh`.
- **Reproduction:** main checkout, parent on `feature/run`, lane on `feature/run-l1`. Branch and main both change line 1 of `docs/changelog`. Set `refs/remotes/origin/main` to the new main with `git update-ref`. Run `git merge origin/main` in the lane. Send a `builder` Edit payload for `docs/changelog` to `scope-writes.sh`. Observed: exit 2. Expected: exit 0.
- **The merge also holds:** a docs file main deleted and the branch changed; a docs file both sides changed that merges cleanly; a docs file only main changed; a new docs file from main; a new plans file from main; a docs file nobody touched.
- **Cases that must fail today:**
  - Edit of the conflict file allowed for `builder` and for `coder`, before and after `git add`.
  - `parent-tree-guard.sh` clean at conflict, after the edit, and after `git add` plus `git rm`.
  - The first two again through the Antigravity adapter, with a registered `builder`.
  - A run whose header names a base other than `main`, merging that base.
  - A clean `git merge --no-commit origin/main` with the default strategy: git does write `AUTO_MERGE`, so untouched incoming docs and plans files are not flagged.
  - `origin/main` has moved past `MERGE_HEAD` since the merge began. This is the case of the stuck PR.
  - After the builder settled the file, a Bash call by `contract-tester` and one by `documenter` at the lane root are not flagged.
- **Cases that must pass today and after (refusals):**
  - No merge running. Merge already committed. File merged cleanly. File not touched. New file. Only another file in conflict.
  - A merge of a branch the lane made. Conflict entries made with `git update-index` and no merge running.
  - A second base merge in the same lane: the file settled in the first merge is closed again.
  - Edit of the conflict file by the other roles at the lane root: `documenter`, `planner`, `committee`, `contract-tester`, none.
  - No `- Base:` header, and a settings file in the lane names another base: merging that other base opens nothing.
  - A `MERGE_HEAD` with two lines. A missing `origin/<base>` ref.
  - A clean `git merge -s recursive --no-commit origin/main`: git writes no `AUTO_MERGE`, so the incoming docs and plans files stay flagged, as today.
  - The same docs path in the parent worktree, for `builder`.
  - A plans file in conflict, for both guards.
  - `parent-tree-guard.sh` flags a cleanly merged docs file that was then changed (unstaged and staged), and a new docs file (untracked and staged).
- **Acceptance:** the first group is red against `86a8812` and the second is green, with output recorded. A control shows the fixture really is in conflict before any case runs.
- **Test oracle:** `new contract tests`
- **Run with:** `tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae tests/base-sync-docs-conflict.test.sh`

### 1.2: `scope-writes.sh` allows a conflicted docs file during a base merge

- **File scope:** `agent-agnostic/hooks/dae-run-detect.sh`, `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/README.md`
- **Specs:** S1, S2, S5, S6, S7, S9, S10
- **Do:** add the three helpers from "Design" to `dae-run-detect.sh`. Use the first two in the `builder)` branch of `scope-writes.sh`, before the denial, together with a check that `agent_type` is `builder` or `coder`. All three fail closed, as "Design" says. Extend the denial text by one sentence naming the exception. List the helpers in the `dae-run-detect.sh` section of the hooks README.
- **Pattern:** the existing `dae_*` functions in `dae-run-detect.sh`.
- **Acceptance:** every `scope-writes.sh` case of 1.1 is green. `tests/scope-writes.test.sh` still passes in full. The user's yes to the guard edits is in the progress log before this starts.
- **Test oracle:** `existing suite` plus the 1.1 tests

### 1.3: `parent-tree-guard.sh` agrees in every step of that merge

- **File scope:** `agent-agnostic/hooks/parent-tree-guard.sh`
- **Specs:** S3, S4, S5, S6, S7, S9, S10
- **Do:** in `scan_root`, for a lane only, apply the two pass rules from "Design" before a path counts as an offender. Neither rule reads the role. Ask question 1 once per scan, not once per path. The ledger and the parent-worktree rules do not change.
- **Pattern:** the `is_lane` handling already in `scan_root` and `role_allows`.
- **Acceptance:** every 1.1 case is green. `tests/parent-tree-guard.test.sh` still passes in full, case 19 included.
- **Test oracle:** `existing suite` plus the 1.1 tests

## Phase 2: Instructions

### 2.1: Base-sync wording in `dae/SKILL.md` and `build-dispatch.md`

- **File scope:** `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/skills/dae/build-dispatch.md`, `tests/test-scope-wiring.test.sh`
- **Specs:** S8
- **Do:** rename the section "Base-sync lane — race variant" to "Base-sync lane", keep the race text under it, and fix the two in-file references to the old name. The section owns these rules; the Base sync bullet in `SKILL.md` points to it in one sentence.
  - Run a plain `git merge origin/<base>` in the lane. Change a docs file only if git lists it as in conflict, and finish before the merge commit, because the guards close again there.
  - The normal variant's exit report lists every file the lane adds to the parent, incoming files too, and says which were conflict resolutions. The race variant is unchanged.
  - A docs line or count the merge made wrong, in a file not in conflict (example: a number of test files), stays blocked for the lane. The lane names it in its exit report.
  - After merge-back and before the integration gates, the orchestrator sends the `documenter` to the parent worktree with that list, then commits it as a record commit.
  - On the race path that commit would invalidate the passed review. If the lane reports such a line there, take the full path instead.
- **Pattern:** the existing wording checks for `$DISPATCH` in `tests/test-scope-wiring.test.sh`.
- **Acceptance:** new wording checks for each rule are red before the edit and green after. No reference to the old section name remains in `agent-agnostic/`, checked with a control search that does hit.
- **Test oracle:** `new contract tests`

## Phase 3: Verify

### 3.1: Affected-only verification

- **File scope:** none (runs only)
- **Specs:** S1, S2, S3, S4, S5, S6, S7, S8, S9
- **Do:** the orchestrator runs these, and nothing else from `tests/`:
  - Through `tests/run-isolated.sh` with the approved hash, one file per command: `base-sync-docs-conflict`, `scope-writes`, `parent-tree-guard`, `workflow-diff-check`, `workflow-diff-check-go-modules`, `agy-port`, `l6-role-escalation-e2e`, `lane-binding-e2e`, `mark-syllabus-guard-e2e`, `push-pr-confirmation`, `resolve-scratch-marker`.
  - Plainly: `hook-registrations`, `agy-hook-adapter`, `test-scope-wiring`, `build-dispatch-verify-scope`, `dae-spec-wiring`, `review-gates-spec`, `neutral-wording`, `push-pr-gate-refusal`.
  - Not run, because nothing they test changes: `builder-launch-guard`, `lane-artifact-shell-guard`, `lane-bind-on-launch`. They too run only through the sealed runner.
  - `shellcheck` on the three changed hooks and the new test, compared with the result at `86a8812`.
- **Acceptance:** all pass, with a `ran:` line for each. `sha256sum` still gives the values from `86a8812`:
  - `tests/run-isolated.sh`: `f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae`
  - `agent-agnostic/hooks/lane-artifact-shell-guard.sh`: `53d9c812c41433d4e90917560aadafb838afdadbd77996275cd808e7714893db`
- **Test oracle:** `existing suite`

## Phase 4: Record

### 4.1: Docs pages and changelog

- **File scope:** `docs/changelog`, `docs/pipeline.md`, `docs/known-issues.md`, `docs/README.md`, `docs/architecture.md`, `docs/antigravity-port.md`, `docs/conventions.md`
- **Specs:** S1, S4, S5, S8
- **Do (documenter, in the parent worktree):** describe the exception and its limits in `pipeline.md`. Add an entry to `known-issues.md` that states the forging hole at its real size: a clean `git merge --no-commit` of the real base plus a forged conflict entry opens any docs file, the Write tool can reach the lane's git folder, and `verify-scope.sh` and the review gates are what catch it. Say there too that a shell write to the conflict file by another role is not caught during the merge. Update the test-file count (82 today, in `docs/README.md` and `docs/architecture.md`) from a real count. Update the sealed-runner count in `antigravity-port.md` and `architecture.md`. Touch `conventions.md` only if it is wrong after the change.
- **Acceptance:** each claim matches the shipped code, and both counts match the tree.
- **Test oracle:** `existing suite`

## Risks, open questions, decision points

**Decisions, settled by the user at the plan gate on 12-16-26**

- **D1. Who may settle the conflict?** Settled: (a).
  - (a) The builder and the coder it starts (chosen). A builder hands writing to its coder, so a builder-only rule would often block the one doing the work.
  - (b) The builder only. This is the literal wording the user was shown.
- **D2. When does permission end?** Settled: (a).
  - (a) At the merge commit (chosen). The file can still be corrected after `git add`.
  - (b) At `git add`. Stricter and closer to "while in conflict". A late correction first needs `git checkout -m -- <file>`, which throws away the resolution. Under (b) the resolve-undo list is used only by `parent-tree-guard.sh`.
- **D3. Should the same rule cover conflicts in the plans folder?** Settled: (a), docs only.
  - (a) No, leave them blocked (chosen). The one shared file there, `unfinished-items.md`, already merges itself in this repo.
  - (b) Yes. A project whose plans folder lacks that merge line can get stuck the same way.
- **D4. Should `workflow-setup.sh` name the repo it looked in?** Nobody asked for it. Its "start-point branch does not exist" message does not say which repo, and that misled a builder once. Settled: (a).
  - (a) Leave it out of this run (chosen).
  - (b) Add it: one line at `workflow-setup.sh:124` and one test.

**Risks**

- **Older or differently configured git.** `AUTO_MERGE` comes from git's `ort` merge, the default since 2.34. With another merge strategy the incoming files stay flagged, as today. It fails closed.
- **Incoming plans files pass `parent-tree-guard.sh`.** This is needed, since most base merges bring archived plans. It covers only files nobody changed; editing them stays blocked.
- **The fix works only once installed.** Live guards run from the install, so the stuck PR waits for the merge and the install sync.

## Skill mapping

| Work | Executed by |
|---|---|
| 1.1 to 1.3, 2.1 | one `builder` lane, with its `contract-tester` and `coder` |
| 3.1 | the orchestrator, integration pass |
| 4.1 | `documenter` via `document-local` |
| Gates | `review-plan`, `review-code`, `review-pr` |

## Post-landing checks

- After the merge, sync the install, then compare the installed `dae-run-detect.sh`, `scope-writes.sh` and `parent-tree-guard.sh` with the source. A difference means the sync is run again.
- In the waiting base-sync lane, have its builder settle the `docs/changelog` conflict with the installed guards. Expect no denial and no flagged file. A failure becomes a known-issues entry and a new ask.
- In the same lane, have the builder try to edit a docs file that is not in conflict. Expect a denial. If it is allowed, reinstall the previous guards and open a new ask.
