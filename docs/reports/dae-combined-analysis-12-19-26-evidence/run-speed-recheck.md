# Re-check of `docs/reports/run-speed-12-19-26.md` from raw transcripts (run 12-20-26)

Scope: the report's main numbers, recomputed with new code (appendix) from the session transcripts under `~/.claude/projects/` (main files plus `subagents/agent-*.jsonl`). Read-only. Nothing left the machine. The old scripts, `runs.json` and caches are gone, so run selection was rebuilt too. User-away time is reported only where items 1 and 3 need it.

Every number is MEASURED unless marked ESTIMATED. Percentiles use linear interpolation. No outlier was removed or capped anywhere; where a tail matters it is stated.

## 0. Comparison

| # | Item | Old report | This re-check | Verdict |
|---|---|---|---|---|
| 1 | Wall / user wait / machine, 28 runs | 200.6 h / 145.0 h / 55.7 h | 200.7 h / 144.5 h / 56.2 h | AGREE |
| 1 | Machine per run, median / p90 | 78 / 232 min | 78.1 / 237.3 min | AGREE |
| 2 | Stage rows: build, plan-review, record, pr-review, orchestrator tools | 1512 / 95 / 62 / 21 / 133 min | 1528 / 97 / 62 / 20.5 / 138 min | AGREE |
| 2 | Stage rows: planning, code-review, push, base-sync, setup | 350 / 97 / 46 / 145 / 17 min | 293 / 87 / 54 / 122 / 14 min | DIFFER (liveness and base-sync rules not recoverable) |
| 2 | Orchestrator model alone / idle | 335 / 605 min | 127 / 827 min | DIFFER (old "model" was gap time, not request time) |
| 2 | Rows sum vs machine total | 3418 vs 3342 (76 over) | 3370 vs 3370 (0 over) | DIFFER; cause of the old overshoot not proven (§2.3) |
| 3 | Idle bucket, all / slices over 2 min | 605 (table) / 552 in 54 slices (prose) | 827 / 743 in 97 slices | DIFFER in size; same explanation for the two old numbers (§3) |
| 4 | Builder wall summed / union / two or more live | 111.8 / 79.0 / 27.8 h | 113.2 / 81.2 / 27.3 h | AGREE (but these are raw wall, not machine time, §4) |
| 4 | Agent-active share by live agents 1 / 2 / 3 / 4+ | 44 / 39 / 9 / 8% | 79.5 / 11.4 / 5.0 / 4.0% | DIFFER (cause not found) |
| 4 | Wait on exactly one agent | 381 min | 1686 min | DIFFER (reviews and push agree; build and planning do not) |
| 5 | Lane phases, medians | 83 / 6 / 273 / 129 / 12 s | 80 / 6 / 273 / 126 / 12 s | AGREE; the 129 s row includes 17 negative values |
| 6 | Polling: `until` and `while kill` loops | 150 calls 304 min; 15 calls 33 min | 159 calls 318 min; 16 calls 33 min | AGREE |
| 6 | Polling: `sleep N;` and `timeout … until` | 360 calls 315 min; 21 calls 50 min | 449 calls 403 min; 7 calls 21 min | DIFFER (old patterns not recoverable) |
| 7 | Stop hook 3, all turn ends | median 32.4 s, p90 41.3 s, n 850 | median 32.4 s, p90 41.4 s, n 846 of 850 | AGREE |
| 7 | Stop hook 3 by project | not split | daedalus-games 36.1 s (n 697); agentic 66 ms (n 149) | Later check confirmed |
| 8 | Guard denials | 276 | 182 hook rejections of tool calls | DIFFER (old count mixed in other things, §8) |
| 9 | Agent table: n, wall, first tool | see report | identical to the rounding shown | AGREE |

Nothing was COULD NOT RECOMPUTE outright. Three old sub-numbers could not be matched under any rule I tried: the base-sync set (old median 577 s), the 44/39/9/8% split, and the 381 min single-agent wait.

## 1. Selection, wall, user wait, machine

### Selection (rebuilt)

- Start: a main-thread tool result containing `PIPELINE=build` whose Bash command has `resolve-type.sh` on its first line. End: the earliest last-write time, after the start, of a forked `push-pr … finalize` agent in the same session. Kept if the end is before the next start in the session, the start is on or after 12-13-26 00:00 UTC, and the end is on or before 12-19-26 19:00 UTC.
- The "first line" condition and the "earliest finalize agent" condition are reconstructions, chosen because they reproduce the old run list exactly. Without the first-line condition a 29th run appears (09c60642, 12-14 13:41). The 19:00 cut-off removes two runs that finished after the old report was written.
- Result: 28 runs, 11 sessions. feature 19, bugfix 6, rework 1, migration 1, hotfix 1. All 28 start times match the old report's list.
- Agents: launch time inside `[start−1 s, end+1 s]`. 1,665 agents: builder 183, coder 400, contract-tester 487, planner 34, documenter 31, general-purpose 521, Explore 8, claude-code-guide 1. Matches the known-good count.
- Project split: 18 runs in daedalus-games and 10 in agentic, by transcript folder. The old report says 19 and 9. One agentic-folder run (hotfix, 12-14 21:18) ran its command in `mythic-made`, so by working repo it is 18 / 9 / 1. The old 19 is not reproduced.

### User wait (excluded)

Union of, clipped to each run window:
- a gap in the main thread that ends at a user row with `origin.kind = human`, measured from the previous assistant, tool-result or user row;
- an `AskUserQuestion` call, tool call to result, any thread;
- a tool call whose result has permission source `user_*` (tool call to `call-started` when that line exists, else to the result), any thread;
- a tool call whose `call-started` line is more than 20 s after the tool call.

Two readings had to be picked:
- "Gap in the main thread": gaps between message rows only. Counting attachment and system rows as events as well gives 57.6 h machine and p90 263 min. The message-row reading matches the old per-run numbers, so it is used.
- Sub-agent permission waits are included. Leaving them out gives 70.0 h machine, which does not match.

### Result (n = 28)

| Quantity | Value |
|---|---|
| Wall, summed | 200.7 h |
| User wait | 144.5 h (72.0%) |
| Machine | 56.16 h (3,370 min) |
| Machine per run, median | 78.1 min |
| Machine per run, p90 | 237.3 min |
| Machine per run, max | 629 min (ff65272f, 12-15 05:21; old report 612) |
| Latest 15 runs | 25.9 h, median 80, p90 209 (old 25.6 / 80 / 209) |

13 of the old report's 15 listed per-run machine values match to the minute. The other two are 40 vs 36 min (09c60642, 12-18 07:30) and 289 vs 273 min (f672a760, 12-18 17:39). Cause of the remaining 0.8% not found.

## 2. Stage table

### Rules used

- An agent is live from its first to its last event, except gaps over 90 s in which none of its tool calls was running. The old wording ("split where an agent finished and was resumed after a gap longer than 90 s") does not say how a long Bash call is treated; I keep the agent live through it. This is the most literal reading that gives sane totals: splitting on every 90 s gap gives build 886 min; never splitting inside a pending hand-back gives planning 954 min.
- Stage by agent type and description; a child of a builder takes the builder's stage. Base-sync is a builder whose description starts with "base sync" (6 builders).
- Each machine slice goes to the highest-priority live stage (build > base-sync > planning > reviews > record > push > setup). With no agent live: orchestrator tool call running → tools; else API request in flight → model; else idle. Orchestrator-alone time before the first planner launch is setup.

### Result (n = 28 runs; machine 3,370 min)

| Stage | Total min | Median/run | p90/run | Share | Old total |
|---|---|---|---|---|---|
| build | 1528.3 | 30.7 | 126.1 | 45.4% | 1512 |
| planning | 293.3 | 8.5 | 20.9 | 8.7% | 350 |
| plan-review | 97.0 | 2.6 | 8.0 | 2.9% | 95 |
| code-review | 86.7 | 0.8 | 11.2 | 2.6% | 97 |
| pr-review | 20.5 | 0.5 | 1.3 | 0.6% | 21 |
| record | 62.2 | 1.4 | 5.9 | 1.8% | 62 |
| push | 53.6 | 1.9 | 3.2 | 1.6% | 46 |
| base-sync | 121.8 | 0.0 | 2.1 | 3.6% | 145 |
| setup | 13.9 | 0.5 | 0.8 | 0.4% | 17 |
| orchestrator model, alone | 126.8 | 3.6 | 9.1 | 3.8% | 335 |
| orchestrator tools, alone | 137.6 | 1.7 | 12.4 | 4.1% | 133 |
| orchestrator idle | 827.1 | 6.1 | 72.8 | 24.5% | 605 |
| other (4 unclassified agents) | 1.1 | 0.0 | 0.1 | 0.0% | — |
| Sum | 3369.9 | | | 100.0% | 3418 |

### 2.1 What holds

- Build is 45% of machine time. Plan-review, record, pr-review and orchestrator tool time agree within 5%.
- Orchestrator-alone time in total agrees: 1,105 min here (model + tools + idle + setup) against 1,090 in the old table.

### 2.2 What does not hold

- **"Orchestrator model thinking, alone, 335 min" is not model time.** With an API request actually in flight and no agent live, the figure is 127 min. The old number can only be reached by calling a whole main-thread gap "model" when it ends in assistant output; classed that way I get 410 min (ESTIMATED reading of the old rule). The earlier independent check found 4.92 h of main-thread request time in total, against the old report's "main-thread model gaps total 38.4 h", which points the same way.
- The time moved out of "model" is waiting, so idle is larger: 827 min, 24.5% of machine time.
- Planning, code-review, push, base-sync and setup differ by 10 to 20%. They depend on the liveness rule and on which builders count as base-sync, and neither old rule is recoverable.

### 2.3 The 76 min overshoot

My rows sum to the machine total exactly, because every slice is given to one bucket. So the old overshoot was double counting, not real time. Sizes of the candidates, measured in this data:

| Candidate double count | Size |
|---|---|
| Agent time counted once per live stage instead of once per slice (stages overlap) | 83.3 min |
| Orchestrator-alone time before the first planner, counted as setup and again as model/tools | 13.8 min |
| Orchestrator model and tool intervals that overlap while alone | 22.4 min |
| Orchestrator model/tool time while an agent is live, if also counted | 157.4 min |

The first is the closest to 76 min. But the old per-row values do not line up with my non-exclusive per-stage values (planning 328, record 77, push 74), so this is a likely cause, not a proven one. **Cause not confirmed.**

## 3. The idle bucket: 605 or 552

- Here: 827.1 min of idle in 2,074 slices. 97 slices are over 2 min and hold 742.6 min. The 1,977 shorter slices hold 84.5 min. Longest slice 38.0 min.
- The old prose defines its number as "slices over 2 min … 552 min over 54 slices". The table row has no such cut-off. So the two old numbers are the same bucket at two cut-offs: 605 is all idle time, 552 is the part in slices over 2 min, and the 53 min between them is short slices. The data here has the same shape (827 / 743 / 84).
- Which is right: 605 is the one that belongs in a table whose rows must sum to machine time. 552 is a subset. Neither size reproduces, because of the model/idle boundary in §2.2. Classing by main-thread gap instead gives 574 min of gaps ending at a notification row.
- The old report's 72 min slice at a run end does not appear; the longest here is 38 min.
- What precedes the 97 long slices (last tool call by any agent in the 5 min before): Bash 58 slices 448 min, Monitor 24 slices 141 min, hand-back 4 slices 72 min, none 6 slices 58 min. The old "267 min after Monitor in 37 slices" is not reproduced (141 min in 24).

## 4. Builder parallelism

| Basis (n = 183 builders) | Summed | Union | Two or more live | Saving |
|---|---|---|---|---|
| First to last event, raw | 113.2 h | 81.2 h | 27.3 h | 28% |
| Same, user wait removed | 45.8 h | 39.2 h | 5.3 h | 14% |
| Live segments, user wait removed | 30.2 h | 26.5 h | 2.7 h | 12% |

- The old 111.8 / 79.0 / 27.8 h reproduces only on the raw basis. That basis includes user waits and dormant builders, so "27.8 h with two or more builders overlapping" is not time two builders were working. In machine time it is 2.7 h.
- Share of agent-active machine time (2,265 min) by live agents: 1 agent 79.5%, 2 agents 11.4%, 3 agents 5.0%, 4 or more 4.0%. On raw launch-to-last intervals of all agents it is 64 / 22 / 8 / 6%. The old 44 / 39 / 9 / 8% matches neither.
- Exactly one live agent with the orchestrator silent: 1,686 min, 50.0% of machine time.

| Stage | Min | Old |
|---|---|---|
| build | 1047.4 | 214 |
| planning | 244.9 | 4 |
| base-sync | 120.6 | — |
| plan-review | 88.3 | 77 |
| code-review | 80.2 | 62 |
| record | 55.9 | 1 |
| push | 30.4 | 29 |
| pr-review | 18.0 | 19 |

The skill-fork stages agree roughly; build, planning and record do not. The old rule must have had a further condition that is not in its Method text.

## 5. Per-lane phases (177 non-base-sync builders)

| Phase | n | Median | p90 | Old median / p90 |
|---|---|---|---|---|
| Launch to contract write | 149 | 80 s | 430 s | 83 / 396 |
| Contract write to first packet | 114 | 6 s | 14 s | 6 / 14 |
| Coder/tester wave span | 122 | 273 s | 3829 s | 273 / 3442 |
| Last child end to first exit-report write, signed | 120 | 126 s | 1021 s | 129 / 1021 |
| Last child end to last exit-report write, positive only | 108 | 174 s | 1289 s | — |
| First exit-report write to builder end | 174 | 12 s | 941 s | 12 / 941 |
| Last exit-report write to builder end | 174 | 11 s | 396 s | — |
| Lane wall, launch to last event | 177 | 701 s | 5072 s | 679 / 5072 |

- The old "last child end to exit report" row is reproduced only by keeping 17 negative values, where the exit report was first written before the last child ended (rework after the report). Without them the tail is 174 s median, not 129 s.
- The old "exit report to builder end" p90 of 941 s uses the first exit-report write. From the last write it is 396 s.
- Base-sync lanes: 6 by my rule, median wall 164 s. The old report says median 577 s; no description rule I tried gives that.

## 6. Polling loops

Bash calls with a result, all selected agents plus main thread inside run windows: n = 20,849. Duration is tool call to result. Pattern is a regex on the command (ESTIMATED class).

| Pattern | Calls | Total min | Avg | Median | p90 | Max |
|---|---|---|---|---|---|---|
| `sleep N; …` at the start | 449 | 403 | 54 s | 2 s | 181 s | 262 s |
| `until …; do sleep` at the start | 159 | 318 | 120 s | 171 s | 181 s | 182 s |
| `while kill -0` / `pgrep` … at the start | 16 | 33 | 123 s | 181 s | 181 s | 181 s |
| `timeout N sh -c 'until …'` | 7 | 21 | 178 s | 181 s | 181 s | 181 s |
| Any other loop containing `sleep` | 162 | 222 | 82 s | 65 s | 181 s | 182 s |

- First four patterns: 631 calls, 774 min. All five: 793 calls, 996 min. The old "about 700 min" is the right order; the per-pattern split differs for `sleep` and `timeout`.
- New: every loop pattern tops out at 181 to 182 s. The calls are being cut off at about 3 minutes, not finishing. So a wait longer than 3 min is paid as several calls plus the model turns between them.

## 7. Stop hooks

850 turn ends inside run windows: daedalus-games 701, agentic 149.

| Hook | daedalus-games median / p90 (n) | agentic median / p90 (n) | Both, median / p90 |
|---|---|---|---|
| 1 | 17 / 27 ms (701) | 19 / 26 ms (149) | 18 / 27 ms |
| 2 | 98 / 161 ms (694) | 66 / 124 ms (149) | 95 / 154 ms |
| 3 | 36,103 / 41,903 ms (697) | 66 / 85 ms (149) | 32,392 / 41,353 ms |
| 4 | 94 / 112 ms (700) | 87 / 104 ms (149) | 93 / 111 ms |
| 5 | 3,088 / 8,795 ms (631) | 3,621 / 7,644 ms (149) | 3,352 / 8,246 ms |

- The old "hook 3, median 32.4 s" is the pooled figure and reproduces. It is true only in daedalus-games (36.1 s, max 83.1 s, 321 min in total). In agentic hook 3 takes 66 ms (max 0.8 s). The later check is confirmed.
- Hook 3 total: 5.36 h (old "about 5.6 h").
- Hook 5 costs about 3 to 4 s per turn end in both projects, 48 min in total.

## 8. Guard denials

Tool results with permission decision `reject`, source `hook`, same scope as §6: n = 182.

| Guard | Count | Old |
|---|---|---|
| lane-artifact-shell-guard | 97 | 100 |
| pr-ready-hygiene-guard | 44 | 43 |
| scope-writes | 19 | 1 |
| pgrep-loop-guard (named by its message) | 13 | 0 |
| art-approval-guard | 6 | 6 |
| branch-squash-guard, builder-launch-guard, no-attribution-guard | 1 each | 1 each |
| parent-tree-guard, look-only-shell-guard | 0 | 3 each |

- The old total of 276 included 117 entries "the parser did not recognise". Likely make-up (ESTIMATED): 19 `scope-writes` and 13 pgrep-loop rejections, plus 98 PostToolUse "Test Check" blocking errors from the test hook, which are not guard denials. 182 + 98 = 280.
- Separate from tool rejections, 189 PostToolUse blocking-error attachments exist: parent-tree-guard 87 (on Bash), Test Check 98 (Write 54, Edit 44), other 4. The old report's "parent-tree-guard 3" misses these 87.
- 66 more rejections came from the permission classifier (source `config`), not from a guard.

## 9. Agent table

Wall is launch to last event. First tool is launch to first tool call. Launch is the parent's tool-call time when the meta file links one, else the agent's first event (all skill forks), so skill-fork start times are not real start-up times.

| Agent | n | Wall median / p90 | First tool median / p90 (n) | Output tokens |
|---|---|---|---|---|
| contract-tester | 487 | 52 / 415 s | 4.3 / 17.0 s (484) | 4.40M |
| coder | 400 | 44 / 229 s | 12.6 / 28.7 s (396) | 2.34M |
| skill:push-pr | 265 | 10 / 32 s | 0.0 / 0.4 s | 0.30M |
| builder | 183 | 679 / 5073 s | 3.6 / 16.9 s | 5.40M |
| skill:init-workspace | 90 | 18 / 29 s | 0.0 / 0.7 s | 0.12M |
| skill:review-plan | 68 | 79 / 222 s | 0.4 / 0.7 s | 0.86M |
| skill:review-code | 38 | 68 / 504 s | 0.5 / 0.8 s | 0.34M |
| skill:review-pr | 37 | 30 / 72 s | 0.0 / 0.8 s | 0.13M |
| planner | 34 | 4771 / 41843 s | 2.8 / 4.0 s | 3.34M |
| documenter | 31 | 112 / 976 s | 3.2 / 7.2 s | 0.51M |
| Explore | 8 | 141 / 181 s | 7.5 / 23.0 s | 0.11M |

- All rows match the old table except coder wall p90 (229 vs 222 s) and push-pr wall p90 (32 vs 30 s).
- Launch to first tool, summed: 620 min over 1,665 agents; documenter 329, builder 128, coder 97, tester 61. Matches. Mean start: coder 14.7 s, tester 7.5 s, builder 42.1 s, documenter 636 s (a few very long queue delays).
- Total agent output 17.98M tokens. Matches.

## 10. Old conclusions that need changing

1. "Orchestrator model thinking while nothing else runs, 335 min, 10%" (bottleneck 4): request time is 127 min, 3.8%. The rest is waiting and belongs in idle.
2. "Orchestrator idle, 605 min, 18%" (bottleneck 2): 827 min, 24.5% under a request-time definition of model. It is the second largest bucket by a wider margin than reported.
3. "27.8 h had two or more builders overlapping … 25% saving": true of raw wall only. In machine time two or more builders were live for 2.7 h, and one agent alone was live for 79.5% of agent-active time. Build is more serial than the old report says.
4. "Stop hook 3 takes a median of 32 s on every turn end": only in daedalus-games. In agentic it is 66 ms.
5. "276 denials": 182 tool-call rejections by guards. `scope-writes` is 19, not 1. parent-tree-guard shows up as 87 PostToolUse blocks, not 3 denials.
6. "Last child end to exit report, median 129 s": includes negative values; 174 s without them.
7. Polling loops hit a ceiling near 181 s per call; the old table's averages hide this.

## 11. Blockers

- One refusal: `look-only-shell-guard` denied a `du` call (not on the read-only list). I dropped it and did not work around it; sizes were not needed.
- No other guard or permission refusal. The only file written is this one.
- Not reproducible for lack of the old code: the exact liveness rule, the base-sync set, the idle/model boundary, the live-agent share rule and the single-agent wait rule. Each is marked DIFFER above with the rule I used instead.

## Appendix — full code

Run as in-memory Python from the shell (`python3 - <<'EOF' … EOF`). Load takes about 12 s. It prints every number in this file.

```python
import json,glob,os,re,datetime,collections,bisect
BASE="/home/icarus64/.claude/projects/"
PROJ={"agentic":"-home-icarus64-repos-agentic","daedalus-games":"-home-icarus64-repos-money-makers-daedalus-games"}
SIDS="a81e8a7a a47e2446 09c60642 fd30b37a 1b523f1a f672a760 fa2b8664 15886f8b 1b307000 ff65272f bd1ea554".split()
def T(s): return datetime.datetime.fromisoformat(s.replace('Z','+00:00')).timestamp()
def F(t): return datetime.datetime.utcfromtimestamp(t).strftime('%m-%d %H:%M')
SKIP=('{"type":"data-flow','{"type":"api-request-blob','{"type":"api-request-shape','{"type":"file-history','{"type":"bridge','{"type":"custom-title','{"type":"agent-name','{"type":"mode"','{"type":"session-owner','{"type":"api-request-route','{"type":"last-prompt','{"type":"atis','{"type":"tools-used','{"type":"pr-link','{"type":"queue-operation')
def txt_of(c,n=700):
    if isinstance(c,str): return c[:n]
    if isinstance(c,list): return " ".join((b.get('text') or '') if isinstance(b,dict) and b.get('type')=='text' else '' for b in c)[:n]
    return ''
def load():
    seen=set(); TH={}; META={}; SP={}; CS={}
    def proc(path,sid,aid):
        ev=TH.setdefault((sid,aid),[])
        with open(path,errors='replace') as fh:
            for l in fh:
                if l.startswith(SKIP): continue
                try:o=json.loads(l)
                except Exception: continue
                t=o.get('type')
                if t=='call-started': CS[o.get('toolUseId')]=T(o['timestamp']); continue
                if t not in('assistant','user','api-request','attachment','system'): continue
                u=o.get('uuid')
                if u:
                    if u in seen: continue
                    seen.add(u)
                ts=o.get('timestamp')
                if not ts: continue
                ts=T(ts)
                if t=='api-request': ev.append(dict(k='Q',t=ts,id=o.get('id')))
                elif t=='assistant':
                    m=o.get('message') or {}; us=m.get('usage') or {}
                    for b in m.get('content') or []:
                        bt=b.get('type')
                        e=dict(k='A',t=ts,mid=m.get('id'),ref=o.get('requestRef'),bt=bt,out=us.get('output_tokens') or 0)
                        if bt=='tool_use':
                            inp=b.get('input') or {}
                            e.update(name=b.get('name'),tid=b.get('id'),cmd=(inp.get('command') or '')[:600],fp=inp.get('file_path'),sat=inp.get('subagent_type'))
                        ev.append(e)
                elif t=='user':
                    c=(o.get('message') or {}).get('content')
                    if isinstance(c,list) and any(isinstance(b,dict) and b.get('type')=='tool_result' for b in c):
                        pd=o.get('permissionDecision') or {}
                        for b in c:
                            if b.get('type')=='tool_result':
                                cc=b.get('content'); tx=cc[:700] if isinstance(cc,str) else txt_of(cc)
                                ev.append(dict(k='R',t=ts,id=b.get('tool_use_id'),txt=tx,pds=pd.get('source'),pdd=pd.get('decision')))
                    else: ev.append(dict(k='U',t=ts,origin=(o.get('origin') or {}).get('kind'),meta=bool(o.get('isMeta'))))
                elif t=='attachment':
                    a=o.get('attachment') or {}
                    if a.get('type')=='hook_blocking_error': ev.append(dict(k='H',t=ts,hn=a.get('hookName'),txt=json.dumps(a.get('blockingError'))[:300]))
                elif t=='system' and o.get('subtype')=='stop_hook_summary':
                    ev.append(dict(k='S',t=ts,infos=[(h.get('command'),h.get('durationMs')) for h in o.get('hookInfos') or []]))
    for pn,pd_ in PROJ.items():
        for f in sorted(glob.glob(BASE+pd_+"/*.jsonl")):
            sid=os.path.basename(f)[:-6]
            if sid[:8] not in SIDS: continue
            SP[sid]=pn; proc(f,sid,None)
            for sf in sorted(glob.glob(BASE+pd_+"/"+sid+"/subagents/agent-*.jsonl")):
                aid=os.path.basename(sf)[6:-6]
                try: META[(sid,aid)]=json.load(open(sf[:-6]+".meta.json"))
                except Exception: META[(sid,aid)]={}
                proc(sf,sid,aid)
    for ev in TH.values(): ev.sort(key=lambda e:e['t'])
    return TH,META,SP,CS
TH,META,SP,CS=load()
LO=T("2026-12-13T00:00:00Z"); CUT=T("2026-12-19T19:00:00Z")
TU={}; RES={}
for ev in TH.values():
    for e in ev:
        if e['k']=='A' and e['bt']=='tool_use': TU[e['tid']]=e
        if e['k']=='R': RES[e['id']]=e
def pct(v,p):
    v=sorted(v); k=(len(v)-1)*p/100; lo=int(k); hi=min(lo+1,len(v)-1); return v[lo]+(v[hi]-v[lo])*(k-lo)
def union(iv):
    out=[]
    for a,b in sorted(i for i in iv if i[1]>i[0]):
        if out and a<=out[-1][1]: out[-1][1]=max(out[-1][1],b)
        else: out.append([a,b])
    return out
def clip(iv,a,b): return [(max(x,a),min(y,b)) for x,y in iv if min(y,b)>max(x,a)]
def tot(iv): return sum(x[1]-x[0] for x in iv)
# ---- run selection
def runs_select():
    R=[]
    for sid in SP:
        starts=[]
        for e in TH[(sid,None)]:
            if e['k']=='R' and 'PIPELINE=build' in e['txt'] and e['id'] in TU and 'resolve-type.sh' in TU[e['id']]['cmd'].split('\n')[0]:
                starts.append((e['t'],re.search(r'TYPE=(\w+)',e['txt']).group(1)))
        fins=[]
        for (s,a),m in META.items():
            d=(m.get('description') or '')
            if s==sid and 'finalize' in d and (m.get('name')=='push-pr' or 'push-pr' in d):
                ts=[e['t'] for e in TH[(s,a)] if e['k'] in 'AR']
                if ts: fins.append(max(ts))
        for i,(st,ty) in enumerate(starts):
            nxt=starts[i+1][0] if i+1<len(starts) else 1e18
            c=[f for f in fins if f>st]
            if c and min(c)<nxt and st>=LO and min(c)<=CUT: R.append(dict(sid=sid,t0=st,end=min(c),type=ty,proj=SP[sid]))
    R.sort(key=lambda r:r['t0']); return R
RUNS=runs_select()
AG={}
for (sid,aid),ev in TH.items():
    if aid is None: continue
    m=META[(sid,aid)]; ts=[e['t'] for e in ev if e['k'] in 'AR']
    if not ts: continue
    pt=TU.get(m.get('toolUseId')); launch=pt['t'] if pt else min(ts)
    for i,r in enumerate(RUNS):
        if r['sid']==sid and r['t0']-1<=launch<=r['end']+1:
            AG[(sid,aid)]=dict(type=m.get('agentType'),parent=m.get('parentAgentId'),run=i,launch=launch,name=m.get('name'),desc=m.get('description') or '',first=min(ts),last=max(ts)); break
print('runs',len(RUNS),dict(collections.Counter(r['type'] for r in RUNS)),dict(collections.Counter(r['proj'] for r in RUNS)),'| agents',len(AG),dict(collections.Counter(a['type'] for a in AG.values())))
inrun=lambda sid,t:any(r['sid']==sid and r['t0']<=t<=r['end'] for r in RUNS)
threads=list(AG)+[(sid,None) for sid in SP]
# ---- 1. user wait
def userwait(sid):
    out=[]; last=None
    for e in TH[(sid,None)]:
        if e['k']=='U' and e['origin']=='human' and last is not None: out.append((last,e['t']))
        if e['k'] in 'ARU': last=e['t']
    for (s,a),tev in TH.items():
        if s!=sid: continue
        for e in tev:
            if e['k']!='R' or e['id'] not in TU: continue
            u=TU[e['id']]; cs=CS.get(e['id'])
            if u['name']=='AskUserQuestion': out.append((u['t'],e['t']))
            if e['pds'] and e['pds'].startswith('user'): out.append((u['t'],cs if cs else e['t']))
            elif cs and cs-u['t']>20: out.append((u['t'],cs))
    return out
UWS={sid:userwait(sid) for sid in SP}
for r in RUNS: r['uw']=union(clip(UWS[r['sid']],r['t0'],r['end'])); r['mach']=r['end']-r['t0']-tot(r['uw'])
W=sum(r['end']-r['t0'] for r in RUNS)/3600; M=sum(r['mach'] for r in RUNS)/60; mm=[r['mach']/60 for r in RUNS]
print('1. wall %.1f h | user wait %.1f h (%.1f%%) | machine %.2f h = %.0f min | per-run machine median %.1f p90 %.1f max %.0f min'%(W,W-M/60,100*(W-M/60)/W,M/60,M,pct(mm,50),pct(mm,90),max(mm)))
print('   latest 15: machine %.1f h median %.0f p90 %.0f'%(sum(mm[13:])/60,pct(mm[13:],50),pct(mm[13:],90)))
for i,r in enumerate(RUNS): print('   %2d %s %-14s %s %-9s builders %2d wall %5.1f h machine %4.0f min'%(i,r['sid'][:8],r['proj'],F(r['t0']),r['type'],sum(1 for a in AG.values() if a['run']==i and a['type']=='builder'),(r['end']-r['t0'])/3600,r['mach']/60))
# ---- 2/3. stages
def stage_of(k):
    a=AG[k]; t=a['type']; d=a['desc'].lower(); n=(a['name'] or '').lower(); p=(k[0],a['parent'])
    if a['parent'] and p in AG and AG[p]['type']=='builder': return stage_of(p)
    if t=='builder': return 'base-sync' if re.search(r'^base.sync',d) else 'build'
    if t in('coder','contract-tester'): return 'build'
    if t in('planner','Explore'): return 'planning'
    if t=='documenter': return 'record'
    s=n+' '+d
    for pat,st in(('review-plan','plan-review'),('review-code','code-review'),('review-pr','pr-review'),('review-race','pr-review'),('push-pr','push'),('cleanup','push'),('comment-pr','push'),('init-workspace','setup'),('explore','planning'),('document','record')):
        if pat in s: return st
    if a['parent'] and p in AG: return stage_of(p)
    return 'other'
def segs(k,gap=90):   # live = first..last event, minus gaps > 90 s during which no tool call of the agent was running
    ev=[e for e in TH[k] if e['k'] in 'ARQ']; out=[]; s=ev[0]['t']; prev=ev[0]
    for e in ev[1:]:
        if e['t']-prev['t']>gap:
            running=(prev['k']=='A' and prev['bt']=='tool_use' and prev['name']!='SubagentHandback' and prev['tid'] in RES and RES[prev['tid']]['t']>=e['t']-0.5)
            if not running: out.append((s,prev['t'])); s=e['t']
        prev=e
    out.append((s,prev['t'])); return out
for k in AG: AG[k]['stage']=stage_of(k); AG[k]['segs']=segs(k)
PRI=['build','base-sync','planning','plan-review','code-review','pr-review','record','push','setup','other']
def orch(sid):
    ev=TH[(sid,None)]; q={e['id']:e['t'] for e in ev if e['k']=='Q'}; model=[];tool=[]; st=collections.OrderedDict()
    for e in ev:
        if e['k']=='A': st.setdefault(e['mid'],[]).append(e)
    for bl in st.values():
        a=q.get(bl[0]['ref'])
        if a is not None: model.append((a,max(b['t'] for b in bl)))
    for e in ev:
        if e['k']=='R' and e['id'] in TU: tool.append((TU[e['id']]['t'],e['t']))
    return model,tool
ORCH={sid:orch(sid) for sid in SP}
def slices(i):
    r=RUNS[i]; a0,b0=r['t0'],r['end']; pts=[]
    def add(iv,lab):
        for x,y in clip(iv,a0,b0): pts.append((x,1,lab)); pts.append((y,-1,lab))
    add(r['uw'],('uw',))
    for k,a in AG.items():
        if k[0]==r['sid']: add(a['segs'],('ag',k))
    m,t=ORCH[r['sid']]; add(m,('om',)); add(t,('ot',))
    pts.sort(key=lambda p:(p[0],p[1])); act=collections.Counter(); out=[]; prev=a0
    for x,d,lab in pts:
        if x>prev: out.append((prev,x,act[('uw',)]>0,[l[1] for l,v in act.items() if v>0 and l[0]=='ag'],act[('om',)]>0,act[('ot',)]>0))
        prev=max(prev,x); act[lab]+=d
    if b0>prev: out.append((prev,b0,False,[],False,False))
    return out
SL=[slices(i) for i in range(len(RUNS))]
per=[collections.Counter() for _ in RUNS]; nonex=collections.Counter(); single=collections.Counter(); nlive=collections.Counter(); idle=[]; dbl=collections.Counter(); gapcls=collections.Counter()
for i,sl in enumerate(SL):
    pl=[a['launch'] for a in AG.values() if a['run']==i and a['type']=='planner']; pl0=min(pl) if pl else None; cur=None
    mev=[e for e in TH[(RUNS[i]['sid'],None)] if e['k'] in 'AR' or (e['k']=='U' and not e['meta'])]; mts=[e['t'] for e in mev]
    for a,b,uw,ags,om,ot in sl:
        if uw: continue
        d=b-a
        if ags:
            sts={AG[k]['stage'] for k in ags}; per[i][next(s for s in PRI if s in sts)]+=d
            for s in sts: nonex[s]+=d
            if om or ot: dbl['orchestrator model/tool time while an agent is live']+=d
            nlive[min(len(ags),4)]+=d
            if len(ags)==1 and not om and not ot: single[AG[ags[0]]['stage']]+=d
            continue
        if om and ot: dbl['orchestrator model and tool overlap, alone']+=d
        if (om or ot) and pl0 and b<=pl0: per[i]['setup']+=d; dbl['orchestrator alone before first planner launch']+=d
        elif ot: per[i]['orch tools']+=d
        elif om: per[i]['orch model']+=d
        else:
            per[i]['orch idle']+=d
            if cur and abs(cur[1]-a)<1e-6: cur[1]=b
            else: cur=[a,b,i]; idle.append(cur)
        # alternative reading: class the orchestrator-alone slice by the main-thread gap it sits in
        j=bisect.bisect_right(mts,a); x=a
        while x<b:
            y=min(b,mts[j] if j<len(mts) else 1e18); n=mev[j] if j<len(mev) else None
            if y>x: gapcls['gap ends at tool result' if n and n['k']=='R' else 'gap ends at assistant output' if n and n['k']=='A' else 'gap ends at notification/user row or run end']+=y-x
            x=y; j+=1
ROWS=['build','planning','plan-review','code-review','pr-review','record','push','base-sync','setup','orch model','orch tools','orch idle','other']
print('2. stage table, machine %.1f min'%M); s=0
for st in ROWS:
    v=[p[st]/60 for p in per]; s+=sum(v); print('   %-12s total %7.1f median %5.1f p90 %6.1f share %5.1f%% | non-exclusive %.1f'%(st,sum(v),pct(v,50),pct(v,90),100*sum(v)/M,nonex[st]/60))
print('   rows sum %.1f | machine %.1f | non-exclusive agent-stage sum minus exclusive %.1f min | %s'%(s,M,(sum(nonex.values())-sum(p[x] for p in per for x in PRI))/60,{k:round(v/60,1) for k,v in dbl.items()}))
print('   orchestrator-alone time classed by main-thread gap instead:',{k:round(v/60,1) for k,v in gapcls.items()})
big=[x for x in idle if x[1]-x[0]>120]
print('3. idle: %.1f min in %d slices | over 2 min: %d slices, %.1f min | 2 min or less: %d slices, %.1f min | five longest (min) %s'%(tot(idle)/60,len(idle),len(big),tot(big)/60,len(idle)-len(big),(tot(idle)-tot(big))/60,sorted(round((x[1]-x[0])/60,1) for x in idle)[-5:]))
mon=collections.Counter()
for a,b,i in big:
    best=None
    for k in AG:
        if k[0]!=RUNS[i]['sid']: continue
        for e in TH[k]:
            if e['k']=='A' and e['bt']=='tool_use' and a-300<=e['t']<=a+1 and (best is None or e['t']>best['t']): best=e
    nm=best['name'] if best else 'none'
    mon[nm]+=(b-a)/60; mon['n '+nm]+=1
print('   over-2-min slices by the last agent tool call in the 5 min before:',{k:round(v,1) for k,v in mon.most_common()})
# ---- 4. parallelism
B=[k for k,a in AG.items() if a['type']=='builder']
def par(getiv):
    s=0;u=0;two=0
    for i,r in enumerate(RUNS):
        pts=[]
        for k in B:
            if AG[k]['run']==i:
                for x,y in getiv(k,r): s+=y-x; pts.append((x,1)); pts.append((y,-1))
        pts.sort(); n=0; prev=None
        for x,d in pts:
            if prev is not None and n>=1: u+=x-prev
            if prev is not None and n>=2: two+=x-prev
            prev=x; n+=d
    return 'summed %.1f h | union %.1f h | two or more live %.1f h | saving %.0f%%'%(s/3600,u/3600,two/3600,100*(1-u/s))
def cut(iv,r):
    out=[]
    for a,b in clip(iv,r['t0'],r['end']):
        x=a
        for c,d in r['uw']:
            if d<=x or c>=b: continue
            if c>x: out.append((x,c))
            x=max(x,d)
        if x<b: out.append((x,b))
    return out
print('4. builders n=%d'%len(B))
print('   first to last event, raw:               ',par(lambda k,r:[(AG[k]['first'],AG[k]['last'])]))
print('   same, user wait removed:                ',par(lambda k,r:cut([(AG[k]['first'],AG[k]['last'])],r)))
print('   live segments, user wait removed:       ',par(lambda k,r:cut(AG[k]['segs'],r)))
tl=sum(nlive.values()); print('   agent-active machine time %.0f min; by live agents %s'%(tl/60,{k:'%.1f%%'%(100*v/tl) for k,v in sorted(nlive.items())}))
nl=collections.Counter()
for i,r in enumerate(RUNS):
    pts=[]
    for k,a in AG.items():
        if a['run']==i: pts.append((a['launch'],1)); pts.append((a['last'],-1))
    pts.sort(); n=0; prev=None
    for x,d in pts:
        if prev is not None and n>=1: nl[min(n,4)]+=x-prev
        prev=x; n+=d
tl=sum(nl.values()); print('   raw launch-to-last intervals of all agents %.1f h; by live agents %s'%(tl/3600,{k:'%.1f%%'%(100*v/tl) for k,v in sorted(nl.items())}))
s1=sum(single.values()); print('   exactly one live agent, orchestrator silent: %.1f min (%.1f%% of machine) %s'%(s1/60,100*s1/60/M,{k:round(v/60,1) for k,v in sorted(single.items(),key=lambda x:-x[1])}))
# ---- 5. lanes
ph=collections.defaultdict(list); kids=collections.defaultdict(list)
for k,a in AG.items():
    if a['parent'] and a['type'] in('coder','contract-tester'): kids[(k[0],a['parent'])].append(a)
for k in B:
    a=AG[k]
    if a['stage']=='base-sync': ph['base-sync lane wall (launch to last event)'].append(a['last']-a['launch']); continue
    tw=[e for e in TH[k] if e['k']=='A' and e['bt']=='tool_use']
    ph['lane wall (launch to last event)'].append(a['last']-a['launch'])
    cw=[e['t'] for e in tw if e['name']=='Write' and '/contracts/' in (e['fp'] or '')]
    xw=[e['t'] for e in tw if e['name']=='Write' and re.search(r'-exit\.md$',e['fp'] or '')]
    pk=[e['t'] for e in tw if e['name']=='Agent' and e['sat'] in('coder','contract-tester')]
    if cw: ph['launch to contract write'].append(cw[0]-a['launch'])
    if cw and [p for p in pk if p>cw[0]]: ph['contract write to first packet'].append(min(p for p in pk if p>cw[0])-cw[0])
    ch=kids.get(k)
    if ch:
        lce=max(c['last'] for c in ch); ph['coder/tester wave span'].append(lce-min(c['launch'] for c in ch))
        if xw:
            ph['last child end to first exit-report write (signed)'].append(min(xw)-lce)
            if max(xw)>lce: ph['last child end to last exit-report write (positive only)'].append(max(xw)-lce)
    if xw: ph['first exit-report write to builder end'].append(a['last']-min(xw)); ph['last exit-report write to builder end'].append(a['last']-max(xw))
print('5. per-lane phases, seconds')
for n,v in ph.items(): print('   %-58s n=%3d median %5.0f p90 %5.0f mean %5.0f negative %d'%(n,len(v),pct(v,50),pct(v,90),sum(v)/len(v),sum(1 for x in v if x<0)))
# ---- 6. polling
PAT=[('timeout N sh -c until ...',r'^\s*timeout \d+\S* (sh|bash) -c\s+.until'),('until ...; do sleep',r'^\s*until\b'),('while kill -0 / pgrep ...; do sleep',r'^\s*while\s+(kill -0|pgrep|ps )'),('sleep N; ...',r'^\s*sleep\s+\d'),('other while/until/for loop with sleep',r'\b(while|until|for)\b.*\bsleep\b')]
pol=collections.defaultdict(list); nb=0
for k in threads:
    for e in TH[k]:
        if e['k']=='A' and e['bt']=='tool_use' and e['name']=='Bash' and e['tid'] in RES and (k[1] is not None or inrun(k[0],e['t'])):
            nb+=1; d=RES[e['tid']]['t']-e['t']; c=e['cmd'].replace('\n',' ')
            for n,p in PAT:
                if re.search(p,c,re.S): pol[n].append(d); break
print('6. polling, Bash calls with a result n=%d'%nb)
for n,_ in PAT:
    v=pol[n]; print('   %-38s n=%3d total %4.0f min avg %3.0f s median %3.0f p90 %3.0f max %3.0f'%(n,len(v),sum(v)/60,sum(v)/len(v),pct(v,50),pct(v,90),max(v)))
print('   first four patterns: n=%d, %.0f min | all five: n=%d, %.0f min'%(sum(len(pol[n]) for n,_ in PAT[:4]),sum(sum(pol[n]) for n,_ in PAT[:4])/60,sum(len(v) for v in pol.values()),sum(sum(v) for v in pol.values())/60))
# ---- 7. stop hooks
sh=collections.defaultdict(list); nt=collections.Counter()
for sid in SP:
    for e in TH[(sid,None)]:
        if e['k']=='S' and inrun(sid,e['t']):
            nt[SP[sid]]+=1
            for c,d in e['infos']:
                if d is not None: sh[(SP[sid],c)].append(d); sh[('both',c)].append(d)
print('7. stop hooks; turn ends inside run windows:',dict(nt))
for k in sorted(sh): v=sh[k]; print('   %-15s %s n=%3d median %6.0f ms p90 %6.0f max %6.0f total %6.1f min'%(k[0],k[1],len(v),pct(v,50),pct(v,90),max(v),sum(v)/6e4))
# ---- 8. denials
den=collections.Counter(); att=collections.Counter(); oth=collections.Counter()
for k in threads:
    for e in TH[k]:
        if k[1] is None and not inrun(k[0],e['t']): continue
        if e['k']=='R' and e['pdd']=='reject':
            if e['pds']=='hook':
                m=re.search(r'([a-z][a-z0-9-]*-guard|scope-writes)',e['txt']); den[m.group(1) if m else ('pgrep-loop-guard' if 'pgrep' in e['txt'] else 'unparsed')]+=1
            else: oth[e['pds']]+=1
        if e['k']=='H':
            m=re.search(r'([a-z][a-z0-9-]*-guard|scope-writes|Test Check)',e['txt']); att[(e['hn'],m.group(1) if m else 'other')]+=1
print('8. PreToolUse hook rejections n=%d: %s'%(sum(den.values()),den.most_common()))
print('   other rejections by source (not guards):',dict(oth),'| blocking-error attachments n=%d: %s'%(sum(att.values()),att.most_common()))
# ---- 9. agents
def tname(a): return 'skill:'+re.sub(r'-\d+$','',a['name']) if a['type']=='general-purpose' and a['name'] else a['type']
ag=collections.defaultdict(lambda:dict(w=[],f=[],out=0))
for k,a in AG.items():
    g=ag[tname(a)]; g['w'].append(a['last']-a['launch'])
    ft=[e['t'] for e in TH[k] if e['k']=='A' and e['bt']=='tool_use']
    if ft: g['f'].append(min(ft)-a['launch'])
    seen=set()
    for e in TH[k]:
        if e['k']=='A' and e['mid'] not in seen: seen.add(e['mid']); g['out']+=e['out']
print('9. agents (wall = launch to last event; first tool = launch to first tool call)')
for n,g in sorted(ag.items(),key=lambda x:-len(x[1]['w'])): print('   %-22s n=%3d wall median %5.0f p90 %6.0f s | first tool n=%3d median %4.1f p90 %4.1f mean %5.1f s sum %3.0f min | output %.2fM'%(n,len(g['w']),pct(g['w'],50),pct(g['w'],90),len(g['f']),pct(g['f'],50),pct(g['f'],90),sum(g['f'])/len(g['f']),sum(g['f'])/60,g['out']/1e6))
print('   all: n=%d, launch to first tool summed %.0f min, output %.2fM tokens'%(len(AG),sum(sum(g['f']) for g in ag.values())/60,sum(g['out'] for g in ag.values())/1e6))
```
