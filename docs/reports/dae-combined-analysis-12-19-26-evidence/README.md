# Evidence for the dae combined analysis (12-19-26)

Files cited by [`../dae-combined-analysis-12-19-26.md`](../dae-combined-analysis-12-19-26.md). Each is a copy of a run file, unchanged in content. Where a copy holds a statement the report had to correct, the Errata section below lists it. Read the Errata before using any figure from these files.

- `explore-accepted.md`: the consolidated record of the five-member explore committee. The report's A, B and C IDs point into it. Entry C23 is superseded by the two model-time files (the 80% model-generation figure is wrong).
- `explore-reverify.md`: the trace of the 30 re-verifications of disputed and minority claims.
- `model-time.md`: the first measurement of where agent model time goes. The report cites its sections as M0 to M8; those IDs are the report's own labels and do not appear in the file. The line ranges for each ID are listed in the report's Evidence section ("Model-time anchors").
- `model-time-check.md`: the independent recomputation. The report cites its sections as K0b to K11; again these are the report's labels, mapped to line ranges in the same place. Where it differs from `model-time.md`, `model-time-check.md` is the correct one.
- `run-speed-recheck.md`: a recomputation of the run-speed numbers (stage table, waits, polling, Stop hooks, denials) from the raw transcripts, made after the original run-speed scripts and caches were removed. Its appendix holds the code to re-run it. Where it and the old run-speed report (`../run-speed-12-19-26.md`) differ, the combined report states both values.

## Precedence

Where `run-speed-recheck.md` differs from the cache-based readings in `explore-accepted.md` (its A5.x entries and B11 "Cache wins"), the recheck takes precedence, because it was rebuilt from raw transcripts. The report applies this rule (Method section).

## Errata

These statements sit in the evidence copies as written. The copies were not edited.

### `run-speed-recheck.md`

- **Section 6, last bullet (line 181): "every loop pattern tops out at 181 to 182 s. The calls are being cut off at about 3 min, not finishing."** The file's own table (lines 172-178) does not show this. Per pattern, median / p90 / max: `sleep N; …` 2 s / 181 s / 262 s; `until …; do sleep` 171 s / 181 s / 182 s; `while kill -0` / `pgrep` 181 s / 181 s / 181 s; `timeout N sh -c 'until …'` 181 s / 181 s / 181 s; any other loop containing `sleep` 65 s / 181 s / 182 s. What the table shows is that p90 is 181 s for all five patterns and that the longest `sleep N;` call is 262 s with a median of 2 s. It does not show a per-call cut-off.
- **Section 5, line 164: "Without them the tail is 174 s median, not 129 s."** The 174 s row (line 159) counts the last exit-report write, positive values only, n = 108. It is not the signed first-write row (line 158, n = 120) with the 17 negative values removed (that would be 103 lanes).
- **Section 3, line 122: "605 is the one that belongs in a table".** Read as a comparison of R2's own two numbers (605 and 552). The recheck's own idle figure is 827.1 min.
- **Section 3, line 124:** the four classes listed (58 + 24 + 4 + 6 = 92 slices, 719 min) do not cover all 97 long slices (742.6 min). The other 5 slices are not classified.
- **Section 8, line 213:** the make-up of R2's 117 unparsed entries (19 + 13 + 98) adds to 130, not 117. It is marked ESTIMATED and is a rough guess.
- **Section 4, line 149: "agree roughly".** Code-review is 80.2 vs 62 min (+29%) and plan-review 88.3 vs 77 min (+15%).
- **Section 9, line 225:** the 265 `skill:push-pr` forks are all push-pr forks (open-draft, update, finalize), not `push-pr update` alone. In the stage table (line 405 of the file) the push stage also takes in cleanup and comment-pr forks.

### `explore-accepted.md` (read against the recheck)

- **C23 (line 182) and the note in A5.17 (line 113): the 80% model-generation figure.** Wrong. Time with an API request in flight is 41.1 h (36.2 h agents, 4.9 h main). The earlier figure counted gaps. See `model-time-check.md`.
- **A5.1 (line 97): "Every stage row reproduces" (CONFIRMED vs cache).** The recheck's stage rows differ from R2's for orchestrator idle (827 vs 605 min), orchestrator model (127 vs 335), planning, base-sync, code-review, push and setup. The cache and the recheck are different readings; the recheck takes precedence.
- **A5.2 (line 98): "18 daedalus-games, 10 agentic".** By transcript folder this holds. By working repo the recheck gets 18, 9 and 1 (one run in the agentic folder ran in `mythic-made`).
- **A5.4 (line 100) and B11 (line 150): "cache wins".** For the single-agent wait the cache reading is 411.8 min (A5.4); the recheck gets 1,686 min and could not match R2's 381. The "base-sync 6.4 min" explanation of 381 vs 411.8 is withdrawn.
- **A5.15 (line 111): polling "about 700 min (546 calls)", CONFIRMED sum.** The recheck gets 774 min over 631 calls for the four named patterns and 996 min over 793 calls with a fifth.
- **A5.16 (line 112): 276 denials, CONFIRMED.** The recheck counts 182 hook rejections of tool calls.
- **A5.14 and C13 (lane start-up, 83 s / 396 s):** the recheck gets 80 s / 430 s.

### `model-time.md` (read against `model-time-check.md`)

- **Builder gaps over 60 s: "400 gaps, 75.1 h".** Counted once, it is 260 gaps, 63.2 h. The 400 figure counts one wait several times. Stated literally (a tool result directly followed by a request more than 60 s later) the count is 0.
- **What the builder gaps are ("waiting on children, tests, being resumed").** Of the 63.2 h, 41% is five usage-limit stalls, 25% background shell or Monitor notices, 22% builders dormant after hand-back, 11% child agents.
- **Product code share of Write/Edit output "18.7%", coders "97% product code", test-to-product "2.2 times".** Corrected to 15.5% (plus 3.3% scratch files), 91.7% and 2.7 times. The builder product share 12% becomes 6.0%.
- **"Size of that waiting" table (planner 119.7 h, contract-tester 9.4 h, coder 4.8 h), labelled MEASURED.** The numbers reproduce but carry the same double count for agents with end-of-turn steps.
- **"794 gaps over 60 s excluded"** is not reproduced under any rule tried. **"Lines deduped by uuid per session":** no duplicate uuid exists, so no dedupe happened.
- **Idle-miss count (336 steps, 26.2%)** against 657 steps, 27.1% in the check: a definition difference; token shares agree.
