# dae rundown (low-level reference)

## Question as asked

**12-19-26 — the ask** — give me a detailed low level rundown of the whole dae skill as its own /dae analysis. also i want to make sure that speeding up builds/builder lanes is on our list of things for the planner to plan. I also want an overview of our current "spec driven processes" to make sure we are properly using/passing specs between agents, and lastly i want to make it so that the way you respond to me is done in a spec sort of way. when the Type of run being run changes i want it to require an ask, and i want that ask to be displayed as a 2 screen wizard. first just asks is switching to run type [type] acceptable now? and the second showing the full run perameters you plan oun useing listed out as a table. i want this to be a REQUIREMENT there should be a type and settings vars in artifacts that only one type of agent can run that only the orchestrater can call and it will have a hook guard on it for the wizard comfemation prompt. these files will be readable but not rightable dae and any agent being run. these files, mixed with agent type will dictacte what hooks are run and where. would this simplify our current structure? i want SIMPLIFICATION plans like the one just mentioned (it can be different than this as long as it keeps core functionality/ideas while simplifying archatecture and speeding up run times) hook and builder startup time are our biggest killer i would assume (also do more analysis on where our run speed goes, ignore idle prompt screens in that, as thats just me stepping away and working afk, i want to know where feature run speed gets hit hardest bottle necked. i wan tto fix this without breaking our guards or async style). capture everthing being asked here break it into items to do, and make sure builders and analysis are run in parallel

## Method

- Run type: analyze. Explore depth: deep. Rigor: low, so one focused reader covered this part and there was no committee. No `accepted.md` exists for this report.
- Code and real artifacts were trusted. Docs were not trusted as ground truth. Where a skill document and a script disagree, the script wins. The disagreements are listed in Findings, section F.
- Source: the explore map `.artifacts/explore-map-dae-rundown-12-19-26.md`, written against `main` at 88d24e9 on 12-19-26. This report adds no claims of its own.
- Coverage limits stated by the source file:
  - Read in full: every file under `dae/`, every file under `agents/`, every skill `SKILL.md`, and the settings wiring.
  - Read only as headers and entry/exit paths, not every line: `branch-squash-guard` (1023 lines), `smart-lint` (1117), `smart-test` (952), `plan-lifecycle` (1034), `base-race-check` (448), `resolve-type` (612), `lane-artifact-shell-guard` (580), `look-only-shell-guard` (709), `parent-tree-guard` (494), `pr-ready-hygiene-guard` (528), `art-approval-guard` (758), `check-diff-hygiene` (273). Statements about their internals are limited to that.
  - The trace assumes type `feature` with the row `{pipeline: build, explore: auto, rigor: low, against: optional, ship: publish, planner: plan-feature, branch: feature/, patience: 3}` (`skills/dae/workflows.yaml:25`), `CLAUDE_DOCS_PUBLISH` unset, no `--plan`, no `--against`, a fresh worktree, no revision loops, no kickbacks, and a base branch that does not move.
- Path shorthand: paths are relative to `agent-agnostic/` unless prefixed `agent-specific/`. `SK` = `skills/dae/SKILL.md`, `BU` = `skills/dae/build.md`, `BD` = `skills/dae/build-dispatch.md`, `PP` = `skills/push-pr/SKILL.md`, `SET` = `agent-specific/claude/settings.json`.
- Marks used in the trace: **E** essential work, **B** bookkeeping, **G** guard.

## Findings

The organization inside this section is free; the fixed frame is the five titled sections. Every item below points to section 4 (Evidence) by the anchors given inline, which are the same anchors the section 4 table repeats.

### A. Trace of one `feature` run, `/dae <ask>` to merged PR (36 steps)

Hooks named per step are only the ones with real work there. The always-on per-call hooks are in section D.

**Phase A: route and setup**

1. **Parse flags** (SK:14-45). Main session (opus, SK:6). Reads SK. **B**
2. **`resolve-type.sh feature ...`** (SK:86-93; script `hooks/resolve-type.sh`, 612 lines). Main. Reads `skills/dae/workflows.yaml` (its only reader). Writes nothing; prints `KEY=value` lines (TYPE, PIPELINE, EXPLORE, RIGOR_*, AGAINST_COUNT, SHIP, PATIENCE, PLANNER, BRANCH). A non-zero exit means stop. Hook: PostToolUse Bash `dae-run-record.sh` parses the command string and stdout, writes the run record `${XDG_RUNTIME_DIR:-/tmp}/dae-run/<session_id>` (`TYPE..., MODE=building, REPO=`) and seeds `<record>.baseline` (a hash of each dirty file, `agent-specific/claude/hooks/dae-run-record.sh:101-119`). **E** (resolution) and **G** (the record only feeds guards, see item 5-O).
3. **Resolve docs dir**: `resolve-config.sh CLAUDE_DOCS_DIR --default /docs --expect path`, then `CLAUDE_DOCS_PUBLISH` (SK:125). Main. Reads `<project>/.claude/settings.local.json`, `settings.json`, `~/.claude/settings.json`. Writes nothing. **B**
4. **`workflow-setup.sh --type feature --name <slug>`** (SK:125, `worktree-modes.md:7`; allow-listed at SET:74). Main. Reads the settings chain and runs `git fetch origin <base>`. Writes: the worktree `<workflows-dir>/<name>/` on branch `feature/<name>`; `.gitignore` entries `.workflows/` and `.artifacts/` in the main checkout (`workflow-setup.sh:105-122`); `<wt>/.artifacts/{contracts,reports}/`; and the `<wt>/.artifacts/progress-log.md` seed (`workflow-setup.sh:204-215`). Prints `WORKTREE:/BRANCH:/BASE:/REUSED:/RUNDIR:`. Hook: `dae-run-record.sh` (setup act) appends `WORKTREE=` to the run record. **E**
5. **Seed progress log** (SK:125, "Seed it with an initial progress-log.md"). The file already exists from step 4. `progress-log.sh --init` refuses an existing file (exit 1). See item 5-A. **B**
6. **`cd` into the parent worktree** (`worktree-modes.md:3`). From here `scope-writes.sh`, `parent-tree-guard.sh`, `workflow-diff-check.sh` and `builder-launch-guard.sh` find the run by walking up to a worktree whose `.artifacts/progress-log.md` exists (`dae-run-detect.sh` `dae_worktree_kind`, `dae_main_marker`). **G**

**Phase B: plan**

7. **Write ask file** (SK:129: the ask travels as a PATH). Main. For `feature` the document does not name the file; `live` names `<run-dir>/asks/<n>.md` (`live.md:20`). The main session's allow-list does not include an arbitrary ask file (the `scope-writes.sh` orchestrator branch allows only `*-review.md`, `sync-report.md`, `explore-map-*.md` and committee files). Open question: where a `build` run's ask file may be written. `build.md:9` says "the path to the file holding that ask verbatim" without naming a location. **B** (document gap)
8. **Spawn `planner`** (BU:9; `agents/planner.md`, model opus) with the ask path, the type and the worktree path. In the same message, **invoke the `init-workspace` fork** for the parent worktree (BU:9, sonnet fork). Hooks: PreToolUse Agent `builder-launch-guard.sh` (exits at once, subagent_type is not builder); PostToolUse Agent `lane-bind-on-launch.sh` (same early exit) and `guard-audit.sh`. `init-workspace` is a Skill call, so no Agent-matcher hooks fire. **E**
9. **Planner works** (planner.md:11-33, `planner/plan-feature.md`). Reads the docs root (resolve-config), manifests and files; may fan out Explore agents or fork `explore` (writes `<run-dir>/explore-map-<scope>-<date>.md`, `explore/SKILL.md:26`). Writes `<plans-dir>/proposals/<slug>-MM-DD-YY.md` and `.spec.md`; may write `proposals/unfinished-items.md` and `.gitattributes`. Hooks on every Write/Edit by the planner: PreToolUse `branch-squash-guard`, `scope-writes` (planner branch: plans dir, explore map and committee files only), `art-approval-guard`; PostToolUse `smart-lint`, `smart-test`, `claude-install-drift`, `parent-tree-guard`, `guard-audit`. Returns an envelope (artifacts: plan path, spec path). **E**
10. **Join `init-workspace`** (SK:129, BU:9). Writes toolchain installs in the worktree. **E**
11. **`review-plan` fork** (BU:13; sonnet). Reads the plan, spec and code. Runs `skills/review-plan/scripts/validate-plan.sh` (286 lines) and `plan-lifecycle.sh check`. Writes `<plans-dir>/proposals/<slug>-MM-DD-YY.plan-review.md` via `report-verdict.sh`, then `validate-report.sh`. Hook note: a fork writing under the plans dir runs under the harness `agent_type`. The orchestrator allow-list lets `*-review.md` through and the planner list does not, so the write works only because the fork is classed as orchestrator (`scope-writes.sh` default branch). **G** and **E**
12. **Present verdict, open the plan** (SK:130, "Open a proposal for human review"): `code <path>`. If `guard-hook-edits:` is non-empty, a wizard question tagged `[plan-gate plan=<abs>]` comes first (hook `plan-gate-warning.sh` prints a banner). Then the wizard `approve | rework | disapprove`. **User confirmation #1** (plus #1b only when hook scripts are edited; this repo's own runs do edit hooks). **E**
13. **`plan-lifecycle.sh promote <proposal> --commit`** (BU:13). Main. Moves the proposal and spec into `<plans-dir>/<slug>-MM-DD-YY/{plan.md,spec.md}` and moves the review/story siblings in by kind name; one commit. Hook: `branch-squash-guard` (a commit on a work branch is fine). **E**
14. **Open the draft PR** (SK:131): wizard question tagged `[confirm action=<action> repo=<o/n> branch=<b> pr=none run-dir=<abs>]` with `Approve`. **User confirmation #2.** Hook `confirm-record.sh` (PostToolUse AskUserQuestion; skips if the payload has `agent_id`) writes `<run-dir>/confirmations/<action>.json`. Then the **`push-pr --stage open-draft`** fork (sonnet) commits the plan dir if needed, runs `confirm-check.sh --action push-pr-open-draft ...`, `git push -u origin <b>:<b>`, `gh pr create --draft`, then `confirm-check.sh ... --consume`. Writes the PR. Hooks on its Bash calls: `no-attribution-guard` (looks at the `gh pr create` text), `branch-squash-guard`, `art-approval-guard` (git commit/push/pr create trigger, exits early otherwise, `art-approval-guard.sh:11`). **E** (publish) and **G** (confirmation chain). Note: the literal action `push-pr-open-draft` is defined at `PP:44`; `SK:143` and `SK:131` write `action=<action>` and never name it (see 5-L).
15. **Record PR URL/state** with `progress-log.sh --set` (SK:157). **B**
16. **Switch to auto mode** (BU:13). **B**

**Phase C: build**

17. **Resolve test command** once (`BD:52`): stack native, else project selector, else a wizard question with 3 options. `progress-log.sh --set <run-dir> "Test command" ...`. **User confirmation #3 only when no selector exists.** **B**
18. **Dispatch lanes** (BD:10-12, 54-67). Main reads the plan syllabus `(lane n)` and `(after:)`. For each dispatchable lane: Agent spawn `builder` (sonnet, `agents/builder.md`) in the background, prompt carrying the own-line `lane-id: l<n>` and `run-dir: <abs>`. Hooks: PreToolUse Agent `builder-launch-guard.sh` (python3; denies if the lines are missing or there is no approved plan, `builder-launch-guard.sh:51-85`); PostToolUse Agent `lane-bind-on-launch.sh` (python3) writes `<run-dir>/lanes/l<n>.agent` via `lane-bind.sh` (20 lines). Progress log lane row via `progress-log.sh --set/--append`. **E** and **G** and **B**
19. **Builder phase 0** (builder.md:23): `workflow-setup.sh --parent <parent-branch> --type feature --name <name>-l<n>` creates the child worktree `<workflows-dir>/<name>-l<n>` on branch `feature/<name>-l<n>`; no run dir, no marker; one `init-workspace` fork per lane against it. Hook: `dae-run-record` (setup act) fires only for the main session payload (no `agent_id`); for a builder it exits at `"agent_id" in d` (`dae-run-record.sh:20`). **E**
20. **Builder phase 1** (builder.md:25): reads detail blocks and the notes of dependency lanes; writes `<run-dir>/contracts/l<n>.md` with the Write tool. Hook `scope-writes.sh` lane-file branch checks that `lanes/l<n>.agent` equals the harness `agent_id` (`scope-writes.sh:119-143`). `lane-artifact-shell-guard` denies shell writes to it. **E** and **G**
21. **Builder phase 2** (builder.md:27): in one message, spawns per packet a `coder` (sonnet) and, if the oracle is `new contract tests`, a `contract-tester` (sonnet). Hooks per spawn: the 3 Agent hooks (`builder-launch-guard` exits early for non-builder). Each coder/tester Write/Edit runs the 8 edit hooks; `smart-test.sh` exits at once for `coder` and `contract-tester` agent_type (`smart-test.sh:210-218`); the `scope-writes` builder branch denies the plans and docs roots (`scope-writes.sh:196-212`). **E**
22. **Builder phases 3-5**: runs the test command affected-only; diagnose and rework (fresh coder/tester, bounded by PATIENCE=3); e2e tail; `check-diff-hygiene.sh --base <parent> --scope all`; commit; Write `<run-dir>/reports/l<n>-exit.md`; `validate-report.sh --kind exit`; return the envelope. **E** (e2e) and **G** (hygiene scan, validate).
23. **Per builder report, merge-back** (BD:14-26), in order, main session:
    - (a) `validate-report.sh --kind exit <exit>`.
    - (b) `verify-scope.sh <child-wt> <parent-branch> --report <exit>`.
    - (c) `git merge <child-branch>` in the parent.
    - (d) `progress-log.sh` lane event and per-subphase outcomes.
    - (e) **`push-pr --stage update`** fork (commits only the listed stragglers, `git push origin <b>:<b>`, no confirmation).
    - (f) On push success: read `lanes/l<n>.agent`, stop that agent, `git worktree remove <child>` (hook `allow-workflow-cleanup.sh` auto-allows a path ending `-l<n>`, `allow-workflow-cleanup.sh:111-123`), `git worktree prune`, delete the child branch (same hook script, `git branch` entry); `git -C <parent> status --porcelain` must be empty.
    - (g) Re-scan the frontier.
    - Repeats for each lane (3 times in the counting model). **E** (merge) and **G** (a, b, f-status) and **B** (d) and **E** (e, publish).
24. **Integration pass** (BU:15): affected-only tests over `merge-base(base,parent)..parent`, plan cross-lane criteria, `verify-run-scope.sh <wt> <base> <run-dir>`, production build if any. Append `ran:`/`skipped:` lines with `progress-log.sh --append`. **E** and **G** (verify-run-scope) and **B**.

**Phase D: code gate and record**

25. **`review-code` fork** (BU:17; sonnet): reads the plan, spec, diff, progress log Tests and exit reports; applies the reuse rule; writes `<plan-dir>/code-review.md` through `report-verdict.sh` and `validate-report.sh`. Main presents the verdict to the user and loops until "clean and approved" (BU:17). **User confirmation #4** (conversational; the document does not say wizard). **E** (gate)
26. **Record: spawn `documenter`** (BU:19, sonnet) with the plan path, run dir, summary and changelog preference. It invokes `document-local` inline. Reads every `<run-dir>/reports/l<n>-exit.md`; calls `mark-syllabus.sh <plan> <id> x|done|dropped` per subphase and `mark-spec.sh status ...` per spec plus `mark-spec.sh round ...`; edits docs under the docs root; maybe symlinks; optional `git commit` (`document-local/SKILL.md:53`); runs `check-unfinished.sh <plan-dir> <docs-root>/known-issues.md`. Hook: `scope-writes.sh` documenter branch (docs root in full; `plan.md` and `spec.md` only under the plans root; `scope-writes.sh:274-290`). Returns its report. **E** (docs) and **B** (ticks and spec statuses feed the archive guard).
27. **Save unfinished items** (SK:133-138). Main messages the warm planner (SendMessage) with the plan path and the documenter's list, and re-runs `check-unfinished.sh` until it passes. The planner may write `proposals/unfinished-items.md`, `.gitattributes` and new proposals. **B** (always runs; an empty list still requires the message and the script pass per SK:134).
28. **`push-pr --stage update`** for the record output (SK:132), listing every planner-changed file. **E** (publish).
29. **Base sync check** (SK:139): `git fetch origin <base>`; ancestor check; `progress-log.sh --set <run-dir> "Base sync" ...`. If the base moved, an extra builder lane runs (see counts). Assumed not moved. **G** and **B**
30. **`review-pr` fork** (SK:140; sonnet): `git diff <base>...<branch>`, spec, `verify-run-scope.sh`, `check-unfinished.sh`; writes `<plan-dir>/pr-review.md` via `report-verdict.sh ... --base-sha --head-sha` and `validate-report.sh`. Main presents the verdict. **E** (gate)
31. **Race check**: `git fetch`; if the base moved, a `review-race` fork plus `base-race-check.sh` (SK:142). Assumed not. **G**

**Phase E: ship and close**

32. **Finalize**: wizard question tagged `[confirm action=... pr=<n> ...]`. **User confirmation #5.** `confirm-record.sh` writes the record. The **`push-pr --stage finalize`** fork then runs: `validate-report.sh pr-review.md | grep`; `git fetch` and `merge-base --is-ancestor`; `gh pr view` mergeable; `base-race-check.sh covers`; `check-diff-hygiene.sh --base --pr`; `git commit` stragglers; `plan-lifecycle.sh check`, then `plan-lifecycle.sh archive <plan-dir> --commit` (moves only `plan.md` and `spec.md` to `completed/`); `git push`; `confirm-check.sh` (check); `gh pr ready` (hook `pr-ready-hygiene-guard.sh` runs `check-diff-hygiene.sh` again, `pr-ready-hygiene-guard.sh:440`; `gh pr ready` is not in `permissions.allow`, SET:56-69, so it likely prompts the user: **permission prompt #1**); `confirm-check.sh --consume`. **E** (publish) and **G** (6 refusal checks).
33. **`resolve-type.sh --end`** (SK:132). Main. `dae-run-record.sh` end act clears the run record when MODE=building and WORKTREE is set (`dae-run-record.sh:128-135`). **B**
34. **User squash-merges the PR** (push-policy). Outside dae.
35. **`cleanup-merged` fork** (after merge; sonnet): `gh pr view` state; from the main checkout `git fetch` and `git pull --ff-only`; `merge-base --is-ancestor`; `resolve-config.sh CLAUDE_GH_AUTO_DELETE`; `git ls-remote`; `git branch -D` (ask list, SET:107: **permission prompt #2**); `git worktree remove` for the parent path (ask list; `allow-workflow-cleanup` only auto-allows `-l<n>`: **permission prompt #3**); `git worktree prune`; `plan-lifecycle.sh locate`; lists `## Post-landing checks`. Returns `remote-delete-pending`; main asks the user (wizard) and runs `git push origin --delete` (ask list, SET:109): **User confirmation #6 and permission prompt #4**. The run dir dies with the worktree. **E** and **G**
36. **Install sync** (repo rule `.claude/rules/source-push-sync.md`, this repo only): `sync-install.sh <old>..<new>` after the pull. Outside the dae skill. **B**

### B. Delta list per other pipeline

Common to all: step 2 `resolve-type.sh`, `dae-run-record.sh`, then the pipeline's middle file. Look-only types (`report` and `proof` pipelines, `MODE=look-only`, `dae-run-detect.sh` `dae_run_mode`) get read-only Bash enforcement.

**report: `map` (default ship chat) and `analyze` (default ship publish)**, `report.md`
- Ship chat: skip setup; no worktree, no run dir, no progress log, no confirmations, no PR. `resolve-scratch.sh --slug <slug>` (197 lines) creates `<main-root>/.artifacts/reports/<slug>-<runid>/` (or `~/.cache/dae/reports/...` outside git) and seeds a marker `.artifacts/scratch-baseline`; the `dae-run-record.sh` scratch act appends `SCRATCHDIR=`. `look-only-shell-guard.sh` now filters Bash; the `scope-writes.sh` look-only branch allows writes only under the scratch dir (`scope-writes.sh:157-171`).
- Explore: the `explore` fork directly at rigor low (map: explore auto; analyze: deep). At `rigor >= med` (analyze explore:med): the `committee` agent (opus) fans out 3 `explore` members writing `committees/explore/claims-c<n>.md`, then `reverify.md`, `accepted.md`.
- At chat plus rigor >= med: `git worktree add --detach <scratch>/snapshot HEAD` (`report.md:31`).
- Write the report from `report-skeleton.md` (5 fixed sections). Deliver in chat. `resolve-scratch.sh --release`. Stop. No documenter, no gates, no push.
- Ship publish: full setup (`docs/` branch); the documenter writes `<docs-root>/reports/<slug>-MM-DD-YY.md`; the draft PR opens at the record commit (no plan to promote) via `open-draft` with confirmation, then update, `review-pr` (scope: nothing outside `<docs-root>/reports/`), finalize, cleanup.
- No planner, no builders, no `review-plan` or `review-code`, no `init-workspace`, no lanes.

**docs: `document`**, `document.md`
- Publish only. `explore` DEEP (rigor explore: med means a committee of 3 on explore). `init-workspace` optional, in parallel. The documenter gets the map path. The draft PR opens at the record commit. PR gate: the map is the coverage spec and the code is the accuracy oracle (`review-pr` step 6). No planner, builders or code gate.
- `confluence-mode.md` only when `CLAUDE_DOCS_PUBLISH` is set; no story file by default.

**proof: `prove`**, `prove.md`, `proof-skeleton.md`
- Same chat/publish split as report. Adds: stage 3 fixes the claim verbatim; stage 5 is a cold **falsify** pass, unconditional at every rigor (a committee at >= med with differing lenses); a six-section proof document. Publish writes `<docs-root>/proofs/<slug>-MM-DD-YY.md`; the PR gate scope is nothing outside `proofs/`.
- `--against <anchor>` runs `resolve-anchor.sh` (250 lines).

**plan: `diagnose`**, `diagnose.md`
- Branch `bug/`. Setup also captures issue and suspect anchors (`resolve-anchor.sh`). Planner module `plan-diagnosis`, explore DEEP; the planner fans out up to 5 investigation subagents. The deliverable is a ranked report (`proposals/<slug>.md`) that becomes `plan.md`; no `review-plan` run (the gate is a human pick, not a gate fork; `diagnose.md:11`). The gate asks which candidates to fix (one, several or none); then `promote --commit` and the draft PR, even when none is picked. Builds run per approved candidate via `build-dispatch.md`. `review-code` gets the report path. Record and ship are the same as build.

**plan: `sync`**, `sync.md`
- Branch `sync/`; `--against` is required. `plan-lifecycle.sh locate`, then `reopen` if archived. Planner `plan-reconcile` writes `sync-report.md` in the plan dir (and a reconciliation plan when there are gaps). A human confirms the classification table. **No promote step**; the draft PR opens committing the sync report. No builders, no code gate. The documenter ticks per classification. PR gate spec = spec.md + plan + sync report. Finalize archives.

**live: `live`**, `live.md`, `planner/plan-live.md`
- Same setup. The router stays conversational (no auto mode). Every ask is written first to `<run-dir>/asks/<n>.md`; the planner appends one `Phase N` per ask, annotated `(lane N)`. `validate-plan.sh` always runs; `review-plan` only when `RIGOR_PLAN >= med`. Each merged lane triggers a planner message to annotate detail blocks. Ship is entered only on the user's say-so; `review-code` is opt-in ("pre-PR code review?", default no at rigor low). The PR gate gets a severity profile that demotes plan deviations; `plan-wrong` is unreachable.

**Other build types** (`bugfix`, `hotfix`, `migration`, `rework`): same as `feature`; only the planner module differs. `plan-bugfix` forces a failing test as 1.1; `plan-rework` has oracle `existing suite` and no testers; `plan-migration` has oracle `equivalence check`. `rework` requires `--against`.

**`--plan <path>` adoption** (any build type): skips the planner, the plan gate and `promote`. `plan-lifecycle.sh adopt <path> --run-dir <rd>` (refuses without a gate record; one user confirmation to override), a staleness guard, `validate-plan.sh`, then the draft PR.

### C. Inventories

**C1. Agents and fork skills**

| Name | Kind | Model | Spawned by | Inputs | Outputs |
|---|---|---|---|---|---|
| planner (`agents/planner.md`, 41 lines) | agent | opus | main (BU:9, diagnose, sync, live) | ask path, type, worktree path, flags | `proposals/<slug>.md`, `.spec.md`, maybe `unfinished-items.md`; envelope |
| planner modules (7 files, 10-31 lines each) | prompt modules | n/a | loaded by planner | type | shape rules |
| builder (64) | agent | sonnet | main, background | plan path, lane id, scope, parent branch, run dir, test command, patience | child worktree, `contracts/l<n>.md`, `reports/l<n>-exit.md`, `notes/l<n>/`, commits |
| coder (24) | agent | sonnet | builder | packet contract slice, owned files | packet source files |
| contract-tester (23) | agent | sonnet | builder | contract slice | test files |
| documenter (14) | agent | sonnet | main | plan path, run dir, summary, changelog pref | docs, plan ticks, spec statuses; report |
| committee (75) | agent | opus | main, only rigor >= med | wrapped skill, tier, run dir | `committees/<skill>/claims-c<n>.md`, `reverify.md`, `accepted.md` |
| explore (114) | fork skill | sonnet | planner, report/prove/document middles | scope, mode, rigor, output path | `explore-map-*.md` (run dir or scratch) |
| init-workspace (44) | fork skill | sonnet | main (parent), each builder (child) | worktree path | toolchain install |
| review-plan (62 + validate-plan.sh 286) | fork skill | sonnet | main | plan path | `plan-review.md` round; envelope with `guard-hook-edits:` |
| review-code (58) | fork skill | sonnet | main | plan path, summary, run dir | `code-review.md` round |
| review-pr (74 + check-unfinished.sh 111) | fork skill | sonnet | main | target, spec, report path, severity profile | `pr-review.md` round |
| review-race (61) | fork skill | sonnet | main on base move | worktree, base ref, report paths | `race-review.md` round |
| push-pr (197) | fork skill | sonnet | main (open-draft, update x(lanes+1), finalize) | worktree, branch, base, stage, run dir | commits, pushes, PR, archive |
| comment-pr (40 + render-pr-comment.sh 66) | fork skill | sonnet | main on non-ready verdict only | report path, PR | PR comment |
| cleanup-merged (48) | fork skill | sonnet | main after merge | branch, plan path, run dir | deletions, ledger, post-landing checks |
| document-local (72) | inline skill (runs inside documenter) | sonnet | documenter | plan/map/sync report | docs, ticks, optional commit |
| dae (163 + 12 files) | router skill | opus | user | flags + ask | everything above |

**C2. Scripts and callers** (lines from `wc -l` at the start of the source run; "Main" = main session)

| Script | Lines | Caller(s) | Purpose |
|---|---|---|---|
| `skills/dae/workflows.yaml` | 38 | `resolve-type.sh` | type table |
| `resolve-type.sh` | 612 | main (start, `--end`) | flags + row to axes |
| `resolve-config.sh` | 242 | main, planner, explore, scope-writes (per write), dae-run-detect, builder-launch-guard, workflow-setup, resolve-scratch, review-pr, cleanup-merged | settings-chain lookup |
| `resolve-anchor.sh` | 250 | main on `--against` | classify anchors |
| `resolve-scratch.sh` | 197 | main on ship chat | scratch dir, marker, release |
| `workflow-setup.sh` | 263 | main (parent), builder (child) | worktree, gitignore, run dir, log seed |
| `progress-log.sh` | 156 | main (many) | only legal writer of progress-log.md |
| `plan-lifecycle.sh` | 1034 | main (promote/adopt/locate/reopen), review-plan (check), push-pr (check, archive), cleanup-merged (locate) | plan state moves + layout check |
| `report-verdict.sh` | 87 | review-plan/code/pr forks | append enum-checked round |
| `validate-report.sh` | 172 | gates, builder, main, push-pr, comment-pr | schema check |
| `validate-plan.sh` | 286 | review-plan fork, main on amend, planner (proposal) | plan/spec schema check |
| `verify-scope.sh` | 193 | main per lane | exit report vs lane diff |
| `verify-run-scope.sh` | 211 | main (integration), review-pr | unclaimed product changes |
| `mark-syllabus.sh` | 45 | documenter | tick checkbox |
| `mark-spec.sh` | 108 | documenter | spec status + Rounds row |
| `base-race-check.sh` | 448 | review-race, push-pr finalize, main (lane-merge) | race scan/record/covers/lane-merge |
| `check-diff-hygiene.sh` | 273 | builder, push-pr finalize, pr-ready-hygiene-guard | attribution + comment scan |
| `check-unfinished.sh` | 111 | main (Save), documenter, review-pr | unfinished items vs spec |
| `lane-bind.sh` | 20 | lane-bind-on-launch; main manual fallback | write `lanes/l<n>.agent` |
| `common-helpers.sh` (198), `dae-run-detect.sh` (299) | 198 / 299 | sourced by guards | roots, roles, run store |
| `guard-run.sh` (71), `guard-audit.sh` (66) | 71 / 66 | wrapper of 9 PreToolUse entries / PostToolUse + Stop | timeout detect |
| `sync-install.sh` | 360 | main, repo rule | install sync |
| `confirm-check.sh` | 129 | push-pr | verify confirmation record |
| `render-pr-comment.sh` | 66 | comment-pr | comment body |
| guards and hooks | see C4 | settings | |

**C3. Files a run creates**

| Path | Writer | Readers |
|---|---|---|
| `${XDG_RUNTIME_DIR:-/tmp}/dae-run/<session_id>` (+ `.baseline`) | `dae-run-record.sh` | `scope-writes`, `look-only-shell-guard`, `parent-tree-guard`, others via `dae_run_read`; idle expiry 720 min (`dae-run-detect.sh` `DAE_RUN_IDLE_MIN`) |
| `${XDG_RUNTIME_DIR:-/tmp}/claude-guard-audit/<session>/<tool_use_id>` | `guard-run.sh` | `guard-audit.sh`; swept by `find -mtime +0 -delete` per guard call (`guard-run.sh:54`) |
| `<workflows-dir>/<name>/` (parent), `<name>-l<n>/` (children) | `workflow-setup.sh` | all |
| `<name>/.artifacts/progress-log.md` | `workflow-setup.sh` seed; `progress-log.sh` | main, guards (marker), resumed sessions |
| `.artifacts/contracts/l<n>.md` | builder (Write) | coders, later lanes, resume |
| `.artifacts/reports/l<n>-exit.md` | builder (Write) | main, `verify-scope`, `verify-run-scope`, documenter, review-code, review-pr |
| `.artifacts/lanes/l<n>.agent` | `lane-bind.sh` | `scope-writes.sh`, main (stop agent) |
| `.artifacts/notes/l<n>/*` | builder | later lanes |
| `.artifacts/confirmations/<action>.json` | `confirm-record.sh` | `confirm-check.sh` |
| `.artifacts/explore-map-*.md` | explore fork | planner, documenter |
| `.artifacts/committees/<skill>/...` | committee + members | gate wrappers |
| `.artifacts/asks/<n>.md` | main (live only) | planner |
| `<plans-dir>/proposals/<slug>.md`, `.spec.md`, `.plan-review.md`, `.story.md` | planner, review-plan, main (story) | gates |
| `<plans-dir>/proposals/unfinished-items.md`, `.gitattributes` | planner | review-pr, check-unfinished |
| `<plans-dir>/<slug>/{plan.md,spec.md,plan-review.md,code-review.md,pr-review.md,race-review.md,sync-report.md,story.md}` | promote; gates; documenter edits plan/spec | gates, finalize |
| `<plans-dir>/completed/<slug>.md`, `.spec.md` | `plan-lifecycle.sh archive` in finalize | cleanup-merged |
| `<docs-root>/**`, `known-issues.md`, `reports/`, `proofs/`, changelog | documenter / document-local | users, CI |
| chat scratch: `<repo>/.artifacts/reports/<slug>-<runid>/` | `resolve-scratch.sh`, report/proof runs | chat |
| `.gitignore` lines `.workflows/`, `.artifacts/` | `workflow-setup.sh` | git |

**C4. Hooks** (wired at `SET:121-356`)

"Idle" means the hook exits before doing real work. "Work" means it does real work. Every PreToolUse Bash/Write entry is wrapped in `guard-run.sh`, so each costs two shell starts (wrapper plus guard) and wrapper subprocesses (jq x3 if present, mktemp x2, find, basename). PostToolUse and Stop entries are not wrapped.

| Event / matcher | Hook | Checks | Idle when | Work in |
|---|---|---|---|---|
| SessionStart | `worktree-reminder.sh` (84) | injects reminder | never | every session |
| SessionStart | `sync-install.sh --check` | install drift (`cd ~/repos/agentic`) | no repo | every session |
| Pre Bash | `no-attribution-guard.sh` (113) | attribution text in git commit/gh pr/issue | command is not a git/gh publisher | commit, PR |
| Pre Bash | `pr-ready-hygiene-guard.sh` (528) | runs `check-diff-hygiene.sh` on `gh pr ready` | not a ready flip | finalize |
| Pre Bash | `art-approval-guard.sh` (758) | store names; unapproved image bytes on commit/push/PR | regex miss (`art-approval-guard.sh:11`) | commit, push, PR create |
| Pre Bash `if git branch` / `if git worktree remove` | `allow-workflow-cleanup.sh` (129) | auto-allow safe lane cleanup | not matching command | lane cleanup |
| Pre Bash | `branch-squash-guard.sh` (1023) | integration-branch rules, squash, force-push; python3 tokenizer | never idle: tokenizes every Bash command, resolves git context per segment | every Bash call |
| Pre Bash | `lane-artifact-shell-guard.sh` (580) | shell writes to lane files / progress log / confirmations / store; python3 scan | read-only commands pass quickly | runs python3 on every call |
| Pre Bash | `look-only-shell-guard.sh` (709) | read-only enforcement | not look-only and no store name (`look-only-shell-guard.sh:22`) | look-only runs |
| Pre Bash | `pgrep-loop-guard.sh` (141) | `while/until pgrep -f` | no loop text | rare |
| Pre Monitor | `pgrep-loop-guard.sh` | same | usually | rare |
| Pre Write/Edit/MultiEdit/NotebookEdit | `branch-squash-guard.sh` | no write on integration branch | not in repo | every edit |
| Pre edit | `scope-writes.sh` (317) | per-role write scope; confirmation/store denial | no run above target and no run record | any edit in a run, any look-only session |
| Pre edit | `art-approval-guard.sh` | approvals store | usually | rare |
| Pre Agent | `builder-launch-guard.sh` (100) | builder prompt has lane-id/run-dir, approved plan exists; python3 | subagent_type is not builder | builder launches |
| Pre AskUserQuestion | `plan-gate-warning.sh` (66) | banner for `[plan-gate ...]` tag | other questions | plan gate with hook edits |
| Post edit | `smart-lint.sh` (1117) | project lint on edited file | extension with no linter (`should_skip_target`) | code edits |
| Post edit | `smart-test.sh` (952) | focused tests for edited file | coder/contract-tester (`smart-test.sh:210`), hook files, non-code | go/py/js/ts/shebang edits |
| Post edit | `claude-install-drift.sh` (137) | repo vs install diff | file not in a mapped dir | edits in the agentic repo |
| Post edit | `parent-tree-guard.sh` (494) | `git status` of the run parent for product changes | no run found | every edit in a run |
| Post edit/Bash/Agent/Stop | `guard-audit.sh` (66) | guards that began but never ended | no audit dir | every call |
| Post Bash | `parent-tree-guard.sh` | same | no run | every Bash in a run |
| Post Bash | `dae-run-record.sh` (137) | records type/scratch/setup/end from `resolve-type`/`resolve-scratch`/`workflow-setup` output; python3 | other commands (but python3 still starts) | those 3 scripts |
| Post Agent | `lane-bind-on-launch.sh` (93) | binds builder id to lane | not builder | builder launches |
| Post AskUserQuestion | `confirm-record.sh` (65) | writes confirmation record | untagged questions | confirm questions |
| Post AskUserQuestion | `art-approval-record` hook | art approvals | untagged | art |
| Stop | `ntfy-notifier.sh notification` (230) | push notification | config absent | every turn end |
| Stop | `parent-tree-guard.sh` | product changes in parent | no run | run turn end |
| Stop | `workflow-diff-check.sh` (214) | project checks over the whole worktree diff | not in a parent worktree (`workflow-diff-check.sh:50-57`) | orchestrator turn end in a run |
| Stop | `prose-question-guard.sh` (120) | turn ends on a prose question | no question | any |
| Not wired but exists | `git-hook-dispatch.sh`, `strip-agent-trailers.sh` | git commit-msg trailer strip | n/a | git hook if configured |

Role notes. In a build run the guards that decide by role are `scope-writes` and `parent-tree-guard` (planner / documenter / builder-coder-tester / orchestrator / scratch; the role comes from the harness `agent_type`, `scope-writes.sh:70-96`). `builder-launch-guard`, `lane-bind-on-launch`, `confirm-record` and `dae-run-record` skip any payload carrying `agent_id` (that is, subagents) or non-builder spawns. `smart-test` skips coder and contract-tester. In `ship: chat` report/proof runs only `look-only-shell-guard`, `scope-writes` (look-only branch) and `parent-tree-guard` (scratch marker) engage; none of the lane, confirm or builder hooks have work.

### D. Counts for a typical 3-lane feature run

Assumptions: ship publish, rigor low (no committee), 3 lanes, 2 packets per lane, oracle `new contract tests` on every packet (so a coder and a tester each), no rework rounds, no plan revision, no gate kickback, base never moves, the planner does not fork `explore`, a test selector exists (no test-command question). A plan that edits hook files (one extra authorization question) is NOT assumed.

- **Agent spawns (type Agent)**: planner 1, builder 3, coder 6, contract-tester 6, documenter 1 = **17**.
- **Fork skill invocations**: init-workspace 4 (1 parent + 3 child), review-plan 1, review-code 1, review-pr 1, push-pr 6 (1 open-draft, 3 update at lane merges, 1 update at record, 1 finalize), cleanup-merged 1 = **14**. (`comment-pr` 0, `review-race` 0, `explore` 0.)
- **Total separate model contexts**: 31 plus the main session. Plus 1 SendMessage to the warm planner (Save step), which is not a spawn.
- **Extra if loops fire**: each rework round adds 1 coder or tester; each plan revision adds 1 `review-plan` fork and 1 `validate-plan` run; a base move adds 1 builder (plus its coder-free lane, `init-workspace` and a `push-pr` update) and 1 `review-race`.
- **User confirmations**: wizard questions: plan gate 1, open-draft confirm 1, finalize confirm 1, remote-branch delete 1 = **4**. Conversational approval of the code gate verdict: 1 (BU:17). Permission-system prompts likely: `gh pr ready` 1 (not in the allow list), `git branch -D` 1, `git worktree remove` of the parent 1, `git push origin --delete` 1 = 4. Total user touches about **9**. Add 1 if hook scripts are edited (the `[plan-gate ...]` question) and 1 if no test selector exists.
- **Helper-script calls by the main session (rough)**: `resolve-type.sh` 2; `resolve-config.sh` 2; `workflow-setup.sh` 1; `plan-lifecycle.sh promote` 1; `progress-log.sh` about 25-30 (setup, stage changes, plan path, PR URL, test command, per lane a dispatch row plus merge outcome plus agent id = 3x3, Tests lines, Base sync, gate rounds 3, finalize); `validate-report.sh` 3 (exit reports); `verify-scope.sh` 3; `verify-run-scope.sh` 1; `check-unfinished.sh` 1-2; `lane-bind.sh` 0 (the hook does it). About **40-45** calls, excluding plain `git` (fetch 2, merge 3, status 3, worktree remove 3, prune 3, branch -d 3).
- **Hook process starts**:
  - Per Bash call (any agent): harness-started hook commands = 7 PreToolUse (+1 more only when the command is `git branch` or `git worktree remove`) + 3 PostToolUse = **10**. Shell processes actually launched are about 7 wrappers + 7 guards + 3 = **17**, plus wrapper subprocesses (jq x3, mktemp x2, find, basename per wrapper, about 49) and python3 starts in `branch-squash-guard`, `lane-artifact-shell-guard` and `dae-run-record` (3 minimum, more if their sub-parsers call python).
  - Per Write/Edit/MultiEdit: 3 Pre (wrapped, so 6 processes) + 5 Post = **8** harness-started, about 11 shell processes. `smart-lint` and `smart-test` do real work only on code files; each can run up to 300 s / 660 s (SET:249, 254).
  - Per Agent launch: 1 Pre (wrapped, 2 processes, python3) + 2 Post (`lane-bind-on-launch` with python3, `guard-audit`) = **3** harness-started.
  - Per AskUserQuestion: 1 Pre + 2 Post = 3. Per Stop: 5. SessionStart: 2.
  - Skill (fork) calls: no hook matches (no `Skill` matcher in SET).
- Not counted because the files do not bound it: the number of Bash calls and edits per agent.

### E. Same job done twice, or a step that exists to feed another step's check

Flag key: **DUP** = same job in two places; **FEED** = a step whose only reason is another check.

- **5-A DUP — progress log seeded twice.** `workflow-setup.sh:204-215` writes the seed; `SK:125` tells main to "seed it"; `progress-log.sh --init` exists and refuses an existing file.
- **5-B DUP — "no unclaimed product writes" enforced five ways.** `scope-writes.sh` (Pre edit), `parent-tree-guard.sh` (Post edit, Post Bash, Stop), `verify-scope.sh` per lane (`BD:14`), `git status --porcelain` per lane (`BD:22`), `verify-run-scope.sh` at integration (`BU:15`) and again in review-pr (`review-pr/SKILL.md` step 3). `SK:159` itself says these two scripts are opt-in.
- **5-C DUP — hygiene scan three times.** Builder teardown (`builder.md:55-61`), finalize step 1b (`PP:98-106`), `pr-ready-hygiene-guard.sh:440` on `gh pr ready`. Attribution is also checked by `no-attribution-guard.sh`, and by `strip-agent-trailers.sh` (a git hook, only if installed globally).
- **5-D DUP — exit report validated by three parties.** The builder runs `validate-report.sh --kind exit` (`builder.md:64`); main runs it before merge (`BD:14`); `verify-scope.sh --report` and `verify-run-scope.sh` read it again.
- **5-E DUP — `pr-review.md` validated twice.** By the gate fork (`review-pr` step 10) and again by finalize 1 (`PP:68-74`); finalize also re-checks that the base is merged (1a), the race window (1c) and that no PR is open (1d), the same questions SK:139-142 asks main to settle first.
- **5-F DUP — base freshness checked in four places.** Base sync step (`SK:139`), race window (`SK:142`), `finalize` 1a and 1c (`PP:78-95`), `base-race-check.sh covers`.
- **5-G DUP — tests run at many layers.** The per-edit `smart-test.sh` hook; the builder per packet and at e2e; the integration pass; review-code (reuse rule); review-pr (reuse rule); `workflow-diff-check.sh` at every orchestrator Stop runs project checks over the whole worktree diff. The reuse rule exists specifically to avoid re-running (`review-code` step 2).
- **5-H DUP — unfinished-items check three times.** Orchestrator Save step (`SK:134`), `document-local` step 2, `review-pr` step 3. A planner message is required even when the list is empty.
- **5-I DUP — plan layout/structure checked three times.** `validate-plan.sh` + `plan-lifecycle.sh check` in review-plan, `plan-lifecycle.sh check` again at finalize 2b, and `archive`'s own guards. Spec statuses are checked by `archive`, `check-unfinished.sh` and `review-pr` step 3.
- **5-J DUP — guard-hook authorization four ways.** `validate-plan.sh` check 12, the `review-plan` envelope `guard-hook-edits:`, the separate wizard question, and the `plan-gate-warning.sh` banner.
- **5-K DUP — two commit actors for record output.** `document-local` step 6 may `git commit`; `push-pr --stage update` also commits "authorized stragglers" (`PP:62`); `SK:132` says main "commits the record output". The document does not say which one wins.
- **5-L DUP/FEED — confirmation is a three-part chain**: the wizard question, the `confirm-record.sh` file, then `confirm-check.sh` check and a second `--consume` call (`PP:44, 57`). `gh pr ready` also has its own permission prompt. Document gap: the literal action `push-pr-open-draft` appears in `PP:44` and `run-artifacts`, not in `SK:131/143`, which say `action=<action>`.
- **5-M FEED — syllabus ticks.** The syllabus is not a progress signal (`SK:157`, `BD:12`); main keeps a lane table in the progress log instead, and the documenter ticks the plan once from exit reports, mainly so that `plan-lifecycle.sh archive`'s completeness guard passes (`document-local` step 2). Two records of lane completion (log lane table, syllabus ticks) are both derived from the exit report.
- **5-N FEED — lane binding chain.** Own-line `lane-id:`/`run-dir:` prompt text (`BD:58-65`) + `builder-launch-guard.sh` + `lane-bind-on-launch.sh` + `lane-bind.sh` + `lanes/l<n>.agent` + the `scope-writes.sh` lane branch + `lane-artifact-shell-guard.sh` exist only to protect who may write `contracts/l<n>.md`, `reports/l<n>-exit.md` and `notes/l<n>/`.
- **5-O FEED — run record in /tmp.** `dae-run-record.sh` parses the command text of `resolve-type.sh`, `resolve-scratch.sh` and `workflow-setup.sh` to write a store that only look-only and scope guards read. For a build run `scope-writes` already finds the run by walking to a worktree with `.artifacts/progress-log.md`, so the record is a second detector (it is the only detector for chat runs).
- **5-P FEED — guard-run/guard-audit.** `guard-run.sh` wraps nine PreToolUse entries only to log begin and end, so that `guard-audit.sh` can notice a guard killed by timeout. `guard-audit.sh` is then wired on four events (SET:268, 288, 302, 350).
- **5-Q DUP — role detection in two places.** `scope-writes.sh:20-96` and `parent-tree-guard.sh` each carry their own copy of `find_parent_worktree`/`find_lane_root`/`resolve_role`; the header says "keep them in step" (`scope-writes.sh` header; `parent-tree-guard.sh` header).
- **5-R DUP — plan "open for review" tooling.** The file is opened in the editor (`SK:130`) and also summarized by the `review-plan` envelope and presented in chat; the plan-review report is a third copy of the verdict.
- **5-S DUP — init-workspace per worktree.** Parent (main) plus one per builder child; the per-lane install is by design (`BD:7`), but each is a separate fork spawn.

### F. Doc vs script disagreements (both anchors)

- `SK:125` ("Seed it with an initial progress-log.md") vs `workflow-setup.sh:204-215` (already seeded).
- `SK:159` says "`verify-run-scope.sh:106` resolves and allows [the plans dir]"; `verify-run-scope.sh:106` is now a base-branch existence check (`git rev-parse --verify -q "$base"`). Stale anchor.
- `report.md:16` cites `dae/SKILL.md:111` for the `RUNDIR:` line contract; SK:111 is the `planner: <module>` row of the seam table. Stale anchor (the RUNDIR text is at SK:125).
- `workflow-diff-check.sh:2` calls itself a "Stop/SubagentStop gate"; `SET:324-355` wires only `Stop`. `SK:163` says Stop.
- `explore/SKILL.md:3` says it is invoked by the planner and the document workflow; `report.md:33`, `prove.md:15` and `diagnose` (via the planner) also call it.
- `diagnose.md` pick gate does not use `review-plan` at all (`diagnose.md:11`), while `SK:123-124` and `SK:131` describe the plan gate as using `review-plan`'s envelope; the `validate-plan.sh` structural check is therefore not run on a diagnosis report by the dispatch described there (`diagnose.md` lacks a mention).
- `SK:143` and `PP:44` disagree on the literal confirm action string (see 5-L).
- The `hotfix` row sets `planner: plan-bugfix+minimal-scope` (`workflows.yaml:27`); no `minimal-scope` module exists under `agents/planner/`; `plan-bugfix.md:8` carries the hotfix rule.
- Where the main session's ask file for a `build` run lives is unspecified (`BU:9`), and the `scope-writes.sh` orchestrator branch would deny a write to most places; `live.md:20` uses `<run-dir>/asks/<n>.md`, which that branch also does not list (only `explore-map-*.md`, committee files, `*-review.md`, `sync-report.md`). Not verified how this is meant to be written; flagged.

## Evidence

Every claim above carries its `file:line` anchor inline in section 3, taken from the explore map. The anchors are grouped here by area so a reader can check them. All paths are relative to `agent-agnostic/` unless prefixed `agent-specific/`.

| Area | Anchors |
|---|---|
| Type row and axes | `skills/dae/workflows.yaml:25`, `:27`, `:38 lines` |
| Router flow | `skills/dae/SKILL.md:6`, `:14-45`, `:86-93`, `:111`, `:123-125`, `:128-134`, `:139-143`, `:155-159`, `:163`; `skills/dae/worktree-modes.md:3`, `:7` |
| Build and dispatch | `skills/dae/build.md:9`, `:13`, `:15`, `:17`, `:19`; `skills/dae/build-dispatch.md:7`, `:10-12`, `:14-26`, `:52`, `:54-67` |
| Other middles | `skills/dae/live.md:20`; `skills/dae/diagnose.md:11`; `skills/dae/report.md:16`, `:31`, `:33`; `skills/dae/prove.md:15` |
| Settings wiring | `agent-specific/claude/settings.json:56-69`, `:74`, `:107`, `:109`, `:121-356`, `:249`, `:254`, `:268`, `:288`, `:302`, `:324-355`, `:350` |
| Run record and detection | `agent-specific/claude/hooks/dae-run-record.sh:20`, `:101-119`, `:128-135`; `hooks/dae-run-detect.sh` (`dae_worktree_kind`, `dae_main_marker`, `dae_run_mode`, `DAE_RUN_IDLE_MIN`) |
| Setup script | `hooks/workflow-setup.sh:105-122`, `:204-215` |
| Write scope | `hooks/scope-writes.sh:20-96`, `:70-96`, `:119-143`, `:157-171`, `:196-212`, `:274-290` |
| Launch and bind | `hooks/builder-launch-guard.sh:51-85`; `hooks/lane-bind.sh` (20 lines) |
| Other guards | `hooks/smart-test.sh:210-218`; `hooks/art-approval-guard.sh:11`; `hooks/look-only-shell-guard.sh:22`; `hooks/pr-ready-hygiene-guard.sh:440`; `hooks/workflow-diff-check.sh:2`, `:50-57`; `hooks/allow-workflow-cleanup.sh:111-123`; `hooks/guard-run.sh:54`; `hooks/verify-run-scope.sh:106` |
| Agents and skills | `agents/planner.md:11-33`; `agents/builder.md:23`, `:25`, `:27`, `:55-61`, `:64`; `skills/explore/SKILL.md:3`, `:26`; `skills/push-pr/SKILL.md:44`, `:57`, `:62`, `:68-74`, `:78-95`, `:98-106`; `skills/document-local/SKILL.md:53`; `skills/review-pr/SKILL.md` (steps 3, 6, 10); `skills/review-code/SKILL.md` (step 2) |
| Planner modules | `agents/planner/plan-bugfix.md:8` |

Counts in the Findings (17 agent spawns, 14 fork invocations, 31 contexts, 10 hook commands per Bash call, and so on) are the source's own arithmetic under the stated assumptions, not a measurement of a real run. The measured run data is in the companion report `run-speed-12-19-26.md`.

## Confidence + open questions

**Confidence.** Medium-high for the trace and the inventories: the router, agent, skill and settings files were read in full, and anchors are given. Medium for statements about the twelve long scripts, which were read as headers and entry/exit paths only. The counts are model-based, valid only under the assumptions in section D. No committee checked this; rigor was low.

**Unverified or undetermined, carried from the source:**
- Where a `build` run's ask file is written, and whether the main session can write it at all. `build.md:9` names no location; the `scope-writes.sh` orchestrator branch would deny most places; `live.md:20` uses `<run-dir>/asks/<n>.md`, which that branch also does not list. How this is meant to work is not verified.
- Whether `gh pr ready`, `git branch -D`, the parent `git worktree remove` and `git push origin --delete` each really prompt the user. This is inferred from the allow and ask lists in settings, not observed. The four prompts are therefore "likely".
- Which of the two commit actors for record output wins (5-K): the documents do not say, and the source did not run it.
- Internals of the twelve long scripts beyond their headers and entry/exit paths.
- Behaviour when loops fire (rework, plan revision, kickback, base move): the source only counts them as "extra if", it does not trace them.
