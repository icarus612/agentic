# Where dae build-run time goes

## Question as asked

**12-19-26 — the ask** — give me a detailed low level rundown of the whole dae skill as its own /dae analysis. also i want to make sure that speeding up builds/builder lanes is on our list of things for the planner to plan. I also want an overview of our current "spec driven processes" to make sure we are properly using/passing specs between agents, and lastly i want to make it so that the way you respond to me is done in a spec sort of way. when the Type of run being run changes i want it to require an ask, and i want that ask to be displayed as a 2 screen wizard. first just asks is switching to run type [type] acceptable now? and the second showing the full run perameters you plan oun useing listed out as a table. i want this to be a REQUIREMENT there should be a type and settings vars in artifacts that only one type of agent can run that only the orchestrater can call and it will have a hook guard on it for the wizard comfemation prompt. these files will be readable but not rightable dae and any agent being run. these files, mixed with agent type will dictacte what hooks are run and where. would this simplify our current structure? i want SIMPLIFICATION plans like the one just mentioned (it can be different than this as long as it keeps core functionality/ideas while simplifying archatecture and speeding up run times) hook and builder startup time are our biggest killer i would assume (also do more analysis on where our run speed goes, ignore idle prompt screens in that, as thats just me stepping away and working afk, i want to know where feature run speed gets hit hardest bottle necked. i wan tto fix this without breaking our guards or async style). capture everthing being asked here break it into items to do, and make sure builders and analysis are run in parallel

## Method

- Run type: analyze. Explore depth: deep. Rigor: low, so one focused reader covered this part and there was no committee. No `accepted.md` exists for this report.
- Code and real artifacts were trusted over docs. Here the real artifacts are the session transcripts and direct process timings; no doc was used as a source of numbers.
- Source: the explore map `.artifacts/explore-map-run-speed-12-19-26.md`, a read-only analysis. This report adds no claims of its own.
- **Which numbers are measured and which are estimated.** The source marks each; this report keeps those marks:
  - **Measured** (read from transcript timestamps): wall and machine time per run, the stage breakdown, parallelism, per-agent wall and first-tool times, per-lane phase times, tool-call durations, polling-loop totals, Stop-hook durations (850 turn ends), guard denial counts.
  - **Estimated or inferred**: the critical-path cost of the Stop hook, the per-call hook overhead (about 0.4 s per Bash call, about 0.34 s per Edit/Write), the 1 to 3% wall-time share of per-call hooks, the cost of guard denials, the hook-index-to-script mapping for Stop hooks, and the split of the idle bucket and the polling loops into "real work" versus waste.
- **How time was cut up.** Events were deduped by message `uuid`. A run starts at a main-thread `resolve-type.sh` result containing `PIPELINE=build` and ends when the forked `push-pr --stage finalize` agent last wrote. Only runs whose finalize came before the next start were kept; runs that overlapped another start in the same session were dropped (conservative). User wait (excluded, as the ask requires) is the union of: a gap in the main thread that ends with a genuine user-typed message; an `AskUserQuestion` call from tool_use to result; a tool whose permission decision source was `user_*` or whose pre-execution time exceeded 20 s. Queued-command text and task notifications are not user wait. Machine time is the rest, cut into slices and assigned to the highest-priority live agent's stage (build > base-sync > planning > reviews > record > push > setup); if no agent is live, the orchestrator's own gap is used; if nothing is logged it is "orchestrator idle". Agent activity is split where an agent finished and was resumed after a gap longer than 90 s. Stage mapping uses agent type plus the description string; committee members inherit their parent's stage.
- **Coverage limits of the source:**
  - 28 complete dae build runs (feature 19, bugfix 6, rework 1, migration 1, hotfix 1), 12-13 to 12-19, from daedalus-games (19) and agentic (9).
  - Pre-execution time is recorded for only about 1,100 main-thread Bash calls, not all.
  - A `hook_*` attachment with `durationMs` is written only when a hook produced output, so silent PreToolUse guards leave no timing record (62 outputs seen, median 164 ms). Stop hooks are named only as "command hook N".
  - The raw Bash and Edit totals contain multi-hour outliers that are permission or stall waits (for example 4 Edits at about 2,125 s each, and `git status` once at 4,349 s). Medians and p90 were used; capped totals exclude calls over 300 s.
  - The direct process timing of guards was taken with a quiet machine and a warm cache, for PreToolUse Bash guards only.
  - The plan's real lane count is not recorded in transcripts; "builders" is a proxy.

## Findings

The organization of this section is free; only the five titled sections are fixed. Evidence references point to section 4.

### 1. Headline

- Wall time summed over the 28 runs is 200.6 h. Of that, 145.0 h (72%) was the user being away, so machine time is 55.7 h. Per run, machine time has a median of 78 min and a p90 of 232 min. (Measured. E1)
- **Hook time is not the main cost.** The one big hook is Stop hook number 3, inferred to be `workflow-diff-check.sh`, which takes a median of 32 s on every turn end. Everything else is small per call. (E6, E7)
- **Builder startup is not the main cost either.** The typical builder reaches its first tool call in 3.6 s. The typical coder takes 12.6 s and the typical tester 4.3 s. The mean is skewed by a heavy tail. (E4)
- **Build lanes are 45% of machine time, mostly model time.** Orchestrator "idle, nothing logged" is 18%, and planning is 10.5%. (E2)

### 2. Runs measured

Complete means a `push-pr --stage finalize` was reached before the next build-run start in the same session. Latest 15 runs, by start (UTC):

| Session | Project | Start | Type | Builders | Wall | Machine |
|---|---|---|---|---|---|---|
| a81e8a7a | agentic | 12-16 23:11 | feature | 6 | 3.6h | 104m |
| a47e2446 | daedalus-games | 12-16 23:17 | bugfix | 2 | 65m | 37m |
| 09c60642 | agentic | 12-17 02:03 | bugfix | 2 | 85m | 46m |
| 09c60642 | agentic | 12-17 05:21 | bugfix | 1 | 7.8h | 14m |
| a47e2446 | daedalus-games | 12-17 05:37 | feature | 14 | 11.4h | 80m |
| fd30b37a | daedalus-games | 12-17 20:20 | feature | 1 | 40m | 18m |
| 1b523f1a | daedalus-games | 12-17 20:25 | rework | 9 | 4.3h | 111m |
| f672a760 | daedalus-games | 12-17 20:27 | feature | 6 | 2.3h | 76m |
| 09c60642 | agentic | 12-17 21:13 | feature | 9 | 4.2h | 51m |
| f672a760 | daedalus-games | 12-18 02:07 | feature | 11 | 12.0h | 201m |
| fa2b8664 | daedalus-games | 12-18 02:42 | feature | 11 | 11.4h | 170m |
| 15886f8b | daedalus-games | 12-18 06:27 | feature | 11 | 8.1h | 215m |
| 09c60642 | agentic | 12-18 07:30 | bugfix | 3 | 7.6h | 36m |
| fa2b8664 | daedalus-games | 12-18 17:31 | feature | 4 | 8.1h | 102m |
| f672a760 | daedalus-games | 12-18 17:39 | feature | 12 | 23.7h | 273m |

The full 28 add these earlier runs (session: type and start, UTC):
- 1b307000: feature 12-13 19:36, feature 12-14 19:48, bugfix 12-14 21:58
- 09c60642: feature 12-14 19:45, feature 12-14 19:59, hotfix 12-14 21:18, feature 12-16 20:19, feature 12-16 22:24
- ff65272f: feature 12-15 05:21 (10.2 h machine), bugfix 12-16 17:55
- a47e2446: migration 12-15 14:38, feature 12-16 06:58
- bd1ea554: feature 12-16 23:05

"Builders" is the count of builder agents started inside the run window. It includes lane builders and base-sync builders and is a proxy for lanes. (Measured. E1)

### 3. Stage breakdown (machine time)

Shares are of machine time. (Measured. E2)

| Stage (28 runs) | Total min | Median/run | p90/run | Share |
|---|---|---|---|---|
| build (builder + coder + contract-tester) | 1512 | 31.6 | 126.6 | 45.3% |
| orchestrator idle, nothing logged | 605 | 1.2 | 57.6 | 18.1% |
| planning (planner and explore) | 350 | 9.8 | 24.9 | 10.5% |
| orchestrator model thinking, alone | 335 | 6.1 | 24.0 | 10.0% |
| base-sync | 145 | 0 | 7.8 | 4.3% |
| orchestrator tool calls, alone | 133 | 1.4 | 12.3 | 4.0% |
| code-review | 97 | 0.7 | 12.7 | 2.9% |
| plan-review | 95 | 2.5 | 7.9 | 2.8% |
| record (documenter) | 62 | 1.3 | 5.8 | 1.9% |
| push-pr / finalize / cleanup agents | 46 | 1.5 | 2.8 | 1.4% |
| pr-review | 21 | 0.5 | 1.5 | 0.6% |
| setup (init-workspace and orchestrator before the planner) | 17 | 0.5 | 0.9 | 0.5% |

The rows add up to 3,418 min (102.3%), which overshoots the 3,342 min machine total (55.7 h) by about 76 min (2.3%), so some time is counted in two stages. The source map does not explain the overlap.

Latest 15 runs only: machine total 25.6 h, median 80 min, p90 209 min. Build is 52.3%, planning 12.4%, orchestrator idle 11.7%, orchestrator model 8.4%, code-review 3.1%, plan-review 3.0%, orchestrator tools 3.0%, record 2.0%, push 1.8%, base-sync 1.3%, pr-review 0.6%, setup 0.5%.

**What the "idle, nothing logged" bucket is.** It is slices over 2 min where the orchestrator turn ended and no agent was producing events. It totals 552 min over 54 slices. 267 min of that (37 slices) sat right after an agent called `Monitor`: waiting on a background test, e2e or pnpm process. The other 285 min is not attributable from the logs, including one 72 min slice at the end of a run. That part is **unknown, not hook time**. Stop-hook windows with nothing else running account for only 26 min of it.

### 4. Parallelism and single-agent waits (measured, E3)

- Builder lanes: 111.8 h of summed builder wall time collapses to 79.0 h of union time. 27.8 h had two or more builders overlapping. Overlap is a modest 25% saving, so build is largely serial.
- Share of agent-active time by number of live agents: 1 agent 44%, 2 agents 39%, 3 agents 9%, 4 or more about 8%.
- Time the orchestrator waited on exactly one agent with nothing else running: 381 min, 11.3% of machine time:

| Stage | Min |
|---|---|
| build | 214 |
| plan-review | 77 |
| code-review | 62 |
| push | 29 |
| pr-review | 19 |
| planning | 4 |
| record | 1 |

- Plan-review and code-review are almost entirely serial waits. Plan review, code review, record and push are strictly sequential stages.

### 5. Agents (all 28 runs, measured, E4)

"1st tool" is the time from the parent's tool_use timestamp to the child's first tool_use. It includes the parent finishing its whole multi-launch message (a builder emitting 15 `Agent` calls in one message needs about 50 s of generation before any start; seen in session ff65272f), so it is an upper bound on true startup.

| Agent | n | Wall median / p90 | 1st tool median / p90 | Output tokens |
|---|---|---|---|---|
| planner | 34 | 4771 s / 41843 s (spans user waits) | 2.8 s / 4.0 s | 3.34M |
| builder | 183 | 679 s / 5073 s | 3.6 s / 16.9 s | 5.40M |
| contract-tester | 487 | 52 s / 415 s | 4.3 s / 17.0 s | 4.40M |
| coder | 400 | 44 s / 222 s | 12.6 s / 28.7 s | 2.34M |
| documenter | 31 | 112 s / 976 s | 3.2 s / 7.2 s | 0.51M |
| skill:review-plan | 68 | 79 s / 222 s | 0.4 s / 0.7 s | 0.86M |
| skill:review-code | 38 | 68 s / 504 s | 0.5 s / 0.8 s | 0.34M |
| skill:review-pr | 37 | 30 s / 72 s | 0.0 s / 0.8 s | 0.13M |
| skill:push-pr | 265 | 10 s / 30 s | 0.0 s / 0.4 s | 0.29M |
| skill:init-workspace | 90 | 18 s / 29 s | 0.0 s / 0.7 s | 0.12M |
| Explore | 8 | 141 s / 181 s | 7.5 s / 23.0 s | 0.11M |

- Total output tokens across agents: 17.98M. Context read (input plus cache) is about 3.2 billion tokens.
- Summed launch-to-first-tool over 1,658 agents is 620 min. Documenter accounts for 329 min of that through a few very long queue delays, builders 129 min, coders 97 min, testers 61 min.
- Coder startup is the standout. Its median of 12.6 s is about 29% of a median coder's wall time (44 s). Mean startup is 14.7 s for coders, 7.5 s for testers and 42 s for builders.

### 6. Per builder lane (measured, 183 builders, 177 non-base-sync, E5)

| Phase | n | Median | p90 | Notes |
|---|---|---|---|---|
| Lane wall | 177 | 679 s | 5072 s | mean 2273 s |
| init-workspace | 64 | 17 s | 27 s | the forked skill itself |
| Launch to contract write | 149 | 83 s | 396 s | includes phase 0 and plan reading |
| Contract write to first packet | 114 | 6 s | 14 s | |
| Coder/tester wave span | 122 | 273 s | 3442 s | |
| Last child end to exit report (e2e tail) | 120 | 129 s | 1021 s | |
| Exit report write to builder end | 174 | 12 s | 941 s | |
| Orchestrator merge-back (builder end to next `push-pr --stage update` end) | 172 | 72 s | 3296 s | mean 1678 s; not user-wait-adjusted |

- Rework (estimate: waves are clusters of launches within 240 s, so round counts are an estimate): of 177 lanes, 92 had one coder/tester wave; 30 had two or more, split 17/6/3/2/2 for 2/3/4/5/6 waves; 55 had none tracked.
- Base-sync builders: 6 lanes, median wall 577 s.
- The merge-back tail p90 is long because it spans the orchestrator ending its turn (Stop hook) and the notification wait. It is a tainted upper bound, not command time.

### 7. Tool calls (measured, E8)

All numbers are tool_result minus tool start, so they include the PostToolUse hook chain.

| Tool | n | Median | p90 |
|---|---|---|---|
| Bash | 20,498 | 0.71 s | 5.5 s |
| Edit | 3,854 | 0.37 s | 0.50 s |
| Write | 1,321 | 0.35 s | 0.50 s |
| Read | 2,841 | 0.02 s | 0.10 s |
| Agent (foreground and background launch) | 1,154 | 3.3 s | 19.7 s |

- Model time versus tool time: main-thread model gaps total 38.4 h; agent model gaps total 233.7 h; Bash execution is about 51 h of cumulative agent time (about 42 h with calls over 300 s excluded). Roughly 80% of agent time is model generation.
- Bash by class, capped at 300 s (calls / total min): other 5,606 / 1,166; build-test-install 4,154 / 688; git-read 3,085 / 307; git-local 1,293 / 113; shell-read 2,708 / 60; validate-verify 1,143 / 39; dae-scripts 667 / 30; progress-log 921 / 29; git-remote 361 / 20; gh 261 / 9; workflow-setup 280 / 7.
- Polling sleeps are the largest slice of "other". Agents wait on background tests with shell loops:

| Pattern | Calls | Total min | Avg |
|---|---|---|---|
| `sleep N; cat ...` | 360 | 315 | 52 s |
| `until grep -q 'Exit code' ...` | 150 | 304 | 121 s |
| `timeout N sh -c 'until ...'` | 21 | 50 | 142 s |
| `while kill -0 ...; do sleep` | 15 | 33 | 131 s |

  Together about 700 min (11.7 h) of cumulative agent time spent polling for background test or e2e runs. The total is measured. How much is real test runtime versus poll rounding and wake-up latency cannot be separated here.
- Slowest real commands (over 300 s): `godot4 --headless` 1,658 s, `run-isolated.sh` 5,682 s, `run_tests.sh --touched` runs of about 72 s each, and godot builds. Nothing in the dae scripts (validate, verify, progress-log, workflow-setup, git remote) exceeds 190 s. Their medians are 0.4 to 2.1 s.

### 8. Hooks (mixed: measured and estimated, E6, E7)

**Stop hook number 3, inferred to be `workflow-diff-check.sh` (runtime measured; critical-path cost estimated; script identity inferred).**
- 850 turn ends: median 32.4 s, p90 41.3 s, max 83 s. Total about 5.6 h of hook runtime. The turn does not complete until the hook finishes (end-of-turn to stop-hook-summary gap median 32.5 s).
- If hook 3 is `workflow-diff-check.sh` (inferred), the script runs `vitest related`, `go test` or `pytest` on every changed file in the run's parent worktree, on every orchestrator turn end. Outside a dae worktree it takes about 59 ms.
- Stop-hook windows with nothing else running: 26 min (0.8% of machine time), a direct serial loss. Stop-hook windows overlapping live agents: 280 min; the agents keep working but the orchestrator cannot react. 543 task notifications and agent messages that arrived during a Stop window waited a median 7.8 s (p90 32.5 s), 119.5 min in total, an upper bound on added delay.
- **Critical-path cost estimate: 26 min to about 2 h, which is 0.8% to 3.6% of machine time.** Stop hook 5 (`guard-audit.sh`) runs in parallel and does not extend the window.
- The hook-index-to-script mapping is inferred from the Stop order in settings and cross-checked against an earlier session that named the scripts: hook 1 at 18 ms (`ntfy-notifier.sh`), hook 2 at 95 ms (`parent-tree-guard.sh`), hook 3 `workflow-diff-check.sh` (inferred), hook 4 at 93 ms (`prose-question-guard.sh`), hook 5 at 3.35 s (`guard-audit.sh`). That mapping is inferred, not read from a name.

**Per-call hooks (estimate, with a small baseline).**
- A trivial Bash command (`ls`, `cat`, `git status`) takes a median 0.64 s in dae runs; the non-dae sample is only 24 calls with a median of 0.23 s. That implies about 0.4 s of overhead per Bash call from pre- and post-hooks.
- Edit and Write take a median 0.36 s against 0.02 s for Read: about 0.34 s from PostToolUse.
- Cumulative: 20,498 Bash calls x 0.4 s is about 2.3 h; 5,175 Edit and Write calls x 0.34 s is about 0.5 h; about 2.8 h in total, spread across parallel agents, so roughly 1 to 3% of wall time. The only non-trivial per-call outliers are `PostToolUse:Edit`/`Write` hook 2 (`smart-test.sh`): median 27 to 97 ms recorded, max about 44 s.
- `SessionStart:compact` hook 2 costs a median 2.9 s on each of 45 compactions, 130 s total.

**Direct process timing** (20 runs each, payload `git status` on a PreToolUse Bash input, via `guard-run.sh`, mean ms; measured on a quiet machine with a warm cache). "Bare" is the guard alone with no `tool_use_id`; "wrapper" is the real wrapper with a `tool_use_id`, which also writes audit files:

| Guard | Bare | With wrapper |
|---|---|---|
| no-attribution-guard | 80 | 139 |
| pr-ready-hygiene-guard | 199 | 215 |
| art-approval-guard | 25 | 67 |
| allow-workflow-cleanup (wired twice) | 34 | 78 |
| branch-squash-guard | 91 | 137 |
| lane-artifact-shell-guard | 92 | 136 |
| look-only-shell-guard | 34 | 79 |
| pgrep-loop-guard | 101 | 130 |

Sum if serial: 654 ms bare, 980 ms wrapped. As parallel max: 199 ms bare, 215 ms wrapped. The PreToolUse Bash chain therefore costs about 0.2 s per call if the harness runs hooks in parallel, which the 0.38 s median pre-execution gap supports. The transcripts do not state whether hooks run in parallel. Skipped (they write or record state): the PostToolUse chain, the Write/Edit guards and the Stop hooks.

**Guard denials (counts measured, cost estimated).**
- 276 denials over 28 runs: `lane-artifact-shell-guard` 100; `pr-ready-hygiene-guard` 43; `art-approval-guard` 6; `parent-tree-guard` 3; `look-only-shell-guard` 3; single denials from `no-attribution-guard`, `scope-writes.sh`, `branch-squash-guard`, `builder-launch-guard`; 117 more had a message the guard-name parser did not recognise.
- Per denial the model's reaction (denial result to next tool_use) has a median of about 1.7 to 1.9 s, 15.6 min in total. Adding the wasted generation of the denied call (75.7 min, an upper bound) gives 16 to about 92 min of agent time, which is 0.5% to 2.8% of machine time, spread across parallel agents.
- `parent-tree-guard` is the expensive one: 3 denials with a 74 s median reaction, 4.1 min in all.

### 9. Top 10 bottlenecks (machine time, all 28 runs; confidence in brackets)

Many of these overlap in cumulative agent time, so they do not sum to 100%. "M" = measured, "E" = estimated.

| Rank | Bottleneck | Size | Basis | Confidence |
|---|---|---|---|---|
| 1 | Build lanes | 1512 min, 45.3% of machine time; about 80% is model generation, not tools | M | High on the number; medium on the model/tool split |
| 2 | Orchestrator idle, nothing logged | 605 min, 18.1%; about 267 min follows a `Monitor` background wait; another 285 min unattributable; only 26 min is Stop-hook time | M, cause ambiguous | Medium on the cause |
| 3 | Planning (planner and explore) | 350 min, 10.5%; median 9.8 min, p90 24.9 min per run (user waits excluded) | M | Medium-high |
| 4 | Orchestrator model thinking while nothing else runs | 335 min, 10.0%; main-thread model gaps total 38.4 h cumulative | M | High |
| 5 | Polling sleep/until loops for background tests | about 700 min (11.7 h) cumulative agent time | M as durations; split between real test time and poll waste unknown | High on the number, low on the split |
| 6 | Reviews (plan, code, PR) | 213 min, 6.3%; 156 of 213 min is the orchestrator waiting on one review agent with nothing else running | M | High |
| 7 | Base-sync builders | 145 min, 4.3%; concentrated in a few runs (p90 per run 7.8 min, median 0) | M | High |
| 8 | Stop hook number 3 (inferred to be `workflow-diff-check.sh`) | 5.6 h runtime; 26 min to about 2 h on the critical path (0.8% to 3.6%) | Runtime M; critical-path share E; hook-to-script mapping inferred | Medium-high |
| 9 | Per-call hook overhead (Pre/PostToolUse chains) | about 2.8 h cumulative, roughly 1 to 3% of wall time; direct timing gives about 0.2 s per Bash call in parallel | E, with a 24-call non-dae baseline | Medium-low |
| 10 | Orchestrator tool calls while nothing else runs, plus record, push and setup | about 133 + 62 + 46 + 17 = 258 min (4.0% + 3.7% = 7.7% of 3,342 min); no single dominant piece (largest orchestrator pieces: build/test/install commands 39 min, `progress-log.sh` 12 min) | M | High |

Guard denials (16 to about 92 min, 0.5% to 2.8%, estimated) and agent startup (coders 97 min, builders 129 min cumulative, measured) fall just below the top 10.

### 10. What the numbers do and do not support

- **Owner suspicion on hooks: mostly refuted.** The per-call guard chain is about 0.2 s per Bash call; guard denials cost under 3% of machine time. The one large hook, Stop hook number 3 (inferred to be `workflow-diff-check.sh`), runs about 32 s on every turn end and costs 0.8% to 3.6% of machine time on the critical path, plus up to about 2 h of delayed agent-to-orchestrator messages. It is the only hook worth fixing, but the script identity is inferred and should be confirmed by timing that hook directly before changing it. The suggested fix: run it only when files changed since the last run, or not on a turn end that is just waiting on agents.
- **Owner suspicion on builder startup: refuted.** Builders start in a median 3.6 s, and init-workspace takes a median 17 s. Coder startup is the larger tail (median 12.6 s), and that time is mostly the parent finishing a long multi-launch message.
- **Where the time is.** Build lanes are mostly agents generating text (about 80% of agent time); the orchestrator is idle or thinking for another 28%. Review, plan and base-sync waits are serial.
- **Not measured.** Per-hook PreToolUse durations for silent guards. The harness permission-classifier cost is only visible as a 0.36 to 0.73 s median pre-execution gap on classifier-decided Bash calls (n=284 with a recorded gap).
- **Context read.** The 3.2 billion tokens of cached input across 1,658 agents is the likely reason model time dominates; the source did not analyse it further.

## Evidence

Evidence for this report is the transcript-derived tables and the scripts that produced them, in the run's `.artifacts` dir. They are named here, not copied. All lie under `/home/icarus64/repos/agentic/.workflows/dae-deep-analysis/.artifacts/`.

- **Analysis scripts and caches:** `timing.py` (the analyzer), `extract2.py` (the extractor), `agg.py` and `grp.py` (aggregators), `hooktime.py` (the hook probe), plus the caches they wrote. The source map names these but gives no line anchors.
- **Source map:** `explore-map-run-speed-12-19-26.md`, whose sections map to the findings above:
  - **E1** headline and run list: map sections 0 and 1.
  - **E2** stage breakdown and the idle-bucket composition: map section 3.
  - **E3** parallelism and single-agent waits: map section 4a.
  - **E4** agent table: map section 4b.
  - **E5** per-lane phases: map section 4c.
  - **E6** Stop hook, per-call hook estimate and `SessionStart:compact`: map section 4e.
  - **E7** direct process timing of guards and guard-denial counts: map section 4e.
  - **E8** tool-call tables and polling patterns: map section 4d.
- **Settings and scripts referenced for the hook mapping:** the Stop list in `agent-specific/claude/settings.json`, which opens at line 324. Its five command entries are, in order: line 330 `ntfy-notifier.sh notification` (hook 1), line 335 `parent-tree-guard.sh` (hook 2), line 340 `workflow-diff-check.sh` (hook 3), line 345 `prose-question-guard.sh` (hook 4), line 350 `guard-audit.sh` (hook 5). The transcripts name hooks only as "command hook N", so the match of hook 3 to `workflow-diff-check.sh` is inferred from this order and from the durations, not read from a name. `workflow-diff-check.sh` takes about 59 ms outside a dae worktree (from the source).
- **Raw data limits:** transcripts are deduped by message `uuid` across all files; the timing data comes from message and tool timestamps, `call-started` records and `stop_hook_summary` records.

## Confidence + open questions

**Confidence.** High for the stage totals, the agent and lane tables, the tool-call tables and the polling totals (all measured from timestamps). Medium-high for the Stop hook's runtime and medium for its critical-path share. Medium-low for per-call hook overhead and for the cost of guard denials (estimated). No committee checked this; rigor was low.

**Scope of the data (recorded as requested):**
- The run set is 28 runs from 12-13 to 12-19 on two projects only (daedalus-games 19, agentic 9).
- Older mythic-made and daedalus-mono sessions were not re-extracted.
- Work done on the user's other machine is not in the data.

**Undetermined (carried from the source):**
- The cause of 285 min of the "idle, nothing logged" bucket (including one 72 min slice at a run end). It is not hook time.
- How much of the 700 min of polling loops is real test runtime versus poll rounding and wake-up latency.
- Whether the harness runs PreToolUse hooks in parallel. The per-call figure of about 0.2 s depends on it; a serial run would be about 1 s wrapped.
- Per-hook durations for silent PreToolUse guards (no timing record exists).
- The harness permission-classifier cost beyond the 0.36 to 0.73 s pre-execution gap on 284 recorded calls.
- The plan's real lane count per run (the "builders" column is a proxy).
- The number of rework rounds per lane (wave counts are an estimate from launch clusters).
- Why model time dominates beyond the observation of about 3.2 billion tokens read; not analysed.
- The Stop-hook index-to-script mapping is inferred, not read from a name. Confirm that hook 3 is `workflow-diff-check.sh` by timing it directly.
- The stage table rows add up to 3,418 min (102.3%) against a machine total of 3,342 min, about 76 min (2.3%) over, so some time is counted in two stages. The source map does not say where the overlap comes from.
