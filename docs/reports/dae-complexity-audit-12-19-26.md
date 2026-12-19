# dae complexity audit (12-19-26)

## Question as asked

lets do an analysis on: 1. agentic as a whole, 2. dae specifically
to me dae seems bloated. i understand  that a large portion of it is  tests and old plan files, and that some of those tests are way to crazy, but outside of that i want ot look at the unnecacarry complexity in dae.  i want to look at a few things. 1. verbose/bloated text (for skills/rules) 2. complex hooks 3. nested logic. i want you to review the plans and change logs for how we got here. as far as i can tell what we need is hooks that lock portions of the repo on to certian phases, (sub)agents that dae can call with clear allow/deny rules. maybe we even have some protected files that hiku/sonnet agents manage in .artifacts that manage state. and basically lock project-plans durring builds/document phases and docs durring plan/build phases and the rest of the repo durring planning/building phases. there whould also be a way for recurrsion to take place, where a map can shift to a feature build where the map can never write to files, and the feature build is started propely. lets also look over all the dae sessions i have had for building games and everything else over the past few months to  see where hangups are and what features are most used (note i use a lot of map/analyze at my vanguard job which doesnt use this computer)

## Method

This was an analyze run (ship: publish). Explore ran at deep depth with rigor med: a committee of 3 ran the `explore` skill and the results were consolidated in `.artifacts/committees/explore/accepted.md` inside the run's worktree. The PR gate runs at rigor low.

What was trusted: at deep explore the docs are not treated as ground truth. The code is trusted instead. If a doc and the code disagree, this report defers to the code. After that, git history is trusted over plan prose, and session-log counts come last.

Two extra read-only research agents ran outside the committee. One read git history (188 commits on main, from 2026-05-30 to 12-17), `project-plans/completed/`, `docs/changelog` and `docs/known-issues.md`. The other read the local Claude Code session logs under `~/.claude/projects` for agentic, daedalus-mono, daedalus-games, mythic-made, treehouse-vineyards and go-interview-homework. Probe and scratch projects were ignored.

Limits that hit this run itself:

- `scope-writes` denied both extra agents' findings files, so their results exist only as agent replies. They are reproduced in this report.
- `look-only-shell-guard` denied python3, awk, xargs, loops, du, mkdir, sleep and `command -v`. So session counts are text-match counts. They are upper bounds, good for ranking only. Monthly line figures are net diffs, not gross churn.
- Work done on another machine (the heavy map/analyze use) is not in the data.

## Findings

This section is free-organised: the headings and order are my own choice for this question, not part of the fixed frame. Each finding points to section 4 for its evidence, and carries ratings for security, scope and experience.

### A. Where the size really is

The size is in hook shell code and its tests, not in prose. There are 58 tracked files in the three hook folders (55 are shell scripts) with 16,366 lines. The tests are 33,847 lines, about 2.07 times the hooks. Skills, rules and agents together are about 2,552 lines and 56,620 words. dae's own skill folder is only 609 lines but 17,863 words. Since 07-16, hook lines have grown 6.1 times (from 13 to 58 scripts), skills 2.1 times and rules 2.4 times. (Evidence: E1, E2, E3, E4, E5.) Ratings: experience high, scope medium, security low.

### B. One idea, several overlapping guards

"Who may write which file" is spread over `scope-writes` (317 lines), `lane-artifact-shell-guard` (580) and `parent-tree-guard` (494). Add `look-only-shell-guard` (709), `builder-launch-guard` and the lane-bind pair, and it comes to about 2,200 lines, with tests several times larger. The `parent-tree-guard` test is 2,514 lines for a 494-line hook. The guards read run state from three different places, and no hook reads an explicit phase value (plan, build or document). (Evidence: E6, E7, E8, E9.) Ratings: experience high, security medium, because layered guards that disagree are easy to get past.

### C. The root cause of the false blocks

The guards judge the text of a shell command, not its effect. Commit bd4b423 (09-26) already said so. The result runs both ways. Agents get past the guards: a builder wrote its contract with a heredoc, and a coder used a script on 12-17. Harmless commands are also blocked: the word "ready" in any command, and awk, python and mkdir in this very run.

The history shows the pattern. `pr-ready-hygiene-guard` was rewritten 4 times, `parent-tree-guard` fixed 6 times and `lane-artifact-shell-guard` fixed 3 times. Then `guard-run.sh` and `guard-audit.sh` were added to watch the guards. 4 of the last 5 commits are hook fixes, and December has 19 plans, nearly all guard or gate fixes.

Session logs rank the blockers by text matches: `lane-artifact-shell-guard` about 1,261, `scope-writes` about 528, `pr-ready-hygiene-guard` about 432, `look-only-shell-guard` about 94 and `branch-squash-guard` about 75. Some guard messages print a raw `$1` or `%s` instead of the reason (48 and 40 matches). "confirm-check.sh: command not found" shows up 39 times and "pr-ready-hygiene-guard.sh: No such file" 35 times. (Evidence: E10, E11, E12.) Ratings: experience high, security medium.

### D. Cost per Bash call and per edit

Up to 9 PreToolUse guards can run on every Bash call, each through the `guard-run.sh` wrapper, which also runs a `find … -delete` each time. Five PostToolUse hooks run on every edit, with a combined timeout budget of 1,080 seconds. `smart-lint` (1,117 lines) and `smart-test` (952 lines) run on every edit and have nothing to do with dae. (Evidence: E13, E14, E15.) Rating: experience medium.

### E. Nested logic

The chain is 12 types, 6 pipelines, 7 middle files and 7 planner modules. On top of that sit 5 axes plus `--plan` (rigor alone is 4 phases times 3 levels), the committee wrapper, 4 gate skills, 4 kickback codes, 3 override tiers, a flag that exists only to be rejected, and per-flag minimum prefixes.

The type table hides little real variation. The 5 build types (feature, bugfix, hotfix, migration, rework) share the pipeline and every axis except `against`, plus planner module and branch prefix. (Evidence: E16, E17, E18.) Ratings: experience medium, scope medium.

### F. What is actually used on this machine (rough counts)

- Heavy use: feature, bugfix/hotfix, rework with `--against`, push-pr, the three review gates, planner/builder/coder/contract-tester, and `--ship chat`.
- Light use: prove, analyze, document, review-race, `--explore deep`, `--patience`.
- Not seen: live, diagnose, sync, `--plan`, worktree resume, any rigor above low. A committee was launched about 15 times against about 1,517 builder launches.

Caveat: analyze defaults to a committee at explore, and the user's map/analyze use on another machine is not counted. Committee use is therefore under-stated here. (Evidence: session-log counts, low confidence; see section 5.) Rating: scope high.

### G. Prose bloat

`dae/SKILL.md` is the largest prose file: 6,182 words at about 38 words per line. Single bullets of about 207 to 400 words pack many conditions (lines 130, 132, 139, 140 and 159; lines 140 and 159 were counted: 382 and 207 words). About 1,300 words at lines 31-43 explain why past decisions were made, not what to do.

14 ideas are each restated in 3 to 6 files: the write allow-list, the confirmation cadence, "rigor low never loads committee", the type table in two places, the hook inventory in four places, and so on. Three always-on rules (`run-artifacts`, `plan-format`, `artifact-locations`) are 4,668 words loaded in every session.

Line-number cross-references have already gone stale (`SKILL.md:159`, `report.md:16`), and the root `AGENTS.md` hook list is missing two hooks. About 2,400 to 2,600 test lines pin wording, so trimming prose also means editing tests. (Evidence: E19, E20, E21, E22, E23, E24.) Rating: experience medium.

### H. How we got here

Dates are 2026; shas are on main.

- 07-26 to 07-31: master redesign. planner, builder, coder, contract-tester, `scope-writes` and `validate-plan` arrive (737f904 to d7f3704).
- 08-08/09: `report-verdict`, `validate-report`, `verify-run-scope` and `plan-lifecycle` land, with a "no PRs" policy (045e960). On 08-18 a staged draft-PR flow reverses it (a4c7c32).
- 08-13 to 08-16: the Antigravity port. Commit af485eb had to restore Claude install paths it broke.
- 08-23 to 08-25: the axes restructure (dac8ea0). Types become presets, with `workflows.yaml`, `resolve-type.sh`, committee and rigor. This is the origin of the nesting.
- 08-27: `--ship` locked (5108f1d). 08-29: unlocked per row (8875739), along with the live type and `parent-tree-guard`.
- 09-01 to 09-27: the pivotal audit (21518ff). The write guards had been inert for about a month because setup never seeded their marker, and `workflow-diff-check` had never run while five documents called it active. The user's policy then, verbatim: "make sure that everything that needs a gate gets one, but ONLY the things that need them. dont over gate… orchestrators dont make writes PERIOD, planners can only edit PLAN_DIR, builders cant edit PLAN_DIR or DOCS_DIR". The fix took 10 lanes and 7 code-gate rounds.
- 09-07 and 09-17: attribution and comment-hygiene hooks (abb1b9c, d07da3e, 0cf8a8a). 09-26: two hooks that had been dead since 07-10 were retired (15758da).
- 10-06 to 10-17: `lane-bind` and `lane-artifact-shell-guard`, after a builder wrote its contract by heredoc (a08f500, 52cc92e, d696b46, 2c8afa8).
- 11-05 to 11-16: timeouts, affected-only tests and the base-sync lane (a5138bf, 3ddf6f2, b8f4407, 81fd9c0).
- 12-10 to 12-17: the December wave, 34 commits and 19 plans. It brought `confirm-record`/`confirm-check`, `builder-launch-guard`, `prose-question-guard`, `guard-run`/`guard-audit`, `review-race`, `spec.md`, art-approval and `look-only-shell-guard` (#25). Hook scripts went from 38 to 58 in a week.

The pattern is: an incident, then a guard, then fixes to the guard. Reversals along the way: `--ship` (free, then locked, then constrained within 4 days), the PR flow four times, ask-of-record storage three times, `--rework` to `--patience`, `--worktree none`, the dev-server hook, the pixel-art Go engine, push-main and the orchestrators/ folder split. (Evidence: git history; medium confidence.)

Line totals by date (net lines):

| Date | Commit | Skills | Hooks | Rules | Agents |
|------|--------|-------:|------:|------:|-------:|
| 07-16 | 313be36 | 2,202 | 2,681 | 485 | 23 |
| 07-30 | 099b492 | 2,221 | 2,953 | 492 | 127 |
| 08-09 | 045e960 | 2,323 | 4,338 | 534 | 162 |
| 08-23 | 5644e79 | 2,425 | 5,472 | 583 | 162 |
| 09-07 | abb1b9c | 2,909 | 7,273 | 626 | 269 |
| 09-26 | 15758da | 2,947 | 8,342 | 704 | 292 |
| 10-17 | 2c8afa8 | 2,965 | 8,750 | 705 | 292 |
| 11-16 | 81fd9c0 | 2,976 | 8,889 | 723 | 294 |
| 12-10 | cdc5b1d | 3,109 | 9,679 | 744 | 294 |
| 12-17 | 43a8210 | 4,710 | 16,241 | 1,151 | 350 |

Commits and completed plans per month:

| Month | 05 | 06 | 07 | 08 | 09 | 10 | 11 | 12 |
|-------|---:|---:|---:|---:|---:|---:|---:|---:|
| Commits | 1 | 5 | 34 | 87 | 8 | 8 | 11 | 34 |
| Completed plans | 0 | 0 | 1 | 10 | 1 | 3 | 5 | 19 |

### I. Process cost

Every guard fix goes through plan, gates, rounds and a PR. Gate round headings in the logs read R1 1,626, R2 838, R3 457, R4 198, R5 73, up to R8. That suggests about half of gated items needed a second round, and some passed the stated cap of 3. The counts are inflated by repeats and need a proper recount. User complaints about the framework in the logs: unwanted sync PRs, questions lost in prose, a bugfix chosen where a full plan was wanted, being told to delete work by hand, and the same memory saved four times. (Evidence: session-log counts; low confidence.)

### J. The proposed shape, judged against the evidence

1. **Phase locks: supported.** This is the 09-01 policy again, and today no hook reads a phase. A suggested shape: one state file in the run folder (run type, phase, plan path), changed only by one trusted script. One write guard looks up role (the harness `agent_type`) times phase in a small table of allowed folders.
   - plan phase: the planner writes the plans folder only.
   - build phase: builders and coders write the product in the worktree; plans and docs are locked.
   - document phase: the documenter writes docs and plan ticks; the product is locked.
   - look-only run: only the report folder is writable.

   This could replace `scope-writes`, `parent-tree-guard` and its ledger, `lane-artifact-shell-guard`, `lane-bind` and `lane-bind-on-launch`, `look-only-shell-guard` and `builder-launch-guard`. That is about 2,200 hook lines and several times that in tests. (Evidence: E6, E8, E9, E25.)
2. **Shell writes are the hard part.** Stop parsing command text and check the effect instead. Compare the changed-file list before and after a Bash call against the same table (`parent-tree-guard` already works this way) and fail the call if a locked folder changed. That removes both the bypasses and the false blocks. The price is catching a bad write just after it happens rather than before.
3. **Agents with clear allow/deny: supported.** Roles already come from the harness and cannot be faked. Give each agent definition a short tool list and let the table do the rest. Whether per-agent tool limits cover every case needed should be checked against the Claude Code docs before planning.
4. **State kept by a cheap model agent: not recommended as stated.** The 09-01 audit is the warning: state that depends on someone remembering to write it went unwritten for a month. A script should own the state file, and any agent may call the script. A cheap agent adds a second thing that can be wrong.
5. **A map turning into a build: supported, and partly present.** #25 lets a look-only run call `resolve-type.sh` with a build type. In the simpler model it is one phase change by the trusted script: the look-only run ends, its report path becomes the build run's input, and the build starts at setup like any other. The map never gains write access.
6. **What to cut or fold, in order of evidence:**
   - (a) the five build types into one build type with a planner-module choice;
   - (b) flag prefix rules, the override tiers and the reject-only `--pipeline` flag;
   - (c) the decision-history text in `SKILL.md`, moved to docs;
   - (d) the 14 restated ideas, each kept in one file;
   - (e) `guard-run`/`guard-audit` once fewer guards exist;
   - (f) types with no recorded use here (live, diagnose, sync), and rigor/committee, but only after the user confirms what the other machine uses;
   - (g) the Antigravity port (about 1,650 to 1,870 hook lines plus a 1,127-line test) if it is not in use.
7. **What to keep:** worktree isolation, the planner/builder split, the blind contract-tester, the three review gates, `push-pr` as sole publisher, the progress log and affected-only tests. The logs show these are the parts in constant use.

## Evidence

Every anchor below comes from the committee's consolidated `accepted.md` (root R = the run worktree, HEAD 88d24e9). Tests, plans and docs are reported separately and are not counted as bloat. Vendored caveman/ultracave/megacave skills (about 309 lines / 2,131 words) are excluded from bloat counts.

Sizes (finding A):

- E1. `agent-agnostic/skills/dae/SKILL.md`: 163 lines / 6,182 words, about 38 words per line, the largest prose file. The `dae/` folder is 13 .md files, 609 lines / 17,863 words (647 / 18,327 with `workflows.yaml`).
- E2. All skills, rules and agents with vendored files excluded: about 2,552 lines / 56,620 words. Next largest skills: push-pr 197/3,645, review-pr 74/2,441, build-dispatch 73/2,227, explore 114/2,018, document-local 72/2,001, review-plan 62/1,925, report.md 49/1,782, review-code 58/1,581, cleanup-merged 48/1,445, build.md 28/1,398, prove.md 28/1,181.
- E3. 18 always-on rules = 569 lines / 9,241 words. Biggest: run-artifacts 48/1,868, plan-format 70/1,618, artifact-locations 36/1,182 (4,668 words together).
- E4. Agents: builder 64/2,369, committee 75/1,831, planner 41/1,342, plan-reconcile 31/1,207. Indexes: `agent-agnostic/AGENTS.md` 306/3,592, root `AGENTS.md` 112/925.
- E5. 58 tracked files in the three hook dirs (55 shell scripts; the other three are README.md, claude-hooks-ignore and statusline.py; checked with `git ls-files`) = 16,366 lines. Largest: smart-lint 1,117, plan-lifecycle 1,034, branch-squash-guard 1,023, smart-test 952, agy-permissions 768, art-approval-guard 758, look-only-shell-guard 709, resolve-type 612, lane-artifact-shell-guard 580, pr-ready-hygiene-guard 528, parent-tree-guard 494, base-race-check 448, agy-hook-adapter 445, sync-install 360, scope-writes 317, dae-run-detect 299. Tests: 93 `.sh` files, 33,847 lines, about 2.07 times the hook code. The Antigravity port is 6 hooks of about 1,650 to 1,870 lines, and its test `agy-port.test.sh` is 1,127 lines. 18 hooks are helper scripts that run only when called by name.

Overlapping guards and shared state (findings B, J):

- E6. `scope-writes.sh:29`, `parent-tree-guard.sh:64` and `look-only-shell-guard.sh:6` all `source dae-run-detect.sh`. `lane-artifact-shell-guard` does not.
- E7. `dae-run-detect.sh` (299 lines) holds the per-session run record behind 10 `dae_*` functions. `dae-run-record.sh` (PostToolUse Bash) writes the record and the guards read it, so guard behaviour depends on an earlier hook's side effect.
- E8. Run state comes from three places: the `.artifacts/progress-log.md` marker walk (scope-writes, parent-tree-guard, workflow-diff-check), the per-session run record (dae-run-detect), and resolve-type's mode. No hook reads an explicit phase value.
- E9. Write-scope concept sizes: `scope-writes` 317 (Write/Edit tools), `lane-artifact-shell-guard` 580 (shell writes to run-dir files), `parent-tree-guard` 494 (after-the-fact check on PostToolUse Bash/Write and on Stop). About 1,391 lines for one concept; about 2,200 lines with `look-only-shell-guard`, `builder-launch-guard` and the write side of `branch-squash-guard`. The other ~14,000 hook lines cover lint and test runners, plan lifecycle, install sync, report validators, art approval and Antigravity. Tests: `parent-tree-guard.test.sh` 2,514 (hook 494, 5.1 times); `lane-artifact-shell-guard` 905 + 353; `scope-writes` 781; `pr-ready-hygiene` 715; `confirm-check` 827.
- E10. The lane-binding chain is 4 scripts: `lane-bind-on-launch.sh` (93 lines) calls `lane-bind.sh`, which writes `lanes/<id>.agent`; `scope-writes.sh` reads it; `lane-artifact-shell-guard` denies shell writes to the same files.
- E11. The two shell-string parsers (`look-only-shell-guard` 709 lines, `lane-artifact-shell-guard` 580 lines) are the likely source of the false blocks. 4 of the last 5 commits are hook changes (#27, #25, #24, #23). At least 8 to 9 completed plans are guard false-positive fixes: look-only-guard-fp, lane-notes-and-guard-fp, parent-tree-guard-baseline, test-leak-shell-guard, progress-log-shell-guard, pr-ready-guard-target, agentic-guard-fixes, hook-timeouts-and-if-scoping, builder-write-scope.
- E12. Push and branch safety is layered: `branch-squash-guard` 1,023 lines on Bash and write tools; `pr-ready-hygiene-guard` 528 and `check-diff-hygiene` 273 run the comment-hygiene check at two points; `art-approval-guard` 758, `no-attribution-guard` 113 and `strip-agent-trailers` 84 also gate commits and pushes; `settings.json` `permissions.deny` at `agent-specific/claude/settings.json:82-104` blocks force-push; the push-policy rule restates it.

Hook wiring (finding D), in `agent-specific/claude/settings.json`:

- E13. 34 hook command entries call 26 distinct scripts (25 without the `guard-run.sh` wrapper). PreToolUse Bash at `:139-190` has 9 entries, all wrapped by `guard-run.sh`: no-attribution, pr-ready-hygiene, art-approval, allow-workflow-cleanup (twice), branch-squash, lane-artifact-shell, look-only-shell (`onFailure: block`) and pgrep-loop. SessionStart at `:128` and `:132` (a `cd ~/repos/agentic && sync-install.sh --check || true` compound).
- E14. `guard-run.sh` (71 lines) writes begin/end markers per call and runs `find … -mtime +0 -delete` on every call (`guard-run.sh:54`). `guard-audit.sh` (66 lines, wired at 4 events) exists only to detect a guard killed by its timeout. Scripts wired more than once: parent-tree-guard 3 times, guard-audit 4, branch-squash 2, art-approval 2, pgrep-loop 2, allow-workflow-cleanup 2.
- E15. PostToolUse on Write|Edit runs 5 hooks: smart-lint, smart-test, claude-install-drift, parent-tree-guard, guard-audit, with a combined timeout budget of 1,080 s. PostToolUse Bash: parent-tree-guard, dae-run-record, guard-audit. Other PostToolUse: Agent (lane-bind-on-launch, guard-audit), AskUserQuestion (confirm-record, art-approval-record). Stop: ntfy-notifier, parent-tree-guard, workflow-diff-check, prose-question-guard, guard-audit. Confirmation chain: plan-gate-warning, then confirm-record writes `confirmations/<action>.json`, then `confirm-check.sh` reads it (129 lines on Claude, 264 on Antigravity; test 827). A normal publish run touches about 14 helper scripts.

Nested logic (finding E):

- E16. 12 types at `agent-agnostic/skills/dae/SKILL.md:51-64` and again at `workflows.yaml:25-36`; 6 pipelines; 7 middle files; 7 planner modules; 5 axes plus `--plan` (rigor alone is 4 phases times 3 levels); committee wrapper at med|high; 4 gate skills plus comment-pr; kickback codes impl-wrong, plan-wrong, map-wrong, needs-input, capped at 3 rounds per gate. The resolver emits 13 or more keys.
- E17. Flags: 10 in the table (`SKILL.md:18-29`) plus `--pipeline`, which exists only to be rejected. Each has its own minimum prefix; `-s` and `-p` are left unassigned. 3 override tiers and a warn-versus-error rule for `--ship` (`SKILL.md:40,42`).
- E18. The 5 build rows (feature, bugfix, hotfix, migration, rework) share pipeline and the `explore`, `rigor`, `ship` and `patience` axes. They differ only in `against`, `planner` and `branch` (`workflows.yaml:25-29`). Four other rows share `explore: deep, rigor.explore: med`. Planner modules plan-feature, plan-rework, plan-migration and plan-bugfix are each 250 words or fewer.

Prose bloat and duplication (finding G):

- E19. Dense single bullets: `SKILL.md:130` (proposal gate, about 400 words), `:132` (Ship, about 350), `:140` (PR gate, 382 words measured, with 5 to 7 variants by pipeline), `:139` (base sync, about 250), `:159` (write allow-list, 207 words measured). Lines 74 and 140 read side by side: line 74 says no control flow keys off a type name; line 140 picks the spec of record per middle file (diagnose, sync, document, report, prove) and names the `analyze` and `prove` types in passing. So the branching is by pipeline, with type names used as labels. That wording sits badly next to line 74, but it is not a real contradiction in behaviour.
- E20. `SKILL.md:31-43` is 13 bullets of decision history, about 1,300 words (an estimate): `:31` "settled … not to be re-litigated", `:33` `--ref` retired, `:35-38` "Why `--rig` not `--r`", "Why `--pl`", "Why `--pat`", `:39` cites commit 5108f1d as a "short-lived reversal", `:41` "briefly both called `rework`", `:67` "alias flips are breaking and intentional", `:70` "plan DP-3", `:73` "behavior change on two shipped rows". Lines with history words: `dae/SKILL.md` 10 to 12, `agent-agnostic/AGENTS.md` 3 to 9, run-artifacts 3 to 5, artifact-locations 2, build-dispatch 2, committee 2. `agent-agnostic/AGENTS.md` carries a "Considered and rejected" list. `SKILL.md:159` ends with "no script change is implied or needed here", which is review commentary.
- E21. Stale cross-references: `SKILL.md:159` cites `verify-run-scope.sh:106` as the plans-dir allowance, but line 106 is the base-branch existence check. `report.md:16` cites `dae/SKILL.md:111` for the `RUNDIR:` contract, but line 111 is the planner seam row.
- E22. Restated ideas, with locations: write allow-list (`SKILL.md:159`, `agent-agnostic/AGENTS.md` scope-writes bullet, `run-artifacts.md:30,34,35`, `build-dispatch.md:9`, `documenter.md:9`); confirmation cadence (`SKILL.md:131,132,143`, push-policy "Permissions", AGENTS.md push-pr row, run-artifacts confirmations bullet); rigor-low-no-committee (`SKILL.md:12,113,119,151`, `explore/SKILL.md:66-72`, run-artifacts committees bullet, `committee.md`); type table (`SKILL.md:51-64`, `workflows.yaml:25-36`, AGENTS.md entry-points row); hook inventory (settings.json, `agent-agnostic/AGENTS.md` hooks section, `hooks/README.md` 246 lines, root `AGENTS.md` twice); no-attribution trailers (the rule at 441 words, AGENTS.md, builder.md, `no-attribution-guard.sh`, `strip-agent-trailers.sh`); ship:chat skip list (`SKILL.md:119,126`, `report.md:16`, `prove.md:8`, the AGENTS.md diagram; `SKILL.md:126` says "reference them, never restate them" and then restates them); run dir dies with worktree (artifact-locations, run-artifacts, `SKILL.md:132,157`, push-pr, cleanup-merged); syllabus unticked until Record (`SKILL.md:155,157`, `run-artifacts:30`, plan-format); plan lifecycle (plan-format, artifact-locations, run-artifacts, `SKILL.md:132,155`); docs root local (artifact-locations, doc-format, AGENTS.md, `SKILL.md:125`); seam rule (`SKILL.md:100,119`, `report.md:16`, AGENTS.md); roles from harness `agent_type` (`SKILL.md:129`, `documenter.md:9`, `build-dispatch.md:9`, AGENTS.md); workflow-diff-check self-scoping (`SKILL.md:163`, AGENTS.md); pointers not payloads (`SKILL.md:160`, `report.md:33`, `orchestrate/SKILL.md:38`, run-artifacts); "holds whether or not a dispatch repeats it" closes `ask-via-wizard:25`, `minimal-code-comments:30`, `optional-inputs:24`. "squash" appears in 16 files and `progress-log.sh` in 10.
- E23. Root `AGENTS.md` Claude-only hook list omits `art-approval-guard` and `art-approval-record`, so it is already stale.
- E24. About 2,400 to 2,600 lines of tests assert wording or wiring in markdown and settings, not behaviour (neutral-wording, `*-rule`, test-scope-*, agent-headers, hook-registrations, dae-spec-wiring, review-gates-spec, report-middle-contract and others), judged from file names. Test infrastructure with its own tests: `run-isolated.sh` 169 lines with a 680-line test; caveman installer tests 619 lines for a 134-line installer. Other large tests: plan-lifecycle 1,621, resolve-type 1,574, workflow-setup-reuse 1,172 (4.5 times), resolve-config-precedence 888 (3.7 times), verify-scope-parsing 735 (3.8 times), resolve-scratch 657 + 664 (6.7 times).
- E25. Other sizes: `project-plans/completed/` holds 58 files (42 plans and 16 specs), 21,341 lines / 310,580 words; the largest are report-pipeline-and-locations (1,396 lines), dae-live-type (1,900) and dae-axes-restructure (1,047). `docs/` is 2,151 lines / 26,658 words (pipeline.md 627/7,077, known-issues 572/6,562, changelog 170/5,101, conventions 274/2,295, architecture 198/1,862). Six `tool-based/` tech dirs (bash, fastapi, git, go, python, react) hold only `AGENTS.md` plus `skills/.gitkeep`. The `look-only-shell-guard` blocked many read-only commands during the audit itself (xargs, awk, du, find -exec, cd, mkdir, sleep, `command -v`).

Findings H, I and the session figures in F and C come from the two extra research agents (git history and session logs), not from file:line anchors. They are rated lower in section 5.

## Confidence + open questions

Confidence:

- High: sizes, hook wiring and duplication. These were verified by the committee of 3 with file:line anchors.
- Medium: the history. It rests on git shas, but the figures are net, not gross.
- Low: session counts. They are text matches, repeats inflate them, there are no per-run time or token figures, and abandoned runs and permission prompts were not measured.

Open questions:

- Is the Antigravity port in use?
- Which types, flags and rigor levels does the other machine (heavy map/analyze use) rely on?
- Do gate rounds really exceed the cap of 3? The round counts need a proper recount.
- Can the effect-based shell check fully replace pre-checks for files git does not track (the run folder)?
- Are per-agent tool limits enough for every case, per the Claude Code docs?

Claims left unverified at consolidation (carried from `accepted.md`):

- Whether jq is installed. `workflows.yaml:6` says "This repo has no jq" but `guard-run.sh:10,21` uses jq when present; the guard denied the check.
- Which libraries the remaining `source` lines load, and what hook bodies beyond the ones quoted do. Bodies of most hooks, build.md, build-dispatch.md, push-pr, review-*, builder.md and committee.md were sized but not read in full.
- Whether each name-matched test really pins prose rather than behaviour.
- Whether the four small planner modules are distinct enough to keep.
- Whether `settings.json` deny entries (`:82-104`) duplicate the auto-mode deny list; not re-read.
- Whether the `workflows.yaml:7` pointer to `resolve-config.sh:21` is accurate.
- The word counts of the history blocks are estimates.
- The committee's consolidated map said 62 hook files; a direct count gives 58.

The next step is not part of this report. Any change needs its own build run.
