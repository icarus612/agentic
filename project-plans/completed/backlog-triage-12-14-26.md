# backlog-triage — one agentic run for every YES item of the 12-13-26 triage

# WARNING: THIS PLAN EDITS GUARD HOOKS

> [!WARNING]
> **Authorization required at the plan gate (item 8).** The subphases below edit enforcement or guard hooks, the harness hook wiring, or the permission lists. The auto-mode safety check refused exactly this kind of edit in `dae-run-gaps-12-12-26` until the user authorized it in the wizard (`docs/known-issues.md:473-479`). Authorize them here, up front, or strike the subphase.
>
> - **2.2** `agent-agnostic/hooks/branch-squash-guard.sh` (PreToolUse Bash + Write guard)
> - **2.3** `agent-agnostic/hooks/worktree-reminder.sh` (SessionStart message only)
> - **2.4** `agent-agnostic/hooks/sync-install.sh`, `agent-agnostic/hooks/claude-install-drift.sh` (comment and message text only)
> - **3.1, 3.2** `agent-agnostic/hooks/plan-lifecycle.sh` (helper the guards trust for plan moves)
> - **3.1, 3.3** `agent-agnostic/hooks/workflow-setup.sh` (seeds the run markers the guards read)
> - **3.5** `agent-agnostic/skills/review-plan/scripts/validate-plan.sh` (plan gate checker)
> - **4.1, 4.2** `agent-agnostic/hooks/lane-artifact-shell-guard.sh` (PreToolUse Bash guard)
> - **4.3** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh` (PreToolUse Bash guard)
> - **4.4** `agent-agnostic/hooks/smart-test.sh` (PostToolUse Write hook)
> - **4.5** `agent-agnostic/hooks/smart-lint.sh` (PostToolUse Write hook)
> - **5.1** `agent-agnostic/hooks/confirm-record.sh`, `agent-agnostic/hooks/confirm-check.sh` (publish confirmation gate)
> - **5.3** `agent-agnostic/hooks/validate-report.sh`, `agent-agnostic/hooks/verify-scope.sh`, `agent-agnostic/hooks/verify-run-scope.sh` (ownership ledger checks)
> - **7.1, 7.3, 7.4** `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/parent-tree-guard.sh` (PreToolUse Write guard, PostToolUse/Stop guard), plus a new shared helper
> - **7.5** `agent-agnostic/hooks/smart-test.sh`
> - **7.6** `agent-agnostic/hooks/workflow-setup.sh`, `agent-agnostic/hooks/resolve-scratch.sh`
> - **8.1** `agent-agnostic/hooks/workflow-dev-server.sh`, `agent-agnostic/hooks/resolve-config.sh` (the config resolver every guard uses)
> - **8.2** `agent-specific/antigravity/hooks.json` (Antigravity hook wiring)
> - **8.4** new `agent-agnostic/hooks/guard-run.sh` and `agent-agnostic/hooks/guard-audit.sh` (wrap every PreToolUse guard)
> - **6.4** new `agent-agnostic/hooks/plan-gate-warning.sh` (PreToolUse `AskUserQuestion` hook; prints the yellow terminal warning, never blocks; DP-6)
> - **9.1** `agent-specific/claude/settings.json`: hook wiring for every guard and for `plan-gate-warning.sh`, `permissions.allow` additions, and moving the remote-branch-delete patterns from `deny` to `ask` (DP-4)

**Plan gate decision, 12-14-26:** the user AUTHORIZED the guard-hook edits in every subphase listed above (wizard option "Authorize all"). The verbatim answer is in the spec's Ask of record.

## Phase syllabus

- [ ] Phase 1: Retire the parked pixel-art-review run
  - [x] 1.1: Copy the run's recorded ask and proposal out, then remove its worktree and branch
- [ ] Phase 2: Landing policy and branch cleanup
  - [x] 2.1: push-policy targets the resolved base and forbids direct pushes      (lane 1)
  - [x] 2.2: branch-squash-guard denies direct pushes to base, main and dev      (lane 1)
  - [x] 2.3: worktree-reminder names the resolved base      (lane 1)
  - [x] 2.4: Retire push-main and rewrite source-push-sync for the PR flow      (lane 1, after: 2.1, 2.2)
  - [x] 2.5: cleanup-merged hands the remote delete back and lists post-landing checks      (lane 1, after: 2.4, 3.4)
- [ ] Phase 3: Plan and worktree tooling
  - [x] 3.1: Value flags never hang in plan-lifecycle and workflow-setup      (lane 2)
  - [x] 3.2: plan-lifecycle --commit, and supersede removes record siblings      (lane 2, after: 3.1)
  - [x] 3.3: workflow-setup cuts from a fresh origin base and derives the child type      (lane 2, after: 3.1)
  - [x] 3.4: plan-format and planner guidance for post-landing checks and the guard-hook warning      (lane 2)
  - [x] 3.5: validate-plan checks the guard-hook warning      (lane 2, after: 3.4)
- [ ] Phase 4: Shell guard false positives and blind spots
  - [x] 4.1: lane-artifact-shell-guard stops misreading fd duplication and unrelated $VAR targets      (lane 3)
  - [x] 4.2: lane-artifact-shell-guard sees interpreter one-liners, heredoc scripts and executed script files      (lane 3, after: 4.1)
  - [x] 4.3: pr-ready-hygiene-guard matches the flip by token sequence and reads executed scripts      (lane 3)
  - [x] 4.4: smart-test classifies extensionless files by shebang      (lane 3)
  - [x] 4.5: smart-lint runs shellcheck on shell scripts      (lane 3)
- [ ] Phase 5: Confirmations and exit reports
  - [x] 5.1: Recorder accepts real answers; the check rejects model-filled answers      (lane 4)
  - [x] 5.2: push-pr consumes confirmations after success and archives with --commit      (lane 4, after: 5.1, 3.2)
  - [x] 5.3: Exit reports may claim no files      (lane 4)
- [ ] Phase 6: Agents and dae orchestration text
  - [x] 6.1: Builder, coder and contract-tester shell discipline, red-run proof and disjoint packets      (lane 5)
  - [x] 6.2: Remove --worktree none from the dae skill files      (lane 5)
  - [x] 6.3: dae promote steps use plan-lifecycle --commit      (lane 5, after: 6.2, 3.2)
  - [x] 6.4: Plan gate shows the guard-hook warning and asks for authorization      (lane 5, after: 6.3, 3.4)
  - [x] 6.5: Merge-back stops the lane's builder before removing its worktree      (lane 5, after: 6.4)
- [ ] Phase 7: Agent identity replaces the dae-role file
  - [x] 7.1: Remove the none-mode branches from the write guards and their tests      (lane 6)
  - [x] 7.2: Re-baseline the agent-identity proposal against the current code      (lane 6, after: 7.1)
  - [x] 7.3: Identity table in scope-writes and parent-tree-guard, plus the closed-lane write backstop      (lane 6, after: 7.2)
  - [x] 7.4: Run detection survives deletion of the run marker      (lane 6, after: 7.3)
  - [x] 7.5: smart-test blind roles read agent_type      (lane 6, after: 7.4, 4.4)
  - [x] 7.6: workflow-setup drops --set-role and the dae-role seed      (lane 6, after: 7.5, 3.3, 2.4)
  - [x] 7.7: dae skill files drop every role flip      (lane 6, after: 7.6, 6.5)
  - [x] 7.8: Identity contract tests and the role-escalation end-to-end test      (lane 6, after: 7.7)
- [ ] Phase 8: Dev server, Antigravity, install checks and the guard audit
  - [x] 8.1: workflow-dev-server limits and resolve-config escape decoding      (lane 7)
  - [x] 8.2: Antigravity wiring for workflow-dev-server      (lane 7, after: 8.1)
  - [x] 8.3: install-caveman real second-run check      (lane 7)
  - [x] 8.4: Guard wrapper and timeout audit      (lane 7)
- [ ] Phase 9: Integrate, retire, record, verify
  - [x] 9.1: settings.json wiring, permission lists and the hook-registration test      (after: 2.2, 2.5, 4.5, 5.2, 6.4, 7.8, 8.1, 8.4)
  - [x] 9.2: AGENTS indexes and the hooks README      (after: 9.1, 6.5, 7.7, 3.5)
  - [x] 9.3: Supersede the three retired proposals      (after: 9.2)
  - [x] 9.4: Verify the five fixed-awaiting-removal entries      (after: 9.1)
  - [x] 9.5: Record the docs      (after: 9.3, 9.4)
  - [x] 9.6: Full suite and hygiene      (after: 9.5)

## Goal & scope

Land every YES item of the 12-13-26 backlog triage that lives in the agentic repo, in one run, as one PR into agentic `main` (the user waived `push-main` for this run: spec Ask of record, "run A landing" and "12-14-26 — grouping"). The item numbers below are the ask file's decision table (`/home/icarus64/.cache/dae/asks/backlog-triage-12-13-26.md`, section "Decisions per item"); each phase names the items it delivers.

**In.**

- Item 0: base-branch-driven push policy, no direct pushes to `main`/`dev`/base, retire `push-main` and the no-PR rule text in agentic, keep the post-merge `sync-install.sh` step (Phase 2).
- Items 3, 4, 5, 6, 8 (planner/validator half), 10, 21's sibling cleanup (Phase 3).
- Items 11, 12, 14, 15, 16 (Phase 4).
- Items 1, 9 (push-pr half), 13 (Phase 5).
- Items 8 (gate half), 9 (builder half), 10 (callers), 20 (skill text), 25, and handoff item 1 (Phase 6).
- Items 19 and 20 (hook half), with 19 strictly after 20 (Phase 7).
- Items 17, 18 (hook fixes and F2), 26 (Phase 8).
- The 12-14-26 allow rules, items 21, 22, 23, 24, and the docs (Phases 1 and 9).

**Supersession notes (per `plan-format`).** This plan supersedes, and 9.3 removes with `plan-lifecycle.sh supersede --by` this plan:

- `project-plans/proposals/agent-identity-write-scope-09-26-26.md`. Item 19 revives it. Its content is folded into Phase 7 in condensed form, re-baselined against the current code by 7.2, because several of its premises have changed since 09-26 (for example `agentic-guard-fixes-11-05-26` already added `agent_type` credit for `planner` and `documenter`, `docs/known-issues.md:94`). Its Ask of record is preserved in git history and quoted in 7.2.
- `project-plans/proposals/none-mode-parent-08-28-26.md`. Item 20 removes `--worktree none` entirely, so the parked redesign has nothing left to redesign. That file asks to be kept until the user decides; the user's decision is item 20 ("AND delete none-mode-parent-08-28-26 proposal").
- `project-plans/proposals/deep-analysis-skill-08-18-26.md` and its `deep-analysis-skill-08-18-26.plan-review.md`. Item 21: superseded by the `committee` agent and the `analyze` type.

**Out (each a separate later run or a user action).**

- Item 2, `branch-squash-guard.sh` `cd` gap: the user said NO (moot once agentic lands by PR).
- D: daedalus-mono's `CLAUDE.md` no-PR text (lines 3-10). Its `CLAUDE_BASE_BRANCH=main` stays. Separate run in that repo.
- E: item 18 F1, mythic-made dropping its own copy of `workflow-dev-server.sh`. Separate PR in mythic-made.
- F: pixel-art-builder's review/rework loop and Tailscale phone access. Separate run in pixel-art-builder, fed by the ask file 1.1 writes.
- GitHub repository settings: turning on auto-delete of head branches and protecting `dev`/`main` on the daedalus repos, and the throwaway-repo test of that combination (item 7). These are outward-facing settings changes made by the user or by a separately confirmed step, never by a builder. This plan only adds the `CLAUDE_GH_AUTO_DELETE` variable those repos will set.
- Setting `CLAUDE_GH_AUTO_DELETE` in any other repo's settings.
- Installing `shellcheck` on the machine (needs `sudo`; listed under Post-landing checks as a user step).

**Not planned:** none. Every spec S1-S33 is cited by a subphase.

## Stack & MAJOR versions

There is no package manifest or lockfile in this repo (`ls package.json pyproject.toml` finds neither). The stack is shell plus inline Python, versions observed on the dev machine on 12-14-26:

- GNU bash 5.1.16 (`bash --version`). Hooks use `set -uo pipefail`, no `-e` (`plan-lifecycle.sh:56`).
- Python 3.11.7 (`python3 --version`), used inline by guards (`lane-artifact-shell-guard.sh:8-279`, `confirm-record.sh`, `confirm-check.sh`).
- jq 1.6 (`tests/hook-registrations.test.sh` needs it).
- git 2.34.1, gh 2.107.0.
- Claude Code 2.1.346 (`claude --version`). The hook events and payload fields this plan relies on are listed as assumptions under Risks where not yet observed.
- `shellcheck`: not installed (`command -v shellcheck` empty).

## Conventions to enforce

- **Source, not install.** Edit only this repo; `~/.claude/` changes only through `sync-install.sh` after merge (`.claude/rules/source-push-sync.md`, `AGENTS.md`).
- **Builders never write the docs root or the plans root.** `docs/` changes happen at Record through the `documenter` (9.5). Plans-dir moves happen through `plan-lifecycle.sh` run by the orchestrator (`artifact-locations`, `run-artifacts`).
- **Tests are standalone bash files** `tests/<name>.test.sh` with `set -uo pipefail`, `REPO_ROOT` from `BASH_SOURCE`, mktemp fixtures, their own PASS/FAIL counters, exit 0 only when all pass. No runner; run each with `bash tests/<name>.test.sh`. New tests follow the same shape (pattern: `tests/plan-lifecycle.test.sh`, `tests/lane-artifact-shell-guard.test.sh`).
- **Red first** for every behavior change: add the failing case, observe it fail, then fix.
- **Hook wiring changes go only through 9.1**, together with `tests/hook-registrations.test.sh` TABLE/COUNTS rows (`hook-registrations.test.sh:27-59`). No `if:` narrowing (`docs/known-issues.md:146-153`).
- **Byte-identical helper copies.** `scope-writes.sh` and `parent-tree-guard.sh` carry identical helper copies, checked by `tests/parent-tree-guard.test.sh` case 19. Change both in one commit.
- **Minimal comments** (`minimal-code-comments`), **no attribution trailers** in any commit or PR text (`no-attribution-trailers`), **never force-push**, **stage named paths only, never `git add -A`** (`shell-discipline`).
- **One command per Bash call; never chain `cd` with git** (`shell-discipline`).
- **Fail closed in guards on doubt** where the guard already does (`confirm-record.sh` writes nothing on doubt; `pr-ready-hygiene-guard.sh` default-deny parse, `docs/known-issues.md:121-129`).
- **Optional inputs are not dead code** (`optional-inputs-are-not-dead-code`): removing `--worktree none` removes a mode, not an unused flag; nothing else is pruned on "no caller" grounds.
- **`domain:` binding.** Universal files stay stack-free (`tech-agnostic`); the godot4 allow rules are the user's explicit 12-14-26 decision for the shared settings file.

## Phase 1: Retire the parked pixel-art-review run

### 1.1 — Copy the run's recorded ask and proposal out, then remove its worktree and branch

- **Specs:** S26
- **Executor:** the orchestrator in the main session, with the user. Not a builder lane: it touches another run's worktree and `~/.cache/dae/asks/`, not this branch.
- **File scope:** writes `/home/icarus64/.cache/dae/asks/pixel-art-builder-review-loop-12-14-26.md`. Removes `/home/icarus64/repos/agentic/.workflows/pixel-art-review` and branch `feature/pixel-art-review`.
- **Facts:** the run's `progress-log.md` has an "Ask of record (verbatim)" section at lines 11-28 and points at the untracked proposal `project-plans/proposals/pixel-art-review-11-29-26.md`, which exists only in that worktree (`git status` `??`). Item 22: "copy it out BEFORE removing that worktree". No pixel-art-builder ask file exists yet in `~/.cache/dae/asks/`.
- **Steps:**
  1. Write the ask file: a header naming the source, then the progress log's Ask of record section byte-for-byte, then the untracked proposal byte-for-byte under its own heading, then the ask file's item 22 and item F lines.
  2. Verify: every non-empty line of `progress-log.md` lines 11-28 and of the proposal appears in the ask file (`grep -qxF` per line, with a count that must equal the source's non-empty line count; positive control: the count is non-zero).
  3. `git worktree remove /home/icarus64/repos/agentic/.workflows/pixel-art-review` (on the ask list: prompts).
  4. `git -C /home/icarus64/repos/agentic branch -D feature/pixel-art-review` (on the ask list: prompts). The branch never merged, so `-d` would refuse; this is the intended prompt.
- **Acceptance:** step 2's counts match; `git worktree list` no longer shows the worktree; the branch is gone.
- **Test oracle:** equivalence check (line-for-line copy).

## Phase 2: Landing policy and branch cleanup

Items 0 and 7. Lane 1.

### 2.1 — push-policy targets the resolved base and forbids direct pushes

- **Specs:** S1
- **File scope:** `agent-agnostic/rules/push-policy.md`.
- **Pattern:** `artifact-locations.md` "Base branch" bullet (the `CLAUDE_BASE_BRANCH` chain, resolved silently by `workflow-setup.sh`). `branch-squash-guard.sh:36-48` already resolves the base this way; the rule text is the only place that hard-codes `dev` (`push-policy.md:3,9-14`).
- **Change:** frontmatter description and body name "the integration branch, resolved through `CLAUDE_BASE_BRANCH`" instead of `dev`. Keep: squash into the integration branch, never commit on it, push-pr as sole publisher, the confirmation and `update` carve-out, no force-push. The dev-to-main merge-commit clause applies only when the resolved base is not `main` and a separate `main` exists. New clause (item 0 answer): nothing is ever pushed directly to `main`, `dev` or the resolved base; every change lands through a `<type>/<name>` branch PR, and `branch-squash-guard.sh` enforces it (DP-1).
- **Acceptance:** `grep -n 'dev' agent-agnostic/rules/push-policy.md` shows `dev` only inside the conditional dev-to-main clause and the no-direct-push clause; the rule names `CLAUDE_BASE_BRANCH`.
- **Test approach:** a new doc-contract test `tests/push-policy-rule.test.sh` (pattern: `tests/ask-via-wizard-rule.test.sh`) asserting the base-variable mention, the no-direct-push clause, and no "universal integration branch" phrase.
- **Test oracle:** new contract tests.

### 2.2 — branch-squash-guard denies direct pushes to base, main and dev

- **Specs:** S2
- **File scope:** `agent-agnostic/hooks/branch-squash-guard.sh`, new `tests/branch-squash-guard.test.sh` (no test file for this guard exists today; the `tests/` listing has none).
- **Guard edit:** yes (see warning).
- **Facts:** Mode A denies a push touching `main` (`branch-squash-guard.sh:347-366`). Mode B (no `dev`, base `main`) allows pushing `main` because the old flow squash-merged locally and pushed (`:12-16`). The hotfix escape `CLAUDE_HOTFIX_MAIN_AUTHORIZED` lifts push-main in Mode A (`:49-60`).
- **Change:** in both modes, deny a `git push` whose destination (explicit refspec target, or the current branch when no refspec is given) is the resolved base, `main` or `dev`. The hotfix escape no longer lifts this push ban (DP-2); it still lifts branch-from-main, merge-into-main and commit-on-main. Update the header comment (`:1-24`) to the new policy and drop the "push main up" wording, and reword the hotfix-escape comment at `:58` so its list of lifted prohibitions no longer contains the token `push-main` (push is no longer lifted). Force-push denial is unchanged.
- **Grep acceptance (own scope):** `grep -n 'push-main\|push main up' agent-agnostic/hooks/branch-squash-guard.sh` returns nothing (positive control before the change: `:58` and `:15`).
- **Acceptance (each a test case, red first):**
  - Mode B fixture (no `dev`): `git push origin main` denied; `git push origin feature/x:feature/x` allowed; `git push -u origin HEAD` while on `main` denied.
  - Mode A fixture (`dev` + `main`, base `dev`): `git push origin dev` denied; `git push origin main` denied; `git push origin bug/y` allowed.
  - Hotfix escape set: `git push origin main` still denied.
  - Existing force-push denial still fires (positive control).
- **Test oracle:** new contract tests.

### 2.3 — worktree-reminder names the resolved base

- **Specs:** S2
- **File scope:** `agent-agnostic/hooks/worktree-reminder.sh`.
- **Facts:** `worktree-reminder.sh:49` (`push_msg`) says "`dev` is the universal integration branch — always branch from it and PR into it".
- **Change:** resolve the base with `resolve-config.sh CLAUDE_BASE_BRANCH --base-branch-default` (pattern: `branch-squash-guard.sh` mode detection) and print it; if resolution fails, say "the repo's integration branch (`CLAUDE_BASE_BRANCH`)". Add "never push it directly".
- **Acceptance:** a new case in a new `tests/worktree-reminder.test.sh`: in a fixture repo with `CLAUDE_BASE_BRANCH=main` the message names `main` and not `dev`.
- **Test oracle:** new contract tests.

### 2.4 — Retire push-main and rewrite source-push-sync for the PR flow

- **Specs:** S3
- **File scope:** delete `.claude/skills/push-main/` (`.agents` is a symlink to `.claude`, so this also removes `.agents/skills/push-main`); delete `tests/push-main-plan-lifecycle.test.sh`; edit `.claude/rules/source-push-sync.md`, `README.md` (lines 169-171), `agent-agnostic/hooks/sync-install.sh` (comment lines 8 and 11 only), `agent-agnostic/hooks/claude-install-drift.sh` (messages at lines 100 and 126), `agent-agnostic/AGENTS.md` (line 203 only, the `push-main` sentence; 9.2 edits other lines of this file later).
- **Facts:** `push-main` is the only consumer of the no-PR flow (`.claude/skills/push-main/SKILL.md`); its only test is `tests/push-main-plan-lifecycle.test.sh` (it also calls `--set-role` at line 89, which 7.6 removes). `tests/push-pr-plan-archive.test.sh` already covers push-pr's archive block. `sync-install.sh:108` refuses a linked worktree and requires HEAD on `main`, so the sync must still run from the main checkout after merge. `claude-install-drift.sh:100` suggests `git add -A && git commit && git push` from the agentic repo.
- **Change:**
  - `source-push-sync.md` step 2: land through the standard dae flow (`workflow-setup.sh`, `push-pr` draft PR into `main`, squash merge by the user). Step 3: after the PR merges and `cleanup-merged` runs, from the main checkout `git pull` `main` and run `sync-install.sh <old>..<new>`, then run the merged plan's post-landing checks (DP-3). Keep the settings-merge paragraph unchanged.
  - `README.md` and `sync-install.sh` comments: "run after the PR merges, from the main checkout" instead of naming `push-main`.
  - `claude-install-drift.sh`: suggest a workflow branch and PR, never `git add -A` or a direct push.
- **Acceptance:** `grep -rn 'push-main' . --exclude-dir=.git --exclude-dir=project-plans --exclude-dir=docs --exclude-dir=.workflows` returns nothing. Planner sweep at `07195d5` found these hits, every one in 2.4's scope or already cleared by 2.2 (an `after:` edge): `README.md:170`, `agent-agnostic/hooks/sync-install.sh:8`, `agent-agnostic/AGENTS.md:203`, `.claude/rules/source-push-sync.md:6-7`, `tests/push-main-plan-lifecycle.test.sh` (deleted), `.claude/skills/push-main/` (deleted), `agent-agnostic/hooks/branch-squash-guard.sh:58` (2.2). Positive control: the same grep before the change returns them. `grep -rniE 'no PRs|push (directly )?to origin/main'` with the same exclusions returns nothing (before: `.claude/rules/source-push-sync.md:6` and the push-main skill).
- **Test approach:** the grep checks above recorded in the exit report; `bash tests/push-pr-plan-archive.test.sh` still passes.
- **Test oracle:** existing suite.

### 2.5 — cleanup-merged hands the remote delete back and lists post-landing checks

- **Specs:** S8, S9
- **File scope:** `agent-agnostic/skills/cleanup-merged/SKILL.md`.
- **Facts:** the skill is `context: fork` (`:5`). Step 2 (`:29`) runs `git push origin --delete <branch>` itself, which `agent-specific/claude/settings.json:86-89` denies. `:29` prescribes `git branch -D` for squash-merged branches while `:42` says "Safe deletes only: `-d` not `-D`" (planner re-grep at `07195d5` shows both lines; the gate could not confirm it, so the builder re-reads the whole file first and records what it found in the exit report before fixing the contradiction). No `CLAUDE_*` auto-delete variable exists anywhere (repo grep for `AUTO_DELETE|delete_branch_on_merge` is empty).
- **Change:**
  - Resolve `CLAUDE_GH_AUTO_DELETE` with `resolve-config.sh CLAUDE_GH_AUTO_DELETE --default false`. True: run `git ls-remote --heads origin <branch>`; empty means done, non-empty is reported as "auto-delete did not remove it" and handed back like the false case.
  - False or unset: the fork never deletes the remote branch. Its envelope returns `remote-delete-pending: <branch>` with the exact command. The main-session caller asks the user through `AskUserQuestion` and runs the command only on approval (the command is on the `ask` list after 9.1, DP-4).
  - Local branch: `-d` after a normal merge; after a squash merge, `-D` after the empty-content-diff check, on the `ask` list. Remove the contradicting line.
  - New last step: read the merged plan's `## Post-landing checks` section from `completed/<id>.md` (format from 3.4) and list each check to the user; the run is not called finished until the user has seen them.
- **Acceptance:** the skill contains no command that deletes a remote branch inside the fork; it names `CLAUDE_GH_AUTO_DELETE` and `ls-remote`; it has the post-landing step.
- **Test approach:** a new doc-contract test `tests/cleanup-merged-contract.test.sh` (pattern: `tests/push-pr-confirmation.test.sh`, which pins push-pr text) asserting those properties.
- **Test oracle:** new contract tests.

## Phase 3: Plan and worktree tooling

Items 3, 4, 5, 6, 8 (planner half), 10, 21 (siblings). Lane 2.

### 3.1 — Value flags never hang in plan-lifecycle and workflow-setup

- **Specs:** S5
- **File scope:** `agent-agnostic/hooks/plan-lifecycle.sh`, `agent-agnostic/hooks/workflow-setup.sh`, `tests/plan-lifecycle.test.sh`, `tests/workflow-setup-reuse.test.sh`.
- **Facts:** `plan-lifecycle.sh:138` does `shift 2` for `--force-incomplete`; with the flag last, `shift 2` fails without shifting and the `while [ $# -gt 0 ]` loop at `:132` spins. The same pattern is on every value flag at `:134-144`. `workflow-setup.sh:102-104` has the same `shift 2` pattern.
- **Change:** one small `need_value <flag> <argc>` check before each `shift 2` that prints the usage error and exits 1 when no value follows.
- **Acceptance:** for each value flag of both scripts, `timeout 5 bash <script> <subcommand-or-args> <flag>` exits 1 (not 124) with a usage message. Existing `plan-lifecycle.test.sh` case 08 still passes.
- **Test oracle:** new contract tests.

### 3.2 — plan-lifecycle --commit, and supersede removes record siblings

- **Specs:** S12
- **File scope:** `agent-agnostic/hooks/plan-lifecycle.sh`, `tests/plan-lifecycle.test.sh`.
- **Facts:** the script says it never commits (`:49-51`), and test case 18 (`plan-lifecycle.test.sh` around `:700-708`) fails if `git commit` appears outside comments. The request is `/home/icarus64/.cache/dae/asks/dae-promote-commit-10-20-26.md`: `promote --commit` and `archive --commit` move and commit only the plan paths in one call, so `parent-tree-guard.sh` never sees an uncommitted promoted plan. `supersede` removes the proposal and its `.spec.md` sibling only (`:440-443`), leaving a `.plan-review.md` behind (`deep-analysis-skill-08-18-26.plan-review.md` would be orphaned).
- **Change:**
  - `--commit` on `promote`, `archive`, `supersede`: after the move, `git add` the destination paths and `git commit -m "chore(plans): <subcommand> <plan-id>" -- <exact paths moved, added and removed>`. Refuses when the index already holds staged changes outside those paths. No commit under `--dry-run`. Commit message has no trailer of any kind.
  - `supersede` of a proposal file also removes `<id>.plan-review.md` and `<id>.story.md` siblings when present.
  - Case 18 is narrowed to "`git commit` only inside the `--commit` code path".
- **Acceptance (red first):** promote/archive/supersede with `--commit` leave `git status --porcelain -- <plans-dir>` empty and add exactly one commit whose file list equals the moved paths; an unrelated staged file makes it refuse; without `--commit` no commit is made; supersede removes all three siblings.
- **Test oracle:** new contract tests.

### 3.3 — workflow-setup cuts from a fresh origin base and derives the child type

- **Specs:** S6, S7
- **File scope:** `agent-agnostic/hooks/workflow-setup.sh`, `tests/workflow-setup-reuse.test.sh`.
- **Facts:** no `fetch` anywhere in `workflow-setup.sh`; base resolution is `:143-150`; the new-branch `git worktree add --no-track "$path" -b "$branch" "$base"` is `:242`; `type="feature"` default at `:96`; `branch="$type/$name"` at `:189`. Item 4 decision: "always fetch and start from origin/<base>; local branch untouched". Item 5: "derive type from parent".
- **Change:**
  - No `--parent`: if an `origin` remote exists, `git fetch origin <base>` (refspec into `refs/remotes/origin/<base>` only), then use `origin/<base>` as the start point. No remote or fetch failure: warn on stderr and use `origin/<base>` if it exists, else local `<base>` (DP-10). The `--reuse` merge paths at `:227` and `:235` use the same start point.
  - `--parent <type>/<n>` without `--type`: `type="${parent%%/*}"`. With `--type` that differs: usage error.
- **Acceptance (red first):** a fixture with a bare `origin` whose `main` is one commit ahead of local `main`: the new branch's parent commit is `origin/main`'s tip and local `main` is unchanged. A fixture with no remote still succeeds and prints the warning. `--parent bug/x --name x-l1` creates `bug/x-l1`; `--parent bug/x --type feature` exits 1.
- **Test oracle:** new contract tests.

### 3.4 — plan-format and planner guidance for post-landing checks and the guard-hook warning

- **Specs:** S8, S10
- **File scope:** `agent-agnostic/rules/plan-format.md`, `agent-agnostic/agents/planner.md`, `agent-agnostic/agents/planner/plan-feature.md`, `plan-bugfix.md`, `plan-rework.md`, `plan-migration.md`, `plan-live.md` (the five modules that produce build plans; `plan-diagnosis.md` and `plan-reconcile.md` are untouched).
- **Facts:** `docs/known-issues.md:457-463` (item 6) gives two options; the user said YES without picking. Archive refuses open spec rows (`plan-lifecycle.sh:362-368`), so a post-landing check cannot be an open spec row or an unchecked subphase. No planner file has any hook-flagging concept (planner.md and every module checked).
- **Change:**
  - `plan-format`: two optional sections. (a) A pre-syllabus guard-hook warning: a `# ` heading line, then a `> [!WARNING]` alert listing each subphase ID and the hook paths it edits. It sits between the title and `## Phase syllabus`, so the syllabus stays the first `## ` section. (b) `## Post-landing checks`: plain bullets, no checkboxes, no spec status; each names what to run after merge and install, and what a failure becomes (a known-issues entry or a new ask).
  - `planner.md` invariants: list every subphase whose file scope includes a hook script (any file wired as a harness hook command, any file under a `hooks/` dir, the harness settings file's `hooks` or `permissions` blocks) in that warning. Put any live check that needs the installed change into `## Post-landing checks`, never into the syllabus.
  - The five modules: one line each pointing at both invariants where their type is likely to edit hooks.
- **Acceptance:** this plan itself conforms (it carries both sections). The rule text and planner invariants contain both rules.
- **Test approach:** extend `tests/spec-format.test.sh`'s pattern into a new `tests/plan-format-rule.test.sh` that greps the rule and `planner.md` for both sections.
- **Test oracle:** new contract tests.

### 3.5 — validate-plan checks the guard-hook warning

- **Specs:** S10
- **File scope:** `agent-agnostic/skills/review-plan/scripts/validate-plan.sh`, `tests/validate-plan.test.sh`.
- **Facts:** the validator's checks 1-11 are listed at `validate-plan.sh:7-21`; the detail-block id matcher accepts `**N.M:` and `### N.M` (`:66-77`).
- **Change:** check 12. If any detail block's file-scope line names a path matching `(^|/)hooks/[^ ]+\.(sh|py|json)` or `settings(\.local)?\.json`, the plan must have the pre-syllabus `> [!WARNING]` block, and every subphase ID it lists must exist in the syllabus; every such subphase must be listed. Missing or wrong → `FAIL:`.
- **Acceptance (red first):** fixtures: hook-editing plan without the block fails; with a correct block passes; block naming `9.9` (absent) fails; a block missing one hook-editing subphase fails; a plan editing no hooks and with no block passes. Running the validator on this plan passes.
- **Test oracle:** new contract tests.

## Phase 4: Shell guard false positives and blind spots

Items 11, 12, 14, 15, 16. Lane 3.

### 4.1 — lane-artifact-shell-guard stops misreading fd duplication and unrelated $VAR targets

- **Specs:** S13
- **File scope:** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`, `tests/lane-artifact-shell-guard.test.sh`.
- **Guard edit:** yes.
- **Facts:** `shlex` with `punctuation_chars=True` turns `ls 2>&1` into `['ls','2','>&','1']` (`:84-88`); `REDIRECTS` includes `>&` (`:94`), and `:230-234` calls `check()` on the token after it, so fd `1` is judged as a file path and, from a parent worktree, reaches `parent_write_deny` (`:149-172`). `VAR_TARGET`/`VAR_PLOG` (`:98`, `:105-106`) match any `$`-token ending in `lanes/…`, `reports/l<n>-exit.md` and so on without requiring `.artifacts/`.
- **Change:** skip the target when the operator is `>&`/`<&` and the target matches `^\d+-?$|^-$`; drop a bare fd digit token before a redirect operator. Require `.artifacts/` in `VAR_TARGET` and `VAR_PLOG`.
- **Acceptance (red first):** from a marked parent worktree as `builder`: `ls 2>&1`, `cmd >&2`, `cmd 1>&2`, `cmd > "$TMP/lanes/x"` allowed. Still denied: `echo x > .artifacts/progress-log.md`, `echo x >> "$RUN/.artifacts/progress-log.md"`, `echo x > "$R/.artifacts/reports/l1-exit.md"` from a non-owning agent (positive controls, existing cases 08f, 11o, 16b-16i stay green).
- **Test oracle:** new contract tests.
- **Shipped differently (Record, 12-14-26):** `.artifacts/` is required only for the broad `lanes/` and `confirmations/` `$VAR` forms, not for `VAR_PLOG` or the contracts/reports forms, because the must-stay-green cases 10a-10i, 11c, 11i and 16b-16l require those denies. The fd cases and `$TMP/lanes/x` are fixed. S13's allow clause is therefore partly met; the user decided "Keep as is" at the code gate on 12-14-26 (known issue in `docs/known-issues.md`).

### 4.2 — lane-artifact-shell-guard sees interpreter one-liners, heredoc scripts and executed script files

- **Specs:** S16
- **File scope:** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`, `tests/lane-artifact-shell-guard.test.sh`.
- **Guard edit:** yes.
- **Facts:** the guard says interpreter one-liners are not inspected (`:2`); heredoc bodies are dropped before tokenizing (`:79-80`); `perl -i` is the only interpreter form handled (`:267-270`). `read_only()` already treats `-c` as non-read-only (`:43`).
- **Change:** before heredoc stripping, capture heredoc bodies fed to `python`/`python3`/`perl`/`node`/`ruby`/`bash`/`sh`. In the dispatch chain (`:255-277`), for those interpreters take the `-c`/`-e`/`-E` argument text, or the script file named as the first non-flag argument (read it when it exists and is under 1 MB), or `./<file>`. Deny when that text matches the progress-log or lane-artifact patterns, with the same message family as `plog_deny`.
- **Acceptance (red first):** `python3 -c 'open(".artifacts/progress-log.md","a").write("x")'` denied; `python3 - <<EOF` with the same body denied; `python3 /tmp/x.py` where the file writes the progress log denied; `python3 -c 'print(1)'` and `python3 /tmp/y.py` with harmless content allowed.
- **Test oracle:** new contract tests.

### 4.3 — pr-ready-hygiene-guard matches the flip by token sequence and reads executed scripts

- **Specs:** S14, S16
- **File scope:** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh`, `tests/pr-ready-hygiene-guard.test.sh`.
- **Guard edit:** yes.
- **Facts:** the prefilter is a substring match on `ready` (`:25`) and on `gh`/`$`/backtick (`:26`), so "already", "high" and "grep" trigger parsing. The tokenizer rejects any newline (`:60-62`), so every heredoc that triggers is denied. The explorer's own read-only `grep ready` command was blocked during planning.
- **Change:** replace `:25-26` with a token-sequence test on the quote-stripped text: a `gh` token, or a `$VAR`/backtick token in that position, followed (after optional global flags such as `-R x`/`--repo x`) by `pr` then `ready`. No match → exit 0 before parsing. When the command runs a script file by path (same forms as 4.2), read it and apply the same test to its text; a match there is denied with "write the flip plainly". Everything after the prefilter is unchanged.
- **Acceptance (red first):** allowed: `echo already done`, `grep -n ready file`, a heredoc commit message containing "ready for review", `git log | grep high`. Still scanned or blocked: every existing flip case in the test file; `$GH pr ready 12`; `` `which gh` pr ready ``; `bash /tmp/f.sh` where the file contains `gh pr ready 5` (blocked).
- **Test oracle:** new contract tests plus existing suite.

### 4.4 — smart-test classifies extensionless files by shebang

- **Specs:** S15
- **File scope:** `agent-agnostic/hooks/smart-test.sh`, new `tests/smart-test-shebang.test.sh`.
- **Facts:** `main()` dispatches only on `\.go$`, `\.py$`, `\.[jt]sx?$` (around `:917-935`); anything else logs "No applicable tests" and exits 0, which is how a renamed scratch file escaped (`docs/known-issues.md:320-331`).
- **Change:** when the path has no extension, read the first line; `#!…python…` → the Python runner, `#!…node…` → the JS runner, `#!…bash|sh` → no test requirement (shell scripts have none today; unchanged). Skip patterns in `should_skip_test_requirement` (`:249`) still apply.
- **Acceptance (red first):** a fixture extensionless file with a python shebang and no test file triggers "Missing required test file"; the same file under a skip pattern does not; a bash-shebang file still logs "No applicable tests".
- **Test oracle:** new contract tests.

### 4.5 — smart-lint runs shellcheck on shell scripts

- **Specs:** S18
- **File scope:** `agent-agnostic/hooks/smart-lint.sh`, new `tests/smart-lint-shell.test.sh`.
- **Facts:** `target_lintable_ext` (`:205-215`) has no `sh`; the hook dispatch at `:1017-1023` has no shell branch; per-language toggles are at `:310-314`. No smart-lint test exists.
- **Change:** add `sh` to the lintable list and a shell branch gated by `CLAUDE_HOOKS_SHELL_ENABLED` (default true). Run `shellcheck -S "${CLAUDE_HOOKS_SHELLCHECK_SEVERITY:-error}" <file>` when on the PATH (DP-7); a finding is a blocking lint failure like other languages. Absent: print one line naming how to install, exit as clean.
- **Acceptance:** tests stub `shellcheck` on a temp PATH: a stub that exits 1 with output makes the hook fail and print it; a stub that exits 0 passes; no stub on PATH prints the hint and passes; `CLAUDE_HOOKS_SHELL_ENABLED=false` skips.
- **Test oracle:** new contract tests.

## Phase 5: Confirmations and exit reports

Items 1, 9 (push-pr), 13. Lane 4.

### 5.1 — Recorder accepts real answers; the check rejects model-filled answers

- **Specs:** S4
- **File scope:** `agent-agnostic/hooks/confirm-record.sh`, `agent-agnostic/hooks/confirm-check.sh`, `tests/confirm-check.test.sh`.
- **Guard edit:** yes.
- **Evidence (handoff-sourced, verified by the planner's explorer):** the daedalus-games run `triage-backlog` got no `confirmations/` dir for two user `Approve` answers (`/home/icarus64/repos/money-makers/daedalus-games/.workflows/triage-backlog/.artifacts/progress-log.md:19`). Its transcript (`/home/icarus64/.claude/projects/-home-icarus64-repos-money-makers-daedalus-games/1b307000-04c7-426c-a00b-15b00851cb0f.jsonl`) shows the model's `tool_use` input with only `questions`, and the result's `toolUseResult` with `questions` and `answers`. `confirm-record.sh:22-24` exits when `tool_input` has an `answers` key at all. Inference A1 (not observed): the hook payload's `tool_input` is the permission-updated input, which carries `answers` for every real answer, so the recorder exits on every real answer.
- **Change:** delete the `answers`-presence exit from the recorder. Move the forgery check to `confirm-check.sh`, which already reads the real transcript by `session_id`: it refuses when the `tool_use` entry with the record's `tool_use_id` has `answers` in its original `input`.
- **Acceptance (red first):** recorder fixture with `tool_input` = `{questions, answers}` and a valid tag writes a record. Check fixture whose transcript `tool_use.input` has no `answers` passes; one whose `tool_use.input` has `answers` refuses. All existing cases stay green (subagent payload, bad tag, missing `progress-log.md` still write nothing).
- **Test oracle:** new contract tests. The live probe is a post-landing check (below).

### 5.2 — push-pr consumes confirmations after success and archives with --commit

- **Specs:** S11, S12
- **File scope:** `agent-agnostic/skills/push-pr/SKILL.md`, `tests/push-pr-confirmation.test.sh`, `tests/push-pr-plan-archive.test.sh`.
- **Facts:** open-draft runs `confirm-check.sh … --consume` at `SKILL.md:44` before the push at `:47` and `gh pr create --draft` at `:48`. Finalize pushes at `:113`, consumes at `:120`, flips at `:124`. `confirm-check.sh --consume` re-validates and then unlinks (`confirm-check.sh:109-113`), so a second call with `--consume` after success is valid within the 900 s window. The finalize archive block is `:106-109`.
- **Change:** open-draft: `confirm-check.sh` without `--consume` → push → `gh pr create --draft` → `confirm-check.sh … --consume`. Finalize: check without `--consume` → `gh pr ready` → consume. A failure between them leaves the record to expire. Archive block becomes `plan-lifecycle.sh archive "$PLAN_DIR" --commit`.
- **Acceptance:** `push-pr-confirmation.test.sh` pins the new order (check, outward action, consume) inside the marked blocks; `push-pr-plan-archive.test.sh` runs the new one-line block against a fixture and the plans dir is clean afterwards.
- **Test oracle:** existing suite, extended red first.

### 5.3 — Exit reports may claim no files

- **Specs:** S17
- **File scope:** `agent-agnostic/hooks/validate-report.sh`, `agent-agnostic/hooks/verify-scope.sh`, `agent-agnostic/hooks/verify-run-scope.sh`, new `tests/validate-report-exit.test.sh`, `tests/verify-scope-parsing.test.sh`.
- **Facts:** `validate-report.sh:139-140` requires at least one `- <non-space>` bullet under `## Files touched`. No `--kind exit` test exists.
- **Change:** a section whose only bullet is exactly `- none` passes. `verify-scope.sh` and `verify-run-scope.sh` read `- none` as zero claimed paths, never as a path named `none`. A missing section, or an empty section, still fails.
- **Acceptance (red first):** fixtures for: `- none` passes; empty section fails; missing section fails; `- none` plus a real path fails (ambiguous); `verify-scope.sh` on a `- none` report with an empty lane diff passes, and with a non-empty diff reports the unclaimed files.
- **Test oracle:** new contract tests.

## Phase 6: Agents and dae orchestration text

Items 8 (gate), 9 (builder), 10 (callers), 20 (skill text), 25, handoff item 1. Lane 5.

### 6.1 — Builder, coder and contract-tester shell discipline, red-run proof and disjoint packets

- **Specs:** S11, S30
- **File scope:** `agent-agnostic/agents/builder.md`, `agent-agnostic/agents/coder.md`, `agent-agnostic/agents/contract-tester.md`.
- **Source:** handoff item 1 (another session, adopted into scope by the caller; see DP-11) and item 9. `builder.md:23` currently allows `cd <child>` chained with non-git commands; nothing mentions stash, red-run proof, the Bash `timeout` parameter, Monitor or `cat >` (`builder.md`, `coder.md:13`, `contract-tester.md:12`).
- **Change:** a short "Shell" list in each of the three files: absolute paths or `git -C`, never `cd X; cmd`; the Bash tool's `timeout` parameter, never a `timeout N` prefix; Monitor, never sleep/until loops; no `VAR=… ;` preambles; Write/Edit, never `cat >`/`tee`; a script file in the scratchpad run by path instead of `python3 - <<EOF`. Builder only: prove a red run without `git stash` (the stash stack is shared across worktrees and sessions). Commit the new tests first and run them red against the unfixed code; when the fix already exists, commit it as a temporary WIP commit, `git -C <child> checkout HEAD~1 -- <fixed files>`, run red, then `git -C <child> checkout HEAD -- <fixed files>` to restore. Never `git stash`, never `git reset` (`reset --soft/--mixed HEAD~` are on the deny list). Packets get disjoint file sets; a shared file (manifest, project file, registry) belongs to exactly one packet.
- **Acceptance:** each file states every rule above; `builder.md` no longer contains the `cd <child>` allowance.
- **Test approach:** new `tests/agent-shell-rules.test.sh` greps the three files for each rule.
- **Test oracle:** new contract tests.

### 6.2 — Remove --worktree none from the dae skill files

- **Specs:** S24
- **File scope:** `agent-agnostic/skills/dae/worktree-modes.md`, `agent-agnostic/skills/dae/build.md`, `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/skills/dae/build-dispatch.md` (`:9`).
- **Facts:** `SKILL.md:27` (flag table), `SKILL.md:142-144` (contrast with the none builder bracket), `worktree-modes.md:1,3,13-15`, `build.md:33` (single-lane rule and builder flip), `build-dispatch.md:9` (gate review round 1).
- **Change:** the flag becomes `--worktree new|resume [<name>]`; delete the `## none` section (which also removes `worktree-modes.md`'s only `dae-role` and `--set-role` mentions), `build.md:33`, the contrast sentence and the `build-dispatch.md:9` mention. A run invoked with `-w none` gets a usage error naming the two modes.
- **Acceptance:** `grep -rn -- '-w none\|worktree none\|none-mode\|`none`' agent-agnostic/skills/dae` returns nothing (positive control: the same grep before the change returns the lines above).
- **Test oracle:** existing implementation (grep evidence in the exit report).

### 6.3 — dae promote steps use plan-lifecycle --commit

- **Specs:** S12
- **File scope:** `agent-agnostic/skills/dae/build.md` (`:19`), `agent-agnostic/skills/dae/live.md` (`:40`), `agent-agnostic/skills/dae/diagnose.md` (`:15`), `agent-agnostic/skills/dae/SKILL.md` (`:146`, "Open the draft PR"), `agent-agnostic/skills/review-plan/SKILL.md` (`:50`, the promote recommendation; 6.4 edits the same file later in this lane).
- **Change:** every `plan-lifecycle.sh promote <proposal-path>` becomes `plan-lifecycle.sh promote <proposal-path> --commit`, and the two prose mentions with no argument, `` `plan-lifecycle.sh promote`, then … `` at `live.md:40` and `SKILL.md:146`, become `` `plan-lifecycle.sh promote --commit`, then … ``. "Open the draft PR" keeps its "if not already committed" wording (`push-pr` open-draft step 1).
- **Acceptance:** per occurrence, not per line: `grep -rnoE 'plan-lifecycle\.sh promote( <[a-z-]+>)?' agent-agnostic/skills` and `grep -rnoE 'plan-lifecycle\.sh promote( <[a-z-]+>)? --commit' agent-agnostic/skills` give the same non-zero count. Planner sweep at `07195d5`: hits at `live.md:40`, `diagnose.md:15`, `SKILL.md:146`, `build.md:19`, `review-plan/SKILL.md:50`, all in this subphase's scope.
- **Test oracle:** existing implementation.

### 6.4 — Plan gate shows the guard-hook warning and asks for authorization

- **Specs:** S10
- **File scope:** `agent-agnostic/skills/dae/build.md` (stage 3, `:19`), `agent-agnostic/skills/dae/SKILL.md` ("Open a proposal for human review", `:145`), `agent-agnostic/skills/review-plan/SKILL.md`, new `agent-agnostic/hooks/plan-gate-warning.sh`, new `tests/plan-gate-warning.test.sh`. The hook's wiring in `settings.json` is 9.1's.
- **Guard edit:** yes (new hook file; DP-6 as decided 12-14-26).
- **Facts:** review-plan is a fork that never talks to the user (`review-plan/SKILL.md:13`); the orchestrator presents the verdict and asks `approve | rework | disapprove` (`dae/SKILL.md:145`). No colour channel exists in the gate today; ANSI is used only by `statusline.py` and hook stderr (`common-helpers.sh:11-16`).
- **Change:** review-plan's envelope lists the plan's warning block subphases under `guard-hook-edits:`. At the gate, when that list is non-empty, the orchestrator first shows the plan's warning heading and alert in chat, then asks a separate `AskUserQuestion` ("Authorize the guard-hook edits in subphases …?": `authorize` | `strike those subphases` | `rework`) before the approve question. The answer is appended to the progress log and quoted in each affected lane's dispatch prompt. The authorization question's text carries the tag `[plan-gate plan=<abs plan path>]`.
  - Terminal colour (DP-6, user choice "Also colour in terminal"): new `plan-gate-warning.sh`, a `PreToolUse` hook on `AskUserQuestion`. When a question carries the `[plan-gate plan=<abs path>]` tag and that plan file has the pre-syllabus `> [!WARNING]` block, it prints hook JSON `{"systemMessage": "<ESC>[1;33m<big banner: GUARD-HOOK EDITS NEED AUTHORIZATION> + the listed subphase IDs<ESC>[0m"}` and exits 0. It never blocks or denies, and prints nothing for an untagged question, a missing plan, or a plan without the block. Honours `NO_COLOR` (plain text, same content), like `statusline.py` (`docs/statusline.md:40`). Pattern for the ANSI codes: `common-helpers.sh:11-16`.
- **Acceptance:** the three skill files carry the step and the tag; the authorization question precedes `approve`. Hook, red first: a tagged question naming a plan with the block yields exit 0 and stdout JSON whose `systemMessage` contains `\u001b[1;33m` (or the raw ESC byte) and every listed subphase ID; `NO_COLOR=1` yields the same IDs with no ESC byte; an untagged question, a nonexistent plan path, and a plan without the block each yield exit 0 and empty stdout. Grep check (own scope): `grep -n 'plan-gate' agent-agnostic/skills/dae/build.md agent-agnostic/skills/dae/SKILL.md agent-agnostic/hooks/plan-gate-warning.sh` returns at least one hit in each of the three files (before the change: none).
- **Test approach:** extend `tests/review-gates-spec.test.sh` (pattern for pinning gate text) with the new step; new `tests/plan-gate-warning.test.sh` (shape: `tests/confirm-check.test.sh`, which feeds `AskUserQuestion` payloads on stdin).
- **Test oracle:** new contract tests.

### 6.5 — Merge-back stops the lane's builder before removing its worktree

- **Specs:** S28
- **File scope:** `agent-agnostic/skills/dae/build-dispatch.md` (step 5, `:19-23`), `agent-agnostic/agents/builder.md` (hand-back, `:37`).
- **Facts:** builders run in the background (`build-dispatch.md:45`); the lane's agent id is in `<run-dir>/lanes/<lane-id>.agent` (`lane-bind-on-launch.sh`). `builder.md:37` already tells the builder to stop its packet agents; nothing makes the orchestrator stop the builder (`docs/known-issues.md:165-182`).
- **Change:** step 5 first reads `lanes/<lane-id>.agent` and stops that agent with TaskStop, then removes the worktree, then runs the existing `git -C <parent> status --porcelain` check. `builder.md` hand-back adds: list any packet agent ids still running in the exit report.
- **Acceptance:** text present in both files, in that order.
- **Test approach:** extend `tests/build-dispatch-verify-scope.test.sh` (it already pins step text) with the order.
- **Test oracle:** new contract tests. Whether TaskStop on a builder also stops its children is a post-landing check; the mechanical backstop is 7.3.

## Phase 7: Agent identity replaces the dae-role file

Items 20 (hooks) then 19. Lane 6. This phase folds in `agent-identity-write-scope-09-26-26` (superseded, 9.3). Its ask: "orchestrators dont make writes PERIOD, planners can only edit things in the PLAN_DIR env var, and builders cant edit anything in the PLAN_DIR or DOCS_DIR" and "make sure that everything that needs a gate gets one, but ONLY the things that need them" (quoted from that proposal's Ask of record, lines 10-17).

### 7.1 — Remove the none-mode branches from the write guards and their tests

- **Specs:** S24
- **File scope:** `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/parent-tree-guard.sh`, `tests/scope-writes.test.sh`, `tests/parent-tree-guard.test.sh`, `tests/builder-launch-guard.test.sh`, delete `tests/none-mode-marker.test.sh`.
- **Guard edit:** yes.
- **Facts:** both `resolve_role` copies honour `builder` only when the marked root is the main checkout (`scope-writes.sh:201-233`, `parent-tree-guard.sh:202-234`); that branch exists only for none mode. None-only tests: `tests/none-mode-marker.test.sh` (whole file), `scope-writes.test.sh` case 13a (`:567-590`) and 55f (`:1887`), `parent-tree-guard.test.sh` case 14 (`:630-640`) and 21c (`:990-1008`), `builder-launch-guard.test.sh` G14 (`:136`). Kept for `ship: chat`: `scope-writes.test.sh` case 23 and `:1079-1093`, `parent-tree-guard.test.sh` case 25, `builder-launch-guard.test.sh` G13.
- **Change:** a main-checkout `builder` resolves like any other unrecognized token there (`scratch`). Delete the none-only cases; keep the chat cases. Remove the `--worktree none` wording from the comments at `scope-writes.sh:31,90,170,185` and `parent-tree-guard.sh:170,185`. Both helper copies stay byte-identical.
- **Acceptance:** all five test files pass; case 19 byte-identity passes; a new case shows main-checkout `dae-role=builder` no longer grants builder roots; `grep -rniE 'worktree none|-w none|none-mode|none mode' agent-agnostic/hooks` returns nothing (positive control: before the change it returns the six comment lines above).
- **Test oracle:** existing suite, edited red first for the new case.

### 7.2 — Re-baseline the agent-identity proposal against the current code

- **Specs:** S22, S23
- **File scope:** none written in the product. Output is the exit report's findings section, which 7.3-7.8 read.
- **Task:** for each subphase of the superseded proposal (its syllabus at lines 23-56, read from `git show HEAD:project-plans/proposals/agent-identity-write-scope-09-26-26.md` once 9.3 has deleted it, or from the file before), record whether the defect still exists at HEAD, with file:line evidence. In particular: (a) does a `coder` or `contract-tester` hook payload carry `agent_type`? Evidence sources: existing run dirs' `plans-ledger` and `lanes/` files, `tests/lane-binding-e2e.test.sh` captures, and `agentic-guard-fixes-11-05-26` findings. (b) Is the forgery corpus in `parent-tree-guard.test.sh` cases 21-26 still reachable? (c) Did `agentic-guard-fixes` already land any part (the `agent_type` credit mode, `docs/known-issues.md:94`)? Items from its Phases 3 and 4 (claims parser, gate and explore identity) that are still live defects are listed for 9.5 to record as known issues; this plan does not build them (DP-9).
- **Acceptance:** one row per superseded subphase: `still-open | already-fixed | moot`, each with evidence.
- **Test oracle:** existing implementation.
- **Shipped differently (Record, 12-14-26):** the re-baseline ran and 7.3-7.8 were built from it, but the superseded proposal's Phase 3 and 4 items were not built (DP-9): gate and explore identity, the three `claims_from_report` copies, the docs rewrite and the inventory test. They are recorded in `docs/known-issues.md`.

### 7.3 — Identity table in scope-writes and parent-tree-guard, plus the closed-lane write backstop

- **Specs:** S22, S28
- **File scope:** `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/parent-tree-guard.sh`, `tests/scope-writes.test.sh`, `tests/parent-tree-guard.test.sh`.
- **Guard edit:** yes.
- **Pattern:** the superseded proposal's 2.1 table. `scope-writes.sh` already extracts `agent_type` and short-circuits on `documenter` inside `resolve_role`; `parent-tree-guard.sh` reads `agent_type` with its own `sfield` helper.
- **Change:** `resolve_role` reads no file. `planner`, `builder`, `coder`, `contract-tester`, `documenter`, `committee` come from `agent_type`; no recognized `agent_type` in a linked parent is `orchestrator`; the main checkout is `scratch`. `agent_type` and the structural lane derivation (`find_lane_root`) must agree or the more restrictive wins. Delete the `dae-role` tamper check in `parent-tree-guard.sh` (it reads a file nothing will write), and reword every comment in both files that names `dae-role` or `--set-role` (at `07195d5`: `scope-writes.sh:167,184,188`, `parent-tree-guard.sh:68,82,167,184,188`, plus any other hit of the grep below) to describe the `agent_type` source. Backstop (item 25): a Write-family call from `builder`/`coder`/`contract-tester` whose target is not under a lane worktree root is denied, with one carve-out: the bound builder's own two run-dir files in the PARENT worktree, `<parent>/.artifacts/contracts/<lane-id>.md` and `<parent>/.artifacts/reports/<lane-id>-exit.md`, stay allowed exactly as today, through the existing lane-binding check (`lanes/<lane-id>.agent`, `scope-writes.sh:282`). Path rules per role are unchanged.
- **Acceptance (red first):** every `agent_type` × root combination in a table-driven test; a `coder` payload targeting the parent worktree is denied; the bound builder writing its own contract and exit report in the parent's run dir is allowed; a different agent writing that lane's contract is still denied; a planner payload with `dae-role` saying `builder` cannot write product files; case 19 byte-identity passes; `grep -n 'set-role\|dae-role' agent-agnostic/hooks/scope-writes.sh agent-agnostic/hooks/parent-tree-guard.sh` returns nothing (positive control: the lines listed above before the change).
- **Test oracle:** new contract tests plus existing suite.
- **Rework (Record, 12-14-26):** the code gate (round 1) found that `documenter`, `planner` and `committee` kept their own role inside a lane child. Lane `l6` was redispatched as an impl-wrong rework (red tests in 764c958, fix in d2ad4ef): in a lane child those roles now resolve to builder in both guards, `resolve_role` copies stay byte-identical, and `parent-tree-guard.test.sh` case 62 flipped from deny to allow-product.

### 7.4 — Run detection survives deletion of the run marker

- **Specs:** S23
- **File scope:** new `agent-agnostic/hooks/dae-run-detect.sh` (sourced helper), `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/parent-tree-guard.sh`, `agent-agnostic/hooks/workflow-diff-check.sh`, `tests/scope-writes.test.sh`, `tests/parent-tree-guard.test.sh`.
- **Guard edit:** yes.
- **Facts:** `find_parent_worktree` walks for `.artifacts/progress-log.md` and exits 0 when none is found (superseded proposal 2.3; `scope-writes.sh` `find_parent_worktree`). `.artifacts/` is gitignored, so deleting it is invisible to `git status`.
- **Change (DP-8 default):** a linked worktree is a dae run when its path is under the resolved `CLAUDE_WORKFLOWS_DIR` of its main checkout and its branch is `<type>/<name>` or `<type>/<name>-l<n>`. The progress log is no longer required for detection. One definition in `dae-run-detect.sh`, sourced by the three hooks (`sync-install.sh` installs it like any hook file).
- **Acceptance (red first):** deleting `.artifacts/progress-log.md` in a fixture run leaves both guards enforcing; an ordinary linked worktree outside the workflows dir gets exit 0 for every write (the fail-closed regression control); the main-checkout `ship: chat` cases still pass.
- **Test oracle:** new contract tests.

### 7.5 — smart-test blind roles read agent_type

- **Specs:** S22
- **File scope:** `agent-agnostic/hooks/smart-test.sh`, `tests/smart-test-role-scope.test.sh`.
- **Facts:** `smart-test.sh:214-235` walks for `.artifacts/dae-role` and skips the suite for `coder`/`contract-tester`, tokens nothing can write (`workflow-setup.sh` accepts only `orchestrator|planner|builder`), so the skip never fires (superseded proposal 2.4).
- **Change:** read `agent_type` from the payload (`_extract_field` idiom); skip for `coder` and `contract-tester` only; delete the `dae-role` walk.
- **Acceptance (red first):** all eight cases re-pointed at `agent_type` pass; case 03's positive control still shows output for a non-blind role; `grep -n 'set-role\|dae-role' agent-agnostic/hooks/smart-test.sh` returns nothing (positive control before the change: `:214-235`).
- **Test oracle:** new contract tests.

### 7.6 — workflow-setup drops --set-role and the dae-role seed

- **Specs:** S22
- **File scope:** `agent-agnostic/hooks/workflow-setup.sh`, `agent-agnostic/hooks/resolve-scratch.sh` (comment only), `tests/workflow-setup-reuse.test.sh`, `tests/resolve-scratch-marker.test.sh`.
- **Facts:** `--set-role` is `workflow-setup.sh:58-90`; the `dae-role` seed is `:253-270`; the `progress-log.md` seed stays. `resolve-scratch.sh:124-140` writes the chat marker and never a `dae-role`; its comment cites the old reason.
- **Change:** remove the mode, its usage strings (header lines `:6`, `:27` and any other header line naming it) and the seed. Reword `resolve-scratch.sh:124-140` so it no longer names `dae-role`: the chat marker is `progress-log.md`, and the role comes from the harness `agent_type`.
- **Acceptance:** `workflow-setup-reuse.test.sh` cases 12, 14, 16-18 rewritten: `--set-role` is a usage error; a new parent has `progress-log.md` and no `dae-role` file. `resolve-scratch-marker.test.sh` passes unchanged. `grep -n 'set-role\|dae-role' agent-agnostic/hooks/workflow-setup.sh agent-agnostic/hooks/resolve-scratch.sh` returns nothing (positive control: the header and `:58-90`, `:253-270`, `:124-140` hits before the change).
- **Test oracle:** existing suite, rewritten red first.

### 7.7 — dae skill files drop every role flip

- **Specs:** S22
- **File scope:** `agent-agnostic/skills/dae/SKILL.md` (Planner role flip, `:127-141`), `agent-agnostic/skills/dae/build.md` (`:11-12`), `agent-agnostic/skills/dae/worktree-modes.md` (any `dae-role`/`--set-role` mention 6.2 did not already remove), `agent-agnostic/skills/dae/live.md` (`:30-32`), `agent-agnostic/skills/dae/diagnose.md` (`:11-13`), `agent-agnostic/agents/documenter.md` (`:11`), `agent-agnostic/rules/run-artifacts.md` if it names `dae-role`.
- **Change:** delete the flip bullet and every `--set-role` call; one sentence in `SKILL.md` states that roles come from the harness `agent_type`.
- **Acceptance:** `grep -rn 'set-role\|dae-role' agent-agnostic` returns nothing (`agent-agnostic/` holds no tests). Planner sweep at `07195d5` found hits in eleven files: the six in this subphase's scope (`SKILL.md`, `build.md`, `live.md`, `diagnose.md`, `worktree-modes.md`, `documenter.md`) and five hook files cleared earlier on this lane's `after:` chain (`scope-writes.sh` and `parent-tree-guard.sh` by 7.3, `smart-test.sh` by 7.5, `workflow-setup.sh` and `resolve-scratch.sh` by 7.6). `run-artifacts.md` has no hit. Positive control: the same grep before the change lists those eleven files.
- **Test oracle:** existing implementation.

### 7.8 — Identity contract tests and the role-escalation end-to-end test

- **Specs:** S22, S23
- **File scope:** `tests/l6-role-escalation-e2e.test.sh`, `tests/lane-binding-e2e.test.sh`, `tests/mark-syllabus-guard-e2e.test.sh`.
- **Facts:** `l6-role-escalation-e2e.test.sh:240-438,553-585` drive `--set-role`; `:469` mentions `--worktree none`.
- **Change:** re-express each escalation as an `agent_type` payload; drop the none-mode half of `:469`, keep the chat half.
- **Acceptance:** all three pass; every escalation that was denied before is still denied.
- **Test oracle:** existing suite, rewritten.

## Phase 8: Dev server, Antigravity, install checks and the guard audit

Items 17, 18, 26. Lane 7.

### 8.1 — workflow-dev-server limits and resolve-config escape decoding

- **Specs:** S20, S33
- **File scope:** `agent-agnostic/hooks/workflow-dev-server.sh`, `agent-agnostic/hooks/resolve-config.sh`, `tests/workflow-dev-server.test.sh`, `tests/resolve-config-precedence.test.sh`.
- **Guard edit:** yes (`resolve-config.sh` is read by every guard).
- **Facts:** the limits list is `docs/known-issues.md:197-211`. macOS `setsid`/`ps -o lstart`/`lsof` stays unverified (no macOS machine) and is recorded, not fixed. The `2>&1` item is 4.1's.
- **Change:** pre-remove parsing handles quoted paths with spaces and `bash -c "…"`; first confirm in the current Claude Code hooks docs that `PostToolUseFailure` exists (A3), and only then add a `--hook-post-failure` entry point that does the same sweep as the PostToolUse entry (wired in 9.1); record the doc evidence, or its absence, in the exit report; the orphan sweep prints one line per server it stops; the `opened` marker is written only after the opener is confirmed alive at the end of its check window; `--start` runs the ready-paths check; tests for the no-free-port and missing-`setsid` messages. `resolve-config.sh` decodes `\uXXXX` in `env` values.
- **Acceptance (red first):** one test case per change; the existing suites stay green.
- **Test oracle:** new contract tests.

### 8.2 — Antigravity wiring for workflow-dev-server

- **Specs:** S21
- **File scope:** `agent-specific/antigravity/hooks.json`, `agent-agnostic/hooks/agy-hook-adapter.sh` only if 8.2's test shows the payload does not reach the command parser, new `tests/agy-dev-server-wiring.test.sh`.
- **Guard edit:** yes (hook wiring).
- **Facts:** `hooks.json` has no `workflow-dev-server` group; entries call `~/.gemini/config/hooks/agy-hook-adapter.sh <hook>` with Antigravity tool names (`run_command` for Bash). The adapter flattens `{toolCall:{name,arguments}}` to `{tool_name, arguments, source}` (`agy-hook-adapter.sh:1-30`). `workflow-dev-server.sh` reads the command from the Claude payload shape; the F2 exclusion reason was exactly this shape difference (`generic-dev-server-hook-11-21-26.md:66`).
- **Change:** add a `workflow-dev-server` group with PreToolUse (`--hook-pre-remove`) and PostToolUse entries on `run_command`. If the adapted payload lacks `tool_input.command`, the adapter also emits `tool_input: {command: arguments.CommandLine}` (field name taken from the adapter's existing mapping).
- **Acceptance:** the test feeds an Antigravity-shaped payload through the adapter into the hook and observes the command parsed (a fixture `pnpm dev` start registers, a `rm -rf <worktree>` pre-remove stops it).
- **Test oracle:** new contract tests.

### 8.3 — install-caveman real second-run check

- **Specs:** S19
- **File scope:** new `tests/install-caveman-real.test.sh`.
- **Facts:** `setup_ran()` (`install-caveman.sh:37-47`) checks `~/.caveman/cloud.json` has a dict `modules`; the real file has `setupAgents`, `modules`, `telemetry`; the CLI is at `/home/icarus64/.local/share/pnpm/caveman`. Existing tests stub everything (`tests/install-caveman.test.sh`).
- **Change:** a test that copies the real `~/.caveman/cloud.json` into a temp `CAVEMAN_HOME`, puts the real `caveman` and `pnpm` first on PATH but wraps `caveman` in a recording shim, runs `install-caveman.sh`, and asserts the reported state is `already` and the shim saw no `setup` call. It skips with a clear message when the real CLI or `cloud.json` is absent. No network.
- **Acceptance:** passes on this machine; the skip path is exercised by a second case with an empty HOME.
- **Test oracle:** existing implementation (the real installed state is the truth).

### 8.4 — Guard wrapper and timeout audit

- **Specs:** S29
- **File scope:** new `agent-agnostic/hooks/guard-run.sh`, new `agent-agnostic/hooks/guard-audit.sh`, new `tests/guard-run.test.sh`.
- **Guard edit:** yes (wraps every guard).
- **Facts:** a timed-out `PreToolUse` guard fails open (`docs/known-issues.md:139-163`); the existing pattern is per-guard backstops (`lane-bind-on-launch.sh` exits 2 after a timed-out `builder-launch-guard.sh`, `docs/known-issues.md:369-370`).
- **Change:** `guard-run.sh <guard> [args]` reads stdin, writes `begin <guard>` to `${XDG_RUNTIME_DIR:-/tmp}/claude-guard-audit/<session_id>/<tool_use_id>`, runs the guard with the same stdin, appends `end <guard> <exit>`, and exits with the guard's code and output. `guard-audit.sh` (PostToolUse on the same matchers, and Stop) reads the file for the payload's `tool_use_id`; a `begin` with no `end` prints a loud line to the user (`systemMessage`) and to stderr (exit 2 feeds it back to the model), naming the guard and the command, and appends it to `claude-guard-audit/<session_id>/timeouts.log`. Files older than one day are pruned on each run.
- **Acceptance:** tests: a guard that exits 0 leaves begin/end and the audit is silent; a guard killed by `timeout 1` (simulating the harness) leaves begin only and the audit reports it with exit 2; the guard's own exit code and stdout pass through unchanged; a payload with no `tool_use_id` passes the guard through untouched and audits nothing (A2).
- **Test oracle:** new contract tests.

## Phase 9: Integrate, retire, record, verify

### 9.1 — settings.json wiring, permission lists and the hook-registration test

- **Specs:** S20, S33, S29, S31, S9, S2
- **File scope:** `agent-specific/claude/settings.json`, `tests/hook-registrations.test.sh`. This is the serialized integration subphase for the shared registry.
- **Guard edit:** yes (all hook wiring and the permission lists).
- **Change:**
  - `permissions.allow`: add, verbatim, `Bash(godot4 --headless:*)`, `Bash(godot4 --version)`, `Bash(GODOT_BIN=godot4 libs/scripts/run_tests.sh:*)`, `Bash(python3 -m pytest:*)`, `Bash(~/.claude/hooks/workflow-setup.sh:*)`, `Bash(~/.claude/hooks/validate-report.sh:*)`, `Bash(~/.claude/hooks/verify-scope.sh:*)`, `Bash(~/.claude/hooks/verify-run-scope.sh:*)`, `Bash(~/.claude/hooks/check-diff-hygiene.sh:*)`, `Bash(~/.claude/hooks/progress-log.sh:*)` (copied from the live `~/.claude/settings.json:70-79`).
  - Move `Bash(git push origin --delete:*)`, `Bash(git push origin -d:*)`, `Bash(git push --delete:*)`, `Bash(git push -d:*)` from `deny` to `ask` (DP-4).
  - Every `PreToolUse` guard command becomes `~/.claude/hooks/guard-run.sh ~/.claude/hooks/<guard>.sh [args]`; its timeout stays. Add `guard-audit.sh` under `PostToolUse` Bash, Write family and Agent, and under `Stop`.
  - Add `PreToolUse` matcher `AskUserQuestion` → `~/.claude/hooks/plan-gate-warning.sh` (timeout 30, not wrapped by `guard-run.sh`: it never blocks). New `PRE_ASK` TABLE row with COUNTS 1.
  - Add `PostToolUseFailure` on `Bash` → `workflow-dev-server.sh --hook-post-failure`, only if 8.1 confirmed the event and added the entry point (A3; otherwise skip and S33 is dropped as A3 says).
  - `hook-registrations.test.sh`: TABLE rows and COUNTS for every changed handler; teach its command parser to read the guard path from the wrapper's first argument so the "script exists and passes `bash -n`" assertion still checks the real guard; add the new event to the jq handler set.
- **Acceptance:** `bash tests/hook-registrations.test.sh` and `bash tests/sync-install-settings-merge.test.sh` pass; `jq` parses the file; the ten allow entries are present (`jq -r '.permissions.allow[]'` with `grep -cxF` = 10).
- **Test oracle:** existing suite, extended red first.

### 9.2 — AGENTS indexes and the hooks README

- **Specs:** S3, S24, S32
- **File scope:** `AGENTS.md`, `agent-agnostic/AGENTS.md`, `agent-agnostic/hooks/README.md`.
- **Facts:** `agent-agnostic/AGENTS.md:62` describes a two-mode push-policy that the rule never had; `:177` "dev/main branch policy"; `:203` names `push-main`.
- **Change:** index the new hooks (`guard-run.sh`, `guard-audit.sh`, `dae-run-detect.sh`, `plan-gate-warning.sh`), drop `push-main` and none mode, describe push-policy as base-branch driven with no direct pushes.
- **Acceptance:** `grep -n 'push-main\|worktree none' AGENTS.md agent-agnostic/AGENTS.md agent-agnostic/hooks/README.md` is empty (planner sweep at `07195d5`: the only hit is `agent-agnostic/AGENTS.md:203`, removed by 2.4, which precedes 9.2 through 2.5 and 9.1); every new hook file is named in `agent-agnostic/hooks/README.md`.
- **Test oracle:** existing implementation.

### 9.3 — Supersede the three retired proposals

- **Specs:** S25
- **Executor:** the orchestrator in the parent worktree (a plans-dir move, like promote), using the worktree's `agent-agnostic/hooks/plan-lifecycle.sh` (the installed copy lacks `--commit` until sync).
- **File scope:** removes `project-plans/proposals/agent-identity-write-scope-09-26-26.md`, `none-mode-parent-08-28-26.md`, `deep-analysis-skill-08-18-26.md`, `deep-analysis-skill-08-18-26.plan-review.md`.
- **Steps:** three calls, one per plan: `plan-lifecycle.sh supersede <proposal> --by <this run's plan.md path> --commit`. `supersede` checks that this plan names each plan id (it does, in Goal & scope).
- **Acceptance:** `ls project-plans/proposals` shows none of the four files; `plan-lifecycle.sh check project-plans` passes; `git status --porcelain -- project-plans` is empty.
- **Test oracle:** existing implementation.

### 9.4 — Verify the five fixed-awaiting-removal entries

- **Specs:** S27
- **File scope:** none written. Evidence goes to the exit report and the progress log for 9.5.
- **Entries and their checks** (`docs/known-issues.md` line numbers at `07195d5`):
  - `:184-190` `parent-tree-guard.sh` inert cross-repo: refuted, no code shipped. Check: the payload-`cwd` finding cited from `agentic-guard-fixes-11-05-26` 1.4 is in that completed plan; `tests/parent-tree-guard.test.sh` passes.
  - `:269-318` push-pr confirmation: `tests/confirm-check.test.sh`, `tests/push-pr-confirmation.test.sh`, `tests/push-pr-gate-refusal.test.sh` pass; but the live recorder check never passed (`:417-423`), so this entry is expected NOT to pass verification until 5.1 lands and the post-landing probe passes. Its residual-gaps text moves to `docs/pipeline.md` at 9.5.
  - `:333-342` archive empty spec: `tests/plan-lifecycle.test.sh` cases for the empty-spec refusal pass.
  - `:344-356` attribution guard marker search: `tests/no-attribution-guard.test.sh` passes, including the `merge-base` case.
  - `:358-382` builder launch binding: `tests/builder-launch-guard.test.sh` and `tests/lane-bind-on-launch.test.sh` pass; its `-w none` residual gap disappears with 7.1.
- **Acceptance:** one verdict per entry (`verified` with the passing test names, or `not verified` with what is still open).
- **Test oracle:** existing suite.

### 9.5 — Record the docs

- **Specs:** S27, S32
- **Executor:** the `documenter` at Record (builders cannot write `docs/`).
- **File scope:** `docs/known-issues.md`, `docs/changelog`, `docs/pipeline.md`, `docs/architecture.md`, `docs/workflow-dev-server.md`, `docs/README.md`.
- **Content:**
  - Remove the entries 9.4 verified; update any that failed with what is still open.
  - Remove or rewrite to "fixed" the entries this run closes: `-w none` (`:12-29`), workflow-dev-server limits (`:192-217`, keep macOS and F1 as open), `2>&1` (`:219-227`), interpreter one-liners (`:229-240`), "ready" (`:242-256`), shellcheck (`:258-267`, keep "install it" as a user step), planner routed around hooks (`:320-331`), pre-spec plans (`:384-395`), exit report with no files (`:397-401`), shell-guard false positives (`:403-407`), caveman probe (`:409-415`), answer recorder (`:417-423`, now pending the post-landing probe), force-incomplete hang (`:433-439`), stale base (`:441-447`), lane type (`:449-455`), post-install live check (`:457-463`), cleanup-merged delete (`:465-471`), auto-mode hook edits (`:473-479`), single-use confirmations (`:481-489`), builder sub-agents (`:165-182`, mitigated by 6.5 + 7.3), hook timeout fails open (`:139-163`, workaround by 8.4; the `if` narrowing half stays). Keep `branch-squash-guard.sh` `cd` gap (`:425-431`) and mark it moot by item 2's NO. Add entries for the 7.2 findings this plan did not build.
  - `pipeline.md`: push-policy, `CLAUDE_GH_AUTO_DELETE`, `guard-run.sh`/`guard-audit.sh`, `dae-run-detect.sh`, identity model, the new validator check, `--commit`.
  - `changelog`: one `## 12-14-26` (or landing date) section, one bullet per change, format per `docs/changelog:3-15`.
- **Acceptance:** each removed heading is gone (`grep -c` = 0) and each kept one appears exactly once.
- **Test oracle:** existing implementation (the shipped code is the truth each doc line is checked against at the PR gate).

### 9.6 — Full suite and hygiene

- **Specs:** S32
- **File scope:** none written.
- **Acceptance:** a baseline of every `tests/*.test.sh` at `07195d5` is recorded in the progress log before any lane runs; at the end every test passes, or matches its baseline for a test this plan does not touch. `agent-agnostic/hooks/check-diff-hygiene.sh --base main --repo-dir <parent worktree>` exits 0. `bash agent-agnostic/skills/review-plan/scripts/validate-plan.sh` on this plan passes. If `shellcheck` is installed by then, `shellcheck -S error agent-agnostic/hooks/*.sh` is clean or its findings are listed as known issues.
- **Test oracle:** existing suite.

## Post-landing checks

Run after the PR merges, `cleanup-merged` runs, and `sync-install.sh <old>..<new>` runs from the main checkout (per the rewritten `source-push-sync`), in a fresh Claude Code session so the new hook wiring is read at start. Each failure becomes a known-issues entry or a new ask; none is a reason to reopen this plan.

- **Recorder live probe (item 1, S4).** The probe in `/home/icarus64/.cache/dae/asks/dae-recorder-probe-and-squash-guard-12-13-26.md` item 1: a scratch dir with `progress-log.md`, one tagged `[confirm action=probe …]` question answered `Approve`, `cat <dir>/confirmations/probe.json`, then `confirm-check.sh --action probe … --consume` passes once and fails the second time. Also answer once through Remote Control.
- **Identity drill (item 19, S22).** Dispatch a real builder that runs a coder; confirm with a temporary payload log, or the ledger, that the coder's payload carries `agent_type: coder`, and that smart-test output does not reach it.
- **TaskStop cascade (item 25, S28).** Stop a builder that has a running packet agent; observe whether the packet agent stops.
- **Guard-hook warning renders (item 8, S10).** Open this plan in VS Code's markdown preview: the heading is large and the `[!WARNING]` alert is yellow. Then reach a plan gate with a tagged question: the `plan-gate-warning.sh` systemMessage shows in yellow in the terminal. If either does not render in colour, record it as a known issue (the text still shows).
- **Guard audit (item 26, S29).** Confirm one real `PreToolUse` payload carries `tool_use_id` (A2) by reading a wrapper stamp file after any Bash call.
- **Dev server dispatch (item 18).** A Bash `pnpm dev` in a workflow worktree registers in the dev-server registry, and a failing Bash call triggers the `PostToolUseFailure` sweep (A3).
- **User steps, not agent steps:** install `shellcheck` (`sudo apt install shellcheck`). Remove or reword the two agentic entries in the live `~/.claude/settings.json` `autoMode.soft_deny` that describe "direct push to origin/main … per its push-main skill" and the push-main branch cleanup; `sync-install.sh` cannot delete install-only keys. Update the two auto-memory notes that describe push-main (`repo-is-source-not-claude-dir.md`, `push-main-branch-delete-friction.md`).

## Risks, open questions, decision points

**Decision points: all DECIDED by the user at the plan gate on 12-14-26** (verbatim option labels in the spec's Ask of record). DP-1: rule clause plus `branch-squash-guard.sh` block ("Rule + hook block (Recommended)"). DP-4: move the four patterns to `ask` ("Move to ask"). DP-6: CHANGED from the default, keep the heading and the `[!WARNING]` callout AND print a yellow ANSI terminal warning through a hook `systemMessage` ("Also colour in terminal"; built in 6.4, wired in 9.1). DP-11: keep 6.1 ("Keep it"). DP-2, DP-3, DP-5, DP-7, DP-8, DP-9, DP-10: defaults accepted ("Accept defaults"). The options as presented are kept below for the record.

- **DP-1 Form of "no push to main or dev directly".** DECIDED 12-14-26: rule clause plus guard block ("Rule + hook block (Recommended)"). The user asked for "a no push to main or dev directly skill". Default: a clause in the always-on `push-policy` rule plus the mechanical deny in `branch-squash-guard.sh` (2.1, 2.2), because a skill only acts when invoked, while a rule plus a guard always hold (`AGENTS.md` litmus: "must always hold" is a rule, "must happen every time, mechanically" is a hook). Alternative: also add a standalone skill that explains the PR route.
- **DP-2 Hotfix escape and pushes.** DECIDED 12-14-26: default ("Accept defaults"). Default: `CLAUDE_HOTFIX_MAIN_AUTHORIZED` no longer lifts the push ban, so a hotfix also lands by PR ("all things should go through bug/feature style prs"). Alternative: keep the escape lifting the push to `main`.
- **DP-3 What triggers agentic's post-merge install sync.** DECIDED 12-14-26: default ("Accept defaults"). Default: the project rule `source-push-sync` tells the session to run it after `cleanup-merged`. Alternative: a project-scoped hook in agentic's `.claude/` that runs after `cleanup-merged`.
- **DP-4 Remote branch delete.** DECIDED 12-14-26: move all four to `ask` ("Move to ask"). `git push origin --delete` and its three variants are on the `deny` list (`settings.json:86-89`), so the main session cannot run the delete even after asking. Default: move all four to `ask`, so the permission prompt is the second check after the wizard. Alternative: keep them denied; the user deletes the branch on GitHub or by hand, and cleanup-merged only prints the command. This loosens four commands the auto-mode deny list blocks today, so it is an explicit authorization choice at this gate, not something the guard-hook authorization covers implicitly.
- **DP-5 Item 6 shape.** DECIDED 12-14-26: default ("Accept defaults"). Default: a `## Post-landing checks` section outside the syllabus and specs, surfaced by `cleanup-merged`. Alternative: a sanctioned `plan-lifecycle.sh` step that ticks a subphase in a completed plan after landing (reopens the "archived plan is closed" rule in `plan-format`).
- **DP-6 How "yellow text and big title" renders.** DECIDED 12-14-26, changed from the default: keep the `# ` heading and the `[!WARNING]` callout AND print a yellow ANSI warning through a hook `systemMessage` at the gate ("Also colour in terminal"); 6.4 builds `plan-gate-warning.sh`, 9.1 wires it. The gate opens the plan in VS Code and asks in chat; chat markdown has no colour. Default: a `# ` heading plus a GitHub `> [!WARNING]` alert, which GitHub renders amber and VS Code's preview is expected to render with an alert colour (unverified, post-landing check). Alternatives: ANSI colour through a hook `systemMessage` (unverified whether Claude Code renders ANSI there); a coloured emoji marker (conflicts with the user's no-emoji instruction).
- **DP-7 shellcheck severity.** DECIDED 12-14-26: default ("Accept defaults"). Default `error`, so existing hooks with warnings do not block every later edit. Alternative: `warning`, plus a serialized cleanup subphase across every hook (touches every lane's files, so it would have to run last).
- **DP-8 Run detection.** DECIDED 12-14-26: default ("Accept defaults"). Default: a linked worktree under the resolved workflows dir on a `<type>/<name>[-l<n>]` branch. Alternative: keep the progress-log marker and accept that deleting it turns the guards off (the superseded proposal's DP-1).
- **DP-9 How much of the agent-identity proposal to build.** DECIDED 12-14-26: default ("Accept defaults"). Default: its core (identity table, run detection, smart-test, token removal, docs, tests: 7.3-7.8), with 7.2 re-baselining the rest and recording still-live defects from its Phases 3-4 (claims parser, gate and explore identity) as known issues. Alternative: build all 22 of its subphases here.
- **DP-10 Offline fallback in workflow-setup.** DECIDED 12-14-26: default ("Accept defaults"). The user said "always fetch and start from origin/<base>". The fallback when there is no `origin` or the fetch fails (warn, then use the best local ref) is the planner's addition, so tests and offline work keep running. Alternative: fail hard.
- **DP-11 Handoff-sourced scope.** DECIDED 12-14-26: keep 6.1 ("Keep it"). Two items came from the daedalus-games session's handoff, not from the user: the builder shell-discipline rules (6.1, S30) and the `confirm-record.sh` transcript evidence behind 5.1. The caller included both. The allow rules (9.1, S31) are the user's own 12-14-26 decision. Confirm or strike 6.1.

**Assumptions not yet observed.**

- **A1** The `PostToolUse` payload's `tool_input` for `AskUserQuestion` carries `answers` after a real answer. Inferred from the transcript shape and the empty `confirmations/` dir; 5.1's fix works whether or not A1 holds, because it stops depending on `tool_input` shape. Post-landing probe.
- **A2** `PreToolUse` and `PostToolUse` payloads carry `tool_use_id`. 8.4 degrades to pass-through without it. Post-landing check.
- **A3** Claude Code 2.1.346 has a `PostToolUseFailure` event. Cited only from `docs/reports/last-5-plans-landed-09-01-26.md:282` (which cites code.claude.com hooks docs). The 8.1 builder confirms it in the current Claude Code docs before writing the entry point. If the event does not exist: 8.1 does not add `--hook-post-failure`, 9.1 adds no `PostToolUseFailure` wiring, S33 is set `dropped` at Record with `mark-spec.sh dropped S33` and a Rounds row giving the reason (event absent in Claude Code at that version), and the known-issues line "PostToolUse does not fire after a failing Bash command" stays. S20 is unaffected.
- **A4** `permissions.deny` in the source settings replaces the install's list on sync (only `allow` is unioned, per `source-push-sync.md`), so moving entries from `deny` to `ask` takes effect after sync. 9.1 checks with `tests/sync-install-settings-merge.test.sh`.
- **A5** The orchestrator may run `plan-lifecycle.sh supersede --commit` in the parent worktree without a sticky `parent-tree-guard.sh` deny, as it does for `promote` (deletions plus an immediate commit leave no uncommitted plans-dir path).
- **A6** TaskStop on a builder also stops its background packet agents. Unknown; 7.3's write backstop holds either way.

**Risks.**

- The auto-mode safety check may still refuse a coder's guard edit despite gate authorization, because the coder's context does not contain the user's wizard answer. 6.4 quotes the authorization into dispatch, but an agent's quote of the user is not the user. If a refusal happens, the builder stops and the orchestrator asks the user again for that edit.
- 7.4 changes how every write guard decides it is inside a run. A mistake there either turns enforcement off or blocks ordinary worktrees. Both directions have a test (7.4 acceptance), and 9.6 runs the full suite.
- 8.4 wraps every `PreToolUse` guard. A bug in `guard-run.sh` would affect every Bash and Write call once synced. Its tests pin pass-through of exit code and stdout byte-for-byte.
- 4.2 and 4.3 read script files named in a command. A large or binary file is skipped (size cap), which is a known gap to record.
- Live evidence for item 12 from this planning pass: the installed `pr-ready-hygiene-guard.sh` blocked the planner's own `python3 - <<'EOF'` edit of this plan because the heredoc text contained "ready"-like words; the edit was redone with the Edit tool, not routed around.
- Many lanes touch hook files whose installed copies stay old until `sync-install.sh` after merge, so this run's own sessions keep the old behaviour, including the old `pr-ready-hygiene-guard.sh` false positives.
- `smart-test.sh` is edited by two lanes (4.4 then 7.5) and `workflow-setup.sh` by two lanes (3.1/3.3 then 7.6); the `after:` edges serialize them.

## Lanes

- **Lane 1** (2.1-2.5): push-policy, branch-squash-guard, worktree-reminder, push-main removal, source-push-sync, README, sync-install and claude-install-drift text, cleanup-merged.
- **Lane 2** (3.1-3.5): plan-lifecycle, workflow-setup (first pass), plan-format, planner definitions, validate-plan.
- **Lane 3** (4.1-4.5): lane-artifact-shell-guard, pr-ready-hygiene-guard, smart-test (first pass), smart-lint.
- **Lane 4** (5.1-5.3): confirm-record, confirm-check, push-pr, validate-report, verify-scope, verify-run-scope.
- **Lane 5** (6.1-6.5): builder/coder/contract-tester, dae skill files, review-plan skill, build-dispatch.
- **Lane 6** (7.1-7.8): scope-writes, parent-tree-guard, new run-detect helper, smart-test and workflow-setup (second pass), role-flip text, identity tests. Starts with the none-mode hook removal (item 20) before the identity work (item 19).
- **Lane 7** (8.1-8.4): workflow-dev-server, resolve-config, Antigravity hooks.json and adapter, caveman real check, guard wrapper and audit.
- **Serialized, no lane:** 1.1 and 9.3 (orchestrator), 9.1 and 9.2 (integration), 9.4 and 9.6 (verification), 9.5 (documenter).

Lanes with no edge between them have disjoint file scopes. The cross-lane file reuse is ordered by `after:` edges: `smart-test.sh` (4.4 → 7.5), `workflow-setup.sh` and its test (3.1, 3.3 → 7.6), dae `SKILL.md`/`build.md` (6.2-6.4 → 7.7), `tests/push-main-plan-lifecycle.test.sh` deleted in 2.4 before 7.6 removes `--set-role`.

## Skill mapping

- `planner` (this plan), `review-plan` (gate, with the 6.4 authorization question asked by the orchestrator).
- `builder` per lane 1-7, each dispatching `coder` and `contract-tester` packets; `init-workspace` for child worktrees.
- Orchestrator (main session): 1.1, 9.3, `plan-lifecycle.sh promote --commit`, lane merge-backs, `push-pr --stage open-draft|update|finalize` into agentic `main`.
- `review-code`, `review-pr`, `review-race` if `main` moves.
- `documenter` → `document-local` at Record (9.5).
- `cleanup-merged` after the merge, then the `source-push-sync` post-merge sync and the Post-landing checks.
