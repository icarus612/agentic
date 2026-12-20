# Explore map (consolidated) — re-check and merge of four dae reports

## Scope & mode

- Mode: deep. Rigor tier: high. Run as a committee of 5 cold `explore` members (`claims-c1.md` … `claims-c5.md` in this dir), consolidated by the `committee` agent. Disputed and minority claims were re-read against the source; the trace is `reverify.md` in this dir.
- Source of truth: worktree `/home/icarus64/repos/agentic/.workflows/dae-combined-analysis` (branch `docs/dae-combined-analysis`, cut from `main` @ 88d24e9). Source trusted over every report and doc. Paths below are relative to that root unless absolute.
- Reports checked (claims, not ground truth):
  - **R1** rundown — `/home/icarus64/repos/agentic/.workflows/dae-deep-analysis/docs/reports/dae-rundown-12-19-26.md`
  - **R2** run speed — `…/dae-deep-analysis/docs/reports/run-speed-12-19-26.md`
  - **R3** spec flow — `…/dae-deep-analysis/docs/reports/spec-flow-12-19-26.md`
  - **R4** complexity audit — `/home/icarus64/repos/agentic/.workflows/dae-complexity-audit/docs/reports/dae-complexity-audit-12-19-26.md`
- R2's numbers were checked against its own cached outputs in `DA` = `/home/icarus64/repos/agentic/.workflows/dae-deep-analysis/.artifacts/` (`agg.out`, `results.json`, `cache/*.jsonl`, `timing.py`, `extract2.py`, `hooktime.py`). Transcripts were not re-extracted.
- Excluded: user-away / idle-waiting time (per the ask); Antigravity port bodies; full bodies of branch-squash-guard, smart-lint, smart-test, plan-lifecycle, base-race-check, resolve-type (headers and cited lines only).
- Tech stack / structure / dependency graph / docs topology: not re-mapped. This run's target is the four reports' claims; the stack is bash + python3 hooks, markdown skills/rules/agents, wired through `agent-specific/claude/settings.json` (`SET`).
- Member file key: `c1`…`c5` = `claims-c1.md`…`claims-c5.md`. "All" = all five. Each entry lists the members that reached it; entries with fewer than 3 members were re-verified (reverify row `R<n>`).

---

## Section A — report claims checked against source

### A1. Guards and who-may-write-what

| ID | Report claim | Verdict | Evidence | What the source says | Tag | From |
|---|---|---|---|---|---|---|
| A1.1 | R1 §A11: gate forks write `*-review.md` because they fall to the orchestrator branch | CONFIRMED (contrast WRONG) | `agent-agnostic/hooks/scope-writes.sh:80-96`, `:291-316`, `:256-258` | Any unrecognised `agent_type` at a parent root resolves to `orchestrator`, so every cold fork (review-*, push-pr, explore) gets the orchestrator list. R1's contrast "the planner list does not allow it" is wrong: the planner may write the whole plans root. | SIMPLICITY — fork rights rest on a default arm, not a named role | c1,c2,c3,c4,c5; R8 |
| A1.2 | R1 §A7, R3 §4: orchestrator list = explore-map, committee files, `*-review.md`, `sync-report.md`; `<run-dir>/asks/<n>.md` is denied | CONFIRMED | `scope-writes.sh:291-316`; `agent-agnostic/skills/dae/live.md:21`; `skills/dae/build.md:9` | Exactly that list; `asks/` falls to DENIED (:314). `live.md:21` tells the router to write it. R1 cites `live.md:20`; the line is 21. | SIMPLICITY — a documented step its own guard forbids | All |
| A1.3 | R3 §4: shell route to `asks/` "UNVERIFIED" | CANNOT VERIFY (leans open) | `agent-agnostic/hooks/lane-artifact-shell-guard.sh:2` | The shell guard does not list `asks/`; `.artifacts/` is gitignored, so parent-tree-guard cannot see it. Not executed. | SIMPLICITY | c1,c2,c3,c4 |
| A1.4 | R1 5-Q: role/root detection copied in two files | WRONG | `scope-writes.sh:33,50,70`; `hooks/parent-tree-guard.sh:68,85,105`; `hooks/workflow-diff-check.sh:38-51`; python copies in `hooks/builder-launch-guard.sh` and `agent-specific/claude/hooks/lane-bind-on-launch.sh:35-45` | Three bash copies of `find_parent_worktree` (+ two python copies of the run test). `scope-writes.sh:28` "keep them in step" names only parent-tree-guard. | SIMPLICITY | c1,c2,c3,c5 (c4 counted 2) |
| A1.5 | R1 scope-writes anchors `:119-143`, `:157-171`, `:196-212` | WRONG (anchors only) | `scope-writes.sh:145-174` (lane files), `:196-206` (look-only), `:217-238` (builder) | Behaviour right; three anchors off by 25-40 lines. `:70-96` and `:274-290` right. R3's anchors right. | NEITHER | All |
| A1.6 | R1 5-N: lane-binding chain exists only to protect contract/exit/notes writes | PARTLY WRONG | `scope-writes.sh:145-174`; `hooks/lane-bind.sh:1-20`; `lane-artifact-shell-guard.sh:2`; `builder-launch-guard.sh:70-85` | True for the bind chain (bind hook → `lane-bind.sh` → `lanes/l<n>.agent` → scope-writes lane branch). False for the shell guard, which also guards the confirmation record, `progress-log.md` for every caller, subagent `lane-bind.sh` calls and lane writes into the parent. builder-launch-guard also refuses a launch with no plan dir. | SIMPLICITY — 5 parts for one write right | c1,c2,c3,c5 confirmed; c4 wrong; R9 |
| A1.7 | R1 5-B: "no unclaimed product writes" enforced five ways | CONFIRMED (six layers) | `SET:210-211`; `SET:262-264,277-279,334-336`; `skills/dae/build-dispatch.md:14,22`; `skills/dae/build.md:15`; `skills/review-pr/SKILL.md:35` | scope-writes, parent-tree-guard (3 events), verify-scope per lane, `git status` per lane, verify-run-scope at integration and at the PR gate. `SKILL.md:159` calls the two verify scripts "opt-in"; `build-dispatch.md:14` makes verify-scope mandatory, so SK:159 is stale. | BOTH — parent-tree-guard fires on every edit/Bash/Stop in a run; five owners for one rule | All; R21 |
| A1.8 | R3 gap 19: nothing stops planner/documenter editing `spec.md` status cells directly | CONFIRMED | `scope-writes.sh:256-258` (planner: whole plans root), `:285` (documenter: any plan.md/spec.md) | Path checks only. `mark-spec.sh` is convention. Append-only of the Ask of record is also unenforced. | NEITHER — spec integrity | All |
| A1.9 | R4 §B/E8: no hook reads a phase; state comes from three places | CONFIRMED | `scope-writes.sh:176-213`; `workflow-diff-check.sh:38-58`; `agent-specific/claude/hooks/dae-run-record.sh:98-135`; `hooks/dae-run-detect.sh:242` | Marker walk, per-session `/tmp` record (`MODE=building|look-only`), resolve-type output. No plan/build/document phase. | SIMPLICITY | All |
| A1.10 | R4 E6: scope-writes, parent-tree-guard, look-only source `dae-run-detect.sh`; lane-artifact does not | CONFIRMED (+1) | `scope-writes.sh:29`; `parent-tree-guard.sh:64`; `look-only-shell-guard.sh:6`; `workflow-diff-check.sh:~36` | Also sourced by workflow-diff-check, which R4 omits. | SIMPLICITY | c1,c2,c3,c4,c5 |
| A1.11 | R1 5-O: `/tmp` run record is a second detector; only detector for chat runs | CONFIRMED | `scope-writes.sh:176-184`; `dae-run-record.sh:13-27` | Marker first, record only when no marker. python3 starts on every Bash call before the name check. Any compound command (`; | & $( backtick newline`) is never recorded, so the run state silently does not exist for that session. | BOTH — a python3 start per Bash call; two detectors | All; R16 |
| A1.12 | R4 §C: guards judge command text, not effect; false blocks both ways | CONFIRMED | `lane-artifact-shell-guard.sh:2`; `look-only-shell-guard.sh:18-26` | Live in this run: every member hit look-only or lane-artifact denials on read-only commands (`command -v`, `for` loops, `du`, `sed`, `paste`, `find -name`, `/usr/bin/time`, a `sed -n` naming confirm-record). | BOTH — each denial costs a model turn; 580- and 709-line text parsers | All |
| A1.13 | R1 C4: art-approval-guard idle unless git commit/push/PR | WRONG | `agent-specific/claude/hooks/art-approval-guard.sh:8-11` | Early-exit regex also matches `.sh`, `.py`, `bash`, `python`, `./`, so every dae script call runs the full guard. File is under `agent-specific/claude/hooks/`. | SPEED | c1,c3,c4 (c2,c5 path only) |
| A1.14 | R1 §A18: builder-launch-guard checks lane-id/run-dir and an approved plan | CONFIRMED (check weaker than named) | `builder-launch-guard.sh:20,51-90` | "Approved plan" = any `plan.md` in a plans subdir other than proposals/completed. Fails open (`|| exit 0`). Starts python3 on every Agent launch. | BOTH | c1,c3,c4,c5; R19 |
| A1.15 | R1 A32-35: `gh pr ready` not allowed; `git branch -D`, parent `git worktree remove`, `git push origin --delete` on ask list | CONFIRMED | `SET:56-69`, `:106-112`; `hooks/allow-workflow-cleanup.sh:111-123` | Exact. Prompts remain "likely" (auto mode decides in this setup). | NEITHER for machine time (user touches) | c1,c2,c3,c5 |
| A1.16 | R4 E13: look-only is the one `onFailure: block` entry | CONFIRMED | `SET:178-183` | Every other guard fails open on error/timeout. | BOTH | c1,c4 + c3 C-guard-01 |
| A1.17 | R1 A21: smart-test skips coder/contract-tester | CONFIRMED | `hooks/smart-test.sh:205-218` | Comment: "courtesy skip, not a security boundary". | NEITHER | All |

### A2. Duplicated jobs (R1 §E)

| ID | R1 item | Verdict | Evidence | Note | Tag | From |
|---|---|---|---|---|---|---|
| A2.1 | 5-A progress log seeded twice | CONFIRMED, anchor WRONG | `hooks/workflow-setup.sh:241-254` (not 204-215); `skills/dae/SKILL.md:125`; `hooks/progress-log.sh:20-23,42` | `--init` has no caller anywhere and its own error text at `:87` is stale. R1's gitignore anchor `:105-122` is really ~`:140-161`. | SIMPLICITY | All |
| A2.2 | 5-C hygiene scan three times | CONFIRMED | `agents/builder.md:58`; `skills/push-pr/SKILL.md:103`; `hooks/pr-ready-hygiene-guard.sh:440` (SCAN=), `:505-507` (calls) | Scopes differ: lane diff vs whole PR; the last two scan the same PR diff. | BOTH | All |
| A2.3 | 5-D exit report validated by three parties | CONFIRMED | `builder.md:64`; `build-dispatch.md:14`; `build.md:15` | verify-scope/verify-run-scope check a different property (files vs diff). | SIMPLICITY | c2,c3,c4,c5 |
| A2.4 | 5-E pr-review validated twice; 5-F base freshness four places | CONFIRMED | `skills/review-pr/SKILL.md:55`; `push-pr/SKILL.md:68-95`; `SKILL.md:139,142` | Finalize re-checks are the mechanical backstop. | SIMPLICITY (5-F BOTH: a git fetch each) | c2,c3,c5 |
| A2.5 | 5-G tests at many layers incl. workflow-diff-check every orchestrator Stop | CONFIRMED | `hooks/workflow-diff-check.sh:63-80,98-203` | No memo of last tested state; re-selects the whole branch diff each Stop. Outside the `test-scope` rule's stage list. | BOTH | All |
| A2.6 | 5-H unfinished-items check three times; planner message even if empty | CONFIRMED | `SKILL.md:133-135`; `skills/document-local/SKILL.md:38`; `review-pr/SKILL.md:36` | Planner message is unconditional; "Spawn the planner if none is warm" can start an opus context just for this. | BOTH | c1,c2,c3,c4,c5; R23 |
| A2.7 | 5-I plan layout three times; 5-J guard-hook authorization four ways | CONFIRMED | `skills/review-plan/scripts/validate-plan.sh:253-271`; `push-pr/SKILL.md:110`; `hooks/plan-lifecycle.sh:380-412`; `SET:232-238` | | SIMPLICITY | c2,c5 (c1,c3,c4 not traced) |
| A2.8 | 5-K two commit actors for record output | CONFIRMED | `document-local/SKILL.md:53`; `push-pr/SKILL.md:62`; `SKILL.md:132` | No tie-break text anywhere. | SIMPLICITY | All |
| A2.9 | 5-L confirmation three-part chain; literal action names absent from SKILL.md | CONFIRMED | `push-pr/SKILL.md:44,57,125,136`; `rules/run-artifacts.md:33`; `SKILL.md:131,143` | | SIMPLICITY | c1,c2,c3,c5 (c4 not read) |
| A2.10 | 5-M syllabus ticks feed archive; 5-S init-workspace per worktree | CONFIRMED | `document-local/SKILL.md:38`; `plan-lifecycle.sh:380-397`; `build-dispatch.md:7`; `builder.md:23` | document-local says the ticks are "what makes the plan archivable at all". | SIMPLICITY | c2,c3,c4,c5 |
| A2.11 | 5-P guard-run/guard-audit exist only to catch timeout kills | CONFIRMED | `hooks/guard-run.sh:2,54`; `hooks/guard-audit.sh:1-2`; `SET:268,288,303,350` | | BOTH | All |
| A2.12 | §F hotfix row names `plan-bugfix+minimal-scope`; no such module | CONFIRMED | `skills/dae/workflows.yaml:27`; `agents/planner/` (7 files) | | SIMPLICITY | All |
| A2.13 | §F `workflow-diff-check.sh:2` says Stop/SubagentStop; only Stop wired | CONFIRMED | `workflow-diff-check.sh:2`; `SET:324-355` | | NEITHER | c2,c3,c4 |
| A2.14 | §F SK:159 → `verify-run-scope.sh:106` and report.md:16 → SK:111 stale | CONFIRMED | `hooks/verify-run-scope.sh:106`; `skills/dae/report.md:16`; `SKILL.md:111,125` | R4 E21 repeats both. | NEITHER | All |
| A2.15 | §F diagnose never uses review-plan | CONFIRMED | `skills/dae/diagnose.md:11` (`grep -c review-plan` = 0) | | NEITHER | c5 (R1 claim; consistent with c-members' reads) |

### A3. Hook inventory and per-call counts

| ID | Claim | Verdict | Evidence | Note | Tag | From |
|---|---|---|---|---|---|---|
| A3.1 | R1 §D: Bash call = 7 Pre (+1 for `git branch`/`git worktree remove`) + 3 Post = 10 | CONFIRMED | `SET:139-190` (`if` at `:159`, `:165`), `:274-290` | The two `if` entries cannot both match, so max 8 Pre. | SPEED | All |
| A3.2 | R1 §D: Write/Edit 3+5=8; Agent 1+2; AskUserQuestion 1+2; Stop 5; SessionStart 2; no Skill matcher | CONFIRMED | `SET:122-352` | Post edit matcher lacks NotebookEdit while Pre includes it. | SPEED | All |
| A3.3 | R4 E13-15: 34 hook entries, 26 distinct scripts, multi-wiring list, 1,080 s post-edit budget | CONFIRMED | `SET:122-352`; timeouts `:249,254,259,264,269` | 300+660+30+60+30. Budget is a ceiling, not a runtime. | SIMPLICITY | All |
| A3.4 | R1 5-P/C2: guard-run wraps nine PreToolUse entries | WRONG | `SET:143-226` | 14 of 15 Pre entries are wrapped (Bash 9, Monitor 1, write tools 3, Agent 1). Only `plan-gate-warning.sh` is not. | BOTH | All |
| A3.5 | R1/R4: guard-run subprocesses (jq ×3, mktemp ×2, find, basename) and `find -delete` per call | CONFIRMED | `guard-run.sh:8-11,19-22,40-58` | Only on the `tool_use_id` path (all real calls). `/usr/bin/jq` exists here, answering R4's open jq question; `workflows.yaml:5-7` states a design constraint, not an absence. | SPEED | c1,c2,c4,c5 |
| A3.6 | R1 C2/C4 line counts (17+ scripts) | CONFIRMED | `wc -l` over `agent-agnostic/hooks`, `agent-specific/claude/hooks` | Every count matches 88d24e9. | NEITHER | All |
| A3.7 | R1 C4: not wired but present: git-hook-dispatch, strip-agent-trailers | CONFIRMED (incomplete) | `~/.claude/hooks/no-pr-merge-guard.sh` | The install also holds `no-pr-merge-guard.sh`, absent from repo and settings. | NEITHER | c2,c3; R26 |

### A4. Spec hop table and trail breaks (R3)

| ID | Claim | Verdict | Evidence | Note | Tag | From |
|---|---|---|---|---|---|---|
| A4.1 | Hops 5-7: builder.md and build-dispatch.md have 0 "spec"; dispatch carries no spec path or S<n> | CONFIRMED | `agents/builder.md` (0), `skills/dae/build-dispatch.md:56`; control `agents/coder.md:7` (2 hits) | The `Specs:` line is in the detail block the builder reads, but nothing says to carry it. | NEITHER (spec quality) | All |
| A4.2 | Hop 9: exit Evidence needs one non-blank line | CONFIRMED | `hooks/validate-report.sh:146-150` | Also: `status: success` with a `-> fail` test line passes validation (`:136-166`). | NEITHER | All; R15 |
| A4.3 | Hops 2-4: validate-plan checks 7, 8, 10, 11; dropped IDs may still be cited | CONFIRMED | `skills/review-plan/scripts/validate-plan.sh:143-156,158-209,222-250,281-282` | | NEITHER | All |
| A4.4 | R3 E3 path `hooks/validate-plan.sh` | WRONG | no such file; real file under `skills/review-plan/scripts/` | Line numbers right, directory wrong. | NEITHER | All |
| A4.5 | Hop 12: `met` from ticks + code gate | CONFIRMED | `document-local/SKILL.md:38` | | NEITHER | All |
| A4.6 | Hop 13: check-unfinished traces only `dropped`; INFO exit 0 without spec | CONFIRMED | `skills/review-pr/scripts/check-unfinished.sh:9-14,92-108` | The `declined: "<words>"` form IS machine-checked as a substring of the Ask (`:74-85`): the one place ask text is compared. | NEITHER | All |
| A4.7 | Hop 15: archive refuses open/zero/unticked/all-dropped; `--force-incomplete` escape | CONFIRMED | `hooks/plan-lifecycle.sh:36,148,376,380-412` | | NEITHER | All |
| A4.8 | §3.5: only dae-run-gaps has open rows (S1, S11) | CONFIRMED | `project-plans/completed/dae-run-gaps-12-12-26.spec.md:25,35` | 16 spec files; 209 met, 6 dropped, 2 open. Archive route unknown. | NEITHER | All |
| A4.9 | §3.4: `Not planned:` in 7 of 16 completed plans | WRONG | `project-plans/completed/` (grep) | 8 plan files contain the phrase. Only 4 name an undelivered spec (`antigravity-port-fixes:78`, `dae-spec-md:58`, `type-binding:71`, `wizard-questions-caveman:52`); 2 say "none"; 2 are prose. 42 completed plans in all. | NEITHER | disputed c1/c2/c3/c5; R10 |
| A4.10 | §3.6: bulk single Rounds rows (15, 10, 5 specs) | CONFIRMED — but by design | `project-plans/completed/lane-notes-and-guard-fp-12-14-26.spec.md:41-45`; `document-local/SKILL.md:38` | The Record instruction asks for "one `mark-spec.sh round` row for this Record pass". The bulk row is the rule working as written. | NEITHER | c1,c2,c5 + c4; R22 |
| A4.11 | §3.7: dae-cleanup still cites dropped S2-S4 | CONFIRMED (moving target) | `/home/icarus64/repos/agentic/.workflows/dae-cleanup/project-plans/proposals/dae-cleanup-12-19-26.md:137,197,226,256` | Spec has since grown to S1-S17; plan still cites dropped S2/S3 (137, 197) and S4 (226, 256). Untracked proposal. | NEITHER | c1,c5 (c2,c3,c4 not opened) |
| A4.12 | §4: no ask-file location for non-live types; `~/.cache/dae/asks` has 9 files | CONFIRMED (wider) | `build.md:9`; `SKILL.md:128`; `live.md:21,39`; `agents/planner/plan-live.md:6`; `docs/changelog:135` | In a build run the main session has NO legal Write location for an ask file: inside the worktree the orchestrator list has no `asks/`; outside it, a building run record allows only `~/.claude/projects/*/memory/*` and `$TMPDIR/claude-<uid>` (`scope-writes.sh:176-213`). | SIMPLICITY | All; R14 |
| A4.13 | §3.8: ask stored twice (progress log + spec) | CANNOT VERIFY in runs | `hooks/progress-log.sh:27` | Script allows arbitrary sections; real logs not re-read. | NEITHER | c4 |

### A5. Stage-time table and hook costs (R2)

| ID | Claim | Verdict | Evidence | Note | Tag | From |
|---|---|---|---|---|---|---|
| A5.1 | 28 runs; 200.6 h wall, 145.0 h away, 55.7 h machine; stage table rows | CONFIRMED vs cache | `DA/results.json`; `DA/agg.out:33-110` | Every stage row reproduces. | SPEED | All |
| A5.2 | 19 daedalus-games / 9 agentic runs | WRONG | `DA/results.json` `proj` | 18 daedalus-games, 10 agentic. | NEITHER | c1,c3,c5 |
| A5.3 | Rows sum to 3,418 min (102.3%), "counted in two stages" | CONFIRMED overshoot; cause OPEN | `DA/timing.py:144-171` | Sweep gives each slice one category, so "double counting" is unlikely; candidates: unclipped tool intervals (`timing.py:95-128`), slices outside [t0,t1], a run with negative machine time (`agg.out:6`). | NEITHER | All; R28 |
| A5.4 | Single-agent wait 381 min, 11.3% | WRONG | `DA/agg.out` `single…` line | 411.8 min = 12.3% (adds base-sync 6.4). Review rows 157.7 (not 156). | SPEED | c1,c2,c3 |
| A5.5 | Live-agent share 1 agent 44%, 2 agents 39% | WRONG | `DA/agg.out` PAR hist | 1 agent 79%, 2 agents 11%, 3 agents 5%, 4+ ~5%. Strengthens "build is serial". R2's own map carries the wrong figure (`DA/explore-map-run-speed-12-19-26.md:95`). | SPEED | c2; R4 |
| A5.6 | Builder overlap "a modest 25% saving" | WRONG (arithmetic) | `DA/agg.out` `builders:` line | 111.8 → 79.0 h union = 32.8 h saved = 29%; 27.8 h is time with ≥2 builders. | SPEED | c1,c3; R7 |
| A5.7 | Stop hook 3 is workflow-diff-check (inferred) | CONFIRMED, now observed | `DA/extract2.py:72-73`; `DA/cache/*.jsonl` SH records 2026-12-19 naming all five Stop hooks in order | Not just inferred. | SPEED | c1,c3,c5; R2 |
| A5.8 | Stop hook 3 median 32 s "on every turn end" | WRONG as framed | `DA/results.json` `stophooks` by `proj` | Blended median is right (850 ends, 32.4 s). Split: daedalus-games 697 ends, median 36.1 s, 5.35 h; agentic 149 ends, median 66 ms. It is a project effect. Cause in daedalus still unproven: no root vitest in its worktrees, so likely the pytest branch (`workflow-diff-check.sh:140-203`). | SPEED | c1,c4 (c2 blended; c3,c5 open); R1, R3 |
| A5.9 | Stop windows: 26 min alone, 280 min overlapping agents | WRONG split | `DA/results.json` `stop` | alone 51.6 min, overlap 254.5 min (total 306 matches). Critical-path lower bound is ~52 min, not 26. | SPEED | c2; R5 |
| A5.10 | guard-audit (hook 5) runs in parallel, does not extend the window | CONFIRMED in daedalus; WRONG in agentic | `DA/agg.out` Stop summary (max-of-hooks 32.35 s ≈ gap 32.5 s, sum 34.4 s); `DA/results.json` | Data shows Stop hooks run in parallel. In agentic runs hook 5 (median 3.6 s) IS the longest Stop hook. | SPEED | c2,c3,c4; R1 |
| A5.11 | Per-call overhead ~0.4 s/Bash, ~0.34 s/Edit-Write | WRONG for Edit/Write; weak for Bash | `DA/agg.out:222-226` | Recorded PostToolUse:Edit/Write hook medians are 17-97 ms. 0.34 s is a subtraction against Read (no write, no permission step). Bash rests on a 24-call baseline. | SPEED | c2,c5 (c1,c3 arithmetic only) |
| A5.12 | Direct guard timing: ~0.2 s/Bash parallel, 0.98 s serial | CONFIRMED arithmetic; LOWER BOUND | `DA/hooktime.py:4-16` | Probe ran with `cwd=/tmp`, fake session, `git status` — the idle path outside any repo/run. "Bare" still went through guard-run's jq call. Serial sum wrongly includes allow-workflow-cleanup. | SPEED | c1,c2,c4,c5 |
| A5.13 | Whether hooks run in parallel is unknown | ANSWERED | Claude Code hooks docs ("matching hooks run in parallel", fetched via Context7 by c5); Stop data in A5.10 | Parallel. Trimming a non-slowest hook saves CPU, not wall time. | SPEED | c2,c3,c5 |
| A5.14 | Builder first tool 3.6 s; coder 12.6 s; "builder startup refuted" | CONFIRMED numbers; framing CONTESTED | `DA/agg.out:140-153,267-269` | Launch → contract write median 83 s, p90 396 s (worktree + init-workspace + plan read). ~3.4 h over 149 lanes. | SPEED | All |
| A5.15 | Polling loops ~700 min (546 calls) | CONFIRMED sum; pattern split not re-derived | R2 §7; `agents/builder.md:38`, `coder.md:18`, `contract-tester.md:17` | All three build agents already say "Monitor, never sleep or until loops"; agents break it. `pgrep-loop-guard.sh` catches only `pgrep -f` loops. | SPEED | c1,c2,c3,c4,c5; R13 |
| A5.16 | 276 denials (lane-artifact 100, pr-ready 43 …, 117 unparsed) | CONFIRMED | `DA/results.json` `denials`; `DA/agg.out:243-255` | 42% have no guard name. | BOTH | All |
| A5.17 | Tool table, 80% model time, agent table, token totals | CONFIRMED | `DA/agg.out:140-170` | "model gaps" include API latency and queueing, not only generation. | SPEED | c2,c4,c5 |
| A5.18 | SessionStart:compact hook 2, 2.9 s × 45 | CONFIRMED | `SET:131-133`; `DA/agg.out` | Hook 2 = `cd ~/repos/agentic && sync-install.sh --check`, matcher "", every session/compact in every project. | BOTH | c1,c2,c3 |

### A6. Size counts (R4)

| ID | Claim | Verdict | Evidence | Note | Tag | From |
|---|---|---|---|---|---|---|
| A6.1 | 58 hook files, 16,366 lines | CONFIRMED | `git ls-files` over the three hook dirs | | SIMPLICITY | All |
| A6.2 | Tests 93 .sh, 33,847 lines | WRONG (slightly) | `git ls-files tests` | 96 files, 33,863 lines; ratio 2.07 holds. | NEITHER | All |
| A6.3 | SKILL.md 163/6,182; dae/ 609/17,863; rule and skill sizes | CONFIRMED | `wc` | | SIMPLICITY | All |
| A6.4 | SKILL.md:31-43 ≈ 1,300 words; bullets 130 ≈400, 132 ≈350, 139 ≈250 | WRONG | `wc -w` | 647 words; 311, 255, 177. Measured 140 (382) and 159 (207) exact. | SIMPLICITY | c3; R11 |
| A6.5 | 12 types; 5 build rows differ only in against/planner/branch | CONFIRMED | `workflows.yaml:25-36` | | SIMPLICITY | All |
| A6.6 | Write-scope concept ~1,391 / ~2,200 lines | CONFIRMED | `wc -l` | 2,313 with the bind pair. | SIMPLICITY | c2,c3,c4,c5 |
| A6.7 | 4 of last 5 commits are hook fixes | CONFIRMED (one is `feat`) | `git log` | | SIMPLICITY | c3,c4,c5 |
| A6.8 | completed/ 58 files, 42 plans + 16 specs, 21,341 lines | CONFIRMED (±1) | `ls`, `wc` | | NEITHER | c3,c5 |
| A6.9 | Six tool-based dirs hold only AGENTS.md + .gitkeep | CONFIRMED | `git ls-files tool-based/<dir>` | | SIMPLICITY | c1,c5 |
| A6.10 | Root AGENTS.md omits art-approval hooks | CONFIRMED | `grep -c art-approval AGENTS.md` = 0 (control: 3 in agent-agnostic/AGENTS.md) | | NEITHER | c2,c3 |
| A6.11 | Deny list `SET:82-104` — duplicate of auto-mode list? | ANSWERED | `SET:82-104` | Same 23 patterns the harness shows as auto-mode denies; one list shown twice, nothing to dedupe in repo. | NEITHER | c3 |
| A6.12 | History shas/dates | CONFIRMED | `git log -1 <sha>` | bd4b423 is 09-27, not 09-26. 189 commits at HEAD. | NEITHER | c2,c5 |
| A6.13 | Session-log counts (scope-writes ~528, 1,517 builder launches, committee ~15), gate round counts | CANNOT VERIFY | — | R4 rates them low. They conflict with R2's measured counts (B5). | NEITHER | All |

---

## Section B — contradictions between the reports

| ID | Between | Resolution (source) | Tag | From |
|---|---|---|---|---|
| B1 | R4 §D "up to 9 PreToolUse guards on every Bash call" vs R1 §D "7 (+1)" | R1 right: 7 per ordinary call, 8 max (`SET:139-190`, `if` at `:159,:165`). | SPEED | All |
| B2 | R1 "guard-run wraps nine" vs R1's own §D wrapper counts vs R4 "9 Bash, all wrapped" | 14 wrapped in all; R4 right for Bash only. | BOTH | All |
| B3 | R1 §D model run (17 spawns, 14 forks, 31 contexts; push-pr 6; review-plan 1; init 4) vs R2 measured | Measured mean ~59 contexts/run (median ~45); builders 6.5, testers 17, coders 14, push-pr 9.5, review-plan 2.4 per run. R1 is a no-loop minimum, not typical. | SPEED | c1,c3,c5 |
| B4 | R2 §10 "hooks mostly refuted" vs R4 §B-D / R1 C4 hook stack as main cost | Different questions: R2 measures time, R4/R1 count code and processes. Per-call hooks are cheap in wall time (parallel); one Stop hook (project-specific) dominates. Hooks are a SIMPLICITY problem first. | BOTH | All |
| B5 | R4 session counts (scope-writes ~528, 1,517 builder launches) vs R2 measured (scope-writes 1 denial, 183 builders) | Different windows and methods; R4's are text-match upper bounds. Use R2 for ranking blockers. | BOTH | c2,c4 |
| B6 | R1 5-C "three hygiene scans" vs R4 E12 "two points" | Three call sites (A2.2). | SIMPLICITY | c3 (read from R4 text) |
| B7 | R1 SK:129 vs R3 SK:128 for ask-as-path | SK:128 (R3 right). | NEITHER | c3; R24 |
| B8 | R1 `live.md:20` vs R3 `live.md:21` | 21 (R3 right). | NEITHER | c4,c2 |
| B9 | R1 5-N "only lane files" vs R4 §B "one guard, several concerns" | R4 closer (A1.6). | SIMPLICITY | c4; R9 |
| B10 | R1 init-workspace every lane vs R2 n=90 forks, 64 of 177 lanes timed | Text says every lane; measured ~1 fork per 2 lanes. Either builders skip it or it is not logged as a fork. | BOTH | c2 |
| B11 | R2 text vs R2 cache (single wait, live-agent share, stop alone, project split) | Cache wins: A5.2, A5.4, A5.5, A5.9. | SPEED | c1,c2,c3,c5 |
| B12 | R4 history "workflow-diff-check had never run" (09-01) vs R2 "largest hook" | Both true at different dates; R4 never says it is now the main hook cost. | SPEED | c3 |
| B13 | All reports' line anchors vs source | R1 workflow-setup and scope-writes anchors, R3 `hooks/validate-plan.sh`: the "stale cross-reference" finding applies to the reports too. Re-read anchors before copying. | NEITHER | c5 + all |

---

## Section C — missed by all four reports

| ID | Finding | Evidence | Tag (reason) | From |
|---|---|---|---|---|
| C1 | **guard-audit's Stop path scans every audit file in the session**, forking a `find -newermt` per file and reading each in bash. Files are pruned only after a day, so cost grows with session length. 3.1-3.6 s median per turn end, 15 s max; the longest Stop hook wherever workflow-diff-check is idle (all agentic runs). | `hooks/guard-audit.sh:19-38,52`; `guard-run.sh:54`; `DA/results.json` | BOTH — per-turn floor; mechanism exists only to report timeouts. Could also be `async` (C9). | c2,c3,c4,c5 |
| C2 | **workflow-diff-check has no "already tested" memory**: it re-runs tests over the whole branch diff at every orchestrator turn end, including turns that only waited on agents. A stored tree hash (HEAD + dirty hash) would skip unchanged turns. It also sits outside the `test-scope` rule, which assigns affected-only tests to builders and the integration pass. | `workflow-diff-check.sh:54-80`; `rules/test-scope.md` | BOTH — removes the one measured 32 s/turn cost (daedalus) and a duplicate test layer | All |
| C3 | **A failing workflow-diff-check blocks the stop (exit 2)** and forces an extra orchestrator turn; one block allowed. Not counted by R2. | `workflow-diff-check.sh:54,205-212` | SPEED | c2,c4; R27 |
| C4 | **Hooks run in parallel** (docs + Stop data). Trimming hooks that are not the slowest saves CPU, not wall time. Hook-count trimming is a SIMPLICITY lever, not a speed lever. | Claude Code hooks docs; `DA/agg.out` Stop summary | SPEED (negative: tells planners what NOT to expect) | c2,c3,c5 |
| C5 | **No agent declares `tools:`, `disallowedTools:` or `hooks:`.** All role separation is global hooks reading `agent_type`. Agent-scoped hooks (supported per `agent-agnostic/AGENTS.md`) are unused, so every global hook fires for every agent. | `agents/*.md:1-5` (frontmatter = name, description, model); grep rc=1 with `^model:` control | BOTH — per-agent limits could replace global checks and stop them firing elsewhere | c1; R12 |
| C6 | **Most guards fail open**: scope-writes on a missing run record or resolve-config error; builder-launch-guard and lane-bind on any python error; any guard killed by timeout. Only look-only fails closed — and it is the one producing analyze-run false blocks. | `scope-writes.sh:99-106,184`; `builder-launch-guard.sh:90`; `SET:182` | SIMPLICITY — security is weaker than the guard count suggests | c1,c3,c4 |
| C7 | **The run record expires after 720 idle minutes**, after which look-only and build-run fallbacks go inert for the rest of the session. R2's runs span 8-24 h wall. | `dae-run-detect.sh:175,193`; `scope-writes.sh:184` | SIMPLICITY | c2; R17 |
| C8 | **The user's proposed read-only state file already exists in embryo**: the `/tmp` run-record store has one writer (dae-run-record after resolve-type), agents are denied writes (`scope-writes.sh:139-143`), three guards read it. Gaps: no phase field; build-run guards ignore it (marker walk); lane-artifact guard ignores it; no wizard confirmation is required to change type; compound commands are never recorded (A1.11); it expires (C7). None of R1-R3 evaluates the user's proposal; R4 §J proposes a phase file without noticing this store. | `scope-writes.sh:139-143`; `dae-run-record.sh:20,27,128-135`; `dae-run-detect.sh` | SIMPLICITY — extend one store instead of adding a new kind | c3,c2,c4 |
| C9 | **Report-only hooks could be `async`** (docs: `"async": true` runs in background, cannot block): guard-audit (4 events), claude-install-drift, ntfy-notifier. No guard strength lost. | Claude Code hooks docs; `SET:244-269,330,350` | SPEED — small, safe | c5 |
| C10 | **Build is serial because of plan shape, not dispatch.** Dispatch is already event-driven with a default cap of 5 builders. One live agent for 79% of agent-active time (A5.5). Lane count per plan is not recorded anywhere. The user's "speed up builder lanes for the planner to plan" is a planner-prompt lever (more lanes, fewer `after:` edges), untouched by all four reports. | `build-dispatch.md:7,10-12,54-67`; `DA/agg.out` PAR hist | SPEED — largest stage (45%) | c2,c5; R20 |
| C11 | **Polling is a rule-adherence problem, not a hook problem**: builder, coder and tester all forbid sleep/until polling, yet 546 such calls (~700 agent-minutes) happened. 267 min of orchestrator idle followed `Monitor`. No dae text says how the orchestrator should wait. | `builder.md:38`; `coder.md:18`; `contract-tester.md:17`; R2 §3, §7 | SPEED | All; R13 |
| C12 | **Every lane, even a one-lane run, pays child worktree + init-workspace + merge + a push-pr `update` fork + cleanup.** push-pr update is mechanical git yet a model fork each time (265 forks, ~9.5/run, 46 min). | `build-dispatch.md:7,14-26`; R2 §5 | BOTH | c2,c3 |
| C13 | **Builder setup before first packet is ~83 s median / 396 s p90 per lane** (R2's own data), ~3.4 h over 149 lanes — R2 called builder startup "refuted" by using time-to-first-tool only. | `DA/agg.out:267-269`; `builder.md:23-25` | SPEED | c1,c2 |
| C14 | **Each builder/coder edit spawns resolve-config.sh twice** (plans root, docs root); unmeasured (silent Pre hook). Cacheable per lane. | `scope-writes.sh:224-225` | SPEED — small, unmeasured | c5; R18 |
| C15 | **python3 starts per call**: Bash 3 (branch-squash, lane-artifact, dae-run-record), Agent 2 (builder-launch-guard, lane-bind-on-launch, even for coder/tester spawns). | `dae-run-record.sh:13`; `builder-launch-guard.sh:10`; `lane-bind-on-launch.sh:10` | SPEED (CPU; wall only if slowest in its parallel set) | c1,c2,c3,c4 |
| C16 | **parent-tree-guard runs `git status` after every Edit, Bash and Stop by every agent in a run**; per-call cost on large worktrees is unmeasured (silent hook). It also keeps a plans/docs ledger and follows named worktrees — more than "git status". | `parent-tree-guard.sh:15-23`; `SET:262-264,277-279,334-336` | BOTH | c1,c3 |
| C17 | **scope-writes mixes four jobs**: role scope, lane-file binding, confirmation-record denial, run-store denial. A redesign must cover all four. | `scope-writes.sh:134-174` | SIMPLICITY | c1 |
| C18 | **Planner may edit plan.md/spec.md at any stage** (by role, not phase). "Lock plans during build" holds only against builders. This is also how mid-run amend works by design. | `scope-writes.sh:239-261`; `SKILL.md:156` | SIMPLICITY — a phase lock is a new rule, not a swap | c1 |
| C19 | **Guard weaker than named**: builder/coder may write a docs file git lists as conflicted during a base merge; launch guard's "approved plan" is any plan.md outside proposals/completed. | `scope-writes.sh:228-231`; `builder-launch-guard.sh:78-84` | SIMPLICITY | c4,c5; R19 |
| C20 | **Exit report can claim success with a failing test** and still pass merge-back validation. | `validate-report.sh:136-166` | NEITHER (correctness) | c2; R15 |
| C21 | **Spec ID trail fix is a convention line, not an architecture change**: coder/tester blindness hides tests and code, not spec IDs; adding `Specs:` to the contract and S<n> to Evidence keeps blindness. | `coder.md:7`; `contract-tester.md:7`; `build-dispatch.md:56` | SIMPLICITY | c3 |
| C22 | **Look-only guard blocks measurement inside analyze runs** (`/usr/bin/time`, `{ }` groups, loops, `paste`, `find -name`, `du` even though `SET:20` allows `du`). The direct timing R2 asks for needs a build-type run or an allow-listed script. | `look-only-shell-guard.sh:20-24`; member blocker logs; `reverify.md` header | SIMPLICITY | c1,c2,c3,c4,c5 |
| C23 | **Model choice and context size are the build-time lever** (80% of agent time is model; 3.2 B tokens read); not analysed by any report. | `SKILL.md:6`; agent `model:` lines; R2 §5 | SPEED | c3 |
| C24 | **Speed numbers are one week, two projects, 18 of 28 runs in one repo.** Any hook/stage cut needs a re-measure step. | `DA/results.json` `proj` | SPEED (confidence) | c5 |
| C25 | **SessionStart drift check of this repo runs in every project** (global hook; 2.9 s per compaction). | `SET:131-133` | BOTH | c1,c2,c3 |

---

## Section D — overlap tags (structural findings)

| Finding | Tag | Evidence for the tag |
|---|---|---|
| workflow-diff-check whole-diff retest each Stop, no memo (A2.5, C2, C3) | BOTH | 5.35 h hook time in daedalus (A5.8); duplicates builder/integration tests |
| guard-run/guard-audit (A2.11, A3.4, C1, C9) | BOTH | 14 wrappers with jq/mktemp/find per call; 3.3 s Stop floor; single purpose |
| Write-scope concept over ~2,200-2,300 lines, 3 state sources, 3+2 locator copies (A1.4, A1.9, A6.6, C8, C17) | SIMPLICITY | Hooks run in parallel (C4), so fewer guards save little wall time |
| Lane-binding chain (A1.6) | SIMPLICITY | 5 parts for one write right; 1 Agent hook pair per launch |
| Shell-text guards and false blocks (A1.12, A5.16, C22) | BOTH | 276 denials / ~10 per run, each a model turn; 1,289 lines of parsers |
| Five/six-way unclaimed-write check (A1.7) | BOTH | parent-tree-guard on every edit/Bash/Stop; five owners |
| Build-type rows fold (A6.5) | SIMPLICITY | table-only change; no runtime effect |
| Plan shape / lane count (C10) | SPEED | 79% single-agent time; build 45% of machine time |
| Polling vs Monitor rule (C11, A5.15) | SPEED | ~700 agent-minutes; rule already written |
| Per-lane fixed costs and push-pr update forks (C12, C13, A2.10) | BOTH | 83 s median lane setup; 265 forks |
| Hygiene scan ×3, base freshness ×4, unfinished-items ×3, confirm chain (A2.2, A2.4, A2.6, A2.9) | SIMPLICITY (5-F, 5-H BOTH) | small per-call time; 5-H may spawn an opus planner |
| Ask-file hand-off undefined and unwritable (A1.2, A4.12) | SIMPLICITY | no speed cost measured |
| Spec trail, `met` derivation, validators (A4.x, C20, C21) | NEITHER | quality/correctness, not time or size |
| Fail-open guards, run-record expiry (C6, C7) | SIMPLICITY | security reasoning, no time effect |
| SessionStart drift check (C25) | BOTH | 130 s in data; repo-specific job in a global hook |
| Async for report-only hooks (C9), resolve-config per edit (C14), python3 starts (C15) | SPEED | small, safe; unmeasured in-run |

---

## Open questions / unverified

Per the `explore` rule, these stay in the map, flagged, never dropped.

- **Cause of the 32 s Stop hook in daedalus-games.** No root vitest in its worktrees; the pytest branch is the likely path (`.pytest_cache`, `services/api` present). Needs one direct timing inside a daedalus run worktree — not possible from a look-only run (C22). (`reverify.md` R3)
- **Stage-table overshoot (~76-79 min)**: real; cause unknown (R28).
- **Idle-after-Monitor bucket (267 min)**: may be real test time mis-filed as orchestrator idle, which would understate build (R29).
- **In-repo per-call guard cost**: R2's probe is an idle-path lower bound; no member could time guards in a worktree (all blocked by look-only).
- **parent-tree-guard and resolve-config per-call cost**: silent hooks, never measured.
- **Shell-redirect route to `asks/`**: not executed (A1.3).
- **Testers 487 vs coders 400**: more tester re-dispatch is a guess (R30).
- **init-workspace frequency per lane** (B10): skipped or unlogged, unknown.
- **R4 session-log counts, gate round counts, type usage on the other machine**: not re-derived.
- **Whether `dae-run-gaps` was archived with `--force-incomplete`** or before the guard existed.
- **R1 §E 5-R** (plan opened/summarized three ways) and R1's four "likely" permission prompts: not traced live.
- **Hook-index stability for non-Stop events** (AskUserQuestion shows "hook 8-11" against one wired hook, `DA/agg.out:232-235`).
