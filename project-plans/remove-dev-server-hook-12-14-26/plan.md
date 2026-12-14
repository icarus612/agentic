# remove-dev-server-hook — delete the shared workflow-dev-server hook and every trace of it

# WARNING: THIS PLAN EDITS GUARD HOOKS

> [!WARNING]
> **Authorization required at the plan gate.** The subphases below edit harness hook wiring or delete a wired hook script. Authorize them up front, or strike the subphase.
>
> - **1.1** `agent-specific/claude/settings.json` (the `hooks` block: removes one PreToolUse Bash entry, one PostToolUse Bash entry, and the whole PostToolUseFailure group)
> - **1.2** `agent-specific/antigravity/hooks.json` (Antigravity hook wiring: removes the `workflow-dev-server` group)
> - **1.3** deletes `agent-agnostic/hooks/workflow-dev-server.sh` (the wired hook script itself)
> - **2.1** `agent-agnostic/hooks/README.md` (text only, under a hooks dir)

## Phase syllabus
- [ ] Phase 1: Unwire and delete the hook
  - [ ] 1.1: Remove the Claude settings wiring and its registration-test rows
  - [ ] 1.2: Remove the Antigravity wiring and keep the generic adapter test
  - [ ] 1.3: Delete the hook script and its contract test      (after: 1.1, 1.2)
  - [ ] 1.4: Neutral key in the resolve-config brace-value test cases
- [ ] Phase 2: Indexes
  - [ ] 2.1: Hooks README section and the agent-agnostic AGENTS index      (after: 1.3)
- [ ] Phase 3: Record
  - [ ] 3.1: Docs root updates and changelog entry      (after: 2.1, 1.4)
- [ ] Phase 4: Verify
  - [ ] 4.1: Repo-wide trace sweep, affected tests, plan and hygiene checks      (after: 3.1)

## Goal & scope

Remove the shared `agent-agnostic/hooks/workflow-dev-server.sh` entirely. The user called it a weak, half-done version ("Remove the existing week version though too", spec Ask of record). The ask's interpretation item 3 is this run. Requirements are `S1`–`S10` in the sibling spec.

**In:**
- the script;
- its Claude wiring (three entries) and Antigravity wiring (one group);
- its contract test, and the dev-server cases of the Antigravity wiring test;
- the registration-test rows that list it;
- the `CLAUDE_DEV_SERVER_*` key used as sample data in two resolve-config test cases;
- the hooks README section and config table, and the `agent-agnostic/AGENTS.md` mention;
- the docs page, plus mentions in `docs/README.md`, `docs/pipeline.md` and `docs/known-issues.md`;
- exact post-landing steps that carry the removal to the live install and stop orphaned servers.

**Out:**
- **Any replacement.** The container-based per-worktree runtime is a separate proposal (`feature/worktree-containers`). Nothing here plans, stubs or names a successor mechanism.
- **Other repos.** mythic-made removes its own copy of the hook, its wiring, rule and docs in its own run E (`hotfix/shared-dev-server` in mythic-made). This run touches nothing outside the agentic repo.
- **Historical records.** `project-plans/completed/` (for example `generic-dev-server-hook-11-21-26.md`, `backlog-triage-12-14-26.md`) and the existing `docs/changelog` lines stay byte-identical. The changelog only gains a new entry.
- **`resolve-config.sh`.** It has no `CLAUDE_DEV_SERVER_*` handling (`git grep` finds no `CLAUDE_DEV_SERVER` in it). Its string- and brace-aware env scanner came in with the hook (`git show a861ce5 -- agent-agnostic/hooks/resolve-config.sh`) but is generic: every `CLAUDE_*` key goes through it. It stays unchanged (S6).
- **`sync-install.sh`.** No code change. Its range mode already propagates file deletions, and the settings-merge gap is handled by a hand step (see Post-landing checks).

Supersedes no plan.

## Stack & MAJOR versions

- Not a runtime project: no manifest or lockfile (`docs/README.md:47-50`, "No manifest, lockfile, or build system"). The code is Bash under `agent-agnostic/hooks/` plus `tests/*.test.sh` contract suites, run as `bash tests/<name>.test.sh`.
- JSON is checked in tests with `jq` (`tests/hook-registrations.test.sh:82,91`) and `python3 -I` (`tests/agy-dev-server-wiring.test.sh:56-68`). `sync-install.sh`'s settings merge needs `python3` (`sync-install.sh:161-197`).
- Shell tool variants: `grep` may be ugrep and `awk` may be mawk (`shell-discipline` rule). Assert on output content, and check each search's exit status.

## Conventions to enforce

- **Source, not install.** Edit only this repo. `~/.claude/` and `~/.gemini/config/` change only through `sync-install.sh` after the merge, plus the documented hand step (`.claude/rules/source-push-sync.md`).
- **Hook wiring changes go together with `tests/hook-registrations.test.sh`.** The TABLE and COUNTS rows (`:31-71`) and the section-5 `unscoped` rows (`:155-178`) must match `settings.json` exactly. Section 2's total-count check (`:121-122`) fails on any stray handler.
- **Builders cannot write the docs root.** `scope-writes.sh:182-190` denies the plans and docs roots to `builder`/`coder`/`contract-tester`. So `docs/**` changes belong to the `documenter` at Record (3.1), as in `backlog-triage-12-14-26` 9.5. `AGENTS.md` files and `agent-agnostic/hooks/README.md` are outside the docs root, so they are builder-writable (2.1).
- **Delete, don't deprecate.** No stub script, no "removed" placeholder section, no compatibility entry (user CLAUDE.md: "NO keeping old and new code together").
- **Minimal comments.** No comment in any edited test explains the removal (`minimal-code-comments` rule). The changelog carries the why.
- **Test scope: affected-only** (`test-scope` rule). Never run the full suite. This repo has no native affected mode and no selector, so each subphase names its exact test files, which are the only suites that reference the changed files. The planner's sweep at `64df38b` found the references: `git grep -l -e workflow-dev-server -e CLAUDE_DEV_SERVER -e hooks.json -- tests` finds `agy-dev-server-wiring`, `hook-registrations`, `resolve-config-precedence`, `workflow-dev-server`; `tests/statusline.test.sh` only names the product "antigravity". `tests/spec-format.test.sh` reads `agent-agnostic/AGENTS.md`, so it is affected by 2.1. Exit reports carry `ran:` / `skipped:` lines.
- **No attribution trailers** in any commit or PR body.
- **Stage named paths** only. Never `git add -A` (`shell-discipline`).

## Phase 1: Unwire and delete the hook

Serial, one lane. The four subphases touch disjoint files. Still, 1.3's deletion is only safe after 1.1 and 1.2 unwire the script: `hook-registrations.test.sh` section 8 (`:191-204`) fails on any wired script that is missing. The whole change is small enough that a second builder would cost more than it saves.

### 1.1 — Remove the Claude settings wiring and its registration-test rows

- **Specs:** S2, S4
- **File scope:**
  - `agent-specific/claude/settings.json`
  - `tests/hook-registrations.test.sh`
- **Facts (at `64df38b`):**
  - `settings.json:175` holds the PreToolUse Bash entry `~/.claude/hooks/guard-run.sh ~/.claude/hooks/workflow-dev-server.sh --hook-pre-remove` (timeout 30). It is the last of that group's handlers.
  - `:257` holds the PostToolUse Bash entry `~/.claude/hooks/workflow-dev-server.sh` (timeout 90), between `parent-tree-guard.sh` and `guard-audit.sh`.
  - `:325-336` holds the whole `PostToolUseFailure` key, whose only group is the Bash `--hook-post-failure` entry.
  - In the test, `:25` (`POST_FAIL`), `:37`, `:48` and `:53` are TABLE rows, and `:63-71` are COUNTS (`PRE_BASH` 7, `POST_BASH` 3, `POST_FAIL` 1). `:159-161` are the `unscoped` rows.
- **Change:**
  - Delete the three handler objects from `settings.json`. Remove the `PostToolUseFailure` key entirely; do not leave an empty list (decision point DP-3).
  - In the test, drop the three TABLE rows and the three `unscoped` rows. Set COUNTS `PRE_BASH` to 6 and `POST_BASH` to 2. Drop the `POST_FAIL` COUNTS row and the now-unused `POST_FAIL` variable.
  - Keep `"PostToolUseFailure"` in the jq `IN(...)` event filter at `:93`. It is harmless with no such key, and it keeps any future failure hook counted by the total-count check.
- **Pattern to follow:** `backlog-triage-12-14-26` 9.1, which paired the settings and test edits the same way.
- **Acceptance:**
  - `jq . agent-specific/claude/settings.json` exits 0.
  - `jq -r '.. | strings | select(test("workflow-dev-server"))' agent-specific/claude/settings.json` prints nothing. Positive control: the same jq with `test("guard-run")` prints at least one line.
  - `jq 'has("hooks") and (.hooks | has("PostToolUseFailure") | not)' agent-specific/claude/settings.json` prints `true`.
  - `git diff main -- agent-specific/claude/settings.json` shows only removals: the three handler objects, the `PostToolUseFailure` key, and the commas they need.
  - `bash tests/hook-registrations.test.sh` ends `N passed, 0 failed`.
- **Test oracle:** existing suite (the registration contract, with rows updated to the new wiring).
- **Tests:** `bash tests/hook-registrations.test.sh`.

### 1.2 — Remove the Antigravity wiring and keep the generic adapter test

- **Specs:** S3, S5
- **File scope:**
  - `agent-specific/antigravity/hooks.json`
  - `tests/agy-dev-server-wiring.test.sh` (deleted)
  - `tests/agy-hook-adapter.test.sh` (new, via `git mv`)
- **Facts:**
  - `hooks.json:95-118` is the `workflow-dev-server` group (PreToolUse and PostToolUse on `run_command`). The other nine top-level keys are `claude-compatibility-shim`, `permissions`, `allow-workflow-cleanup`, `branch-squash-guard`, `post-tool-checks`, `session-start`, `scope-writes`, `workflow-diff-check` and `stop-notifier` (python key dump at `64df38b`).
  - Nothing else under `agent-specific/antigravity/` names the hook. The other files are `rules/clean-code.md`, `rules/strict-types.md` and four skill dirs, and the repo-wide `git grep` has no hit there.
  - `tests/agy-dev-server-wiring.test.sh` has three sections. Section (a), `:64-98`, tests the hooks.json group. Section (b), `:100-134`, runs the real hook through the adapter. Section (c), `:136-169`, is a generic adapter contract through a recording stub: `tool_input.command`, cwd lifted from `arguments.Cwd`, `tool_name` and `arguments` preserved, extra args forwarded, and the no-Cwd/no-args case.
  - It is the only test of `agent-agnostic/hooks/agy-hook-adapter.sh` (`git grep -l agy-hook-adapter -- tests`).
- **Change (default per DP-1):**
  - Delete the `workflow-dev-server` key from `hooks.json`.
  - `git mv tests/agy-dev-server-wiring.test.sh tests/agy-hook-adapter.test.sh`. Delete sections (a) and (b), the `HOOK` variable, the `SPID` cleanup, and the helpers only they use (`wait_until`, `alive`, `dead`, `has_file`, `jq_get`, if unused).
  - Keep section (c) unchanged except one point: `$WT` came from (b). Replace it with a scratch dir, for example `"$SCRATCH/wt"` created by `mkdir -p`.
  - Add one hooks.json check: the file parses and has no `workflow-dev-server` key. The header line names the adapter, not the hook.
- **Pattern to follow:** the surviving section (c) itself. Keep its PASS/FAIL helpers and summary line.
- **Acceptance:**
  - `python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(sorted(d))' agent-specific/antigravity/hooks.json` prints the nine keys above and no `workflow-dev-server`.
  - `git diff main -- agent-specific/antigravity/hooks.json` shows only that group's removal and its comma.
  - `git grep -n -e workflow-dev-server -e dev-server -e CLAUDE_DEV_SERVER -- agent-specific tests/agy-hook-adapter.test.sh` prints nothing (exit 1). Positive control: `git grep -c agy-hook-adapter -- tests/agy-hook-adapter.test.sh` is at least 1.
  - `bash tests/agy-hook-adapter.test.sh` ends `failed: 0` and reports at least the seven section (c) assertions as PASS.
- **Test oracle:** existing suite (section (c) is kept assertion-for-assertion; only its fixture path changes).
- **Tests:** `bash tests/agy-hook-adapter.test.sh`.

### 1.3 — Delete the hook script and its contract test

- **Specs:** S1, S4
- **File scope:**
  - `agent-agnostic/hooks/workflow-dev-server.sh` (deleted)
  - `tests/workflow-dev-server.test.sh` (deleted)
- **Facts:** the script is 640+ lines, added in `a861ce5` and extended in `cc4f916` (`git log -- agent-agnostic/hooks/workflow-dev-server.sh`). The test exercises only that script (`tests/workflow-dev-server.test.sh:7`).
- **Change:** `git rm` both files.
- **Acceptance:**
  - Both paths are absent: `test ! -e` succeeds for each.
  - `bash tests/hook-registrations.test.sh` still passes. Its section 8 proves no wired script is missing.
  - `git grep -n -e workflow-dev-server -e CLAUDE_DEV_SERVER -- agent-agnostic/hooks ':!agent-agnostic/hooks/README.md'` prints nothing (exit 1). Positive control: `git grep -c guard-run -- agent-agnostic/hooks` hits.
- **Test oracle:** existing suite.
- **Tests:** `bash tests/hook-registrations.test.sh`. Record `skipped: tests/workflow-dev-server.test.sh -> deleted with the hook`.

### 1.4 — Neutral key in the resolve-config brace-value test cases

- **Specs:** S6
- **File scope:** `tests/resolve-config-precedence.test.sh`
- **Facts:**
  - Case 21 (`:782-790`) and case 28 (`:869-877`) use `CLAUDE_DEV_SERVER_CMD` only as sample data. They test that a value with braces and spaces (`serve --port {port}`) resolves, and that a sibling key after it resolves.
  - `resolve-config.sh` itself has no dev-server knowledge (`git grep -n CLAUDE_DEV_SERVER -- agent-agnostic/hooks/resolve-config.sh` is empty, exit 1). The same pattern hits the test file, which is the positive control.
- **Change:** rename the key in both cases to a neutral name, `CLAUDE_TEST_BRACE_VALUE`. Keep the value `serve --port {port}` and every assertion label and expectation unchanged (DP-2).
- **Acceptance:**
  - `git grep -n CLAUDE_DEV_SERVER -- tests/resolve-config-precedence.test.sh` prints nothing (exit 1).
  - `git diff main -- agent-agnostic/hooks/resolve-config.sh` is empty.
  - `bash tests/resolve-config-precedence.test.sh` ends `N passed, 0 failed` with the same N as on `main`. The builder records the `main` count first.
- **Test oracle:** existing suite.
- **Tests:** `bash tests/resolve-config-precedence.test.sh`.

## Phase 2: Indexes

### 2.1 — Hooks README section and the agent-agnostic AGENTS index

- **Specs:** S7
- **File scope:**
  - `agent-agnostic/hooks/README.md`
  - `agent-agnostic/AGENTS.md`
- **Facts:**
  - `README.md:120-162` is the whole `### workflow-dev-server.sh` section: wiring JSON, modes, "Inert when unset", the `CLAUDE_DEV_SERVER_*` table (`:147-154`), state, pid-reuse guard, CLI modes, and the link to `docs/workflow-dev-server.md`. It ends just before `### guard-run.sh` (`:164`).
  - `agent-agnostic/AGENTS.md:183-188` ends the global-hooks sentence with "…`plan-gate-warning.sh` (…; never blocks), and `workflow-dev-server.sh` (…, inert without `CLAUDE_DEV_SERVER_CMD`). Configured by…".
  - The root `AGENTS.md` has no mention (repo-wide grep).
- **Change:**
  - Delete the README section, from its heading up to the `### guard-run.sh` heading.
  - Rewrite the AGENTS sentence so `plan-gate-warning.sh` is the last item, joined by "and". Keep "Configured by `CLAUDE_HOOKS_*` env vars — see …" unchanged.
- **Pattern to follow:** neighbouring README sections and the existing AGENTS list punctuation.
- **Acceptance:**
  - `git grep -n -e workflow-dev-server -e CLAUDE_DEV_SERVER -e 'dev server' -- agent-agnostic/hooks/README.md agent-agnostic/AGENTS.md AGENTS.md` prints nothing (exit 1). Positive control: `git grep -c guard-run.sh -- agent-agnostic/hooks/README.md` hits.
  - Every markdown link in the README still resolves: no link points at `docs/workflow-dev-server.md`.
- **Test oracle:** existing implementation (text checked against the shipped wiring).
- **Tests:** `bash tests/spec-format.test.sh`. It is the only suite that reads either file: `git grep -l -e hooks/README.md -e agent-agnostic/AGENTS.md -- tests` returns only it at `64df38b`. It reads `agent-agnostic/AGENTS.md` for row order (`tests/spec-format.test.sh:10,148`).

## Phase 3: Record

### 3.1 — Docs root updates and changelog entry

- **Specs:** S8
- **Executor:** the `documenter` (`document-local`) at Record. Builders are denied the docs root (`scope-writes.sh:182-190`).
- **File scope:**
  - `docs/workflow-dev-server.md` (deleted)
  - `docs/README.md`
  - `docs/pipeline.md`
  - `docs/known-issues.md`
  - `docs/changelog`
- **Content (line numbers at `64df38b`):**
  - Delete `docs/workflow-dev-server.md`.
  - `docs/README.md:42`: drop the map row. `:50`: the suite count reads 74 but `ls tests/*.test.sh | wc -l` is 77 at `64df38b`. Set it to the post-run count with that same command (76 under DP-1's default; DP-4).
  - `docs/pipeline.md:329-332`: delete the `workflow-dev-server.sh` bullet.
  - `docs/known-issues.md:176-190`: delete the "workflow-dev-server hook limits" entry. Its one generic point moves into a short standalone entry: `resolve-config.sh` decodes `\uXXXX` escapes with `awk`, verified under mawk only. Source: `agent-agnostic/hooks/resolve-config.sh`; status: no plan. Its macOS, live-dispatch and F1 points die with the hook.
  - `docs/known-issues.md:303`: delete the "Dev server dispatch (S33)" bullet from the backlog-triage post-landing list. It is moot now.
  - `docs/changelog`: one new bullet under the landing-date section, in the format of `docs/changelog:3-30`. It names the removed script, wiring, tests and docs, the reason (the user judged it a half-done version; a container-based replacement is a separate proposal), and the post-landing hand step. Existing lines stay unchanged, including `:25`, which describes the hook's last changes.
- **Acceptance:**
  - `git diff main -- docs/changelog` shows additions only.
  - `git diff main --stat -- project-plans/completed` is empty.
  - `git grep -n -e workflow-dev-server -e CLAUDE_DEV_SERVER -- docs ':!docs/changelog'` prints nothing (exit 1). Positive control: the same grep on `docs/changelog` hits.
  - `grep -c 'workflow-dev-server hook limits' docs/known-issues.md` is 0, and the new resolve-config heading appears exactly once.
- **Test oracle:** existing implementation (each doc line is checked against the shipped tree at the PR gate).

## Phase 4: Verify

### 4.1 — Repo-wide trace sweep, affected tests, plan and hygiene checks

- **Specs:** S9, S10
- **Executor:** the orchestrator's integration pass after Record, on the parent worktree. The PR gate re-checks it.
- **File scope:** none written. Evidence goes to the progress log `Tests` section.
- **Checks:**
  - **Sweep (S9).** `git -C <parent> grep -n -I -e workflow-dev-server -e CLAUDE_DEV_SERVER -- . ':!project-plans/completed' ':!docs/changelog' ':!project-plans/remove-dev-server-hook-12-14-26' ':!project-plans/proposals/remove-dev-server-hook-12-14-26*'` prints nothing and exits 1, not 128.
  - **Sweep positive controls.** Without the last two excludes, the same command hits this plan, which proves the pattern and pathspecs work. The same pattern over `project-plans/completed` also hits. The sweep covers `tool-based/`. That tree has no hit at `64df38b` (exit 1), and its positive control is `git grep -c svelte -- tool-based`.
  - **Affected tests, run once each at the parent HEAD:**
    - `bash tests/hook-registrations.test.sh`
    - `bash tests/agy-hook-adapter.test.sh`
    - `bash tests/resolve-config-precedence.test.sh`
    - `bash tests/spec-format.test.sh`
  - **Skipped tests:** `tests/guard-run.test.sh` (it tests the wrapper script, which is unchanged; it reads no settings file, per `grep -n settings tests/guard-run.test.sh` being empty) and `tests/sync-install-settings-merge.test.sh` (`sync-install.sh` is unchanged). Record each with a `skipped:` line. Never run the full suite (`test-scope`).
  - **Hygiene and plan checks:** `agent-agnostic/hooks/check-diff-hygiene.sh --base main --repo-dir <parent>` exits 0. `bash agent-agnostic/skills/review-plan/scripts/validate-plan.sh <plan.md>` prints `OK`.
  - **S10:** this plan's `## Post-landing checks` has the three step groups (install deletion, live settings hand removal, orphan servers) with literal commands.
- **Acceptance:** every check above holds, with each `ran:` line `-> pass`.
- **Test oracle:** existing suite.

## Risks, open questions, decision points

- **DP-1 — `tests/agy-dev-server-wiring.test.sh`.**
  - **(A, default)** Keep its generic section (c) as `tests/agy-hook-adapter.test.sh`. It is the only test of `agy-hook-adapter.sh`, which still wraps the other nine Antigravity groups.
  - **(B)** Delete the whole file, as the ask's "remove every trace" could be read. This leaves the adapter untested.
- **DP-2 — resolve-config test cases 21 and 28.**
  - **(A, default)** Rename the sample key to `CLAUDE_TEST_BRACE_VALUE`, so the repo-wide grep is clean and coverage of brace-bearing values is kept.
  - **(B)** Leave them. The key is only sample data, but the S9 sweep would then need a third exclude.
- **DP-3 — the live `PostToolUseFailure` entry.**
  - Verified against the merge code (`sync-install.sh:165-172`). Dicts merge per key, lists and scalars take the source value, and install-only keys are kept. So the PreToolUse and PostToolUse handler lists are replaced by the source lists, and those two entries leave the live file on their own. `hooks.PostToolUseFailure` would be install-only once the source drops it, so it survives.
  - **(A, default)** Drop the key from the source, and hand-remove the live entry with the post-landing jq step below.
  - **(B)** Keep `"PostToolUseFailure": []` in the source, so the merge itself empties the live list. No hand step is needed, but an empty placeholder key stays in the source.
- **DP-4 — the `docs/README.md` suite count.** It is already stale (74 against 77 at `64df38b`).
  - **(A, default)** Correct it at Record with the computed count.
  - **(B)** Change only what this run removed (74 to 73) and leave the drift alone.
- **Risk — a live session after the sync.** Claude Code reads hook config at session start. A session that was running when `sync-install.sh` deleted the installed script still has the old entries. `guard-run.sh` then runs `bash <missing>` (`guard-run.sh:32-37`), which gives a non-blocking exit 127 hook error on every Bash call, and on every failing Bash call before the hand step. Mitigation: start a fresh session after the post-landing steps.
- **Risk — servers owned by mythic-made's own copy.** mythic-made's local hook writes the same `.artifacts/dev-server.pid` file (`docs/workflow-dev-server.md`, "Coexistence"). Until its run E lands, a pid file in a mythic-made worktree may belong to that still-wired hook. The orphan step stops such a server only when its worktree is gone.
- **Assumption (unverified):** no live server is running now. On 12-14-26, `find ~/repos -maxdepth 6 -path '*/.artifacts/dev-server.pid'` returned nothing, and `~/.local/state/dae/dev-servers` does not exist. mythic-made was not found under `~/repos` at that depth, so the post-landing search is broader.
- **Assumption (unverified):** Antigravity reads `~/.gemini/config/hooks.json` fresh at its next start. The sync copies that file whole (`sync-install.sh:216-219`, only `settings.json` merges), so the group leaves the live copy without a hand step.

## Skill mapping

- `planner` writes this plan. `review-plan` is the gate, and the orchestrator asks the guard-hook authorization question for 1.1, 1.2, 1.3 and 2.1.
- One `builder` runs lane 1 (subphases 1.1–1.4 and 2.1), dispatching `coder` and `contract-tester` packets. `init-workspace` runs in its child worktree.
- The orchestrator handles `plan-lifecycle.sh promote --commit`, the merge-back, the 4.1 integration pass, and `push-pr --stage open-draft|update|finalize` into agentic `main`.
- `review-code` and `review-pr` are the gates; `review-race` runs if `main` moves.
- `documenter` runs `document-local` at Record (3.1).
- `cleanup-merged` runs after the merge, then the `source-push-sync` step 3 sync and the Post-landing checks below.

## Post-landing checks

Run these after the PR merges and `cleanup-merged` runs, from the main checkout on `main`. Each failure becomes a `docs/known-issues.md` entry or a new ask. None reopens this plan.

- **Install deletion (S10a).** Record the old tip as `old=$(git rev-parse HEAD)` before `git pull`, and the new tip as `new=$(git rev-parse HEAD)` after it. Then run `agent-agnostic/hooks/sync-install.sh "$old..$new"` (range mode, both targets by default; `sync-install.sh:97-99`).
  - Never use a bare or `--full` run here: a full reconcile cannot delete files (`sync-install.sh:58-63`).
  - Expect four output lines: `DELETED (claude): hooks/workflow-dev-server.sh`, `DELETED (agy): hooks/workflow-dev-server.sh`, `MERGED (claude): settings.json`, `SYNCED (agy): hooks.json`.
  - Then `ls ~/.claude/hooks/workflow-dev-server.sh ~/.gemini/config/hooks/workflow-dev-server.sh` must fail with "No such file" for both. Positive control: `ls ~/.claude/hooks/guard-run.sh` succeeds.
  - `jq 'has("workflow-dev-server")' ~/.gemini/config/hooks.json` prints `false`.
- **Live settings hand removal (S10b, user step: it edits the live harness `hooks` block).** The merge keeps the install-only `PostToolUseFailure` key (DP-3).
  - Back up: `cp ~/.claude/settings.json ~/.claude/settings.json.bak-remove-dev-server`.
  - Then run:
    ```
    jq '.hooks.PostToolUseFailure |= ((. // []) | map(.hooks |= map(select((.command // "") | test("workflow-dev-server") | not))) | map(select(.hooks | length > 0))) | if (.hooks.PostToolUseFailure | length) == 0 then del(.hooks.PostToolUseFailure) else . end' ~/.claude/settings.json > ~/.claude/settings.json.tmp
    ```
  - Check that `jq . ~/.claude/settings.json.tmp` exits 0, then `mv ~/.claude/settings.json.tmp ~/.claude/settings.json`.
  - Verify: `jq -r '.. | strings | select(test("workflow-dev-server"))' ~/.claude/settings.json` prints nothing. Positive control: the same jq with `test("guard-run")` prints lines.
  - `agent-agnostic/hooks/sync-install.sh --check --claude` reports no `STALE (claude): settings.json`.
- **Orphaned servers (S10c).**
  - List candidates: `find "$HOME" -xdev -path '*/.artifacts/dev-server.pid' -not -path '*/node_modules/*' 2>/dev/null`, and `ls "${XDG_STATE_HOME:-$HOME/.local/state}/dae/dev-servers" 2>/dev/null`. Positive control for the find: `find "$HOME/repos" -xdev -path '*/.git/HEAD' -print -quit` prints a path.
  - For each pid file: line 1 is the pid, line 2 the start time. Treat it as a live orphan only if `ps -o lstart= -p <pid>` prints exactly line 2. This is the hook's own pid-reuse guard (`workflow-dev-server.sh:89`, removed by this run, at `64df38b`).
  - Skip a live server whose worktree is a mythic-made worktree that still exists; mythic-made's own hook owns it until its run E lands. Stop every other live orphan with `kill -TERM -- -<pid>`. It was started under `setsid`, so the pid is its process group. After a few seconds, `kill -KILL -- -<pid>` if `kill -0 -- -<pid>` still succeeds.
  - Then remove its `dev-server.{pid,url,log,opened}` files and the registry dir.
  - Report each pid stopped, or "none found".
- **Fresh session.** Start a new Claude Code session. One successful and one failing Bash call show no hook error naming `workflow-dev-server.sh` and no `dev-server` system message.
