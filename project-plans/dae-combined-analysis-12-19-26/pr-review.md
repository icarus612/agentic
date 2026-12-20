# pr-review

## Round 1 — 12-20-26

```
verdict: rejected
next: impl-wrong
blocking: 3
non-blocking: 14
base: 2d14f38be03b645777f94add0ae520a61af5b68e
head: b97071752db2908aede753d0c841641e74878cb9
```

Target: branch docs/dae-combined-analysis at b970717 against main (2d14f38), draft PR #30. Plan-less analyze run; spec of record is the Ask of record in the progress log plus the report. Severity profile: none applied. Rigor high: judged from the five-member committee's consolidated file (`.artifacts/committees/review-pr/accepted.md`, trace in `reverify.md`).

Checks: the diff holds one file, `docs/reports/dae-combined-analysis-12-19-26.md` (+500); nothing outside `docs/reports/` changed. `verify-run-scope.sh`: `OK: all 1 changed files claimed by 0 exit report(s) or harness-owned` (no UNCLAIMED lines; no exit report exists because the base sync was a plain merge done by the orchestrator on the user's instruction, which is a known fact, not a finding). Tests and check-unfinished.sh not run: docs-only diff, no plan dir. Step 6 applies (docs-only branch): a claim contradicting source is blocking.

### Findings

- [blocking] Report :310 says the shell guards are "the only fail-closed entry (`onFailure: block`)". `agent-specific/claude/settings.json:182` is the only `onFailure` hit, and it belongs to look-only-shell-guard; the lane-artifact-shell-guard entry at `:175-176` has none. The report contradicts itself (:235 "Only look-only fails closed"). Re-verified (V1).
- [blocking] Report :308 says `find_parent_worktree` is "copied three times in bash and twice in python". Source has three bash definitions only (`scope-writes.sh:33`, `parent-tree-guard.sh:68`, `workflow-diff-check.sh:38`); the two python copies are of the run test, not of this function. Report :49 and :320 state it correctly. A doc claim contradicting source, so blocking under step 6. Re-verified (V2).
- [blocking] Report :298 says look-only "allows only the scratch dir (:196-206)". `scope-writes.sh:189-195` exits 0 for the memory dir `$HOME/.claude/projects/*/memory/*` before the look-only branch, in every mode, so "only" is false. A doc claim contradicting source, so blocking under step 6. Re-verified (V3).
- [non-blocking] Evidence anchors do not resolve after the fact. All `DA/` anchors point into `.workflows/dae-deep-analysis/.artifacts/`, which was removed after its PR merged (confirmed gone; not in `git worktree list`), so the run-speed cache anchors at :436 and :441 (stage table, A5.x) and the `dae-cleanup` proposal at :455 cannot be opened. Most [A]/[C]/[M]/[K] IDs also point only into gitignored run-dir files. The data is not in the diff, so the claims are not checkable from the branch.
- [non-blocking] Report :105 (and :330 item 12) says the 381 to 411.8 min gap "is base-sync 6.4 min and review rows of 157.7, not 156". Those explain about 8.1 of 30.8 min; accepted.md:100 says only "adds base-sync 6.4". The wording overstates its source. (V5)
- [non-blocking] Report :464 lists as CONFIRMED the ranges "A4.1 to A4.8" and "A6.3 to A6.12", which contain A4.4 and A6.4, marked WRONG at accepted.md:82 and :123 and corrected by the report's own Findings 9 items 9 and 25. (V6)
- [non-blocking] Report :3 says it "replaces four earlier reports", but `docs/reports/` still holds dae-rundown, run-speed and spec-flow-12-19-26.md; the diff deletes nothing and nothing marks them superseded. (V8; see Open questions)
- [non-blocking] Report :142: the forked-skills row gives n = 500 but its named parts sum to 498 (68+38+37+265+90); the source map has the same shape with two forks unnamed.
- [non-blocking] Report :21 cross-references are wrong: it calls Findings "Section 3" and says findings point to "section 4" by anchor ID, but Findings is the `##` at :23 (subsections 1-9) and anchors resolve in `## Evidence` (:371). Prose "section 7/9" at :131, :252, :295, :316 uses the Findings numbering, so the two schemes collide.
- [non-blocking] Report :13/:29/:35 gives counts "at 88d24e9" and does not say the branch later merged origin/main 2d14f38 (b970717). `git diff 88d24e9 origin/main` touches only `docs/reports/`, so the code counts hold; the commit count is 192 at the tip against the 189 stated.
- [non-blocking] Polling figures are not reconciled: :109 (about 700 agent-min, 546 calls, all agents), :175 (579 builder polling Bash calls), :199 (782 commands, 15.6 h builder Bash, ESTIMATED). Classes and windows differ and the report does not say so. (V7)
- [non-blocking] Report :309 says coder/tester blindness "comes from what the builder pastes to them", citing [C21, A4.1], which do not state this. Source supports it only loosely: contract slice in the prompt (`builder.md:27`, `coder.md:7`, `contract-tester.md:7`) plus a prose never-read rule (`builder.md:13`); no read-blocking hook found. Paraphrase is loose, not contradicted. (V4, PARTLY)
- [non-blocking] Report :125-128: "waiting for first output 6.8 h" sits under "MEASURED unless marked" with no mark; the map (:26) estimates it for the 16% of steps that start with text and the check measures 5.84 h on the rest. (V10)
- [non-blocking] Report :286: the 77% "Builder Write/Edit is 77% run artifacts" comes only from the first measurement (map :176, :266); the check confirms 41.4% / 30.7% but not the 77% total, and it is not marked first-measurement. (V11)
- [non-blocking] Report :373 says every cited ID "resolves to an entry in accepted.md", but M*/K* IDs live in the model-time files (anchored :460-462); it also says the files are "named in the table at the end", but they are bullets. (V14, V15)
- [non-blocking] Report :258 says "Rows 1 to 15 are accepted.md section D"; section D has 16 rows and the report carries the 16th as 15b. (V12)
- [non-blocking] Report :19 excludes "the Antigravity port bodies" while :30 counts antigravity hook files in the 58 / 16,366. Numbers are right; wording is loose. (V13)

### Open questions

- Should the three earlier reports in `docs/reports/` be deleted or marked superseded, given :3 says this report "replaces" them? The ask says "merge into one" and is silent on deletion.
- Is the Evidence section meant to stay readable after merge? If yes, the ID-to-anchor data (accepted.md, the model-time files, the R2 cache) needs a durable home; the `DA` cache is already gone.
- :180, the 336 vs 657 idle-step gap: the check file attributes it to "almost all main-session steps", but its own table (main 336, sub-agents 321) does not settle which side the first file's 336 came from. Unverified (V9).
- :105: what accounts for the other ~22.7 min of the single-agent-wait difference? Not traceable now that `DA/agg.out` is gone. (V5)
- Stage-table build share: 1,512 / 3,342 = 45.2%, report and agg.out give 45.3%. Not re-derived.
- Not re-traced by any member: the 36-step trace in Findings 2, R1's "likely" permission prompts, per-hook Stop medians in `DA/agg.out`, writing-speed fits, per-agent first-output columns, and anchors `dae-run-record.sh:128-135`, `lane-bind-on-launch.sh:35-45`, `builder-launch-guard.sh:70-90`, `parent-tree-guard.sh:15-23`. The report discloses most as not re-checked.

### Unfinished items

- none. Every Ask-of-record deliverable is present; the plan is a separate later run by the user's standing note.

## Round 2 — 12-20-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 20
base: 2d14f38be03b645777f94add0ae520a61af5b68e
head: 67ff0185c08b58d8adf557ad7fc45c61cd847199
```

Target: branch docs/dae-combined-analysis at 67ff018 against main (2d14f38), draft PR #30. Plan-less analyze run; spec of record is the Ask of record in the progress log plus the report. Severity profile: none applied. Rigor high: judged from the five-member committee's consolidated file (`.artifacts/committees/review-pr/accepted.md`, trace in `reverify.md`, V1 to V17); I re-read the polling lines myself.

Checks: the diff adds 8 files, all under `docs/reports/` (the report, 6 evidence files) plus this gate's own record; nothing else changed and the tree is clean. `verify-run-scope.sh`: `OK: all 8 changed files claimed by 0 exit report(s) or harness-owned`. No exit report exists because the base sync was a plain merge by the orchestrator on the user's instruction (known fact, not a finding). The three older reports on main are untouched, by the user's decision. Evidence copies match their sources. The Ask of record matches the progress log verbatim. Hand re-addition of the recheck-derived numbers by all five members matched the recheck. Tests and `check-unfinished.sh`: not run, docs-only diff with no plan dir. Step 6 applies. Round 1 findings B1, B2 and B3 are FIXED (all five members agree, spot-checked against source).

### Findings

- [blocking] Polling ceiling contradicts its source. Report :136 says "every loop pattern tops out at 181 to 182 s per call. The calls are cut off at about 3 minutes and not finishing"; :299 (overlap row 9) says "every loop call is cut off near 181 s". The recheck table (`run-speed-recheck.md:170-176`) shows `sleep N;` max 262 s and median 2 s, and "other loop" median 65 s. 181 s is the p90 of all five patterns, not a per-call cutoff. The recheck's own prose (:181) makes the same overstatement, so the report copied a wrong reading rather than the table. Step 6 makes a doc claim contradicting source blocking, and I rate this one load-bearing: it asserts a harness cut-off mechanism and feeds the polling-versus-Monitor recommendation. Round 1 blocked on the same class. Fix: say p90 is 181 s for every pattern, name the 262 s max, drop "cut off", and correct the recheck copy at :181 and :174 if it stays in the evidence set. (V1)
- [non-blocking] Commit count stale: :13 and :35 say 192 commits at the tip; `git rev-list --count HEAD` gives 193 (192 was b970717).
- [non-blocking] :293 (overlap row 3) says "3+2 locator copies", which re-blurs the round-1 B2 fix. `find_parent_worktree()` has 3 bash definitions (`scope-writes.sh:33`, `parent-tree-guard.sh:68`, `workflow-diff-check.sh:38`); the 2 python files carry a run-folder walk. :49 and :337 are correct. Say "3 bash definitions + 2 python run-folder walks". Not blocking because the 2 are a real, differently named locator, unlike the round-1 wording.
- [non-blocking] Lane start-up figures 83 s / 396 s at :271, :300 and :367; the recheck (:155) gives 80 s / 430 s, and :18 says the recheck wins. (V2)
- [non-blocking] :120 labels lane phases AGREE and :122 says the recheck "confirms the median and p90 within 80 s / 430 s"; recheck :155,157 shows p90 430 vs 396 s (+9%) and totals 3,829 vs 3,442 s (+11%). Medians agree, p90s do not.
- [non-blocking] CONFIRMED list at :498 keeps A5.1, A5.15 and A5.16 without pointing at the recheck values that override them (182 denials, 774 min polling, stage rows). `explore-accepted.md:97,111,112`; the cache-wins note at :150 is also overridden per :18.
- [non-blocking] :209 "the recheck counts 336 ... and 321": :18 defines "the recheck" as the run-speed recheck; those figures are in `model-time-check.md:189-191`. (V3)
- [non-blocking] Run-dir paths cited as evidence at :436 (C22, `committees/explore/reverify.md`) and :507 (`reverify.md` R3). The committed copy is `explore-reverify.md` in the evidence dir. (V4)
- [non-blocking] :118 "the review and push rows roughly agree"; recheck :143-144 gives code-review +29% and plan-review +15%. Wording only. (V5)
- [non-blocking] :120 "174 s median (108 lanes)" mixes two recheck rows (:158 first write, n=120, and :159 last write, n=108); the recheck has the same mix-up at :164. (V6)
- [non-blocking] `evidence/README.md:7-8` says the M/K IDs are in the files; neither model-time file contains M0-M8 or K0b-K11 (grep 0, positive control hit on the report). The mapping exists only at :495-496. (V7)
- [non-blocking] :112 lists 92 idle slices / 719 min after "the 97 long idle slices" (742.6 min, recheck :120); 5 slices are unlisted and not said to be. (V8)
- [non-blocking] :149 (from recheck :213) gives 19 + 13 + 98 = 130 against 117 unparsed; the 280 vs 276 gap is noted at :537, this one is not. ESTIMATED either way. (V9)
- [non-blocking] :122 and :300 attach 265 forks / 53.6 min to `push-pr update`; recheck :225 says 265 is all `push-pr` forks and :405 maps `cleanup` and `comment-pr` into the push stage. (V10)
- [non-blocking] :111 ("the 605 figure is the one that belongs in a table") beside "the report relies on 827 min" reads as a contradiction. Clarity only. (V11)
- [non-blocking] ID collision: :16 defines R1-R4 as the old reports, but :507-509 use R3, R28 and R29 as reverify IDs. (V12)
- [non-blocking] :15 says all source evidence comes from `explore-accepted.md`, which :18 and :407 contradict by routing run-speed and model-time numbers to the recheck and model-time files. (V13)
- [non-blocking] :160 says builder Bash model time is "about three times" something with no context; the 15.6 h polling-like and 7.45 h live-child overlap caveats are given only at :228 (`model-time-check.md:89`). (V14)
- [non-blocking] :345 "R2 (and R1/R4 through it)" attributes the 80% claim to R1 and R4; `git grep` on origin/main finds it only in `run-speed-12-19-26.md:160,215,232` (positive control hit), none in dae-rundown or spec-flow, and R4 has no file. (V15)
- [non-blocking] `evidence/README.md:5-9` names only C23 superseded and model-time-check over model-time; it omits the recheck-over-cache precedence that :18 states. (V16)
- [non-blocking] No short answer up front: the report goes Method, then Findings 1-9 with no headline summary. :545 "Making builder lanes faster for the planner to plan" is garbled. Presentation. (V17)

Disclosed, not a defect: the `DA/` cache anchors cannot be opened (:407, :475; A5.7-A5.12, C12, C13, A4.11), and the report says so. The recheck substitutes for most numbers.

### Open questions

- :144 Stop-window split (51.6 / 254.5 min), :146-147 guard timing and :122 3.4 h come from R2's deleted cache and were not recomputed. The report discloses this.
- :105 and :118 "R2's rule not recoverable" and :106 "410 min": cannot be re-derived now.
- :84 per-run "40 vs 36" and "289 vs 273": the recheck does not say which side is which.
- The recheck's appendix code was not re-run (needs raw transcripts); its numbers were checked against the file only.
- Evidence anchor tables beyond `scope-writes.sh`, `settings.json` and the three `find_parent_worktree` definitions were not re-traced (e.g. `dae-run-record.sh:128-135`, `builder-launch-guard.sh:70-90`, `parent-tree-guard.sh:15-23`).
- Corrections items 2, 4 and 19: old-report text not located by grep (they rest on A1.4, A1.6, A5.12).
- Should the evidence copies keep absolute local paths and session-id prefixes (`explore-accepted.md:6-12`, recheck :261-263)? Owner's call; nothing secret was seen.

### Unfinished items

- none. Every Ask-of-record deliverable is present; the plan is a separate later run by the user's standing note.
