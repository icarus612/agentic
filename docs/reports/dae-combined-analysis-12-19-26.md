# dae combined analysis: structure, run steps, time, spec flow

This report re-checks and summarises four earlier reports: the rundown, run speed, spec flow and the complexity audit. Three of them (`docs/reports/dae-rundown-12-19-26.md`, `docs/reports/run-speed-12-19-26.md`, `docs/reports/spec-flow-12-19-26.md`) remain in `docs/reports/` as written. This report corrects them where they differ, and Findings 9 names each old report next to its correction. The fourth, the complexity audit (PR #28), was closed unmerged and is not in `docs/reports/`. The report also adds a measurement of where agent model time goes. A five-reader re-check of the source and a recomputation of the run-speed numbers from raw transcripts found the earlier reports wrong in places.

## Question as asked

The text below is the progress log's "Ask of record" section, copied verbatim.

> 12-19-26 (verbatim): "should we do an analyze to merge the current 3 into one comprehensive one? as well as whatever you just mentioned as a follow up? then take that and turn it into a plan (high rigor on the analysis and plans for this)". Wizard answers 12-19-26: run type = "Yes, switch to analyze"; settings = "Use these settings" (analyze, report, explore deep, rigor high at explore and PR review, ship publish, new worktree dae-combined-analysis, base main); scope = "All four (Recommended)" (rundown, run speed, spec flow, plus the first audit in draft PR #28). Follow-up named in chat: measure how agent model time splits between re-reading context, thinking and writing, and steps per agent type, from the same 28 run transcripts. Standing user notes: ignore idle / user-away time entirely; goal is simpler structure and faster runs with no loss of function; the plan is a SEPARATE later run with its own type ask, high rigor on the plan.

## Method

- Run type: analyze. Explore depth: deep. Rigor: high, ship: publish. Base `main` at 88d24e9. Code counts below are at 88d24e9; the branch later merged `main` at 2d14f38, which changed only `docs/reports/` (so the code counts hold), and the commit count at `67ff018` (the branch HEAD when this was checked) is 193.
- Depth deep means the docs are distrusted as ground truth and the code is trusted. On any conflict between a doc, a report and the source, this report defers to the source (hook scripts, skills, `agent-specific/claude/settings.json`). For measured run data it defers to the cached outputs and the raw transcripts.
- Rigor high means a committee. Five cold `explore` members re-checked the four earlier reports against the source. Disputed and minority claims were re-read (30 re-verifications, 4 left open). The consolidated record is [`explore-accepted.md`](dae-combined-analysis-12-19-26-evidence/explore-accepted.md) in the evidence folder (121 entries: 83 checked claims, 13 cross-report contradictions, 25 findings missed by all four reports, plus overlap tags). Its trace is [`explore-reverify.md`](dae-combined-analysis-12-19-26-evidence/explore-reverify.md). All source-code evidence (hooks, skills, settings, counts, spec flow) in this report comes from `explore-accepted.md` (called `accepted.md` below), not from any one member's claims file. Run-speed numbers come from the recheck and model-time numbers from the two model-time files; where the recheck differs from `accepted.md`'s cache-based readings (A5.x, B11), the recheck takes precedence.
- The four earlier reports are called R1 (rundown, `dae-rundown-12-19-26.md`), R2 (run speed, `run-speed-12-19-26.md`), R3 (spec flow, `spec-flow-12-19-26.md`), R4 (complexity audit, PR #28, closed unmerged). Their claims count here only as far as `accepted.md` confirmed them. Where this report cites an R1 step or an R4 proposal that the committee did not re-trace, it says so.
- Model-time measurement: one agent measured it from the raw transcripts of the same 28 build runs (11 sessions). A second, cold agent recomputed it from scratch with new code. Where the two differ, the recomputation wins. This report states both numbers and says that the check corrected the first.
- Speed numbers in R2 were checked in two ways. The committee checked them against R2's own cached outputs. A cold agent then recomputed the main ones from the raw transcripts with new code, after the original scripts and caches were removed ([`run-speed-recheck.md`](dae-combined-analysis-12-19-26-evidence/run-speed-recheck.md), called "the recheck" below; its code is in its appendix). It marks each item AGREE or DIFFER against R2. Where it DIFFERs, this report states both values, says which it relies on, and gives the recheck's stated cause or "cause not found". Where the recheck and the committee's cache reading disagree, this report relies on the recheck, because it rebuilt the numbers from transcripts. The run data is one week (12-13 to 12-19), 28 runs. By transcript folder that is 18 daedalus-games runs and 10 agentic runs; by working repo it is 18, 9 and 1 (one run in the agentic folder ran in `mythic-made`). R2 wrote 19 and 9, which the recheck did not reproduce.
- Excluded on purpose: time when the user was away or the run was waiting on the user (named only to explain a number); the bodies of the Antigravity port files (its hook files are still counted in the 58 files / 16,366 lines); the full bodies of branch-squash-guard, smart-lint, smart-test, plan-lifecycle, base-race-check and resolve-type.
- Marks: MEASURED and ESTIMATED follow the sources. Anything not marked rests on the cited source line.
- The Findings section is free-organised: a short Summary, then subsections 1 to 9. Its subheadings were chosen for this question. Only the five titled sections of the frame are fixed. Every finding points to the Evidence section by an anchor ID in square brackets. Prose references written "Findings N" mean subsection N of Findings.

## Findings

### Summary

Each point names the subsection that backs it.

- dae is 58 hook files (16,366 lines) with 96 test files (33,863 lines), wired through 34 hook entries. Role separation rests on global hooks, not on agent definitions. (Findings 1)
- One run repeats several jobs (hygiene scan at three call sites, exit-report validation by three parties, base freshness in four places) and keeps run state in three places. (Findings 2)
- Over 28 runs, build is 45.4% of machine time (3,370 min), and for 79.5% of agent-active time only one agent is live. Build is serial because of plan shape, not dispatch. In machine time two or more builders were live for 2.7 h, not the 27.8 h that R2 wrote. (Findings 3)
- Per-call hooks are cheap in wall time because they run in parallel. One Stop hook (`workflow-diff-check.sh`) in one project (daedalus-games, 5.35 h) dominates hook time. Hooks are first a simplicity problem. (Findings 3, hooks)
- Polling loops in the four named patterns cost 774 min (996 min with a fifth pattern). The rule against them is already written and agents break it. The p90 call length is 181 s for every pattern. (Findings 3, polling)
- The earlier "about 80% of agent time is model generation" is wrong. Time with a request in flight is 41.1 h (36.2 h agents, 4.9 h main). Model time follows output tokens, not context size. (Findings 4)
- Every sub-agent starts at 61K to 69K tokens before it does anything, half of all sub-agent context tokens, but this costs tokens more than time. (Findings 4)
- The spec trail breaks at the builder, and the ask file has no legal write location. The first is a convention-line fix. (Findings 5)
- 25 findings were missed by all four earlier reports, each tagged SPEED, SIMPLICITY, BOTH or NEITHER. (Findings 6 and 7)
- The user's four proposals are set against what already exists. No design is added. (Findings 8)
- Where the recheck and the model-time check differ from the earlier reports, the corrections and both values are in Findings 9. This report makes no plan and no recommendation beyond what the evidence supports.

### 1. dae in one picture: structure and size

**What it is.** A set of markdown skills, rules and agents, plus bash and python3 hook scripts wired through one settings file (`agent-specific/claude/settings.json`). [A6.1, A6.3, A3.3]

**Size.** (MEASURED by line and file count at 88d24e9)
- 58 files in the three hook dirs, 16,366 lines. [A6.1]
- Tests: 96 `.sh` files, 33,863 lines, about 2.07 times the hook code. (R4 said 93 files and 33,847 lines; the ratio holds.) [A6.2]
- `skills/dae/SKILL.md`: 163 lines, 6,182 words. The `dae/` skill dir: 609 lines, 17,863 words. [A6.3]
- Settings wiring: 34 hook entries over 26 distinct scripts. Post-edit timeout budget 1,080 s (300+660+30+60+30). That figure is a ceiling, not a run time. [A3.3]
- `project-plans/completed/`: 58 files (42 plans and 16 specs), 21,341 lines (plus or minus one). [A6.8]
- 189 commits at 88d24e9 (193 at `67ff018`, the branch HEAD when checked, after the later merge of `main`). 4 of the last 5 commits are hook fixes (one is typed `feat`). [A6.7, A6.12]
- Six `tool-based/` dirs hold only `AGENTS.md` and a `.gitkeep`. [A6.9]
- 12 types in `workflows.yaml`. The 5 build rows differ only in `against`, planner module and branch prefix. [A6.5]
- The write-scope idea (who may write which file) spans scope-writes, lane-artifact-shell-guard, parent-tree-guard, look-only-shell-guard, builder-launch-guard and the lane-bind pair: about 2,200 lines, about 2,313 with the bind pair. [A6.6]

**Agents and skills.** (Names and models from R1; not re-traced by the committee beyond A2.x.) Planner (opus), builder, coder, contract-tester, documenter, committee, plus fork skills: explore, init-workspace, review-plan, review-code, review-pr, review-race, push-pr, comment-pr, cleanup-merged, and the inline skill document-local. No agent file declares `tools:`, `disallowedTools:` or `hooks:`. All role separation is global hooks reading the harness `agent_type`. [C5]

**Hooks per call.** (Confirmed.) [A3.1, A3.2]
- A Bash call fires 7 PreToolUse hooks (at most 8) and 3 PostToolUse hooks.
- Write/Edit fires 3 + 5 = 8. Agent launch 1 + 2. AskUserQuestion 1 + 2. Stop 5. SessionStart 2. No `Skill` matcher exists, so fork-skill calls fire no hooks.
- `guard-run.sh` wraps 14 of the 15 PreToolUse entries (Bash 9, Monitor 1, write tools 3, Agent 1). Only `plan-gate-warning.sh` is not wrapped. [A3.4]
- Each wrapped call starts jq (three times), mktemp (twice), find and basename, and runs `find -delete` on the audit dir. [A3.5]
- Hooks run in parallel, so trimming a hook that is not the slowest saves CPU, not wall time. [A5.13, C4]

**Run state is kept in three places** and no hook reads a phase. The places are the `.artifacts/progress-log.md` marker walk, a per-session `/tmp` run record, and the output of `resolve-type`. [A1.9] Role and run detection has three bash definitions of `find_parent_worktree` (`scope-writes.sh:33`, `parent-tree-guard.sh:68`, `workflow-diff-check.sh:38`), plus the same run-folder walk written separately in python in `builder-launch-guard.sh` and `lane-bind-on-launch.sh`. [A1.4]

### 2. What one run does

This is the structure of the 36-step `feature` trace in R1. The committee did not re-trace every step. Items it checked carry IDs. Counts are R1's own arithmetic under a no-loop assumption, not a measurement.

1. **Route and setup.** Parse flags, `resolve-type.sh` (reads `workflows.yaml`), resolve docs dir, `workflow-setup.sh` (creates worktree, gitignore entries, run dir, progress-log seed). The progress log is seeded twice: once by `workflow-setup.sh`, once by an instruction in `SKILL.md`. `progress-log.sh --init` has no caller in the repo and its error text is stale. [A2.1]
2. **Plan.** The orchestrator hands the planner the ask as a path. The planner (opus) writes the proposal and its spec. `init-workspace` runs in parallel. `review-plan` runs as a fork. The user approves at a plan gate; `plan-lifecycle.sh promote` moves the proposal into its plan dir; `push-pr --stage open-draft` opens a draft PR after a confirmation.
3. **Build.** The orchestrator reads the syllabus lanes and `(after:)` edges and launches builders. Each builder makes a child worktree, writes a contract, spawns coders and contract-testers per packet, runs affected-only tests, scans hygiene, commits, writes an exit report and hands back. Per lane the orchestrator validates the exit report, runs `verify-scope.sh`, merges, logs, and forks a `push-pr --stage update`. Then it removes the child worktree. Then an integration pass runs. [A2.3, A2.10, C12]
4. **Gate and record.** `review-code`, then the documenter ticks the syllabus, sets spec statuses, writes docs. Unfinished items are saved through the warm planner. `push-pr update`, base sync check, `review-pr`, race check.
5. **Ship and close.** User confirmation, `push-pr --stage finalize` (archives only `plan.md` and `spec.md` into `completed/`, flips the PR to ready), `resolve-type.sh --end`. The user squash-merges. `cleanup-merged` removes the branch and worktree. Several of these steps stop at an ask-list permission prompt (`gh pr ready`, `git branch -D`, parent `git worktree remove`, `git push origin --delete`). The prompts are listed as "likely"; auto mode decides in this setup. [A1.15]

**Other pipelines** (from R1, structure only): `map` and `analyze` use `report.md` with no planner or builders; `document` uses an explore map as the coverage spec; `prove` adds a falsify pass; `diagnose` makes the ranked report the plan; `sync` reconciles shipped work against a plan; `live` is conversational with an `asks/<n>.md` file per ask. `diagnose` never uses `review-plan`. [A2.15]

**Counts per run: R1's model versus measurement.** R1 counted 17 agent spawns, 14 fork invocations and 31 contexts for a 3-lane no-loop feature run. Measured over the 28 runs: about 59 contexts per run on average (median about 45). Per run, builders 6.5, testers 17, coders 14, push-pr 9.5, review-plan 2.4. R1's figure is a no-loop minimum, not typical. [B3]

**Duplicated jobs.** (All CONFIRMED unless noted.)
- Hygiene scan at three call sites: builder teardown, `push-pr` finalize, `pr-ready-hygiene-guard` on `gh pr ready`. The last two scan the same PR diff. [A2.2]
- Exit report validated by three parties. [A2.3]
- `pr-review.md` validated twice; base freshness checked in four places. [A2.4]
- Tests re-run at many layers, including `workflow-diff-check.sh` at every orchestrator Stop. [A2.5]
- Unfinished-items check three times; the planner message is sent even for an empty list. [A2.6]
- Plan layout checked three times; guard-hook authorization four ways. [A2.7]
- Two commit actors for record output with no tie-break text. [A2.8]
- Confirmation is a three-part chain (wizard, `confirm-record.sh` file, `confirm-check.sh` plus `--consume`); the literal action names are absent from `SKILL.md`. [A2.9]
- `guard-run`/`guard-audit` exist only to catch timeout kills. [A2.11]
- "No unclaimed product writes" is enforced in six layers: scope-writes, parent-tree-guard (3 events), verify-scope per lane, `git status` per lane, verify-run-scope at integration and at the PR gate. [A1.7]
- The lane-binding chain protects lane files, but the shell guard also protects the confirmation record, `progress-log.md` for every caller and lane writes into the parent. [A1.6]

**Doc-versus-script disagreements** (confirmed): `hotfix` row names `plan-bugfix+minimal-scope` and no such module exists; `workflow-diff-check.sh:2` says Stop/SubagentStop but only Stop is wired; `SKILL.md:159` and `report.md:16` cite stale line anchors; `SKILL.md:159` calls the two verify scripts "opt-in" while `build-dispatch.md:14` makes verify-scope mandatory. [A2.12, A2.13, A2.14, A1.7]

### 3. Where time goes

Machine time only. The run's user-away time (144.5 h of the 200.7 h wall, 72.0%, recheck) is excluded throughout and is not discussed again. Figures are MEASURED. They come from the recheck (`run-speed-recheck.md`) where it has them, and otherwise from R2's cache (`results.json`, `agg.out`), whose scripts and caches were removed after that run's PR merged. The recheck rebuilt the run selection too. [A5.1]

**Totals.** Wall, user wait and machine time over the 28 runs: recheck 200.7 h / 144.5 h / 56.2 h (3,370 min); R2 200.6 h / 145.0 h / 55.7 h (3,342 min). AGREE. Machine time per run, median / p90: recheck 78.1 / 237.3 min, R2 78 / 232 min. AGREE. The recheck's maximum per run is 629 min (R2 612). 13 of R2's 15 listed per-run values match to the minute; the two that do not are 40 vs 36 min and 289 vs 273 min, and the recheck did not find the cause of that 0.8%. [A5.1, recheck 0 and 1]

**Stage table.** 28 runs, 3,370 min of machine time. The recheck's rows sum to the machine total exactly, because every slice of time is given to one row (highest-priority live stage first; with no agent live: orchestrator tool call running, else a request in flight, else idle). R2's rows summed to 3,418 min against 3,342 min. The report relies on the recheck's rows. Where a row DIFFERs from R2, the old value is shown next to it.

| Stage | Recheck min | Share | R2 min | Verdict |
|---|---|---|---|---|
| build (builder + coder + contract-tester) | 1528.3 | 45.4% | 1512 | AGREE |
| orchestrator idle | 827.1 | 24.5% | 605 | DIFFER |
| planning (planner and explore) | 293.3 | 8.7% | 350 | DIFFER |
| orchestrator tool calls, alone | 137.6 | 4.1% | 133 | AGREE |
| orchestrator model (request in flight), alone | 126.8 | 3.8% | 335 | DIFFER |
| base-sync | 121.8 | 3.6% | 145 | DIFFER |
| plan-review | 97.0 | 2.9% | 95 | AGREE |
| code-review | 86.7 | 2.6% | 97 | DIFFER |
| record (documenter) | 62.2 | 1.8% | 62 | AGREE |
| push-pr / finalize / cleanup agents | 53.6 | 1.6% | 46 | DIFFER |
| pr-review | 20.5 | 0.6% | 21 | AGREE |
| setup | 13.9 | 0.4% | 17 | DIFFER |
| other (4 unclassified agents) | 1.1 | 0.0% | not listed | |
| Sum | 3369.9 | 100.0% | 3,418 | |

- **What holds.** Build is 45% of machine time. Plan-review, record, pr-review, orchestrator tools and build agree within 5%. Orchestrator-alone time in total agrees: 1,105 min in the recheck (model + tools + idle + setup) against 1,090 in R2's table. [recheck 2.1]
- **Orchestrator model, alone: 335 min (R2) against 127 min (recheck).** R2's row was a main-thread gap, not request time. The recheck counts model time only while an API request is in flight and no agent is live. Classing a whole main-thread gap as "model" when it ends in assistant output gives 410 min (ESTIMATED reading of R2's rule), which is closer to R2's figure. The independent model-time check (Findings 4) found 4.92 h of main-thread request time in all, against R2's "main-thread model gaps 38.4 h". That points the same way. The report relies on 127 min. [recheck 2.2]
- **Orchestrator idle: 605 min (R2) against 827 min (recheck).** The time that left the "model" row is waiting, so it moved into idle. The report relies on 827 min. [recheck 2.2]
- **Planning, code-review, push, base-sync and setup differ by 10 to 20%.** They depend on the liveness rule (when an agent counts as live) and on which builders count as base-sync. The recheck says neither of R2's rules is recoverable. This report relies on the recheck's values and does not explain the differences further. [recheck 2.2]
- **Build share.** R2 printed 45.3%; 1,512 / 3,342 is 45.2%. The recheck gets 45.4% (1,528.3 / 3,369.9). The report uses 45.4% and calls it 45%.
- **The old overshoot.** R2's rows summed to 3,418 min (102.3%) against 3,342 min, 76 min over. The recheck's rows sum to the total exactly, so the old overshoot was double counting and not real time. R2's own cause ("counted in two stages") is not supported by the committee's reading of the sweep code, which gives each slice one category. Of four candidate double counts the recheck measured, the closest to 76 min is agent time counted once per live stage instead of once per slice (83.3 min). The other three are 13.8, 22.4 and 157.4 min. R2's per-row values do not line up with the recheck's non-exclusive per-stage values, so this is a likely cause and not a proven one. **Cause not confirmed.** [A5.3, recheck 2.3]
- **The idle bucket: 605 or 552.** R2's table says 605 and its prose says 552 min "over 54 slices of more than 2 min". The recheck shows these are one bucket at two cut-offs: all idle time (605) and the part in slices over 2 min (552), with the 53 min between them in shorter slices. Its own data has the same shape: 827 min in all, 743 min in 97 slices over 2 min, 84.5 min in the 1,977 shorter slices. Of R2's two numbers, 605 is the one that fits a table whose rows must sum to machine time (552 is a subset). The report's own table uses the recheck's matching figure, 827 min, with 743 min in slices over 2 min. Longest slice 38.0 min; R2's 72 min slice at a run end does not appear. [recheck 3]
- **What preceded the 97 long idle slices** (last tool call by any agent in the 5 minutes before): Bash 58 slices (448 min), Monitor 24 (141 min), hand-back 4 (72 min), none 6 (58 min). These four classes cover 92 slices and 719 min; the other 5 slices (about 24 min of the 742.6 min) are not classified in the recheck. R2's "267 min after Monitor in 37 slices" is not reproduced (141 min in 24). Whether idle after Monitor hides real test time filed as idle is not known: `explore-reverify.md` item R29 is still open. [recheck 3]

**Build is serial because of plan shape, not dispatch.** Dispatch is event-driven with a default cap of 5 builders. The lane count per plan is not recorded anywhere. The lever is the planner prompt (more lanes, fewer `after:` edges). [C10] The recheck's figures for how serial the build is:
- **Share of agent-active machine time (2,265 min) by number of live agents:** 1 agent 79.5%, 2 agents 11.4%, 3 agents 5.0%, 4 or more 4.0% (recheck). R2 wrote 44 / 39 / 9 / 8%. The cache reading (committee, A5.5) gave 79 / 11 / 5 / about 5%, which matches the recheck. On raw launch-to-last intervals of all agents the recheck gets 64 / 22 / 8 / 6%. R2's split matches neither. Cause not found. The report relies on the recheck. [A5.5, recheck 4]
- **Builders, raw wall clock** (first to last event, n = 183, includes user waits and builders that are dormant): summed 113.2 h, union 81.2 h, two or more live 27.3 h, saving 28% (recheck). R2: 111.8 / 79.0 / 27.8 h, saving 25% as written (111.8 to 79.0 h is a 29% saving by arithmetic, A5.6). AGREE on the figures.
- **But raw wall is not machine time.** With user wait removed, the recheck gets summed 45.8 h, union 39.2 h, two or more live 5.3 h, saving 14%. Counting only live segments with user wait removed, it gets 30.2 h, 26.5 h, 2.7 h and 12%. So "27.8 h with two or more builders overlapping" is true of raw wall only. In machine time two or more builders were live for 2.7 h. The report relies on the machine-time figures. [recheck 4]
- **Waiting on exactly one agent** (one live agent, orchestrator silent): recheck 1,686 min, 50.0% of machine time. R2 wrote 381 min (11.3%). The committee's reading of R2's cache gave 411.8 min (12.3%, a line labelled "single agent, orchestrator idle"). The recheck could not match 381 under any rule it tried, and the cause of the difference is not found. Per stage the recheck gets build 1,047.4 min (R2 214), planning 244.9 (R2 4), base-sync 120.6, plan-review 88.3 (R2 77), code-review 80.2 (R2 62), record 55.9 (R2 1), push 30.4 (R2 29), pr-review 18.0 (R2 19). The push and pr-review rows are close (30.4 vs 29, 18.0 vs 19); plan-review (88.3 vs 77, +15%) and code-review (80.2 vs 62, +29%) are higher in the recheck, which itself says "agree roughly". Build, planning and record differ most, so R2's rule must have had a condition not in its method text. The report relies on the recheck, and the earlier "base-sync 6.4 min" explanation of the 381 vs 411.8 gap no longer stands: the sources do not explain it. [A5.4, recheck 4]

**Per-lane phases** (recheck, 177 non-base-sync builders; medians against R2). Launch to contract write: 80 s (R2 83 s), p90 430 s (R2 396 s), n = 149. Contract write to first packet: 6 s (R2 6 s). Coder/tester wave span: 273 s (R2 273 s), p90 3,829 s (R2 3,442 s). Last child end to first exit-report write: 126 s (R2 129 s), p90 1,021 s (R2 1,021 s). First exit-report write to builder end: 12 s (R2 12 s), p90 941 s (R2 941 s). Lane wall, launch to last event: 701 s (R2 679 s), p90 5,072 s (R2 5,072 s). The medians agree within 4% (80 vs 83 s is the largest relative gap; 701 vs 679 s is +3%). The p90s agree for four rows and differ for two: launch to contract write 430 vs 396 s (+9%) and wave span 3,829 vs 3,442 s (+11%). Two more details differ. The R2 row "last child end to exit report, 129 s" is reproduced only by keeping 17 negative values (an exit report first written before the last child ended, that is rework after the report). The recheck's separate row that counts the last exit-report write and keeps positive values only gives a 174 s median over 108 lanes. That is a different row, not the same row with the 17 values removed (that would be 103 lanes), so it is not directly comparable to 129 s. R2's "exit report to builder end" p90 of 941 s uses the first exit-report write; from the last write it is 396 s. Base-sync lanes: 6 by the recheck's rule, median wall 164 s. R2 says 577 s. The recheck found no rule that gives 577 s, so that figure is open. [recheck 5]

**Per-lane start-up.** Launch to contract write: median 80 s, p90 430 s in the recheck (R2: 83 s / 396 s; worktree, init-workspace, plan read), n = 149. The report relies on the recheck's 80 s / 430 s. The "about 3.4 h over 149 lanes" is R2's cache figure; the recheck did not recompute it. R2's "builder startup refuted" used time to first tool call only (3.6 s), a different quantity. The recheck confirms the first-tool figures (builder 3.6 s median, coder 12.6 s) and the summed 620 min over 1,665 agents. Every lane, even in a one-lane run, pays a child worktree, init-workspace, merge, a `push-pr update` fork and cleanup. `push-pr update` is mechanical git yet runs as a model fork every time. The 265 forks (about 9.5 per run) are all `push-pr` forks, which include open-draft and finalize as well as update; the push stage (46 min in R2, 53.6 min in the recheck) also takes in cleanup and comment-pr forks. Neither number is `push-pr update` alone. [A5.14, C12, C13, recheck 9]

**Polling.** The recheck counted Bash calls with a result (20,849, all selected agents plus the main thread in run windows). Pattern is a regex on the command (ESTIMATED class).

| Pattern | Recheck calls / min | R2 calls / min | Verdict |
|---|---|---|---|
| `until …; do sleep` | 159 / 318 | 150 / 304 | AGREE |
| `while kill -0` / `pgrep` loops | 16 / 33 | 15 / 33 | AGREE |
| `sleep N; …` at the start | 449 / 403 | 360 / 315 | DIFFER (R2's pattern not recoverable) |
| `timeout N sh -c 'until …'` | 7 / 21 | 21 / 50 | DIFFER (R2's pattern not recoverable) |
| any other loop containing `sleep` | 162 / 222 | not listed | |

The first four patterns total 631 calls and 774 min in the recheck against 546 calls and about 702 min in R2. All five total 793 calls and 996 min. R2's "about 700 min" is the right order of size. The report relies on the recheck: 774 min for the four named patterns, 996 min with the fifth. The sum is not the same thing as real test time: the split between test time and poll rounding was not derived. [A5.15, recheck 6]

Call duration per pattern, from the recheck's polling table (median / p90 / max): `sleep N; …` 2 s / 181 s / 262 s; `until …; do sleep` 171 s / 181 s / 182 s; `while kill -0` / `pgrep` 181 s / 181 s / 181 s; `timeout N sh -c 'until …'` 181 s / 181 s / 181 s; any other loop containing `sleep` 65 s / 181 s / 182 s. The p90 is 181 s for all five patterns. The longest `sleep N;` call is 262 s and its median is 2 s, so the table does not show a per-call cut-off. Three patterns (`until`, `while`/`pgrep`, `timeout`) have medians of 171 to 181 s. The recheck's own sentence that every pattern "tops out at 181 to 182 s" and that calls "are being cut off" is not supported by its table (see the Errata in the evidence README). The report makes no claim about why calls cluster near 181 s.

Other polling counts in this report use other regexes over other scopes and are not additive with the table above or with each other: 579 builder Bash polling loops (`sleep`, `until`, `while kill -0`; Findings 4, avoidable steps) and 782 builder commands that look like polling loops (15.6 h of builder Bash, ESTIMATED class; Findings 4, builder totals). No source reconciles these with 631 or 793, so the report does not combine them. Builder, coder and tester files already say to use Monitor and never sleep or until loops. Agents break the rule. `pgrep-loop-guard.sh` catches only `pgrep -f` loops. No dae text says how the orchestrator should wait. [A5.15, C11]

**Hooks.**
- Stop hook 3 is `workflow-diff-check.sh`, now observed (the Stop-hook records name all five hooks in order), not just inferred. [A5.7]
- Blended: 850 turn ends in run windows, hook 3 median 32.4 s (AGREE: the recheck gets 32.4 s median, 41.4 s p90 on 846 of 850 ends; R2 41.3 s p90). That is a project effect, which R2 did not split and the recheck confirms. daedalus-games: 701 turn ends (hook 3 recorded on 697), median 36.1 s, max 83.1 s, 5.35 h in the cache and 5.36 h in the recheck (R2 wrote about 5.6 h). agentic: 149 ends, median 66 ms, max 0.8 s. Hook 5 (guard-audit) costs about 3 to 4 s per turn end in both projects, 48 min in all. Cause in daedalus-games is not proven; the likely path is the pytest branch. [A5.8, recheck 7]
- `workflow-diff-check.sh` re-runs tests over the whole branch diff at every orchestrator Stop, with no memory of what it already tested, even after turns that only waited on agents. A failing check blocks the stop (exit 2) and forces an extra orchestrator turn. [C2, C3]
- Stop windows: 51.6 min with nothing else running and 254.5 min overlapping live agents (R2 wrote 26 and 280; read from R2's cache, not recomputed by the recheck). The critical-path lower bound is about 52 min. [A5.9]
- `guard-audit` (Stop hook 5) runs in parallel in daedalus. In agentic runs it is the longest Stop hook (median 3.6 s). Its Stop path scans every audit file in the session; files are pruned only after a day, so cost grows with session length: 3.1 to 3.6 s median per turn end, 15 s max. [A5.10, C1]
- Per-call overhead: recorded PostToolUse Edit/Write hook medians are 17 to 97 ms. R2's 0.34 s per Edit/Write is a subtraction against Read, not a hook measurement; its 0.4 s per Bash rests on a 24-call baseline. [A5.11]
- Direct guard timing (about 0.2 s per Bash call in parallel, 0.98 s serial) is arithmetic-correct but a lower bound: the probe ran outside any repo or run, on the idle path. [A5.12]
- `SessionStart:compact` hook 2 (`cd ~/repos/agentic && sync-install.sh --check`) runs in every project: 2.9 s on each of 45 compactions, 130 s. [A5.18, C25]
- **Guard denials.** R2 wrote 276 denials over 28 runs (`lane-artifact-shell-guard` 100, `pr-ready-hygiene-guard` 43, 117 with no parsed guard name). The recheck counts tool results with permission decision `reject` from a hook: 182. By guard, recheck against R2: lane-artifact-shell-guard 97 (100), pr-ready-hygiene-guard 44 (43), scope-writes 19 (1), pgrep-loop-guard 13 (0), art-approval-guard 6 (6), branch-squash-guard, builder-launch-guard and no-attribution-guard 1 each (1 each), parent-tree-guard 0 (3), look-only-shell-guard 0 (3). DIFFER. R2's total included the 117 entries "the parser did not recognise". The recheck's likely make-up of those (ESTIMATED): the 19 scope-writes and 13 pgrep-loop rejections, plus 98 PostToolUse "Test Check" blocking errors from the test hook, which are not guard denials (182 + 98 = 280). Those three parts add to 130, not 117, and 280 is not 276; the 13 and the 4 are not explained, so this make-up is a rough guess only. Separately, 189 PostToolUse blocking-error attachments exist: parent-tree-guard 87 (on Bash), Test Check 98 (Write 54, Edit 44), other 4. R2's "parent-tree-guard 3" misses those 87. A further 66 rejections came from the permission classifier (source `config`), not from a guard. The report relies on 182 guard rejections, about 6.5 per run (182 / 28, arithmetic). Each rejection costs a model turn. [A5.16, A1.12, recheck 8]
- Conclusion supported by the checked data: hooks are first a simplicity problem. Per-call hooks are cheap in wall time because they run in parallel. One Stop hook in one project dominates hook wall time. [B4, C4]

### 4. Model-time measurement

All figures MEASURED unless marked ESTIMATED. A step is one API call. Data: same 28 runs, 1,665 sub-agents plus the main thread in the run windows, 27,976 steps. A second, independent recomputation confirmed the totals below.

**Headline: time with an API request in flight is 41.1 h.** That is 36.2 h in sub-agents and 4.9 h in the main session. The recomputation got 36.21 h and 4.92 h. Both agree. (Summed across parallel agents, not wall-clock.) [M0, K0b]
- It splits: waiting for first output 6.8 h (16%, ESTIMATED: the first measurement estimated it for the 16% of steps that start with text, and the check measured 5.84 h on the rest), thinking 10.4 h (25%), writing tool-call input 22.9 h (56%), writing plain text 1.1 h (3%). The text share and the thinking/text split inside mixed steps are ESTIMATED. [M3]
- By type: builder 11.03 h, planner 7.88, contract-tester 7.53, coder 4.29, general-purpose 4.21, documenter 1.01, Explore 0.25. [K3]

**Correction to "about 80% of agent time is model generation".** The earlier figure measured the gap from the last logged event to the next assistant block (agent 233.7 h, main thread 38.4 h). That gap includes waiting on background children, on background tests and on being resumed. The measurement counts only the span from a request being sent to its last block: 36.2 h for agents and 4.9 h for main. The rest of the earlier figure was gaps. For a builder, Bash run time is 35.7 h (30.2 h with each call capped at 300 s) against 11.0 h of model time, about three times. Of that Bash time, 15.6 h is in commands that look like polling loops (ESTIMATED class) and 7.45 h overlaps a time when one of that builder's own children was alive (see "Builder totals" below). `accepted.md` entry C23 and the confirming note in A5.17 still repeat the 80% figure. The measurement supersedes both. [M7, K4, C23, A5.17]

**Steps per agent run** (median / p90 steps; recomputation agrees). [M1, K5]

| Agent | n | Steps | Tool calls | Model time per run |
|---|---|---|---|---|
| builder | 183 | 40 / 111 | 45 / 110 | 155 s / 457 s |
| coder | 400 | 5 / 13 | 9 / 20 | 24 s / 78 s |
| contract-tester | 487 | 5 / 14 | 8 / 21 | 36 s / 123 s |
| planner | 34 | 50 / 132 | 72 / 185 | 611 s / 1,843 s |
| documenter | 31 | 14 / 53 | 20 / 63 | 49 s / 270 s |
| forked skills (500: review-plan 68, review-code 38, review-pr 37, push-pr 265, init-workspace 90; these named parts sum to 498, and the source map leaves 2 forks unnamed) | 500 | 5 / 13 | 5 / 16 | 12 s / 69 s |
| main session (per run window) | 28 | 100 / 253 (recomputed 99.5 / 253) | 125 / 300 | 452 s / 1,241 s |

79% of builder steps carry exactly one tool call. [M1]

**Context per step and the fixed start.** [M2, K6]
- Median context per step: builder 146K, coder 85K, contract-tester 86K, planner 174K, documenter 142K, forked skills 86K, main 231K. Total context read 4.10 billion tokens over 27,976 steps, 94.5% from cache.
- **Every sub-agent starts at 61K to 69K tokens** before it does anything (first request median: builder 69.4K, coder 61.2K, contract-tester 61.4K, planner 64.4K). That same start is re-read on every later step. It is 70.5% of all context tokens coders read (recomputed; first reported as 71%), contract-tester 68.2%, builder 42.8%, planner 35.6%. Across all sub-agents it is 1,630M of 3,260M context tokens (50.0%).
- What the first request holds, median characters: tool definitions + system prompt 45K to 58K; CLAUDE.md + rules reminder 67K to 69K; deferred-tool and skill listing 42K (p90 about 64K); other reminders 5K to 6K; the task prompt itself 1.1K (coder) to 2.4K (builder). A coder's own task is about 1% of its first request. The recomputation counted the whole first request as "fixed" and did not separate the task prompt.
- Growth per step over an agent's life: builder 69K to 148K (p90 230K), coder 61K to 85K, planner 64K to 217K.
- **Model time follows output tokens, not context size.** Median time to first output does not grow with context: Sonnet 0.74 s at 50 to 100K, 0.66 s at 100 to 150K, 0.65 s at 300 to 500K. It does rise with cache creation (0.60 s with none, 2.35 s over 100K created). Writing time is a straight line in output tokens: 0.0057 s per token for Sonnet (R-squared 0.96), 0.0081 for Opus (0.99) (ESTIMATE, fit; not re-checked by the recomputation). So context re-read is a token cost, not a time cost. [M3]
- The first-step wait on a sub-agent is 1.4 to 1.9 s against 0.7 s on later steps; about 1.1 s extra on each first step, about 0.5 h in all (ESTIMATE). [M3, M6]

**What the model writes.** 19.98M output tokens. Thinking 22.2% (MEASURED), tool-call input 74.9%, plain text 2.9% (both ESTIMATED by character share; recomputation agrees). [M4, K7]
- By agent: builder 5.40M (22.9% / 75.6% / 1.4%), contract-tester 4.40M, planner 3.34M (30% thinking), coder 2.34M, main 2.00M (9.4% text), forked skills 1.74M (15.5% text), documenter 0.51M.
- By tool, share of tool-input tokens (ESTIMATED; counts and writing hours MEASURED): Bash 37.7% (20,841 calls, 8.6 h), Write 26.4% (1,325, 5.9 h), Edit 11.3% (3,828, 2.4 h), SubagentHandback final reports 10.6% (1,520, 2.7 h), Agent launch prompts 6.3% (1,154, 1.6 h), Read 2.1%, SendMessage 1.4%, Monitor 1.3%.
- **Write and Edit by path** (5.65M tokens, 28.3% of output; ESTIMATED tokens). The recomputation corrected the first measurement: [K8]

| What | First measurement | Recomputation |
|---|---|---|
| Test files | 41.9% | 41.9% |
| Product code | 18.7% | **15.5%** (plus 3.3% scratch files under `/tmp/` and `/scratchpad/`) |
| Plans, specs, review records and other run artifacts | 16.8% + 1.3% notes | 19.0% |
| Contracts | 10.1% | 10.1% |
| Exit reports | 7.5% | 7.5% |
| Docs and other markdown | 3.6% | 2.7% |

  The first measurement's "product code" was everything left over, so it held scratch files. Per agent: coder 91.7% product + 5.6% scratch (first said 97% product); builder 6.0% product + 5.6% scratch (first said 12%). Tests against product code: 2.7 times (first said 2.2 times). Builder Write/Edit tokens: contracts 41.4%, exit reports 30.7%, tests 10.1%. Contract-testers write 98.8% test files.
- Bash text: 9.19M characters in 20,841 calls (8.6 h to write). 1,653 heredoc commands (8% of calls) hold 46% of the characters and took 3.3 h. Heredocs by purpose: dae script bodies such as `report-verdict.sh` and `progress-log.sh` 308 calls (0.83 h); inline Python or Node 438 (0.71 h); temp and scratch files 235 (0.64 h); inline Godot scripts 197 (0.32 h). Absolute `/home/` paths are 19% of Bash characters (26% for builders), about 1.6 h (ESTIMATE). [M8]
- Builders write each lane's result twice: 199 exit-report Writes (0.82M characters) and 330 handbacks (0.76M characters). 154 contract Writes, 1.16M characters. [M8]

**Avoidable steps (bounds, not a count).** [M8]
- One tool call per step: 8,709 steps (31%) follow a single-call Read, Grep, Glob or non-polling Bash step (upper bound, 1,206M context tokens re-read). Lower bound 995 steps (3.6%) when only clearly read-only calls count. Each avoided step saves about 0.7 s of first-output wait. About 0.2 h at the lower bound, about 1.7 h at the upper (ESTIMATE).
- Builder end-of-turn steps with no tool call: 1,145 (11%), median 24 output tokens, 0.33 h, re-reading 199M context tokens. 1,128 builder steps call `Monitor`; 579 builder Bash calls are polling loops. The main session has 266 steps that exist only to call `progress-log.sh` (56.2M tokens re-read).
- Found small: repeated reads of the same file by one agent (427 of 2,823 Read calls); launch prompts (short, 2.0M characters in all; the most repeated line is the no-attribution rule).

**Cache behaviour.** [M5, K9]
- 99.9% of steps pay some cache creation; the median is 1.3K tokens. Of 4,101M context tokens, 94.5% was cache read and 5.5% (226M) cache creation (recomputed 5.51%).
- Of creation tokens: first steps (cold starts) 39.7%; steps after more than 5 minutes idle 26.2% (336 steps) in the first measurement, 27.1% (657 steps) in the recomputation, which counts every step after idle, not only misses. The token shares agree. The step-count difference is almost all main-session steps, which use the 1-hour lifetime. The two files' own tables show it (`model-time-check.md:189-191`): the model-time check counts 336 main-session steps and 321 sub-agent steps after more than 5 minutes idle; the first file's by-agent table has 20 main-session misses and 314 sub-agent misses (builder 124, coder 34, contract-tester 47, planner 100, documenter 7, forked skills 2), which is 334 of its 336 (two are not listed by agent). So the gap is the main-session steps (336 against 20), and the sub-agent counts agree to within a few steps (321 against 314 listed). This is read from the two files' tables, not recomputed.
- A sub-agent's first step reads only 14K to 19K tokens from cache and creates 46K to 61K. Sibling coders launched by one builder never share more than about 15K. The only message-level cache marker sits after the task prompt. That this is why siblings cannot share is an inference, not a measurement.
- All sub-agent cache creation uses the 5-minute lifetime (213.3M tokens). Only the main session uses the 1-hour lifetime (12.8M).
- Idle misses cost about 5 minutes of extra wait in all (ESTIMATE). The largest group is the planner resumed after a handback (96 steps, 22.6M tokens).

**Builder long gaps** (the checked file's "gaps over 60 s before a request"). [M7, K10]
- First measurement: 400 gaps, 75.1 h. The recomputation reproduces that only under a rule that counts one wait several times (396 gaps, 74.7 h), because 1,145 builder steps are an end of turn with no tool call. Counted once, it is **260 gaps, 63.2 h**. The check corrected the first figure. Stated literally (a tool result directly followed by a request more than 60 s later) the count is 0: a request always follows a wake-up event within 0.2 s. So these gaps are builders sitting ended-turn until woken. Only 58 of the 260 gaps (11.55 h) start at a tool result; 202 start at an end-of-turn text block.
- What woke the builder (MEASURED; every gap classified by rule, a random sample of 40 read by hand and matched):

| Class | Gaps | Hours | Share |
|---|---|---|---|
| Usage-limit stall, resumed by a "limit has reset" message | 5 | 26.21 | 41% |
| Background shell or Monitor notice (test run, polling monitor), no child working | 152 | 15.96 | 25% |
| Parent message after the builder had already handed back (rework, art approval, record fix) | 35 | 13.80 | 22% |
| Child agent hand-back or child task notice | 65 | 7.17 | 11% |
| Background shell notice while a child worked half the gap or more | 3 | 0.07 | 0% |

- Waiting on a child or a background test is 23.2 h (37%). Excluding the 6 gaps longer than 1 h leaves 254 gaps, 29.5 h (background shell 16.0, child 7.2, parent message 5.3, limit 1.1). Child agents were working during only 1.67 h of all gap time; builders mostly wait for children inside Bash polling or foreground calls.
- Other planner, contract-tester and coder gap totals in the first file (119.7 h, 9.4 h, 4.8 h) reproduce, but carry the same double count for agents with end-of-turn steps and were labelled MEASURED without saying what they are.
- Builder totals (recomputation agrees): request in flight 11.03 h; Bash run time 35.70 h over 6,761 calls (15.6 h of it in 782 polling-loop-like commands, ESTIMATED class; 7.45 h overlaps a time when one of that builder's own children was alive); first event to last event summed over builders 475.6 h.

**Limits of the measurement.** The definition of in-flight time is sound to well under 1%, except that the auto-mode classifier request attached to every assistant line is not logged and its cost is not in the 41.1 h. Thinking content is not stored in transcripts. Not re-checked by the recomputation: the writing-speed fits, the per-agent first-output and thinking columns, the request-blob character breakdown, and all of the avoidable-steps section except the items listed above. [K0b, K11]

### 5. How the spec travels

**The intended model.** `spec.md` holds the Ask of record (verbatim, dated, append-only), a Specs table of `S<n>` rows with a status, and a Rounds table. Status changes go through `mark-spec.sh`. Each plan subphase block carries a `Specs:` line. The documenter ticks the syllabus and sets statuses once, at Record. (R3; hops 2 to 4, 11 to 15 confirmed below.)

**Hops, confirmed against source.**
- Plan checks: `validate-plan.sh` (real path `skills/review-plan/scripts/validate-plan.sh`, not `hooks/validate-plan.sh`) checks the ask block is non-empty, spec IDs are unique and valid, every block cites existing IDs and every ID is cited or on a `Not planned:` line. It does not check that a cited spec is non-dropped. Verbatim-ness is not checked. [A4.3, A4.4]
- **The S<n> trail breaks at the builder.** `builder.md` has 0 matches for "spec"; `build-dispatch.md` carries no spec path or S<n>. The `Specs:` line is in the detail block the builder reads, but nothing says to carry it. Coder and tester blindness hides tests and code, not spec IDs, so adding `Specs:` to the contract and S<n> to Evidence keeps blindness. The fix is a convention line, not an architecture change. [A4.1, C21]
- Exit report Evidence needs one non-blank line. A report with `status: success` and a `-> fail` test line passes validation. [A4.2, C20]
- `met` is set from "all citing subphases ticked + code gate passed", not from per-spec test evidence. [A4.5]
- `check-unfinished.sh` traces only `dropped` rows. The `declined: "<words>"` form is machine-checked as a substring of the Ask, the one place ask text is compared. With no `spec.md` it prints INFO and exits 0. [A4.6]
- Archive refuses open or zero rows, unticked or all-dropped syllabus. `--force-incomplete` is the escape. [A4.7]
- Of the completed specs, only `dae-run-gaps-12-12-26.spec.md` has open rows (S1, S11). 16 spec files: 209 met, 6 dropped, 2 open. Whether it was archived by `--force-incomplete` is unknown. [A4.8]
- `Not planned:` appears in 8 of the completed plan files (R3 said 7 of 16). Only 4 name an undelivered spec. 42 plans in all. [A4.9]
- Bulk Rounds rows (one row for 15, 10 or 5 specs) are the Record instruction working as written ("one row for this Record pass"). [A4.10]
- A `dae-cleanup` proposal seen during the run still cited dropped S2, S3, S4 in four places while its spec had grown to S1 to S17. It was an untracked proposal and a moving target, later withdrawn without being committed. [A4.11]
- Spec integrity: nothing stops the planner or documenter from editing `spec.md` status cells directly (path checks only). Append-only of the Ask of record is also unenforced. [A1.8]

**The ask file has no legal home.** `build.md` and `SKILL.md` say the ask goes to the planner as a path but define none. `live.md:21` tells the router to write `<run-dir>/asks/<n>.md`, which the orchestrator allow-list denies. In a build run the main session has no legal Write location for an ask file at all: inside the worktree the orchestrator list has no `asks/`, outside it a building run record allows only `~/.claude/projects/*/memory/*` and `$TMPDIR/claude-<uid>`. `~/.cache/dae/asks` holds 9 files by earlier convention. A shell-redirect route to `asks/` was not executed. The shell guard does not list `asks/`. [A1.2, A1.3, A4.12]

**The ask is stored twice** (progress log and spec) in practice; whether real logs do this could not be verified. [A4.13]

**Runs without a plan.** `map` and `analyze` use the report's "Question as asked" section verbatim as the spec; `document` uses the explore map and the code; `prove` uses the claim; `diagnose`'s report is the plan; `sync` uses spec + plan + sync report. Verbatim fidelity of "Question as asked" is prose-only (R3; not re-checked by the committee).

### 6. Missed by all four reports

(`accepted.md` section C. Items already used above keep their IDs.)

1. **guard-audit's Stop path** scans every audit file in the session and forks a `find -newermt` per file. 3.1 to 3.6 s median per turn end; the longest Stop hook wherever `workflow-diff-check` is idle. [C1]
2. **`workflow-diff-check` has no "already tested" memory.** A stored tree hash (HEAD plus dirty hash) would skip unchanged turns. It also sits outside the `test-scope` rule. [C2]
3. **A failing `workflow-diff-check` blocks the stop** and forces an extra orchestrator turn. Not counted by R2. [C3]
4. **Hooks run in parallel**, so hook-count trimming is a simplicity lever, not a speed lever. [C4]
5. **No agent declares `tools:`, `disallowedTools:` or `hooks:`.** Agent-scoped hooks are supported per `agent-agnostic/AGENTS.md` but not used, so every global hook fires for every agent. [C5]
6. **Most guards fail open** (missing run record, resolve-config error, python error, timeout). Only the look-only shell guard fails closed (`onFailure: block`, `agent-specific/claude/settings.json:182`, the only such entry in that file), and it is the one producing analyze-run false blocks. [C6]
7. **The run record expires after 720 idle minutes**, after which look-only and build-run fallbacks go inert for the rest of the session. R2's runs span 8 to 24 h wall. [C7]
8. **A read-only state store already exists in embryo** (see Findings 8, proposal a). [C8]
9. **Report-only hooks could be `async`** (docs: `"async": true` runs in the background and cannot block): guard-audit (4 events), `claude-install-drift`, `ntfy-notifier`. No guard strength is lost. [C9]
10. **Build is serial because of plan shape.** [C10]
11. **Polling is a rule-adherence problem, not a hook problem.** [C11]
12. **Per-lane fixed cost** and `push-pr update` as a model fork. [C12]
13. **Builder setup is about 80 s median / 430 s p90 per lane** (recheck; R2 and `accepted.md` C13 say 83 s / 396 s), about 3.4 h over 149 lanes (R2's cache). [C13]
14. **Each builder or coder edit spawns `resolve-config.sh` twice** (plans root, docs root). Unmeasured. [C14]
15. **python3 starts per call**: Bash 3 (branch-squash, lane-artifact, dae-run-record), Agent 2 (builder-launch-guard, lane-bind-on-launch, even for coder and tester spawns). [C15]
16. **parent-tree-guard runs `git status` after every Edit, Bash and Stop by every agent in a run.** It also keeps a plans/docs ledger and follows named worktrees. Per-call cost on large worktrees is unmeasured. [C16]
17. **scope-writes mixes four jobs:** role scope, lane-file binding, confirmation-record denial, run-store denial. A redesign must cover all four. [C17]
18. **The planner may edit `plan.md` and `spec.md` at any stage** (by role, not phase). "Lock plans during build" holds only against builders. This is also how mid-run amend works by design. [C18]
19. **Guards weaker than named:** builder or coder may write a docs file git lists as conflicted during a base merge; the launch guard's "approved plan" is any `plan.md` outside `proposals/` and `completed/`. [C19, A1.14]
20. **Exit report can claim success with a failing test.** [C20]
21. **The spec trail fix is a convention line.** [C21]
22. **The look-only guard blocks measurement inside analyze runs** (`/usr/bin/time`, `{ }` groups, loops, `paste`, `find -name`, `du`, even though settings allow `du`). Direct timing needs a build-type run or an allow-listed script. Every member of this run's committee hit denials on read-only commands and none worked around them. [C22, A1.12]
23. **Model choice and context size as the build-time lever** (C23). Superseded: the 80% figure it relies on is wrong (Findings 4) and model time does not follow context size.
24. **Speed numbers are one week, two projects, 18 of 28 runs in one repo.** Any hook or stage cut needs a re-measure step. [C24]
25. **The SessionStart drift check of this repo runs in every project.** [C25]

### 7. Overlap table

Each finding is tagged SPEED (affects run time), SIMPLICITY (affects structure size or clarity), BOTH, or NEITHER, with the evidence for the tag. Rows 1 to 15 are `accepted.md` section D (which has 16 rows; the 16th is carried here as 15b). Rows 16 to 24 extend it with the model-time findings.

| # | Finding | Tag | Evidence for the tag |
|---|---|---|---|
| 1 | workflow-diff-check whole-diff retest each Stop, no memo [A2.5, C2, C3] | BOTH | 5.35 h hook time in daedalus [A5.8]; duplicates builder and integration tests |
| 2 | guard-run / guard-audit [A2.11, A3.4, C1, C9] | BOTH | 14 wrappers with jq, mktemp, find per call; 3.3 s Stop floor; single purpose |
| 3 | Write-scope concept over about 2,200 to 2,300 lines, 3 state sources, `find_parent_worktree` defined 3 times in bash plus 2 python run-folder walks [A1.4, A1.9, A6.6, C8, C17] | SIMPLICITY | Hooks run in parallel [C4], so fewer guards save little wall time |
| 4 | Lane-binding chain [A1.6] | SIMPLICITY | 5 parts for one write right; 1 Agent hook pair per launch |
| 5 | Shell-text guards and false blocks [A1.12, A5.16, C22] | BOTH | 182 guard rejections, about 6.5 per run (recheck; R2 wrote 276), each a model turn; 1,289 lines of parsers |
| 6 | Five/six-way unclaimed-write check [A1.7] | BOTH | parent-tree-guard on every edit, Bash and Stop; five owners |
| 7 | Build-type rows fold [A6.5] | SIMPLICITY | table-only change; no runtime effect |
| 8 | Plan shape and lane count [C10] | SPEED | one agent live for 79.5% of agent-active machine time; in machine time two or more builders were live for 2.7 h (raw wall 27.3 h includes user waits); build 45.4% of machine time (recheck) |
| 9 | Polling versus Monitor rule [C11, A5.15] | SPEED | 774 min in the four named loop patterns, 996 min with a fifth (recheck; R2 wrote about 700); p90 call length is 181 s for each of the five patterns (max 262 s); rule already written |
| 10 | Per-lane fixed costs and push-pr update forks [C12, C13, A2.10] | BOTH | 80 s median lane setup (recheck; R2 83 s); 265 `push-pr` forks (all stages, not update alone) |
| 11 | Hygiene scan x3, base freshness x4, unfinished-items x3, confirm chain [A2.2, A2.4, A2.6, A2.9] | SIMPLICITY (base freshness and unfinished-items BOTH) | small per-call time; unfinished-items may spawn an opus planner |
| 12 | Ask-file hand-off undefined and unwritable [A1.2, A4.12] | SIMPLICITY | no speed cost measured |
| 13 | Spec trail, `met` derivation, validators [A4.x, C20, C21] | NEITHER | quality and correctness, not time or size |
| 14 | Fail-open guards, run-record expiry [C6, C7] | SIMPLICITY | security reasoning, no time effect |
| 15 | SessionStart drift check [C25] | BOTH | 130 s in data; repo-specific job in a global hook |
| 15b | Async for report-only hooks, resolve-config per edit, python3 starts [C9, C14, C15] | SPEED | small, safe; unmeasured in-run |
| 16 | Fixed 61K to 69K start of every sub-agent, re-read each step [M2, M8] | SPEED (tokens; time small) | 50% of sub-agent context tokens; extra wait about 0.5 h in all (ESTIMATE); model time does not follow context size [M3]. Largest parts are the rules reminder and the skill and tool listing |
| 17 | Bash text writes: dae script bodies and file bodies written through heredocs [M8] | SPEED | Bash is 38% of tool-input tokens, 8.6 h writing; 1,653 heredocs took 3.3 h; 308 are dae script bodies (0.83 h) |
| 18 | Each lane's result written twice, exit report and handback [M8] | BOTH | 199 exit-report Writes and 330 handbacks; 2.7 h writing all handbacks; two records of one result |
| 19 | One tool call per step, builder wake-up and Monitor steps [M8] | SPEED | 0.2 h to 1.7 h bound (ESTIMATE); 1,145 builder steps with no tool call, 0.33 h |
| 20 | Builder gaps: background shell or test waits (152 gaps, 16.0 h) [K10] | SPEED | Ties to polling and Monitor use [C11]; time is waiting, not model |
| 21 | Builder gaps: usage-limit stalls (5 gaps, 26.2 h) [K10] | NEITHER | An external limit, not structure |
| 22 | Builder gaps: dormant after hand-back, resumed by parent message (35 gaps, 13.8 h) [K10] | NEITHER | Evidence shows cause (rework, art approval, record fix) but not a structural lever |
| 23 | Cache misses after idle and cold starts [M5] | NEITHER | first steps 39.7% and idle 26% of creation tokens, but about 5 minutes extra wait (ESTIMATE) |
| 24 | Builder Write/Edit is 77% run artifacts (contracts 41%, exit reports 31%); the 77% total is from the first measurement only, the check confirmed 41.4% and 30.7% [M4, M8, K8] | BOTH | 1.05M tokens of contracts, exit reports, notes; also a records-for-records layer in structure |

### 8. The user's proposals against the evidence

No design is added here. For each proposal: what exists, what is missing, what evidence bears on it.

**(a) A read-only type-and-settings state file, written by one gated script, readable by every agent.**
- Exists: the `/tmp` run-record store. One writer (`dae-run-record` after `resolve-type`), agents denied writes to it (`scope-writes.sh:139-143`), three guards read it. [C8, A1.11]
- Missing: no phase field; build-run guards ignore it (they use the marker walk); the lane-artifact guard ignores it; no wizard confirmation is required to change type; compound commands (`; | & $( backtick newline`) are never recorded, so the state silently does not exist for that session; it expires after 720 idle minutes. [C8, A1.11, C7]
- Evidence: run state is read from three places today [A1.9]. A python3 process starts on every Bash call before the name check in `dae-run-record.sh` [A1.11, C15]. The committee found that R4 section J proposes a phase file without noticing this store; R1 to R3 do not evaluate the user's proposal. Direct guard timing is a lower bound [A5.12], and the committee judged it a simplicity lever first, not a speed lever [C4].

**(b) Phase locks on plans and docs.**
- Exists: role scope by `agent_type`. The builder branch denies the plans and docs roots (`scope-writes.sh:217-238`); the planner may write the whole plans root (`:256-258`); the documenter may write the docs root and any `plan.md`/`spec.md` (`:285`); look-only allows the report scratch dir (`:196-206`), and, in every mode, the memory dir `~/.claude/projects/*/memory/*` (`:189-195`, checked before the look-only branch). [A1.1, A1.5, A1.8]
- Missing: no hook reads a phase [A1.9]. The planner can edit `plan.md` and `spec.md` at any stage, which is also how mid-run amend works (`SKILL.md:156`), so "lock plans during build" holds only against builders. A phase lock is a new rule, not a swap [C18]. `spec.md` status cells and the Ask of record have no write guard beyond role paths [A1.8].
- Evidence: scope-writes mixes four jobs a redesign must cover [C17]. Shell writes are guarded by two text parsers (look-only-shell-guard 709 lines, lane-artifact-shell-guard 580), which judge command text and not effect and produce false blocks both ways [A1.12]. `parent-tree-guard` already works by effect after the call, on Edit, Bash and Stop [C16]. R4 estimated that one table could replace about 2,200 hook lines; the committee confirmed the sizes [A6.6] but not that estimate.

**(c) A required confirmation when the run type changes.**
- Exists: a wizard confirmation chain for three publish actions (wizard question, `confirm-record.sh` writes `<run-dir>/confirmations/<action>.json`, `confirm-check.sh` checks and consumes). [A2.9] The type is resolved by `resolve-type.sh`, and `dae-run-record.sh` records it. [A1.9, C8]
- Missing: no wizard confirmation is required to change type. [C8] Chat (`ship: chat`) runs have no run dir, so no `confirmations/` dir exists for them (R1, not re-traced by the committee).
- Evidence: the confirm chain is a three-part chain whose literal action names are absent from `SKILL.md` [A2.9]. Compound commands are never recorded [A1.11]. R4 states that a look-only run can call `resolve-type.sh` with a build type (#25); the committee did not re-verify that claim.

**(d) A shared block-writes / block-reads helper taking allow and block lists.**
- Exists: shared helper libraries for run and role detection, sourced by `scope-writes.sh`, `parent-tree-guard.sh`, `look-only-shell-guard.sh` and `workflow-diff-check.sh` (`dae-run-detect.sh`); but `find_parent_worktree` is still defined three times in bash (`scope-writes.sh:33`, `parent-tree-guard.sh:68`, `workflow-diff-check.sh:38`); the python files `builder-launch-guard.sh` and `lane-bind-on-launch.sh` carry their own copy of the run-folder walk, not of that function. [A1.10, A1.4] The allow lists are written inline per role inside `scope-writes.sh` (orchestrator `:291-316`, planner `:256-258`, builder `:217-238`, documenter `:285`, look-only `:196-206`). [A1.1, A1.5]
- Missing: no table of allow and block lists shared across the Write/Edit guard, the two shell parsers and the after-the-fact guard. The committee found no read-blocking hook in the files it examined; the only read-side separation found is that coder and contract-tester blindness is carried by what the builder puts in their prompt (the contract slice: `builder.md:27`, `coder.md:7`, `contract-tester.md:7`) and a prose never-read rule (`builder.md:13`), not by a read block. [C21, A4.1]
- Evidence: 182 guard rejections of tool calls in the 28 runs by the recheck's count (R2 wrote 276, of which 117 had no parsed guard name; see Findings 3, guard denials) [A5.16]; every member of this run's committee hit look-only or lane-artifact denials on read-only commands [A1.12, C22]; the look-only shell guard is the only entry with `onFailure: block` (`agent-specific/claude/settings.json:182`; the lane-artifact shell guard at `:175-176` has none) and is the source of the analyze-run false blocks [A1.16, C6]. Most guards fail open [C6].

### 9. Corrections to the earlier reports

The first item is the headline correction. The rest are every claim `accepted.md` marked WRONG, every cross-report contradiction (its section B) with the resolution, the run-speed items where the recheck DIFFERs from R2 (items 11 to 15 and 21 to 21e), and the model-time corrections. The old reports stay in `docs/reports/` as written: R1 is `dae-rundown-12-19-26.md`, R2 is `run-speed-12-19-26.md`, R3 is `spec-flow-12-19-26.md`. A reader of one of those files finds its correction here under the same R-number. R4 (the complexity audit, PR #28) was closed unmerged and has no file on `main`.

**The 80% model-generation figure.** R2 said about 80% of agent time is model generation (a search of `main` finds the claim only in `run-speed-12-19-26.md`, not in the rundown or spec-flow reports; R4 has no file) (agent model gaps 233.7 h, main 38.4 h). Measured time with a request in flight is 41.1 h (36.2 h agents, 4.9 h main). The rest of the earlier figure was gaps. The recomputation agrees on 36.21 h and 4.92 h. `accepted.md` C23 (and the note in A5.17) still repeat the 80% figure; the measurement supersedes them. R2's rank-1 bottleneck wording ("about 80% is model generation") and its §10 remark that 3.2 billion tokens read is "the likely reason model time dominates" are superseded too: model time follows output tokens, not context size.

**Claims marked WRONG (R1 to R4).**
1. R1 A11: "the planner list does not allow it" (gate forks write `*-review.md`). Wrong: the planner may write the whole plans root. The fork writes because any unknown `agent_type` becomes `orchestrator`. [A1.1]
2. R1 5-Q: role and root detection copied in two files. Wrong: three bash definitions of `find_parent_worktree`; the two python files carry a separate copy of the run-folder walk. [A1.4]
3. R1 `scope-writes.sh` anchors `:119-143`, `:157-171`, `:196-212`. Wrong by 25 to 40 lines; correct anchors `:145-174`, `:196-206`, `:217-238`. Behaviour was right. [A1.5]
4. R1 5-N: the lane-binding chain exists only for contract, exit and notes writes. Partly wrong: the shell guard also guards the confirmation record, `progress-log.md`, subagent `lane-bind.sh` calls and lane writes into the parent. [A1.6]
5. R1 C4: art-approval-guard is idle unless a git commit, push or PR call. Wrong: its early-exit regex also matches `.sh`, `.py`, `bash`, `python`, `./`, so every dae script call runs the full guard. [A1.13]
6. R1 5-P / C2: guard-run wraps nine PreToolUse entries. Wrong: 14 of 15. R4's "9 Bash, all wrapped" is right for Bash only. [A3.4, B2]
7. R1 5-A anchors (`workflow-setup.sh:204-215`, gitignore `:105-122`). Wrong: `:241-254` and about `:140-161`. [A2.1]
8. R1 §E dependency: `progress-log.sh --init` error text at `:87` is stale; the mode has no caller. [A2.1]
9. R3 E3: path `hooks/validate-plan.sh`. Wrong directory; real file under `skills/review-plan/scripts/`. [A4.4]
10. R3 §3.4: `Not planned:` in 7 of 16 completed plans. Wrong: 8 plan files contain the phrase, only 4 name an undelivered spec. 42 plans in all. [A4.9]
11. R2 (`run-speed-12-19-26.md`): 19 daedalus-games runs and 9 agentic. Wrong: 18 and 10 by transcript folder (committee and recheck). By working repo the recheck gets 18, 9 and 1, because one agentic-folder run ran in `mythic-made`. The old 19 is not reproduced. [A5.2, recheck 1]
12. R2: single-agent wait 381 min, 11.3%. The committee's cache reading gave 411.8 min, 12.3% (review rows 157.7). The recheck gets 1,686 min, 50.0% of machine time for "exactly one live agent, orchestrator silent", and could not match 381 under any rule. The report relies on the recheck. The earlier explanation "the difference is base-sync 6.4 min and review rows of 157.7, not 156" accounted for about 8.1 of the 30.8 min gap and is withdrawn; the cause of the difference is not found. [A5.4, recheck 4]
13. R2: live-agent share 1 agent 44%, 2 agents 39%, 3 agents 9%, 4 or more 8%. Wrong: the recheck gets 79.5%, 11.4%, 5.0%, 4.0% (the committee's cache reading, 79 / 11 / 5 / about 5%, agrees). R2's own map carries the wrong figure. Cause not found. [A5.5, recheck 4]
14. R2: builder overlap "a modest 25% saving". By arithmetic 111.8 h to 79.0 h is a 29% saving, and the recheck gets 28% on raw wall (113.2 h to 81.2 h). The bigger correction is the basis: that is raw wall, which includes user waits and dormant builders. In machine time two or more builders were live for 2.7 h (R2 wrote 27.8 h), and the saving is 12%. [A5.6, recheck 4]
15. R2: Stop hook 3 median 32 s "on every turn end". Wrong as framed: the blended median is right (the recheck confirms 32.4 s), but it is daedalus-games (701 ends, 697 with hook 3 recorded, median 36.1 s, 5.35 to 5.36 h) against agentic (149 ends, 66 ms). [A5.8, recheck 7]
16. R2: Stop windows 26 min alone, 280 min overlapping. Wrong split: 51.6 min alone, 254.5 min overlapping (total 306 matches). [A5.9]
17. R2: `guard-audit` does not extend the Stop window. True in daedalus, wrong in agentic where it is the longest Stop hook. [A5.10]
18. R2: per-call overhead 0.34 s per Edit/Write (and 0.4 s per Bash). Wrong for Edit/Write (recorded hook medians 17 to 97 ms); weak for Bash (24-call baseline). [A5.11]
19. R2: direct guard timing as "about 0.2 s per Bash". Right arithmetic, but a lower bound (idle path, outside any repo or run). Serial sum wrongly includes `allow-workflow-cleanup`. [A5.12]
20. R2: "builder startup refuted". Median confirmed, p90 higher in the recheck, framing contested: launch to contract write median 80 s (R2 83 s), p90 430 s (R2 396 s), about 3.4 h over 149 lanes (R2's cache). [A5.14, C13]
21. R2: stage table rows "counted in two stages", summing to 3,418 min (102.3%) against 3,342 min. The recheck's rows sum to the machine total (3,370 min) exactly, so the old overshoot was double counting and not real time. The cause is not confirmed (closest candidate: agent time counted once per live stage, 83.3 min). Also in the same table: "orchestrator model thinking, alone, 335 min" is 127 min of request time in the recheck, and "orchestrator idle, 605 min" is 827 min. See Findings 3. [A5.3, recheck 2]
21a. R2: the idle bucket "605" in the table and "552 min over 54 slices" in the prose. These are one bucket at two cut-offs (all idle time; slices over 2 min). The recheck has 827 min in all and 743 min in 97 slices over 2 min. R2's "267 min of idle after Monitor in 37 slices" is not reproduced (141 min in 24). [recheck 3]
21b. R2: polling `sleep N;` and `timeout … until` rows (360 calls 315 min; 21 calls 50 min). The recheck gets 449 calls 403 min and 7 calls 21 min. R2's patterns are not recoverable. The `until` and `while kill` rows agree. [recheck 6]
21c. R2: "276 denials". The recheck counts 182 hook rejections of tool calls. `scope-writes` is 19, not 1. parent-tree-guard shows up as 87 PostToolUse blocks, not 3 denials. [recheck 8]
21d. R2: lane phase "last child end to exit report, median 129 s". The recheck reproduces it only with 17 negative values kept. Its separate row (last exit-report write, positive values only) gives 174 s over 108 lanes, which is a different row and not directly comparable. R2's base-sync lane median of 577 s is not reproduced (the recheck gets 164 s over 6 lanes). [recheck 5]
21e. R2: stage rows planning 350, code-review 97, push 46, base-sync 145, setup 17 min. The recheck gets 293, 87, 54, 122 and 14 min. R2's liveness and base-sync rules are not recoverable. [recheck 2]
22. R4 §D: "up to 9 PreToolUse guards on every Bash call". Wrong against R1: 7 per ordinary call, 8 at most. [B1]
23. R4 history: `bd4b423` dated 09-26. It is 09-27. [A6.12]
24. R4 test counts: 93 `.sh` files, 33,847 lines. Slightly wrong: 96 files, 33,863 lines; ratio 2.07 holds. [A6.2]
25. R4 `SKILL.md:31-43` about 1,300 words; bullets 130 about 400, 132 about 350, 139 about 250. Wrong: 647 words; 311, 255, 177. Lines 140 (382 words) and 159 (207) were exact. [A6.4]
26. R4: "workflow-diff-check had never run" versus R2's "largest hook" (B12): both true at different dates. R4 never says it is now the main hook cost. [B12]
27. R1 stale-anchor finding applies to the reports too: R1 workflow-setup and scope-writes anchors and R3's `hooks/validate-plan.sh` were wrong; re-read anchors before copying. [B13]

**Cross-report contradictions (section B) and resolutions.**
- B1: R4 "up to 9 PreToolUse guards per Bash call" vs R1 "7 (+1)". R1 right.
- B2: guard-run wrapper counts. 14 wrapped in all; R4 right for Bash only.
- B3: R1's model run (17 spawns, 14 forks, 31 contexts) vs R2 measured about 59 contexts per run (median about 45). R1 is a no-loop minimum.
- B4: R2 "hooks mostly refuted" vs R4 and R1 "hook stack is the main cost". Different questions: R2 measures wall time, R4 and R1 count code and processes. Per-call hooks are cheap in wall time (parallel); one Stop hook in one project dominates. Hooks are a simplicity problem first.
- B5: R4 session counts (scope-writes about 528, 1,517 builder launches) vs R2 measured (scope-writes 1 denial, 183 builders). Different windows and methods; R4's are text-match upper bounds. Use R2 for ranking blockers.
- B6: R1 "three hygiene scans" vs R4 "two points". Three call sites.
- B7: R1 `SKILL.md:129` vs R3 `:128` for ask-as-path. `:128`, R3 right.
- B8: R1 `live.md:20` vs R3 `:21`. `:21`, R3 right.
- B9: R1 "only lane files" vs R4 "one guard, several concerns". R4 closer.
- B10: R1 init-workspace per lane vs R2 n=90 forks for 64 of 177 lanes timed. Text says every lane; measured about 1 fork per 2 lanes. Either builders skip it or it is not logged as a fork.
- B11: R2 text vs R2 cache. The committee had the cache win: A5.2, A5.4, A5.5, A5.9. The recheck, built from transcripts, then refines two of these: the single-agent wait (A5.4) is 1,686 min and not the cache's 411.8 min, and the project split (A5.2) is 18 / 10 by folder and 18 / 9 / 1 by working repo (items 11 and 12 above). A5.5 and A5.9 stand (A5.9 not recomputed).
- B12: see above. B13: see above.

**Model-time corrections from the independent check (the check wins; both numbers stated).**
- Builder gaps over 60 s: first measurement 400 gaps, 75.1 h; check 260 gaps, 63.2 h counted once (396 gaps, 74.7 h reproduces the first only under a rule that counts one wait several times). Stated literally the count is 0.
- What those gaps are: first file said waiting on children, tests and being resumed. The check shows 41% usage-limit stalls, 25% background shell, 22% dormant after hand-back, 11% child agent.
- Product code share of Write/Edit output: first 18.7%, check 15.5% (plus scratch 3.3%). Coders 97% product code became 91.7%. Test to product ratio 2.2 became 2.7. Builder product share 12% became 6.0%.
- Docs share 3.6% became 2.7%; records and other run artifacts 16.8% + 1.3% became 19.0%.
- Idle-miss count 336 (26.2%) vs 657 (27.1%): a definition difference, token shares agree.
- Side figure "794 gaps over 60 s, 24,960 at or under" for all agents: not reproduced under any rule tried (858 / 25,457 and 1,030 / 25,285). It does not affect model-time totals.
- "Lines deduped by uuid per session": no duplicate uuid exists, so no dedupe happened. Harmless.
- The first file's "Size of that waiting" table (planner 119.7 h, contract-tester 9.4 h, coder 4.8 h) is labelled MEASURED; the numbers reproduce but carry the same double count.

## Evidence

Paths are relative to `agent-agnostic/` unless prefixed `agent-specific/` or absolute. `SET` is `agent-specific/claude/settings.json`. `DA` marks the cache of the earlier run-speed run; its scripts and caches were removed after that run's PR merged, so `DA/` line anchors cannot be opened. A recomputation of the run-speed numbers from raw transcripts is in the evidence folder ([`run-speed-recheck.md`](dae-combined-analysis-12-19-26-evidence/run-speed-recheck.md); cited "recheck N" by its section number, with its code in its appendix). Evidence files are in [`dae-combined-analysis-12-19-26-evidence/`](dae-combined-analysis-12-19-26-evidence/README.md). Every A, B and C ID cited in Findings resolves to an entry in [`explore-accepted.md`](dae-combined-analysis-12-19-26-evidence/explore-accepted.md) (the consolidated record) and is quoted with that entry's anchors. M and K IDs resolve to line ranges in [`model-time.md`](dae-combined-analysis-12-19-26-evidence/model-time.md) and [`model-time-check.md`](dae-combined-analysis-12-19-26-evidence/model-time-check.md), listed in the bullets under "Model-time anchors" below.

**Guards and write scope** [accepted.md A1, C5 to C8, C16 to C19]

| ID | Anchors |
|---|---|
| A1.1 | `hooks/scope-writes.sh:80-96`, `:291-316`, `:256-258` |
| A1.2 | `hooks/scope-writes.sh:291-316`, `:314`; `skills/dae/live.md:21`; `skills/dae/build.md:9` |
| A1.3 | `hooks/lane-artifact-shell-guard.sh:2` |
| A1.4 | `hooks/scope-writes.sh:28,33,50,70`; `hooks/parent-tree-guard.sh:68,85,105`; `hooks/workflow-diff-check.sh:38-51`; `hooks/builder-launch-guard.sh`; `agent-specific/claude/hooks/lane-bind-on-launch.sh:35-45` |
| A1.5 | `hooks/scope-writes.sh:145-174` (lane files), `:196-206` (look-only), `:217-238` (builder) |
| A1.6 | `hooks/scope-writes.sh:145-174`; `hooks/lane-bind.sh:1-20`; `hooks/lane-artifact-shell-guard.sh:2`; `hooks/builder-launch-guard.sh:70-85` |
| A1.7 | `SET:210-211`, `:262-264,277-279,334-336`; `skills/dae/build-dispatch.md:14,22`; `skills/dae/build.md:15`; `skills/review-pr/SKILL.md:35`; `skills/dae/SKILL.md:159` |
| A1.8 | `hooks/scope-writes.sh:256-258`, `:285` |
| A1.9 | `hooks/scope-writes.sh:176-213`; `hooks/workflow-diff-check.sh:38-58`; `agent-specific/claude/hooks/dae-run-record.sh:98-135`; `hooks/dae-run-detect.sh:242` |
| A1.10 | `hooks/scope-writes.sh:29`; `hooks/parent-tree-guard.sh:64`; `hooks/look-only-shell-guard.sh:6`; `hooks/workflow-diff-check.sh:~36` |
| A1.11 | `hooks/scope-writes.sh:176-184`; `agent-specific/claude/hooks/dae-run-record.sh:13-27` |
| A1.12 | `hooks/lane-artifact-shell-guard.sh:2`; `hooks/look-only-shell-guard.sh:18-26` |
| A1.14 | `hooks/builder-launch-guard.sh:20,51-90` |
| A1.15 | `SET:56-69,106-112`; `hooks/allow-workflow-cleanup.sh:111-123` |
| A1.16 | `SET:178-183` |
| C5 | `agents/*.md:1-5` (frontmatter is name, description, model) |
| C6 | `hooks/scope-writes.sh:99-106,184`; `hooks/builder-launch-guard.sh:90`; `SET:182` |
| C7 | `hooks/dae-run-detect.sh:175,193`; `hooks/scope-writes.sh:184` |
| C8 | `hooks/scope-writes.sh:139-143`; `agent-specific/claude/hooks/dae-run-record.sh:20,27,128-135`; `hooks/dae-run-detect.sh` |
| C16 | `hooks/parent-tree-guard.sh:15-23`; `SET:262-264,277-279,334-336` |
| C17 | `hooks/scope-writes.sh:134-174` |
| C18 | `hooks/scope-writes.sh:239-261`; `skills/dae/SKILL.md:156` |
| C19 | `hooks/scope-writes.sh:228-231`; `hooks/builder-launch-guard.sh:78-84` |
| C22 | `hooks/look-only-shell-guard.sh:20-24`; [`explore-reverify.md`](dae-combined-analysis-12-19-26-evidence/explore-reverify.md) header |

**Duplicated jobs and doc/script gaps** [A2]

| ID | Anchors |
|---|---|
| A2.1 | `hooks/workflow-setup.sh:241-254`; `skills/dae/SKILL.md:125`; `hooks/progress-log.sh:20-23,42,87` |
| A2.2 | `agents/builder.md:58`; `skills/push-pr/SKILL.md:103`; `hooks/pr-ready-hygiene-guard.sh:440,505-507` |
| A2.3 | `agents/builder.md:64`; `skills/dae/build-dispatch.md:14`; `skills/dae/build.md:15` |
| A2.4 | `skills/review-pr/SKILL.md:55`; `skills/push-pr/SKILL.md:68-95`; `skills/dae/SKILL.md:139,142` |
| A2.5 | `hooks/workflow-diff-check.sh:63-80,98-203` |
| A2.6 | `skills/dae/SKILL.md:133-135`; `skills/document-local/SKILL.md:38`; `skills/review-pr/SKILL.md:36` |
| A2.7 | `skills/review-plan/scripts/validate-plan.sh:253-271`; `skills/push-pr/SKILL.md:110`; `hooks/plan-lifecycle.sh:380-412`; `SET:232-238` |
| A2.8 | `skills/document-local/SKILL.md:53`; `skills/push-pr/SKILL.md:62`; `skills/dae/SKILL.md:132` |
| A2.9 | `skills/push-pr/SKILL.md:44,57,125,136`; `rules/run-artifacts.md:33`; `skills/dae/SKILL.md:131,143` |
| A2.10 | `skills/document-local/SKILL.md:38`; `hooks/plan-lifecycle.sh:380-397`; `skills/dae/build-dispatch.md:7`; `agents/builder.md:23` |
| A2.11 | `hooks/guard-run.sh:2,54`; `hooks/guard-audit.sh:1-2`; `SET:268,288,303,350` |
| A2.12 | `skills/dae/workflows.yaml:27`; `agents/planner/` |
| A2.13 | `hooks/workflow-diff-check.sh:2`; `SET:324-355` |
| A2.14 | `hooks/verify-run-scope.sh:106`; `skills/dae/report.md:16`; `skills/dae/SKILL.md:111,125` |
| A2.15 | `skills/dae/diagnose.md:11` |

**Hooks and counts** [A3, A6, C1 to C4, C9, C12 to C15, C25]

| ID | Anchors |
|---|---|
| A3.1 | `SET:139-190` (the `if` entries at `:159`, `:165`), `:274-290` |
| A3.2, A3.3 | `SET:122-352`; timeouts `:249,254,259,264,269` |
| A3.4 | `SET:143-226` |
| A3.5 | `hooks/guard-run.sh:8-11,19-22,40-58` |
| A6.1 to A6.9 | `git ls-files` over the three hook dirs and `tests/`; `wc` counts; `skills/dae/workflows.yaml:25-36`; `project-plans/completed/` |
| C1 | `hooks/guard-audit.sh:19-38,52`; `hooks/guard-run.sh:54` |
| C2, C3 | `hooks/workflow-diff-check.sh:54-80`, `:205-212`; `rules/test-scope.md` |
| C9 | `SET:244-269,330,350`; Claude Code hooks docs |
| C12, C13 | `skills/dae/build-dispatch.md:7,14-26`; `agents/builder.md:23-25`; `DA/agg.out:267-269` |
| C14 | `hooks/scope-writes.sh:224-225` |
| C15 | `agent-specific/claude/hooks/dae-run-record.sh:13`; `hooks/builder-launch-guard.sh:10`; `agent-specific/claude/hooks/lane-bind-on-launch.sh:10` |
| C25 | `SET:131-133` |

**Run speed data** [A5, B3 to B11, C10, C11, C24]. The recheck's own sections are cited as "recheck N": 0 comparison table, 1 selection and totals, 2 stage table (2.1 to 2.3), 3 idle bucket, 4 builder parallelism, 5 lane phases, 6 polling, 7 Stop hooks, 8 guard denials, 9 agent table, 10 old conclusions it changes, 11 blockers. Older anchors were in the cache of the R2 run (removed; see above): `DA/results.json`, `DA/agg.out:33-110` (stage rows), `DA/agg.out:140-170` (agent and tool tables), `DA/agg.out:222-226` (per-call hook medians), `DA/agg.out:232-235` (hook index), `DA/agg.out:243-255` (denials), `DA/agg.out:267-269` (lane setup), `DA/timing.py:95-128,144-171`, `DA/extract2.py:72-73`, `DA/hooktime.py:4-16`, and the explore map `DA/explore-map-run-speed-12-19-26.md:95`. Further anchors: `skills/dae/build-dispatch.md:7,10-12,54-67` (dispatch, cap), `agents/builder.md:38`, `agents/coder.md:18`, `agents/contract-tester.md:17` (no-polling rules).

**Spec flow** [A4]

| ID | Anchors |
|---|---|
| A4.1 | `agents/builder.md` (0 matches for "spec"); `skills/dae/build-dispatch.md:56`; control `agents/coder.md:7` |
| A4.2 | `hooks/validate-report.sh:136-166`, `:146-150` |
| A4.3 | `skills/review-plan/scripts/validate-plan.sh:143-156,158-209,222-250,281-282` |
| A4.4 | no file `hooks/validate-plan.sh`; real file under `skills/review-plan/scripts/` |
| A4.5 | `skills/document-local/SKILL.md:38` |
| A4.6 | `skills/review-pr/scripts/check-unfinished.sh:9-14,74-85,92-108` |
| A4.7 | `hooks/plan-lifecycle.sh:36,148,376,380-412` |
| A4.8, A4.9, A4.10 | `project-plans/completed/dae-run-gaps-12-12-26.spec.md:25,35`; `project-plans/completed/antigravity-port-fixes:78`, `dae-spec-md:58`, `type-binding:71`, `wizard-questions-caveman:52`; `project-plans/completed/lane-notes-and-guard-fp-12-14-26.spec.md:41-45` |
| A4.11 | not citable: an untracked `dae-cleanup` proposal that was withdrawn without being committed (the committee saw it at four places that cite S2, S3 and S4) |
| A4.12 | `skills/dae/build.md:9`; `skills/dae/SKILL.md:128`; `skills/dae/live.md:21,39`; `agents/planner/plan-live.md:6`; `docs/changelog:135`; `hooks/scope-writes.sh:176-213` |
| A4.13 | `hooks/progress-log.sh:27` |
| C20, C21 | `hooks/validate-report.sh:136-166`; `agents/coder.md:7`; `agents/contract-tester.md:7`; `skills/dae/build-dispatch.md:56` |

**Model-time anchors.** Line numbers are in the two measurement files in the evidence folder.
- [`model-time.md`](dae-combined-analysis-12-19-26-evidence/model-time.md) (source 2, "M"): M0 headline `:7-14`; method `:16-31`; M1 steps per agent `:33-52`; M2 tokens and the fixed start `:54-97`; M3 model time by phase and drivers `:99-129`; M4 output by agent, tool and path `:131-177`; M5 cache `:179-209`; M7 check against earlier report `:211-230`; M8 avoidable steps `:232-272`; limits `:274-280`; M6 is `:260` and `:129`.
- [`model-time-check.md`](dae-combined-analysis-12-19-26-evidence/model-time-check.md) (source 3, "K"): verdict table `:9-22` (K0b with `:38-74`); selection `:24-30`; K3 type totals `:52`; K4 builder totals and Bash time `:78-90`; K5 steps `:122-132`; K6 first request `:134-149`; K7 output mix `:151-165`; K8 path table `:167-181`; K9 cache `:183-198`; K10 builder gaps `:91-120`; K11 limits and not re-checked `:209-211`; corrections list `:200-207`.

**Where the committee's checks stand, by ID range.** CONFIRMED, as the committee checked them: A1.1 (contrast WRONG), A1.2, A1.6 (partly wrong), A1.7, A1.8 to A1.12, A1.14 to A1.17, A2.x, A3.1 to A3.3, A3.5 to A3.7, A4.1 to A4.3, A4.5 to A4.8, A4.10 to A4.12, A5.1, A5.7, A5.13 to A5.16, A5.18 (A5.1, A5.15 and A5.16 were checked against R2's cache; the recheck's values, which take precedence, are in Findings 3: stage rows, 774 min of polling, 182 guard rejections), A6.1, A6.3, A6.5 to A6.12 (A4.4, A4.9, A6.2 and A6.4 are left out of the list on purpose: all four are WRONG, corrected in Findings 9 items 9, 10, 24 and 25). WRONG or corrected: see Findings 9. CANNOT VERIFY: A1.3, A4.13, A6.13.

## Confidence + open questions

**Confidence.** High for sizes, hook wiring and counts (verified by five readers at `main` 88d24e9, with `file:line` anchors) and for the model-time totals (two independent computations agree on every headline number except the builder-gap rule and the product-code share, which the check corrected). Medium for the run-speed numbers: the recheck rebuilt them from raw transcripts and agrees with R2 on wall, machine time, build, the review rows, lane phases, the `until` and `while kill` polling rows, the Stop hooks and the agent table; it differs on the stage rows that depend on R2's lost liveness and base-sync rules, the model/idle boundary, the live-agent share, the single-agent wait, two polling patterns and the denial count. Each is stated with both values in Findings 3. Medium for the 36-step run trace, which the committee did not re-trace line by line. Low for R4's session-log counts, gate-round counts and git-history figures: they are text-match upper bounds or net line diffs and conflict with R2's measured counts, so use R2's counts to rank blockers [B5, A6.13]. Speed results come from one week and two projects, 18 of 28 runs in one repo, so any cut needs a re-measure step [C24].

### Open questions and unverified items (carried over in full)

From `accepted.md`:
- **Cause of the 32 s Stop hook in daedalus-games.** No root vitest in its worktrees; the pytest branch is the likely path (`.pytest_cache`, `services/api` present). It needs one direct timing inside a daedalus run worktree, not possible from a look-only run (C22). (`explore-reverify.md` item R3)
- **Stage-table overshoot (about 76 to 79 min in R2's table):** the recheck's rows sum exactly, so it was double counting. The cause is not confirmed; the closest candidate is agent time counted once per live stage (83.3 min) (`explore-reverify.md` item R28, recheck 2.3).
- **Idle-after-Monitor bucket:** R2's 267 min in 37 slices is not reproduced; the recheck has 141 min in 24 slices. Whether this idle hides real test time that would understate build is still not known (`explore-reverify.md` item R29, recheck 3).
- **In-repo per-call guard cost:** R2's probe is an idle-path lower bound; no member could time guards in a worktree (all blocked by look-only).
- **parent-tree-guard and resolve-config per-call cost:** silent hooks, never measured.
- **Shell-redirect route to `asks/`:** not executed (A1.3).
- **Testers 487 vs coders 400:** that more tester re-dispatch explains it is a guess (R30).
- **init-workspace frequency per lane** (B10): skipped or unlogged, unknown.
- **R4 session-log counts, gate round counts, type usage on the other machine:** not re-derived.
- **Whether `dae-run-gaps` was archived with `--force-incomplete`** or before the guard existed.
- **R1 §E 5-R** (plan opened or summarized three ways) and R1's four "likely" permission prompts: not traced live.
- **Hook-index stability for non-Stop events** (AskUserQuestion shows "hook 8-11" against one wired hook, `DA/agg.out:232-235`).

From the model-time files:
- The auto-mode classifier request (`serverClassifierRequest` on every assistant line) has no request line; if it costs model time it is not in the 41.1 h. Not measurable from these fields.
- Text-block time and the thinking/text split inside mixed steps are ESTIMATED. Token shares per tool are ESTIMATED from character counts; JSON overhead is not modelled.
- Thinking content is not stored in transcripts, so what the thinking was cannot be said.
- The avoidable-step counts are bounds, not a count of calls that could truly be merged.
- Not re-checked by the independent recomputation: the writing-speed fits, the per-agent first-output and thinking columns, the request-blob character breakdown, and all of the avoidable-steps section except the items listed.
- That the message-level cache marker position is why sibling coders cannot share cache is an inference, not a measurement.
- The first measurement's helper script was refused by the write guard in this run, so its code is not on disk; the recomputation's code is in the appendix of its file.

From the run-speed recheck (items it could not match under any rule it tried, plus its own limits):
- **R2's base-sync lane set.** The recheck gets 6 lanes with median wall 164 s; R2 says 577 s. No description rule gives 577 s (recheck 5).
- **R2's live-agent share (44 / 39 / 9 / 8%).** Matches neither the recheck's machine-time split (79.5 / 11.4 / 5.0 / 4.0%) nor its raw launch-to-last split (64 / 22 / 8 / 6%). Cause not found (recheck 4).
- **R2's single-agent wait of 381 min.** Not matched; the recheck's definition gives 1,686 min. The 381 vs 411.8 vs 1,686 differences are unexplained (recheck 4). The earlier "base-sync 6.4 min" explanation is withdrawn.
- **R2's liveness rule and idle/model boundary.** The planning, code-review, push, base-sync and setup rows differ by 10 to 20% and cannot be reconciled without R2's lost code. The recheck's own choice of how an agent is "live" (live through a long Bash call) changes totals: splitting on every 90 s gap gives build 886 min; never splitting inside a pending hand-back gives planning 954 min (recheck 2).
- **The 0.8% in per-run machine time.** Two of 15 per-run values differ (40 vs 36 min, 289 vs 273 min); cause not found (recheck 1).
- **R2's polling split** for `sleep N;` and `timeout … until`: old patterns not recoverable (recheck 6). The polling counts of 546, 631, 793, 579 and 782 are from different regexes and scopes and are not reconciled with each other.
- **Run selection.** The recheck rebuilt it with two reconstructed conditions that reproduce R2's run list; a 29th run (12-14 13:41) appears without the first one. The 19 vs 18 daedalus-games run count is not reproduced (recheck 1).
- **Guard denials:** the make-up of R2's 117 unparsed entries is an estimate (182 + 98 = 280 against 276) (recheck 8).
- **Not recomputed by the recheck:** the Stop-window split (51.6 / 254.5 min), the guard-timing probe and the per-call hook overhead (read from R2's cache only).

Carried from R1, R3 and R4 and not settled by the committee:
- R1: whether the four ask-list prompts really prompt (inferred from allow and ask lists); which of the two commit actors for record output wins (A2.8: no tie-break text exists); internals of the long scripts beyond headers; behaviour when loops fire (rework, plan revision, kickback, base move), which R1 counts as "extra if" and does not trace.
- R3: contract files in real runs (none survive, so whether builders cite S<n> in practice is not known); whether `validate-plan.sh` applies correctly to a diagnose-report-shaped plan; whether the `dae-cleanup` plan was amended after S2 to S4 were dropped (its progress log says the planner stopped mid-amend); any exit-report example from a live run; who writes `~/.cache/dae/asks`.
- R4: is the Antigravity port in use; which types, flags and rigor levels the other machine (heavy map/analyze use) relies on; whether gate rounds really exceed the cap of 3 (round counts need a proper recount); whether an effect-based shell check can fully replace pre-checks for files git does not track (the run folder); whether per-agent tool limits cover every case, per the Claude Code docs; whether each name-matched test pins prose rather than behaviour; whether the four small planner modules are distinct enough to keep; the history word counts are estimates.

**Not covered by this run.** The ask also wanted "that" turned into a plan, with high rigor on the plan. The standing note on the ask says the plan is a separate later run with its own type ask. No plan, subphases or recommendations beyond what the evidence supports are in this report. The evidence points at plan shape (more lanes, fewer `after:` edges; C10) as the lever for faster builds, but no plan for it is written here.
