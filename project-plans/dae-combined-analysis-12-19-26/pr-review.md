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
