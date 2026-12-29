# dae-simplify-12-20-26.plan-review

## Round 1 — 12-21-26

```
verdict: rejected
next: plan-wrong
blocking: 11
non-blocking: 27
```

Source: five-member committee (rigor high), consolidated in `.artifacts/committees/review-plan/accepted.md` (trace `reverify.md`). IDs below are accepted.md IDs; P:n = plan line, S:n = spec line. Not re-reviewed by this gate; findings carried with their evidence.

Structural scripts (run by this gate):
- `validate-plan.sh <plan>` → exit 0: `OK: plan is structurally valid (27 subphases)`; two INFO lines (lane disjointness and ask/spec faithfulness not machine-checked).
- `plan-lifecycle.sh check <plan file>` → exit 1, `usage: check [<path>] — <path> must be a directory under the plans dir` (a usage error, not a layout FAIL). The committee ran `check project-plans` and bare `check` → exit 0, `OK: plans dir layout is conformant`.

guard-hook-edits: 1.1, 1.2, 2.1, 2.2, 3.1, 3.2, 3.3, 3.4, 4.1, 4.2, 4.3, 4.4, 5.1, 5.2, 5.3, 6.1, 8.1, 8.2, 8.3, 8.4 (the 20 subphases in the plan's WARNING block, P:3-24). See also N18 (8.3 edits `lane-bind-on-launch.sh`, missing from the WARNING).

### Findings

- [blocking] B1: S32 dropped on the planner's own call with no decision point. P:78 `Not planned: S32 — ... a chat-style ask, not a hook or skill change in this plan's reach`; S:17 asks for it; D1–D20 (P:436-457) have no row. The plan edits skill/rule text elsewhere (7.x, 8.4), so "not in reach" is a judgement. 5/5 members.
- [blocking] B2: S19's ready flip has no script, test or `Not planned:` line. S:57 lists it among prompts a trusted script replaces; the trusted list (P:314) has no script running `gh pr ready`; P:317 only says the prompt "is removed". Ask S:25 also names "create" and "review", neither planned nor declined. 5/5.
- [blocking] B3: 8.1's "fewer PreToolUse hooks per Bash call" cannot pass as wired. `settings.json` today: 7 unconditional Bash hooks plus 2 `if`-filtered cleanup entries; after 8.1 (P:379) remove 2, add `dae-guard.sh` and `allow-trusted.sh` (no `if`) = 7. Write/Edit 3→3, Agent 1→1. P:384, P:420 require "fewer"/"lower". Needs an `if` filter or a different claim. 5/5, re-verified.
- [blocking] B4: 8.3's repo-wide grep acceptance fails on files no subphase owns: `README.md:37,136,150,153` and `agent-agnostic/agents/builder.md:25` name deleted scripts; 8.4 lists only `AGENTS.md`, `agent-agnostic/AGENTS.md`, `hooks/README.md`. 4/5, re-verified.
- [blocking] B5: 1.1 deletes `dae_run_path/read/write/touch/clear` (P:124) while callers stay live until 8.3 (`scope-writes.sh`, `look-only-shell-guard.sh`, `parent-tree-guard.sh:459,465`, `dae-run-record.sh`); old tests use them (`tests/scope-writes-run-record.test.sh:80,125,134`, `tests/parent-tree-guard-run-record.test.sh:190`). The old suite cannot run from 1.1 to 8.3, yet 3.1/3.3 use it as equivalence oracle (P:190, P:212). Move the deletion to 8.3. 2/5, re-verified.
- [blocking] B6: Nothing seeds the after-call check's baseline once the recorder is gone. `dae-run-record.sh:116-118` seeds `<record>.baseline`; `parent-tree-guard.sh:465-475` judges against it. 3.3 "keeps its baseline file" (P:211); 1.1 `set`/`setup` (P:122) never mention it; 8.3 deletes the recorder. Pre-existing dirty files get reported, or the check fails open. 1/5, re-verified.
- [blocking] B7: Protections that apply in every session today become run-scoped. `scope-writes.sh:134-143` denies writes to `confirmations/` paths and the run store before any run lookup; P:180 says "no opinion … as today" — untrue for these. S20's `{install}` block is a rules-table row (P:182, P:318), so `~/.claude/hooks/` is unprotected outside a run (`Bash(cp:*)` allowed). The pin file sits in the directory it protects (P:315). The 1.2 run-type record moves outside `{rundir}/confirmations/`. Rows need an "always" mode. 4/5, re-verified.
- [blocking] B8: 5.3 moves two `allow-workflow-cleanup.sh` cases into a hook its own text says cannot allow them. P:316 says `allow-trusted.sh` acts only on `~/.claude/hooks/<listed name>` and "prints nothing"; P:97 says a hook allow cannot beat an ask rule; P:383 keeps those ask rules; P:319 still requires "the two old cases still allow". Self-contradiction regardless of platform behaviour (see Q2). 4/5, re-verified.
- [blocking] B9: 8.2 is `Behaviour: same` but the Antigravity swap changes behaviour and cannot work as described. `agent-specific/antigravity/hooks.json` wires no look-only guard or recorder, so `dae-guard.sh` adds new rules there; `agy-hook-adapter.sh:340` sets `session_id` to the caller's own `conv_id`, root id only in `root_conversation_id` (:350-351), so a worker's lookup misses root state (P:392 only says "confirm"); `run-state.sh set` needs a record from the Claude-only `confirm-record.sh` (P:122, P:148), agy has none, and 7.1 makes the shared skill call `set`. Risk named at P:431, no fix. 5/5, re-verified.
- [blocking] B10: Plan cites Antigravity skill/rules copies that do not exist (P:287, 332, 341, 352, 361, 370, 413). `agent-specific/antigravity/skills/` holds only agy-parallel-waves, godot-safe-signals, go-table-tests, python-data-structs, ts-async-errors; `rules/` holds antigravity-runtime, clean-code, strict-types. Stated agy effects for 4.6, 6.1, 6.2, 7.1–7.3, 8.4 are wrong; whether shared text reaches agy via `sync-install.sh --agy` is unstated. 2/5, re-verified.
- [blocking] B11: 2.1 describes block-access as a written-path detector, but the parser it moves is deny-by-default: `look-only-shell-guard.sh:631-633` returns for `RO_WORDS` else `raise Deny("... not on the read-only list")`; tests keep `pnpm install` and `chmod +x f` denied (`tests/look-only-shell-guard.test.sh:77,97,187,204`). P:156 lists only named write forms, so built as described unknown programs pass, failing 2.1's own replay acceptance (P:159). Plan must say unknown commands count as writes. 1/5, re-verified.
- [non-blocking] N1: 3.1 marked `same` but adds rules (`run-state.sh` row P:179; `{install}/**` for every role P:182; `{install}` undefined and collides with `{memory}`); 3.1 absent from behaviour table (P:463-484). 5/5.
- [non-blocking] N2: 4.1 marked `same` but skips tests on an unchanged key (P:236: HEAD + hash of dirty/untracked files; ignored files, deps, environment outside it). S13 asks for the memo, so only the label is wrong; memo file writable inside `{rundir}`. 4/5.
- [non-blocking] N3: Table rows settle 2.2, 4.5, 6.1 at D1, which asks only split-or-not (P:438). 3.4→D14 covers only the ask file of four changes; 5.2→D10 covers only names. 3/5.
- [non-blocking] N4: Run state now depends on model-called `run-state.sh` steps; recorder hook gone. A missed `set`/`setup`/`phase` leaves no state and P:180 gives no opinion; look-only runs have no worktree fallback; no Stop-time check. 3/5.
- [non-blocking] N5: Recorder tests (`tests/dae-run-record*.test.sh`) deleted (P:398) without a port (P:190 omits them); S3 names the recorder as replaced. 2/5, re-verified.
- [non-blocking] N6: Trusted scripts run commit and push inside one call; plan does not say which per-command guards still see them. 4.4 restates only main/dev/base refusal. `art-approval-guard.sh:9-11` already scans script runs and `strip-agent-trailers.sh` acts at git level, so the loss is smaller than first claimed. 2/5, downgraded.
- [non-blocking] N7: 4.3 conflicts with `pgrep-loop-guard.sh` Monitor wiring (`settings.json:192-196`; script reads `command` only :18) and its own message (`kill -0 <pid>` :134-135); 7.2 tells the orchestrator to Monitor a file. A `tool_name` branch is needed but undescribed (P:255). 3/5, re-verified.
- [non-blocking] N8: Deleted-guard behaviours not named as rows: published look-only allowances, rigor snapshot worktree, merge-base trust exemption and `trust_deadline`, `names_store` in every session (`look-only-shell-guard.sh:17-22`); `ship`/`rigor` state keys not listed in 1.1. 3/5.
- [non-blocking] N9: Undeclared edges: 5.1 reads run state but is `after: 4.4` only; 5.3 uses `run-state.sh` and the 3.1 `{install}` row with no edge to lane 1. `cleanup-run.sh` needs "run state ended" (P:295) but state is keyed by `session_id` and cleanup usually runs in a later session; D19 (P:457) also says cleanup-run ends the state. 4/5.
- [non-blocking] N10: Delete order is right; the gate is prose only. "Delete only after their cases pass" (P:401) has no recorded green run; old case count not recorded. 4/5.
- [non-blocking] N11: `onFailure: "block"` on one global guard has no recovery path (today only look-only blocks, `settings.json:182`). A crash, missing `python3` or bad table row refuses every Write/Bash/Agent call in every project, including the fix. D15 discloses the trade-off but not the global reach or missing break-glass; fail-direction change unlabelled in 3.1/8.2. 4/5.
- [non-blocking] N12: `Bash(~/.claude/hooks/run-state.sh:*)` (P:382) is allowed for sub-agents too; `phase`, `end`, `setup` need no record, so a call slipping past `dae-guard.sh` can lift phase locks. The table has no access type for "run this script" (P:180). 5/5.
- [non-blocking] N13: S26's cause is traceable: `dae-run-record.sh:128-134` `end` clears the record only when `MODE=building` with a worktree; a look-only run keeps `MODE=look-only` until idle expiry. 3.4 should start from this. 3/5, re-verified.
- [non-blocking] N14: Phase rows (P:198-202) cover only plan, build, document; setup, review, ship and the docs/plan/live/proof pipelines uncovered; orchestrator `*-review.md` writes untested. 2/5, re-verified.
- [non-blocking] N15: `plan=none` has no writer (P:221 keys a row on it; P:122 does not list the key); a run setting it could bypass the approved-plan launch check (`builder-launch-guard.sh:86-87`). 2/5, re-verified.
- [non-blocking] N16: 1.2's tag will not parse with the existing recorder: `confirm-record.sh:11-14` needs `repo= branch= pr= run-dir=`; :43 needs a run dir with `progress-log.md`; loop :34-44 handles one question at a time; :61 keeps one file per action. "Add one action" (P:141) understates the change. 1/5, re-verified.
- [non-blocking] N17: Guard-audit marker plus 120 s grace can drop a hung guard for good: a file skipped for grace is older than the marker written at that sweep, so later sweeps never read it; P:246 acceptance does not cover it. 1/5, re-verified.
- [non-blocking] N18: 8.3 edits `lane-bind-on-launch.sh` (P:398) but the guard-hook warning omits it (P:23). 1/5, re-verified.
- [non-blocking] N19: 5.1 makes the teardown script delete the remote branch; `cleanup-merged/SKILL.md:3,31` says the skill never does (hands back `remote-delete-pending`); 5.1's behaviour sentence omits the change. 1/5, re-verified.
- [non-blocking] N20: Adapter name check must tell `--after` apart: `agy-hook-adapter.sh:302-307,365` `target_hook` is the first argument's basename; after the swap both `dae-guard.sh` entries match, so the parent-tree special case would hit the before-call guard. 1/5, re-verified.
- [non-blocking] N21: Pin and `{install}` cover only `~/.claude/hooks`; `sync-install.sh --agy` installs to `~/.gemini/config`. 1/5, re-verified.
- [non-blocking] N22: `ntfy-notifier.sh` is a Stop hook (`settings.json:324-331`) but P:380 lists it among PostToolUse async entries. 1/5, re-verified.
- [non-blocking] N23: Some specs have tests that cannot fail: S17 lane start time measured only after landing; S2 (no inline lists) has no test, rows like `dae_merge_conflict_path` and lane binding stay as code; S12, S18, S29 rest on greps or recorded measurements. 4/5.
- [non-blocking] N24: Narrowings made without a decision point (planner readings the user never ruled on): (a) S9 "never has write access" read as "no write outside `{scratch}`" (S:47 vs P:222-224), 2/5, re-verified; (b) 12-18 ask's "verbose/bloated text" and "nested logic" have no spec and no `Not planned:` (S:11; P:65), 2/5, re-verified; (c) S19 and D10 hold wizard confirmations fixed "either way" though ask (b) proposed hooks over some ask questions (S:25, S:57, P:447), 1/5, re-verified; (d) S10 document-phase carve-out for the documenter missing from Planner picks (P:201), 1/5, re-verified; (e) D6 option (b) is "same as (a) in practice" (P:443), 1/5, re-verified; (f) D4(a) adds a kickback path 7.1 does not describe (P:441, P:349), 1/5, re-verified; (g) folding `allow-workflow-cleanup.sh` goes beyond S3's list, in Planner picks with no D row (P:508), 1/5; (h) S6 says state under run `.artifacts`, D2(a) uses the main checkout's (S:44, P:439) — wording only, 2/5, re-verified.
- [non-blocking] N25: `lane-artifact-shell-guard.sh:27-32` has no `sed`/`awk` in its read-only list and false-blocks read-only commands naming the confirmation record (hit by all five members; refusal text "BLOCKED - the command names the confirmation record (confirmations / confirm-record)"). 2.2 widens the read-only set for look-only runs only. 5/5.
- [non-blocking] N26: `resolve-type.sh --end` loses its only caller; plan does not say the flag stays. It is an optional input and must not be deleted in 8.3. 3/5.
- [non-blocking] N27: No acceptance measures per-call guard cost; Python already runs on every Bash call today (`lane-artifact-shell-guard.sh:6-8`), Write and Agent calls gain a state and table read. 1/5, re-verified, corrected.

Carried as facts (accepted.md "Confirmed as sound"): all 27 subphases carry a Behaviour line and all 20 `new` ones are in the table (P:463-484); lane file scopes are disjoint across lanes; spot-checked line anchors match source; delete order is correct; no time estimates, renamed types or flags; every block has an `Antigravity:` line (content wrong per B9, B10, N20, N21); `async` and `onFailure: "block"` exist in Claude Code 2.1.353. D1 size evidence (facts only, user's choice): 27 subphases / 8 phases / 6 lanes (sizes 6, 2, 7, 3, 4, 5); 20 hook-editing subphases; 8 new hook files; 7 scripts (2,466 lines) and 10 test files deleted; ~104 file-scope paths; longest `after:` chain 12 of 27; 8.3 alone names ~30 files vs `builder.md:25` mis-scope threshold of ~20–25.

### Open questions

- Q1. Does a Claude Code sub-agent's hook payload carry the parent's `session_id`? Evidence indirect only (`look-only-shell-guard.sh:11-14`); answered by the plan's live post-landing check (P:533); the fallback folder walk does not cover look-only or chat runs.
- Q2. Does a PreToolUse `allow` lose to an `ask` rule? Does Claude Code match `Bash(~/.claude/hooks/<name>:*)` per subcommand of a compound command (if so, `x.sh && other` runs the allowed part with no pin check)? No local changelog entry settles either.
- Q3. Do matching hooks run in parallel, and does a deny from any one always beat `allow-trusted.sh`?
- Q4. Are commands inside a trusted script free of permission rules, as P:97 says?
- Q5. With `onFailure` set, does a guard crash pass through the `guard-run.sh` wrapper correctly? Precedent in the look-only entry; passthrough not traced.
- Q6. Can `cleanup-run.sh` lose ignored or untracked files outside `.artifacts/`? Acceptance has no dirty-worktree case.
- Q7. Does every topology-derived deny survive when no state file exists (see N4)?
- Q8. When is an async guard-audit `systemMessage` delivered, and does the timeout alarm reach the model in time?
- Q9. Ask for the user at the gate: D1 (one PR vs split) — the size facts above favour a decision; and B1/B2/N24(a–c) are scope narrowings that need the user's ruling, not the planner's.

## Round 2 — 12-21-26

```
verdict: rejected
next: plan-wrong
blocking: 7
non-blocking: 21
```

Source: five-member committee (rigor high), consolidated in `.artifacts/committees/review-plan/accepted.md` (trace `reverify.md`). IDs are accepted.md round 2 IDs (they restart from round 1's); P:n = plan line, S:n = spec line. This gate did not redo the review; findings are carried with the committee's evidence. Plan is now 13 subphases (round 1 saw 27).

Structural scripts (run by this gate):
- `validate-plan.sh <plan>` → `OK: plan is structurally valid (13 subphases)`; two INFO lines (lane disjointness and ask/spec faithfulness are not machine-checked). No FAIL.
- `plan-lifecycle.sh check project-plans` → `OK: plans dir layout is conformant`.

guard-hook-edits: 1.2, 2.1, 2.2, 2.3, 2.5, 3.1, 4.1, 5.1 (the plan's WARNING block, P:3-12).

Committee-run refusals (recorded, not worked around by this gate): `lane-artifact-shell-guard` refused read-only `wc`, `grep`, `git grep`, `ls`, `sed -n` calls whose text named the confirmation recorder: "BLOCKED - the command names the confirmation record (confirmations / confirm-record) ... Only read-only commands may mention it: cat head tail less wc ls stat ...". Those commands are on its own list, so these are false blocks (round 1 N25, still live).

### Findings

- [blocking] B1: What an `UNKNOWN` shell command does under an allow list is undefined; both readings break something. P:245 makes every unlisted word `UNKNOWN`; P:247-250 define only the no-list case. Builder, coder, contract-tester (P:361-364), orchestrator and documenter rows are allow lists. If refused: `pnpm test`, `git commit`, `workflow-setup.sh`, `progress-log.sh`, `report-verdict.sh`, `mark-syllabus.sh` and `push-pr` helpers all stop, so no build runs. If allowed: Bash is an open write route and only the Stop backstop remains. `UNKNOWN` also counts as a read (P:251), so the coder read block has the same hole. The 2.1 read-only list (P:242) drops words the old list allowed (`echo`, `printf`, `sort`, `uniq`, `cut`, `tr`, `date`, `pwd`, `test`, `git merge-base`/`cat-file`) and the four `DAE_SCRIPTS`, including `resolve-scratch.sh`. Needs a user decision; may pull part of plan B's trusted scripts into A. 5/5 (c1 C6, c2 C2, c3 C6, c4 C2, c5 C1).
- [blocking] B2: Nothing gives the guard real paths for `worktree`, `run_dir`, `{report}`, `{scratch}`, `{lane}`, `{parent}`. The new recorder fires only on `AskUserQuestion|Agent` (P:268) and writes `state.json` at the two-screen ask. The old Bash recorder took `WORKTREE` from `workflow-setup.sh` output and `SCRATCHDIR` from `resolve-scratch.sh --slug` output (`dae-run-record.sh:57-77,121-127`); 5.1 deletes it (P:449) with no replacement named. S9 and S24 (look run writes only its report folder) cannot be tested without a source for `{report}`. The mapping from state `type` to the table's `run` column (`build`/`look`) and to `ship: publish` is not written. 4/5 (c1 C8, c2 C4, c3 C5, c5 C2; c4 C5).
- [blocking] B3: Step 2's "no state, exit 0" (P:341) contradicts the "always on" rows (P:352); round 1 B7 is not delivered. `{settings}` (`~/.claude/**`) is outside both a run worktree and a run dir, so with no state it is never checked, which is the route P:352 names for setting `DAE_GUARD_OFF`. "Run dir" has two meanings (`{rundir}` = worktree `.artifacts`; `run_dir(session)` = main checkout `.artifacts/runs/<session>/`, P:292), so whether a no-state write to `state.json` is caught (S6) is ambiguous. Old `scope-writes.sh:134-143` denied these before any run lookup. The 3.1 acceptance has no no-state case for these rows. 4/5 (c4 C1, c5 C4; c1 C20), re-verified.
- [blocking] B4: The lane graph deadlocks under the dispatcher's own rule, so "Four at once, then one" cannot run. P:19-23: 2.2 (lane 2) is after 2.3 (lane 3), and 2.3 (lane 3) is after 1.2 (lane 2). `build-dispatch.md:7` defines a lane as a chain whose only `(after:)` edges are internal; the frontier rule dispatches a lane only when every outside dependency belongs to a merged lane. Lane 2 waits for lane 3 and lane 3 for lane 2; lane 1 (3.1 after 2.3, 2.5; 3.2 after 2.2) waits for both; only lane 4 can start. `validate-plan.sh` checks the subphase graph only. 5/5 (c2 C1; c1 C22, c3 C2, c4 C10, c5 C18), re-verified.
- [blocking] B5: The auditor cannot write its own report; block wins over its allow. P:352 blocks `{runstate}/**` for every agent; P:354 lets the auditor write only `{runstate}/auditor/*.md`, inside it; P:250 "With both lists, block wins". S35 ("nobody but the auditor can write the report") cannot pass its true fixture. Plan must say whether the block is narrowed or the rows are ordered. 1/5 (c5 C3), re-verified.
- [blocking] B6: S43 promises "every read route", but git object reads are not judged. P:242 turns read-only `git` subcommands into reads of their path arguments; `git show <lane-branch>:tests/x.test.ts`, `git cat-file` and `git grep` with no path carry no path inside `{lane}`. Acceptance (P:258) tests only `cat`, `grep -r`, `head` and Read. Directory reads (`ls tests/`, `find`) containing a blocked path are unstated. The user answered "Yes, enforce". 2/5 (c1 C7; c5 C24), re-verified.
- [blocking] B7: Three tests that run deleted files are in no subphase's scope. `tests/lane-bind.test.sh` (tests `lane-bind.sh`, deleted at P:440), `tests/confirm-check.test.sh:9` and `tests/push-pr-confirmation.test.sh:12` (both run the deleted confirmation recorder). None is in 1.1's eleven files (P:211) or 5.1's lists (P:442-443). They fail after 5.1; the two confirmation tests hold the push-pr confirmation protection, which needs a port to `dae-record.py`, not a silent delete. Same class as round 1 B4. 5/5 (c2 C5, c5 C5; c1 C25, c3 C15, c4 C4), re-verified.
- [non-blocking] N1: The Stop entry fails open on a crash; S36 says every guarded action is refused. Docs: `onFailure: "block"` "has no effect on Stop, SubagentStop ...". The plan's own Stack note says so (P:185), but 3.1/5.1 wire `--stop` as if it held. S35, S40 and the git backstop all fail open on a crash. No `stop_hook_active` handling stated; old Stop guards honour it. 5/5 (c1 C12, c2 N3, c3 C13, c4 C8, c5 C6).
- [non-blocking] N2: "No `agent_type` means the main session" is wrong for `claude --agent` sessions. Docs: `agent_type` is "Present when the session uses `--agent` or the hook fires inside a subagent". Old recorders test `"agent_id" in d`. P:268, P:340 switch the discriminator without a reason; use `agent_id`. 5/5 (c1 C14, c2 O2, c3 C11, c4 C8, c5 C8).
- [non-blocking] N3: The new `.py` guard must be committed executable with a `python3` shebang. `guard-run.sh` runs a non-executable guard as `bash <file>`, which fails on Python; with `onFailure: "block"` every guarded call (Read included) is refused. No acceptance line checks the bit or shebang; no `timeout` stated for the new entry (others use 30 s). 5/5 (c1 C13, c2 N9, c3 C17, c4 C8, c5 C7).
- [non-blocking] N4: About 140-150 ms is added to every Read, Grep and Glob. `guard-run.sh` alone about 66-77 ms; a Python start with the guard's imports about 70-76 ms; today no hook runs on those tools. The user called hook start-up time the "biggest killer". The plan defers measuring to plan B; a shell short-circuit before Python, or keeping reads out of `guard-run.sh`, is possible inside A. 5/5 (c1 C17, c2 N10, c3 C18, c4 C9, c5 C10).
- [non-blocking] N5: The Antigravity effect is understated. `hooks.json` wires seven entries to deleted files. `agy-hook-adapter.sh:398-408` maps the 127 exit to `{"decision": "ask"}`, so every wired call raises a permission prompt, not the "warning" of P:566. "Runs quietly" (P:49, P:565) is not true: `agy-agent-register.sh:60-71` calls the deleted `lane-bind.sh` and exits 1 on every builder lane; `agy-permissions.sh:55` and `agy-hook-adapter.sh:307,365` name deleted files; none is in scope. It takes effect only when `sync-install.sh --agy` runs. The statement should say "ask prompt" and "lane registration fails". 5/5 (c1 C24, c2 N2, c3 C21, c4 C12, c5 C22), re-verified.
- [non-blocking] N6: The Stop backstop cannot tell planner and documenter writes from orchestrator writes. P:347 checks `git status --porcelain` against what the main-session agents may not write, with no ledger or baseline; uncommitted plan and docs edits may refuse every turn end, or be exempted wholesale. For a look run at `rigor: low` (no worktree) the tree it reads is unstated. `resolve-scratch.sh:26` still seeds a baseline nothing reads. 5/5 (c1 C10, c2 N4, c3 C13, c4 C3, c5 C11).
- [non-blocking] N7: The builder-launch prompt check and the loud "not bound" alert are not in 3.1. `builder-launch-guard.sh:57-62` refuses a launch without `lane-id:`/`run-dir:` lines; `lane-bind-on-launch.sh:80-84` exits 2 when a builder is unbound. The new recorder "never blocks" (P:268), so a malformed launch gives a builder that cannot write its exit report, with no early message. 4/5 (c1 C9, c3 C8, c4 C5, c5 C12(d)).
- [non-blocking] N8: Published look-only allowances (PR #27) have no table row. The old guard lets `ship: publish` look runs write the worktree `.artifacts` and plans dir, run `gh`, install scripts, `find -exec`, and a rigor snapshot worktree. The look row (P:366) allows only `{report}` and `{scratch}`; no row uses `ship`. 5/5 (c1 C11, c2 N6, c3 C7, c4 C5, c5 C12(e)).
- [non-blocking] N9: Builder rows lose the plans/docs deny inside a lane. P:362 allows everything inside `{lane}`; the old rule denied the plans and docs roots there (merge-back collisions), except conflicted docs files in a base merge. 4/5 (c2 N5, c3 C3(a), c5 C12(a)), re-verified.
- [non-blocking] N10: The `{settings}` block refuses auto-memory writes. `~/.claude/**` includes `~/.claude/projects/*/memory/`; block wins (P:250); `{memory}` and `{tmp}` are tokens with no row. Old `scope-writes.sh:189-195` allows memory in every run. Fix together with B5. 3/5 (c2 C3, c3 C4, c5 C12(b)), re-verified.
- [non-blocking] N11: S41 narrows "after every planner round" without a user answer. The user's words: "each round failed (and passed to maybe)"; set 4 option chosen: "wizard questions after every planner round". S:119 and P:470 add "after a passed round whenever questions remain". 3/5 (c1 C2, c3 C1, c4 C7).
- [non-blocking] N12: S37 joins "Planner always may" with "freeze at merge" without asking. S37 refuses planner edits to frozen detail blocks (P:345). A reasonable join of two answers, not put to the user as a pair. 3/5 (c2 N7, c4 C7, c5 C14).
- [non-blocking] N13: Spec S1 says `.../<session>/state`; the plan says `state.json`. 3/5 (c1 C4, c2 N12, c5 C16).
- [non-blocking] N14: Comment-only and Antigravity files naming deleted guards sit outside 5.2's scope. `allow-workflow-cleanup.sh:49`, `branch-squash-guard.sh:65,99`, `resolve-scratch.sh:26` (comments); `build.md:13` and `review-plan/SKILL.md` describe the old `[plan-gate]` placement. 5.1's grep covers only `agent-specific/claude/`, 5.2's only its listed files. 5/5 (c1 C21, c2 N1, c3 C15, c4 C6, c5 C21), rv (c3 C9 downgraded).
- [non-blocking] N15: Review records the order checks read can be hand-written. The orchestrator may Write `*-review.md` (P:356); `review_at_head` reads them (P:298, P:375); a builder writes its own exit report `## Tests` lines that `lane_tested` reads. S10 and S42 now rest on them. Block direct writes, or state the limit in Risks. 2/5 (c2 N8, c5 C13), re-verified.
- [non-blocking] N16: No rule for agent types the table does not list (committee, general-purpose, Explore). The old fallback was the orchestrator rule; the new rows list seven agent types only. 1/5 (c5 C12(c)), re-verified.
- [non-blocking] N17: 2.3 reads a record format 2.2 defines later. `plan_approved` reads `approvals/<plan-id>.json` (P:294), written by 2.2 (P:271), which runs after 2.3. Pin the format in 1.2's output or in 2.3. 2/5 (c3 C19, c5 C18), re-verified.
- [non-blocking] N18: 4.1 may change `review-pr/scripts/check-unfinished.sh`, outside its file scope. 1/5 (c1 C26), re-verified.
- [non-blocking] N19: The "does code use rigor" question (12-20-26) has no home. P:117 flags it to the orchestrator; no spec row, no saved item. The caller should answer it. 2/5 (c1 C3, c4 C7), re-verified.
- [non-blocking] N20: The "fewer lines" promise is unknowable until built; read-tool hook count goes up. Entries 34 → 26 is counted and real (5/5); new files add behaviour the old ones lacked; 6.1 measures it. The new PreToolUse matcher is far wider than any old one. 4/5 (c1 C18, c3 C20, c4 C11, c5 C20).
- [non-blocking] N21: Minor wording. 2.2 and 5.2 carry mixed `Behaviour:` labels rather than exactly `same` or `new`; the coverage table has no row for the 12-19-26 "Would this simplify our current structure?"; `resolve-type.sh --end` becomes an input that "lifts nothing by itself" and its purpose should be stated. c3 C20, c5 C20, c2 N13, c2 N11.

Carried as sound (accepted.md): whole-ask coverage (every Ask of record item has a home; plans B, C, D and the Antigravity conversion are saved with scope); the 12-21-26 answers applied as said except "Four at once, then one" (B4) and the S37/S41 readings (N11, N12); round 1 B1, B3 fixed, B2/B8 moved to plan B, B5/B9/B10 dissolved, B11 fixed for look runs only (see B1), B4 partly (N14, B7), B6 partly (N6), B7 not delivered (B3); the `DAE_GUARD_OFF` switch form is sound for PreToolUse; old protection tests are ported before deletion in design apart from B7; within-lane scopes are disjoint; no time estimates; no optional input removed as dead code. Rejected at re-verification: c4 C7 (S32 narrows the ask), c3 C14 (B7 fixed), c4 C5 (builder exclusion and memory kept), c3 C9 (approve question outside 5.2 scope), c1 C7 sub-point.

### Open questions

- Q1. Does a sub-agent's hook payload carry the parent's `session_id`? Indirect evidence says yes (sub-agent transcripts under the parent's session folder share its `sessionId`); 1.2 probes it, and a different id routes to "Stop and ask me". (c1-c5)
- Q2. Precedence across parallel PreToolUse hooks: one member (c3 C16) quotes deny > defer > ask > allow; four could not reach that section. 1.2 probes it.
- Q3. The AskUserQuestion `tool_response` shape for two questions in one call (the two-screen ask). (c1 C28, c3 O5, c5 C9)
- Q4. Can `DAE_GUARD_OFF` be set through a settings `env` block mid-session, or by launching a nested `claude -p` with it set? S36 says "for its own session"; the nested route is not addressed. (c1 C29, c2 O4, c3 O2, c4 C8)
- Q5. Install order in `sync-install.sh`: if deleted guard files go before the settings merge, a running session hits old entries pointing at missing files; the old look-only entry has `onFailure: "block"`, so Bash would be refused in that window. (c1 C23, c3 O6, c4 C10, c5 C19)
- Q6. After `[run-end]` removes `state.json`, does S40 block the next Stop in a worktree that stands until `cleanup-merged`? How "inside a run worktree" is judged on Stop is not stated. (c5 C23)
- Q7. PR review parts 1 and 2 recorded before the documenter's record commit are stale at the final HEAD, so all three must be re-run; does the split buy anything? (c4 C13.3)
- Q8. Does the user start main sessions with `claude --agent`? Decides how much N2 matters. (c3 O4)
- Q9. For the user: decisions on N1, N2, N3 are still theirs to answer; 4.1 and 5.1 scopes depend on them. B1 also needs the user's choice between refusing and allowing unlisted shell words.

## Round 3 — 12-21-26

```
verdict: rejected
next: plan-wrong
blocking: 9
non-blocking: 20
```

Source: five-member committee (rigor high), consolidated in `.artifacts/committees/review-plan/accepted.md` (trace `reverify.md`). IDs below restart for round 3 and match accepted.md. P:n = plan line, S:n = spec line.

### Structural check (run by this gate)

```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (13 subphases)
```

`plan-lifecycle.sh check project-plans` → `OK: plans dir layout is conformant`. No FAIL from either script.

guard-hook-edits: 1.2, 2.1, 2.2, 2.3, 2.5, 3.1, 4.1, 5.1, 5.2 (the plan's WARNING block, P:3-13). N9 notes the block omits 5.2's edit of `agent-agnostic/hooks/README.md`.

Refusals hit during the committee review (recorded, not worked around): `lane-artifact-shell-guard` refused read-only `grep`, `git grep`, `wc` and a `for` loop whose text named the confirmation recorder; `pr-ready-hygiene-guard` refused a read-only `grep` whose pattern held the words of the PR ready-flip command ("unresolvable invocation"). Both are false blocks; files were read with the Read tool. This gate hit the same `lane-artifact-shell-guard` refusal once, on a heredoc append whose text named the confirmation record; nothing ran, and the body was written with the Edit tool as instructed.

### Findings

- [blocking] B1: The after-check is skipped for failing, last and background commands. Only PostToolUse is wired for `--post` (P:553). c1's live probe on 2.1.353: a non-zero exit fires PostToolUseFailure only; a `run_in_background: true` call fires PostToolUse at launch with empty stdout; c4 showed a `( ... ) &` child writing after the call returned. The orphan-baseline fallback (P:435) never runs for an agent's last command, and the merge row (P:472) reads violation files only, so a lane can merge with an uncompared baseline. Fix direction: wire PostToolUseFailure for Bash, sweep orphan baselines at lane merge, agent end and `--stop`, treat background commands explicitly, and add the cases to 1.2's probe and 3.1's acceptance. (accepted.md B1, 5/5)
- [blocking] B2: The after-check pins other agents' concurrent writes on the running agent. The baseline covers the cwd worktree, the shared parent worktree, the run dir's lane, run-end and progress-log paths and `{runstate}` (P:431-434); the orchestrator's progress-log appends, other lanes' merges (HEAD moves), the recorder's lane and approval files and the guard's own baseline and violation files all become violations of whichever agent is running a command. The old `parent-tree-guard.sh` kept a (hash, path) ledger; the plan drops it unstated, and Risks (P:652-653) names only agents sharing one worktree. Fix direction: exclude the guard's and recorder's own files and the progress log, scope the snapshot to the agent's own worktree, or credit other agents' Write calls in the window. (accepted.md B2, 5/5, re-verified)
- [blocking] B3: Round 2 B5 is not fixed. Step 1 (P:396-397) refuses writes to `{runstate}/**` by path before any state lookup; the auditor's only target is `{runstate}/auditor/*.md` (P:455), and the agent-row override lives in step 4 (P:406). The plan's own acceptance "the auditor's write to its report passes" (P:484) cannot pass, so S35 cannot be met. Fix: carve `{runstate}/auditor/*.md` out of step 1 for agent type auditor, or move the block into the table. (accepted.md B3, 5/5)
- [blocking] B4: Even with B3 fixed, `branch-squash-guard.sh` (still wired) denies the auditor's Write. `{runstate}` is `<main checkout>/.artifacts/runs/<session>/` (P:223); `branch-squash-guard.sh:208-226` denies Write/Edit/MultiEdit/NotebookEdit in a repo whose HEAD is the base branch, except an untracked file under `<checkout>/.artifacts/reports/` (`reports_write_allowed`, :192-203). The main checkout is on `main`. Fixture tests of `dae-guard.py` alone would pass and a real run would fail; 5.2 touches only that guard's comments. (accepted.md B4, 1/5 c4, re-verified)
- [blocking] B5: Approval, confirmation, lane and state records can be forged through any unreadable command, so S6 (S:92, "no agent and no session can write it by any route") is not delivered. `block_writes` never refuses `UNREAD` (P:294); the before-run text check exists only for reads (P:298). An inline `python3 -c` writing the approvals, state, lanes or confirmation-record paths runs, and `plan_approved`, `confirm-check.sh` and `state()` honour it before the after-check flags it. The old `lane-artifact-shell-guard.sh:2` refused these before running; neither Risks nor S44 says prevention became detection. Fix inside the user's choice: refuse an `UNREAD` command whose text names an always-on path. (accepted.md B5, 1/5 c1, re-verified)
- [blocking] B6: The ready flip (S42) can never pass in `push-pr`'s own step order. P:475 needs all three review parts passing at HEAD; `push-pr/SKILL.md` finalize step 2 commits the `pr-review.md` round (line 109), step 2b commits the archive into `completed/` (110-117), step 5 flips (129). Part 3 needs `head-sha == HEAD` with no tolerance (P:328); parts 1-2 tolerate only the docs root and plan-dir files, not `completed/`. At the flip HEAD is two commits past every recorded commit, so the flip is refused after every passing review. Needs an agreed comparison point and a test using the real step order. (accepted.md B6, 1/5 c1, re-verified)
- [blocking] B7: Builders in `diagnose` and `live` runs are refused by the `plan_approved` launch row. P:471 requires `plan_approved` for every builder launch and only a `[plan-gate plan=…]` answer starting `Approve` writes one (P:350). Diagnose's gate is a candidate pick (`diagnose.md:11`) yet its fix stage dispatches builders (`diagnose.md:13`); in `live`, each new ask appends a phase and dispatches a lane with no approve (`live.md:39-43`) and the new detail blocks change the fingerprint (P:323). S30 requires no change of function. (accepted.md B7, 1/5 c4, widened to live and re-verified)
- [blocking] B8: Spec S4/S5 "given no list it blocks every write/read" (S:90-91, the user's 12-19-26 words) has no behaviour and no test. 2.1's list rules (P:300) cover allow, block and both, never neither; no acceptance line (P:302-309) or `cases.tsv` row covers it. Needs one rule line and one case each. (accepted.md B8, 2/5, re-verified)
- [blocking] B9: The always-on `{install}` row is new global behaviour the user never chose, and its only spec went to plan B. Step 1 (P:397, P:400) refuses writes to `~/.claude/{settings*.json,hooks/,skills/,rules/,agents/,CLAUDE.md}` and every repo's `.claude/settings*.json` for every agent in every session; no old guard protects these (`scope-writes.sh:134-195`). S20, the spec that asked for install protection, is `dropped` and moved to plan B (S:106, P:75). It also refuses the user's own edits via skills like `update-config`; the only way back is `DAE_GUARD_OFF=1`. Needs a user decision or removal from plan A (a narrow row for the `DAE_GUARD_OFF` setting alone may suffice). (accepted.md B9, 3/5)
- [non-blocking] N1: What the snapshot cannot see is not stated: sibling lane worktrees, the main checkout when cwd is a lane, `/tmp`, `$HOME` outside `{install}`, ignored paths, other repos, tools outside the main matcher such as `Monitor`. S44 reads as "what actually changed"; state the limits in Risks. (accepted.md N1, 4/5)
- [non-blocking] N2: The after-check's cost is unmeasured. Each `UNREAD` Bash call runs `git status --untracked-files=all` plus `git hash-object` per dirty path, twice, in up to two worktrees, inside a 30 s timeout with `onFailure: block` (a timeout would refuse the command); 6.1 times only a Read (P:606). Python also starts on every Bash, Write, Agent, AskUserQuestion and Skill call. (accepted.md N2, 5/5)
- [non-blocking] N3: Round 2 B2's core is fixed, but six path tokens have no stated source: `{report}` is listed as from `paths.json` (P:450) which holds only `worktree`, `run_dir`, `scratch` (P:228); the coder/contract-tester map to `{lane}` is unstated; `{plans}`, `{docs}`, `{workflows}` and `{tests}` name no resolver. (accepted.md N3, 4/5, re-verified)
- [non-blocking] N4: Refusing every command that runs `claude` or whose text contains `DAE_GUARD_OFF`, for every agent (P:293, P:398), came from a review question, not the user (S36 says only that no agent can set the switch for its own session). It refuses `claude --version`, `claude mcp`, the post-landing re-run of 1.2's probe (P:708), `git grep DAE_GUARD_OFF` and commit messages naming it. Narrow it or put it to the user. (accepted.md N4, 5/5)
- [non-blocking] N5: The read-block rows are broader than S43 states and the side effects were not shown to the user: a coder's `grep -r foo .`, Grep of the lane root and `git diff`/`git grep` with no pathspec (P:291) are refused whenever any test file exists (`coder.md:10` encourages reading other source); the contract-tester row blocks every `{lane}` path outside `{tests}` (P:469), including `package.json` and test config it needs (`contract-tester.md:11`). Say so at D17. (accepted.md N5, 4/5)
- [non-blocking] N6: Read routes beyond the five named git forms stay open: `cp`/`mv`/`ln`/`install` give only a write of the target (P:290), so copying a test file to `/tmp` then Reading it passes; `git blame`, `git cat-file --batch`, `git ls-tree`, `git archive`, `git checkout <rev> -- tests/` are not named. The source of a copy must count as a read. (accepted.md N6, 2/5, re-verified)
- [non-blocking] N7: 2.1 drops the old per-word option denials (`look-only-shell-guard.sh:597-604`: `sort -o`/`--output`, `uniq <in> <out>`, `less -o`, `rg --pre`, `date -s`, env-prefix tricks). Read-only words skip the after-check, and 2.1's acceptance would pass `sort -o f`. List them in the acceptance. (accepted.md N7, 2/5, re-verified)
- [non-blocking] N8: 5.2's repo-wide grep (P:589) cannot pass: it excludes only `project-plans/`, `docs/reports/` and the Antigravity folder, but deleted guard names remain in `docs/architecture.md`, `docs/pipeline.md`, `docs/known-issues.md`, `docs/changelog` and two `docs/antigravity-*.md` files. Exclude `docs/` from the lane grep and check it at Record. (accepted.md N8, 3/5)
- [non-blocking] N9: Format nits. 5.2's label reads `new (the guard-name swaps keep their meaning)` (P:575), not exactly `same | new`; the WARNING block omits 5.2's edit of `agent-agnostic/hooks/README.md`, a file under a `hooks/` dir that `plan-format` counts as a hook script. (accepted.md N9, 4/5 label, 2/5 block)
- [non-blocking] N10: Five deleted e2e tests are not in 1.1's mapped list: 5.1 deletes `lane-binding-e2e`, `l6-role-escalation-e2e`, `dae-run-matrix`, `dae-run-record-helpers`, `mark-syllabus-guard-e2e` (P:543) but 1.1 maps fourteen files (P:256). Their cases (forged role files, every type and ship value, mark-syllabus per identity) do not survive. Add them to 1.1. (accepted.md N10, 2/5, re-verified)
- [non-blocking] N11: The violation wizard's "Stop the run" does nothing: both options write an `.answer` (P:351) and step 2 lifts on any `.answer` (P:401). Check the answer text and define "Stop the run". (accepted.md N11, 2/5, re-verified)
- [non-blocking] N12: `lane_tested` (P:325) needs a `ran: ... @ <lane head sha> -> pass` line, but `validate-report.sh:155-162` accepts lanes with only `skipped:` lines and short shas of 7-40 hex characters. A lane with no affected tests can never merge. (accepted.md N12, 1/5, re-verified)
- [non-blocking] N13: With no state inside a run worktree, writes have no rule: step 3 refuses only builder launches and step 4 picks rows by state (P:402-404). A restarted session id or a run started before install leaves lane writes unconstrained; the old guard derived scope from worktree layout. Say what step 4 does or fail closed. (accepted.md N13, 1/5, re-verified)
- [non-blocking] N14: Look runs lose the before-run ban and Risks does not say so. `gh pr create`, `curl -X POST`, `git push`, `pnpm install` are `UNREAD` and run (P:466); remote effects leave no local change to flag. The old `look-only-shell-guard.sh` refused anything off its list. (accepted.md N14, 2/5, re-verified)
- [non-blocking] N15: `stop_hook_active` narrows S35 silently: S35 (S:121) says the orchestrator "cannot end its turn" while an auditor report is unanswered; P:426 allows the second stop. Risks names only the crash case. (accepted.md N15, 1/5, re-verified)
- [non-blocking] N16: The base-sync lane "launches without approval" (P:464) but nothing says how the guard recognises it against the `plan_approved` row (P:471), or checks its writes are conflicted files. (accepted.md N16, 1/5, re-verified)
- [non-blocking] N17: The round 2 N16 answer "as the old fallback did" is half true. Old `scope-writes.sh:67-90`: unrecognised agent = builder at a lane root, orchestrator at a linked parent, scratch in the main checkout; P:407 gives orchestrator rows everywhere, so an `Explore` or `general-purpose` agent inside a lane loses lane confinement. (accepted.md N17, 1/5, re-verified)
- [non-blocking] N18: Lane 5 spans about 70 files and lane 4 about 43, past `builder.md:25`'s 20-25 file mis-scope threshold. The user chose five lanes; the plan should say the threshold is knowingly exceeded. (accepted.md N18, 1/5, re-verified)
- [non-blocking] N19: D17's Godot line cites `run-godot-test/SKILL.md:32` for gdUnit4, but that line is a plain `godot --headless ... -s` run; gdUnit4 is at `tool-based/godot/rules/godot-affected-tests.md:3,9`. `tool-based/vitest/rules/vitest-changed-tests.md` is not cited. (accepted.md N19, 1/5, re-verified)
- [non-blocking] N20: If 1.2 stops lane 2 for "Stop and ask me", lane 5 cannot start either (3.1 is after 2.3); P:270 says only that lanes 1, 3 and 4 carry on. (accepted.md N20, 1/5, re-verified)

Carried as sound (accepted.md): round 2 B3 (always-on before state), B4 (lane graph; lane 5 waits for all four), B1's word list, B2's core (`paths.json`), B6's named git routes and B7 (`confirm-check` and `lane-bind` tests ported) are fixed; hook entries 34 → 27 and ten files (2,581 lines) deleted, no line-count promise; Claude Code facts in the plan match the docs; whole-ask coverage holds and the last 12-21-26 answers are applied as said; the Antigravity statement (P:51-55) is true; no time estimates; no optional input removed as dead code. Rejected at re-verification: c2 C14(a), c2 C15(b)/c3 C15(b)/c5 C13 first bullet, c3 C13, c4 C24.

### Open questions

- Q1. Does a sub-agent's hook payload carry the parent's `session_id`? 1.2 probes it; a different id routes to "Stop and ask me". (accepted.md Q1)
- Q2. Which event does a Bash timeout fire in 2.1.353? Add it, a non-zero exit and a background launch to 1.2's probe list. (Q2)
- Q3. Which git subcommands count as writes, and what are the targets of `git merge`, `git commit`, `git pull`, `git checkout`, `git worktree add`? If lane merges and base syncs are `UNREAD` they are judged under B2's rules. (Q3)
- Q4. With parallel tool calls from one agent, does the second `--pre` treat the first's in-flight baseline as an orphan? (Q4)
- Q5. Does `--post` carry `timeout` and `onFailure`? 5.1 states them for the two PreToolUse entries only. (Q5)
- Q6. Does a PostToolUse `decision: "block"` reach the violating sub-agent and its caller? (Q6)
- Q7. `Skill` is in the main matcher (P:551) but no row names it; intended? (Q7)
- Q8. Does the `claude` refusal match only a first word `claude`, or any text containing it (e.g. `~/.claude/hooks`)? (Q8)
- Q9. How does the guard decide a planner `Edit` touches a frozen detail block (`frozen_ids`, P:330, P:415)? (Q9)
- Q10. Can 3.2 run recorder and confirm-check rows through `dae-guard.py`, or does 1.1 need a target column? (Q10)
- Q11. Are Write-tool writes to `progress-log.md` refused? P:456 names shell writes only; old `scope-writes.sh` denied Write/Edit. (Q11)
- Q12. Can a coder spawn an agent whose reads the read entry does not check? (Q12)
- Q13. Does `tests/neutral-wording.test.sh` (names the confirmation recorder at :50 and :107) still pass after the swap? It is not in 5.1's edit list. (Q13)
- Q14. If an agent runs `sync-install.sh` inside a live run, the after-check flags the install changes; which flow does the user want? (Q14)
- Q15. For an allowed `UNREAD` command, does `--pre` print `permissionDecision: allow` or stay silent? An explicit allow could skip an ask the user would otherwise see. (Q15)
- Q16. Does a resumed or restarted session keep its `session_id`? Decides how often N13 bites. (Q16)
- Q17. For the user, through the planner: B9 (keep `{install}` always on in A?), B5 (refuse unreadable commands naming approval/confirmation/state paths before they run?), N4 (narrow the `claude` refusal?), N11 (what "Stop the run" does), and D17 (test runners and test-file patterns per stack). (Q17)

## Round 4 — 12-22-26

```
verdict: rejected
next: plan-wrong
blocking: 10
non-blocking: 14
```

Source: five-member committee consolidation, `.artifacts/committees/review-plan/accepted.md` (trace `reverify.md`). IDs below are accepted.md's (restart at round 4). P:n = plan line, S:n = spec line.

Structural: `validate-plan.sh` → `OK: plan is structurally valid (13 subphases)` (two INFO lines, no FAIL). `plan-lifecycle.sh check project-plans` → `OK: plans dir layout is conformant`.

guard-hook-edits: 1.1, 2.1, 2.2, 2.3, 2.5, 3.1, 4.1, 5.1, 5.2 (plan WARNING block, P:3-13).

Check 1: this is the base the user chose (no command reader, no after-check). Wired entries 34 → 26, guard family 11 → 3. Round 3 B1, B2, B5 dissolved; B8, B9 fixed.

### Findings

- [blocking] B1: Missing build-order edges around `sandbox_lists`. 2.2 (lane 1, `after: 1.1` only) calls `dae_core.sandbox_lists`, `is_main`, `runstate`, `paths`, which 2.1 (lane 2) creates (P:20-21, P:334, P:363). 2.1 builds `sandbox_lists` without waiting for 1.1, though P:368 says the deny-list shape depends on 1.1; 2.2's scope cannot edit `dae_core.py`. Fix: `after: 2.1` on 2.2, and `after: 1.1` on 2.1 or move `sandbox_lists` into 2.2. (accepted.md B1, 3/5)
- [blocking] B2: The merge check cannot catch a coder's shell edit of a test file a tester already wrote, though P:48 and S47 (S:145) say it does. `writes.log` holds type, id, path only (P:254); `tests_written_by_testers` asks only that a line exists (P:343, P:451). Fix: record a content hash per allowed write and compare at merge, or state what is caught and correct P:48 and S47. (accepted.md B2, 3/5)
- [blocking] B3: The floor breaks single-use confirmations. `confirm-check.sh --consume` unlinks the record (`confirm-check.sh:117-121`); push-pr runs it from Bash (`push-pr/SKILL.md:53-57,132-136`), sandboxed during a run; P:366 denies shell writes to `confirmations/`. The record is left to expire and stays reusable. No plan line, test or 1.1 probe covers it. (accepted.md B3, 2/5)
- [blocking] B4: Shell protection of gitignored run-dir files is lost and unstated; P:48 says it is caught at merge. The floor allows the whole parent worktree (P:365) and denies only `confirmations/`, `lanes/`, `run-ended` (P:366). `progress-log.md`, `contracts/`, `reports/<lane>-exit.md`, `notes/`, `hidden/*.list` never appear in a diff. The exit report is what `lane_tested` and `verify-scope.sh` trust. Fix: deny `contracts/`, `reports/`, `notes/`, `hidden/` in the floor; state the `progress-log.md` gap; correct P:48. (accepted.md B4, 3/5)
- [blocking] B5: Every lane's package install breaks under the floor, and 1.1 would not show it. P:216 default writes are working dirs and temp; P:365 adds only run worktrees, scratch, temp, `.git`. `pnpm store path` is `~/.local/share/pnpm/store/v10/v3`; pip, uv and Go caches are also under `$HOME`. Builder lanes run `init-workspace` and affected tests inside the floor (`build-dispatch.md:7`). 1.1 (P:277) and S49 test only the network side. Fix: per-stack cache write locations in 2.2, a cache-write fact in 1.1. (accepted.md B5, 4/5)
- [blocking] B6: The per-run switch can fail open with no signal. P:369 states no consequence when the recorder refuses a tracked `settings.local.json`; `state.json` is written before the block (P:363) and a Post hook cannot block, so a crash leaves a live run with no floor. S44 (S:142) commits the floor for every shell command. Fix: a `floor_on` fact checked at builder launch, and a needs-input stop when the block cannot be written. (accepted.md B6, 5/5)
- [blocking] B7: A resumed or restarted run cannot launch or merge lanes. `{runstate}` is per session (P:246); approvals, lane records and `writes.log` live in it (P:252-254); S8 (S:106) names "a resumed run in a new session". `plan_approved` then finds no approval and `--merge-lane` refuses every earlier test file. P:151's "S10 reads committed and git records only" is false for those. Fix: key run records by run, or carry them over at the S8 answer, with a two-session test. (accepted.md B7, 4/5)
- [blocking] B8: The documenter launch row (P:321, `all_lanes_merged, review_at_head(code-review.md)`) refuses Record in runs with no code review: document (`document.md:3,11`), sync (`sync.md:13`), analyze/map/prove with `ship: publish` (`report.md:43`, `prove.md:23`), live (`live.md:72`). Fix: condition the row on a run that had a code gate, with a fixture per type. (accepted.md B8, 1/5, re-verified)
- [blocking] B9: The ready check refuses the flip after a clean race path. A base-sync lane merges base commits after the passing PR-gate round (`push-pr/SKILL.md:87-97`; `build-dispatch.md:44-48`); `only_record_commits(C, HEAD)` (P:458) fails on them. The plan never mentions the race path and S42 (S:140) does not cover it. Needs a user decision: let a clean `race-review.md` round bridge base-only commits, or accept a full re-review. (accepted.md B9, 1/5, re-verified)
- [blocking] B10: 2.5 refuses every plan-review and code-review round. P:419 refuses a round with no part "unless the plan's syllabus has no open checkbox", but `report-verdict.sh` writes gate rounds part-less while every box is open (ticked only at Record); P:421 says part-less rounds "stay valid". Fix: scope the refusal to the PR review report, say how the script knows the kind, add a part-less plan-review round with open boxes as a passing case. (accepted.md B10, 1/5, re-verified as a text contradiction)
- [non-blocking] N1: The merge check's file part checks little for a builder lane: `lane_in_scope` (P:451) vs builder row "anywhere in `{lane}` except plans/docs" (P:314); lockfiles and formatter output pass. Name it in P:41/P:48, say `verify-scope.sh` still covers declared scope, add fixtures; diagnose plans need a `{lane_scope}`/freeze rule. (accepted.md N1, 5/5, downgraded: no false statement)
- [non-blocking] N2: A lane merges through the script by instruction only; a raw `git merge` is not refused (P:449) and `--merge-run` lists no stale-lane check. P:41 overstates. (accepted.md N2, 2/5)
- [non-blocking] N3: `paths.json` is built from printed output of a command matched by name and widens an OS write allow list (P:251, P:365, P:436). Validate recorded paths are under `{workflows}` or scratch root, keep the first-word rule (`dae-run-record.sh:30-77`), add a forged-line case to 2.2; S38 (S:136) should name the P:237 exception. (accepted.md N3, 3/5)
- [non-blocking] N4: `[plan-gate plan=...]` already tags the "Authorize the guard-hook edits" question (`build.md:13`) and today's approve option is lower-case; the recorder matches a label starting `Approve` (P:371). State which question carries the tag, the case rule, and test that `authorize` is never an approval. (accepted.md N4, 2/5)
- [non-blocking] N5: Effect on other sessions and concurrent runs under-stated: the rest of the main checkout is shell-write-denied while a run is live (P:366); D19 (P:648-651) should say so. Two recorders rebuild one file with no lock; `sandbox-prior.json` has no owner rule across runs. (accepted.md N5, 4/5)
- [non-blocking] N6: Look runs' shell writes are not named: `.git` and a snapshot worktree stay shell-writable, so S9's "exactly one write" holds for file tools only. Add to the gap list. (accepted.md N6, 3/5)
- [non-blocking] N7: `lane_tested` as a merge condition (P:322, P:451) has no user answer and S46 does not list it. Name it as a planner addition or cut it. (accepted.md N7, 1/5)
- [non-blocking] N8: S47's "builder (in its end-to-end step)" is by instruction only; the builder row allows test writes at any step (P:314). State it at S47's home as S48 does. (accepted.md N8, 4/5)
- [non-blocking] N9: 1.1's label is `same (a probe; ...)` (P:270), not exactly `same`; the round 3 N9 answer (P:611) says every label is exact. (accepted.md N9, 2/5)
- [non-blocking] N10: `dae-run-detect.sh` stays whole (P:536) though most helpers lose every caller and their tests are deleted. Say which functions stay. (accepted.md N10, 1/5)
- [non-blocking] N11: For a base-sync lane, incoming base test files have no `writes.log` line; P:451-452 do not say the test check is skipped for base files. (accepted.md N11, 1/5)
- [non-blocking] N12: The old after-check flagged an uncommitted dirty parent tree; `--merge-run` reads commits only. Name the loss or add a porcelain check. (accepted.md N12, 1/5)
- [non-blocking] N13: Simpler by wiring (34 → 26, family 11 → 3) and by the removed reader, but logic moved into `dae_core.py` and the recorder; new size has no bar (P:580). Not a defect. (accepted.md N13, 4/5)
- [non-blocking] N14: Build order otherwise holds: old wiring swapped in one step (5.1) after 3.2 proves the checklist; nineteen tests mapped before deletion; lanes 3 and 4 disjoint. Only B1 breaks the lane rule. (accepted.md N14, 4/5)

### Open questions

- Q1: Does the floor break git commands that write `.git/config` (`git push -u` in push-pr open-draft `SKILL.md:47`, `git branch -d/-D`, `git worktree add/remove`)? Add to 1.1. (accepted.md Q1)
- Q2: Which `settings.local.json` does a dae session read when started in a linked worktree or under `claude --resume` from another folder? (Q2)
- Q3: If bwrap cannot start, does Claude Code refuse commands or run them unsandboxed? Add a broken-bwrap case to 1.1. (Q3)
- Q4: Does nested bwrap work for `tests/run-isolated.sh` inside the floor? (Q4)
- Q5: Does an `allowWrite` glob cover a lane worktree created after the block was written? (Q5)
- Q6: Do `resolve-scratch.sh --slug` (`:175`) and `workflow-setup.sh`'s `.gitignore` append (`:144-161`) run after the floor is on, before their paths are in `paths.json`? (Q6)
- Q7: Is `.claude/settings.local.json` git-ignored here? The repo `.gitignore` has no entry; the recorder refuses a tracked one. (Q7)
- Q8: If B4's fix denies `progress-log.md` to shell, how does `progress-log.sh` (run by Bash) still write it? (Q8)
- Q9: Does `claude --resume` keep `session_id`? It narrows B7 to restarts with a new session if so. (Q9)
- Sandbox facts the plan states but the explore map does not list as documented (settings files and `.git/hooks` fail by default; file tools outside the sandbox) are tested in 1.1 before 2.2, so they are open, not blocking.

Refusals during the committee review (recorded, not worked around): `lane-artifact-shell-guard` refused read-only `wc`, `grep`, `git grep` and a python count whose text named the confirmation recorder ("BLOCKED - the command names the confirmation record"); files were read with the Read tool.

## Round 5 — 12-25-26

```
verdict: rejected
next: plan-wrong
blocking: 2
non-blocking: 12
```

Solo verdict round after the high-rigor committee (5 of 5 members). Judged the piece 0 plan only; rounds 1 to 4 above judged the older, larger draft. Committee files: `.artifacts/committees/review-plan/accepted.md`, `reverify.md`.

Structural scripts:
- `validate-plan.sh`: `OK: plan is structurally valid (14 subphases)`.
- `plan-lifecycle.sh check --plans-dir project-plans`, verbatim: `FAIL: unrecognized filename in proposals/: dae-simplify-12-20-26.questions.md` (exit 1). Ruling: this is the exact gap subphase 2.2 closes, by the user's choice (12-24-26, "Teach the plan tool the questions file"). It is not counted as a plan defect and cannot clear before the build. It is listed non-blocking (N1) so the user sees it. The real defect is that 2.2 is incomplete (B1).

### Four questions

- Do we understand the ask: yes — the 12-line read-back was confirmed 12-23-26 ("Yes, that is it") and S50 to S60 match it line for line; the later answers (report focus, script refuses, dae and planner only, leave P1 saved, state file piece) are carried.
- Is this what was asked for: yes — every open spec (S29, S30, S32, S41, S50 to S60) has a proving subphase, and the one small PR per piece choice (12-23-26) is followed.
- Is there drift: no — no hook added or rewired, no type or flag renamed, `ask-via-wizard.md` untouched, the saved P1 gap left saved. A few small mechanisms are the planner's own and are named in N4.
- Is anything asked for missing: yes — small: the read-back confirmation wizard is not put into the orchestrator step (N6); "roughly proportional" was narrowed to a yes/no trigger without saying so (N5); the 12-21-26 question about raising the loop and write maximums has no home (OQ2); analysis reports are open as Q7 (OQ1).

### Findings

- [blocking] B1: 2.2 misses the `archive` allow-list. `agent-agnostic/hooks/plan-lifecycle.sh:370` allows only `plan.md|spec.md|story.md|plan-review.md|code-review.md|pr-review.md|sync-report.md|race-review.md` and refuses anything else ("unexpected entry ... refusing to remove"). 2.2's scope (plan lines 194) names only :119, :855 and the header, and 2.1 says `questions.md` is "removed with the other records" at archive, which is false without this edit. Finalize would refuse every plan dir that holds `questions.md`. Fix: add :370 to 2.2's scope and an archive fixture case to its acceptance. (committee c1, c3, c4, c5; read at :365-373 this round)
- [blocking] B2: 3.5 sends diagnose and sync reports to `review-plan`, but that skill's step 2 always runs `validate-plan.sh`, which fails any report (a diagnosis is "NOT a phased plan", `agents/planner/plan-diagnosis.md:3`; `sync-report.md` is a record, `plan-reconcile.md:3-5`). Neither 3.5 nor 4.1 says how step 2 treats a report, so 3.5's acceptance cannot pass. Fix: in 4.1 say step 2 is skipped or swapped for a report-shape check when the input is a report, and name which sync file is checked. (c1, c2; re-read in reverify.md)
- [non-blocking] N1: the structural FAIL above; expected before the build, ruled on above.
- [non-blocking] N2: `plan-lifecycle.sh` supersede removes only `spec plan-review story` siblings (:483) and the header says "five known record kinds" (:22). Add both to 2.2.
- [non-blocking] N3: wrong cite in 4.3: rule 5 is `validate-report.sh:23`, not `:24`.
- [non-blocking] N4: small mechanisms the user never saw: the `yes|no — <evidence>` line form, the `### Four questions` heading, the `progress-page-delete-pending` name. Each serves a user-chosen item (S60, the progress page cleanup) and copies an existing pattern. Show them to the user.
- [non-blocking] N5: "roughly proportional" (12-22-26) was narrowed to "blocking count did not go down"; the user confirmed that trigger (12-23-26) but the plan does not say proportional was set aside.
- [non-blocking] N6: S55 says the user confirms the read-back through a wizard, but 3.1 covers only "open questions". Add one clause and one grep.
- [non-blocking] N7: undeclared cross-lane edges: 4.2 reads the `Progress page` section 3.3 defines; 4.1's cap sentence points at the rule 3.2 writes. No file collision. Add `after:` edges or fix the wording.
- [non-blocking] N8: existing tests that read the edited files (`dae-spec-wiring`, `review-gates-spec`, `plan-format-rule`, `test-scope-wiring`, `spec-format`) are in no affected-only list.
- [non-blocking] N9: `docs/pipeline.md:248` still says "3 loops"; 3.2's sweep covers skills only.
- [non-blocking] N10: no Phase 1 subphase tells the planner to append wizard answers to the Ask of record, though 3.1 relies on it.
- [non-blocking] N11: after 4.3 installs, any plan-review report whose last round lacks the section fails until its next round. Note it in Risks.
- [non-blocking] N12: 3.1's test compares against the merge-base, which can pass for the wrong reason or error in a clone without `main`; a byte check would do.

### Open questions

- OQ1: Q7: should analyze, map and prove reports get the four questions? The user's own example was an analysis report. If "later", it needs a line in `unfinished-items.md`; none exists.
- OQ2: the 12-21-26 question "Should we increase the default plan loop max and builder code write max?" has no home (no spec, no Not planned line, no saved line). It may have been only a question.
- OQ3: Q8 (where a sync check's rounds go) is still a current guess and 3.5 builds on it. Answer before the build.
- OQ4: does any dae hook refuse artifact tool calls from the main session? Untested; 3.3 and 4.2 depend on it (the plan already says so).
- OQ5: where is the "ask file" 3.1 writes to in a build run, and may the orchestrator write it (`scope-writes.sh:292-316` allows listed names only)? Not confirmed.
- OQ6: should `--plan` adoption (skips the plan gate, `dae/SKILL.md:127`) also get the four questions?
- OQ7: in a live run, does every new user message need a read-back stop?
- OQ8: on round 1 there is no earlier count; what does "did not go down" mean there (1.2, 3.2)?

## Round 6 — 12-26-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 14
```

Solo verdict round after the high-rigor committee (5 of 5). Committee files: `.artifacts/committees/review-plan/accepted.md`, `reverify.md`. Read the plan in full and re-read `plan-lifecycle.sh` this round (adopt check at :524, candidate list at :628-634, refusal at :653-657).

Structural scripts: `validate-plan.sh` → `OK: plan is structurally valid (14 subphases)`. `plan-lifecycle.sh check` fails on `dae-simplify-12-20-26.questions.md`; expected until 2.2 is built (user's choice 12-24-26), not counted as a defect.

### Four questions

- Do we understand the ask: yes — the 12-line read-back was confirmed 12-23-26 ("Yes, that is it"); S50 to S60 match it; the 12-24 and 12-25 answers are carried in the plan.
- Is this what was asked for: yes — every read-back line has a subphase, and the plan keeps to one small PR per piece.
- Is there drift: no — no hook added or rewired, no type or flag renamed, `ask-via-wizard.md` untouched; a few new names the user has not seen are listed in NB1.
- Is anything asked for missing: no — later pieces are saved in `unfinished-items.md`; two small gaps from the newest answers are NB13 and NB14.

### What the user's 12-25-26 answers settle

- Q9 (already-approved plan handed to dae is not re-checked, "No, it was checked in its own run"): settles OQ-C's direction. Adoption must keep accepting older approved plans, so B1's fix is "4.3 must not refuse adoption", not "tell the user adoption changed". The plan still has to be edited to say so, and the test file needs one owner.
- Q10 (every new ask in a live run gets a read-back): settles the live-run question OQ-A in part only. The plan must now say it in 3.1 or 3.4 (NB14). It does not settle whether phase 2 and up gets an approve step.
- Q11 (keep the three names): settles those three only. NB1's other new names are still unseen.
- Not settled: OQ-A (approve step), OQ-B, OQ-D, OQ-E, OQ4.

### Findings

- [blocking] B1: 4.3 breaks `plan-lifecycle.sh adopt` and its existing test, and the plan does not say so. `adopt_qualify_candidate` runs `validate-report.sh` on the source plan's review file and returns 1 on failure (:524); with no qualifying candidate, adopt refuses unless `--assume-gated` is passed (:653-657). After 4.3 any older plan review whose last round has no `### Four questions` section fails, so adopting an earlier approved plan is refused. The `gated-src` fixture (`tests/plan-lifecycle.test.sh:300`) has no such section, so the case at :749-760 fails. 4.3's test list (P:446) leaves that test out, the Risks note (P:462) names only runs in flight, and the test file is lane 2's (P:204), so fixing it from lane 4 collides. The user's answer to Q9 says approved plans are not re-checked, so the fix direction is known: the new rule must not apply when adopt calls the script (for example a flag or a separate check), 4.3's acceptance gets an adopt case, and the test file gets one owner with an `after: 2.2` edge. (committee c1, c2, c3, c5; re-read here)
- [non-blocking] NB1: the user has not seen the `report: diagnosis|sync` input, the `skipped: validate-plan.sh -> report input (<kind>)` line, the module-parts check, or the second review of a sync run's reconciliation plan. Q11 lists only the answer lines, the heading and `progress-page-delete-pending`. Put these to the user.
- [non-blocking] NB2: 3.2's sweep misses `dae/SKILL.md:142`, "The cap of 3 gate loops applies to `review-race` rounds too". Add it to the scope and the grep, and state what race rounds follow.
- [non-blocking] NB3: the edge `4.2 after: 3.3` holds all of lane 4, including 4.1 and 4.3, behind lane 3. 3.5 uses 4.1's `report:` input with no edge, and adding one makes a cycle. Move 4.2 into lane 3 after 3.3, or say the wait is on purpose.
- [non-blocking] NB4: the plan never says where the ask file lives in a normal build run (`build.md:9` gives only a path); 3.1's text describes this run's own scratch file. The orchestrator write to `<run-dir>/asks/<n>.md` is not on the `scope-writes.sh` allow-list (:292-316). Carried only as a post-landing check (P:483).
- [non-blocking] NB5: the sha256 pins in `tests/dae-asking.test.sh` (P:267, P:271) fail on any later edit of `ask-via-wizard.md` or `workflows.yaml`. Say a later piece must update them.
- [non-blocking] NB6: 4.1's acceptance (P:393) says "Steps 7(a) and 7(b) are unchanged" but P:378 rewords 7(b) for reports. Add "without `report:`".
- [non-blocking] NB7: affected-only test lists omit tests that read the edited files. 4.1: `validate-plan`, `spec-format`, `neutral-wording`, `agy-port`. 3.x: `report-middle-contract`, `dae-run-matrix`, `resolve-type`. Name them or say "every test that reads the edited file".
- [non-blocking] NB8: the S29/S30 test pins only two files, so it cannot fail on dispatch text or `resolve-type.sh` flags. Risk is low; no subphase edits them.
- [non-blocking] NB9: no subphase says how a confirmed read-back is marked, yet 3.1 (P:252) acts on an "unconfirmed" one. Add one clause to 1.3.
- [non-blocking] NB10: the sync class list (P:377) omits `unverified`, which `plan-reconcile.md` allows; a correct sync report would fail the check. The diagnosis cite `plan-diagnosis.md:3` is thin; ranking rules are under "Rank and report".
- [non-blocking] NB11: after a reset the count goes back to 3 (P:283); unclear whether the first round after a visit to the user compares with the round before.
- [non-blocking] NB12: `review-plan/SKILL.md` step 2 also runs `plan-lifecycle.sh check <plan-path>`, which errors on a file path (:1004, "must be a directory"). Old text, but 3.5 sends more file paths through it and 4.1 skips only `validate-plan.sh`.

Newer, from the user's 12-25-26 answers (the 14 non-blocking count includes these two; the committee had 12):
- [non-blocking] NB13: the Risks section (P:450-455) still lists Q9 to Q11 as open; they are answered and should be recorded as answered, with Q9's answer carried into 4.3.
- [non-blocking] NB14: Q10's answer (every new ask in a live run gets a read-back) is not in `live.md`'s subphases (3.1/3.4). Add it.

### Open questions

- OQ-A: for phases 2 and up of a live run, does 3.4 add a human approve step, or only run the check and show its verdict? `live.md:39-41` has no approve step today; P:321-322 is unclear.
- OQ-B: which words does the sync report check compare against? The reconciled plan's `spec.md` holds the old plan's ask, not the sync request; an older plan may have no `spec.md`; when every item is done or dropped no new spec is written.
- OQ-D: is the orchestrator's write to `<run-dir>/asks/<n>.md` refused at run time? The code says not allowed; untested.
- OQ-E: where does a sync planner write its questions when no reconciliation proposal exists?
- OQ4 (carried): does any hook refuse artifact tool calls from the main session? Post-landing check (P:463).

## Round 7 — 12-28-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 11
```

High-rigor committee round (5 of 5 members). Committee files: `.artifacts/committees/review-plan/accepted.md`, `reverify.md`, `claims-c1.md` to `claims-c5.md`. Cites checked against main at 08cd789.


Structural scripts: `validate-plan.sh` → `OK: plan is structurally valid (15 subphases)`. `plan-lifecycle.sh check --plans-dir project-plans` → `FAIL: unrecognized filename in proposals/: dae-simplify-12-20-26.questions.md`; expected until 2.2 is built (user's choice 12-24-26), not counted as a defect, as in round 6.

### Four questions

- Do we understand the ask: yes — the read-back was confirmed 12-23-26; Q1 to Q15 answers are carried in the plan (c1-c5).
- Is this what was asked for: yes — every read-back line has a subphase; no hook added or rewired, no shell rule changed (c2, c3).
- Is there drift: no — nothing in piece 0 adds a shell guard, a forced stop, or an analyze/map/prove report check, so the 12-27 and 12-28 moves to the closed shell and plan C are not contradicted (c2, c3).
- Is anything asked for missing: not settled — the L9 answer of 12-27 places "planner picks never reach you" in piece 0, and the plan does not say how it is handled (NB3, OQ1).

### Round 6 blocking finding

B1 is fixed: 4.3 adds a separate `--kind plan-review`; the default kind that `adopt` uses is unchanged (plan P:6, P:431, P:506). (c1, c2, c3, c4, c5)

### Answers checked

- Q12 (live phases 2+: check, show verdict, keep going) is built in 3.4 as answered (c1, c3, c4).
- Q13, Q14 (`report:` input; sync compared against the sync request's words) are in 3.5 and 4.4 (c3, c4).
- Q15 (shortest wording, raise `ALWAYS_MAX` by only the overflow) is in 2.1; the plan's 66,259-byte total at 08cd789 is verified (reverify.md).
- 12-28 L10 (questions file removed at the end; answers saved once, in the spec) is honoured (c1, c3).

### Findings

- [non-blocking] NB1: P:62 is stale. It says analyze, map and prove reports are "saved as its own item"; the user answered L16 on 12-28-26 "Built into the auditor": plan C. Reword. (c1, c2, c3, c4, c5)
- [non-blocking] NB2: P:66 still says S35 (the forced stop) "moved to piece 3"; L11 was answered 12-28-26 (b) "Together with the auditor": plan C. Reword. (c4; re-verified)
- [non-blocking] NB3: P:490 "No question in the questions file blocks piece 0" holds only on the current guesses. N2 (b) and N4 (b) each say "That changes piece 0 at its plan check". Also, L9 was answered 12-27-26 "Each inside the piece it touches", and that option mapped "planner picks never reaching you: piece 0"; N2's current guess sends it to plan C instead, and the plan says nothing about that item. Name N2 and N4 in Risks and say whether 1.1 closes "planner picks". (c1, c2, c3, c4, c5; L9 point c1, re-verified)
- [non-blocking] NB4: the questions file contradicts itself on the status page. "Decisions taken outside L1 to L19" says the session page "is the same thing as piece 0's progress page"; N4 says the session page "is not covered yet". Piece 0 follows S32 and N4 (a): a per-run page deleted after merge. Fix the questions-file line so a builder does not widen 3.3. (c1, c2, c3, c5)
- [non-blocking] NB5: 1.3 never says how a read-back is marked confirmed, yet 3.1 (P:252) acts on an "unconfirmed" one. Add one clause to 1.3 and one grep. (c4, c5; carried round 6 NB9; re-verified)
- [non-blocking] NB6: P:51 says each out item "is saved as one line" in `unfinished-items.md`. Those lines exist only as uncommitted edits in the parent worktree (` M`; none at 08cd789), and no subphase owns the file. Say who commits them. (c1, c2; re-verified)
- [non-blocking] NB7: P:52-53 label the one-file plan "Piece 1" and the closed shell "Piece 2"; L1 was answered 12-27-26 "The closed shell next, then the one-file plan". Labels only; reword so a later planner is not misled. (c2, c4; re-verified)
- [non-blocking] NB8: 2.2 and 4.3 edit two bash scripts and the plan adds new bash tests; the user decided 12-28-26 that every bash script is dropped or rewritten in Python inside the closed-shell piece. Not a conflict, but say in Risks that these join that piece's keep/drop/merge list. (c1, c3, c5)
- [non-blocking] NB9: 3.1 (P:258) names the ask file for build and live runs only. `diagnose.md:9` and `sync.md:9` name none; `SKILL.md:128` already passes the ask of record as a path to every planner type. Name it for diagnose and sync, since 3.5 relies on "the sync request's own ask file". (c2; re-verified)
- [non-blocking] NB10: no contract test proves that a diagnosis or sync round with the four lines passes `--kind plan-review`; only post-landing check P:528 covers it. Add one fixture case. (c5; re-verified)
- [non-blocking] NB11: 4.1 (P:386) runs `plan-lifecycle.sh check` with no path, which scans all of `proposals/`; an unrelated file there can fail another plan's review. Say the reviewer reads only lines about its own plan id. (c3; re-verified)

### Open questions

- OQ1: N2 — do the two P1 items that touch piece 0 go to plan C (current guess) or into piece 0 now? The user's L9 answer names piece 0 for "planner picks never reach you". Put this to the user before approval, since the user's rule is ask over assume. (c1-c5)
- OQ2: N4 — session status page right after piece 0 (current guess), widened into piece 0 now, or with plan C? (c1-c5)
- OQ3: is the orchestrator's write to `<run-dir>/asks/<n>.md` refused at run time (`scope-writes.sh:292-316` does not list it), and who writes the build-run ask file? Untested; post-landing check P:527. (c1-c5)
- OQ4: does any hook refuse artifact-tool calls from the main session (3.3, 4.2)? Untested; post-landing check. (c2, c3, c4, c5)
- OQ5: the `plan-diagnosis.md` "Rank and report" and `plan-reconcile.md:7-12` cites for 4.4 were not re-read this round; round 6 accepted them. (c3)
- Checked and closed: N1, N3, L12 and L15 touch later pieces only; nothing in piece 0 depends on them. (c1-c5)

## Round 8 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

High-rigor committee round (5 of 5 members), scoped to the round 7 amendment. Committee files: `.artifacts/committees/review-plan/accepted.md`, `reverify.md`, `claims-c1.md` to `claims-c5.md`. Cites checked against main at 08cd789.

Structural scripts: `validate-plan.sh` → `OK: plan is structurally valid (15 subphases)`. `plan-lifecycle.sh check --plans-dir project-plans` → `FAIL: unrecognized filename in proposals/: dae-simplify-12-20-26.questions.md`; expected until 2.2 is built (user's choice 12-24-26), not counted as a defect, as in rounds 6 and 7. (c1-c5)

### Four questions

- Do we understand the ask: yes — the 12-29-26 answer "Yes, prove it in this first PR (Recommended)" is in the Ask of record (S:210) and S61, S62 are taken from the two saved P1 items (S:276-277, S:378). (c1-c5)
- Is this what was asked for: yes — S61 removes the "records it as deliberate with reasoning" pass (08cd789 review-plan/SKILL.md:33); S62 sends each pick to the user and makes the drift line name it (P:112, P:396). (c1-c5)
- Is there drift: no in the plan; but two texts outside 4.1 keep the old rule (NB2), and the new rule meets the gate `rework` path unhandled (NB1). (c1-c5; re-verified)
- Is anything asked for missing: no — both P1 items have a proving subphase, greps that fail on today's text, and a live post-landing check each (P:414, P:521, P:552-553). The plan says honestly that the greps prove wording, not behaviour. (c1-c5)

### Round 7 findings checked

NB1, NB2, NB5, NB6, NB7, NB9, NB10, NB11 are fixed in plan text (P:64, P:71, P:169-177, P:68, P:51-58, P:268, P:462, P:398). NB3, NB4, NB8 are handled as notes (P:63, P:518, P:522; questions file :329, :365). OQ3 and OQ4 are post-landing checks (P:548, P:551). OQ5: the 4.4 cites hold (`plan-diagnosis.md:3`, `:16`; `plan-reconcile.md:7-12`). (c1-c5; OQ5 re-read by c1, c4, c5)

Lane scopes of 1.1 (`planner.md`, lane 1) and 4.1 (`review-plan/SKILL.md`, lane 4; 4.4 is `after: 4.1`) stay disjoint from other lanes. The guard-hook warning lists 2.2 and 4.3 and is complete; 1.1 and 4.1 edit no hook. (c1-c5)

### Findings

- [non-blocking] NB1: S61 breaks the gate `rework` path. The new step 7(b) accepts a divergence only with "a dated user answer in the Ask of record" (P:395). But `planner.md:13` at 08cd789 says "A gate correction amends the plan and gets no Ask of record entry", and a `rework` choice at the plan gate routes the user's corrections straight to the planner (dae `SKILL.md:130`). So a user's own gate correction that moves the plan off the first ask would be blocked as `plan-wrong` on the next round, until the cap. Mid-run new asks (`SKILL.md:156`) and answers to the questions file (3.1) do reach the Ask of record and are fine. A bare `approve` accepts nothing, which looks intended but is unwritten. Fix: 1.1 (owns `planner.md`) changes :13 so a gate correction that changes what is built is appended verbatim to the Ask of record, and 4.1 says in one clause that a bare approve is not an answer. Fix before approval. (c1-08, c2-07, c3-05, c4-06, c5-05; planner.md:13 from c5; re-verified)
- [non-blocking] NB2: dae `SKILL.md:148` and `docs/architecture.md:147` at 08cd789 still say "an unrecorded divergence routes `plan-wrong`", which reads as "a recorded one passes" — the rule S61 removes. No subphase edits :148 (3.2 edits :137, :142, :149), and the documenter list (P:535) does not name architecture.md:147. Fix: add :148 to 3.2 with a grep that "unrecorded divergence" is gone, and add architecture.md:147 to the documenter list. (c1-07, c2-05, c3-04, c4-05, c5-06; re-verified)
- [non-blocking] NB3: "pick" has no bound. P:111 limits questions to a choice "that changes what gets built"; P:112 makes a pick "every value or choice the planner fills in that the user's words do not fix", and 4.1 must "name each pick" (P:396). Read literally this covers every file and helper name, so the drift line cannot be graded. Scope is the user's call (OQ3). (c1-13; c5-26 related; re-verified)
- [non-blocking] NB4: P:63 says both P1 entries "leave `unfinished-items.md`", but neither copy (worktree or 08cd789) has a line for them; the worktree copy mentions them only inside the plan C line, already saying they moved to piece 0. Reword P:63 so a builder does not look for lines that are not there. (c1-28, c4-20; re-verified)
- [non-blocking] NB5: P:67 and P:518 still call the session status page "still open (N4)" and quote the user's ask-back. The user has since decided it separately. The plan builds no session page and 3.3 stays per run, so nothing is contradicted; the wording is stale. (c1-27, c4-21, c5-25; c2-14 agrees no contradiction; re-verified)

### Open questions

- OQ1: Does a `Not planned: S<n> — <reason>` line, or a sync report's `dropped`/`diverged` item, count as a divergence that needs a dated user answer under S61? P:395 limits S61 to "a divergence from the user's words", and c3 reads a `diverged` item as a class of work, not a departure; but neither case is written down, and P:78's "dropped in earlier rounds" cites no user answer in the plan. (c4-07, c1-12, c5-11; c3-08 disagrees on sync)
- OQ2: Live phases 2 and up show the verdict and keep going (P:342, user's Q12 answer). With S61 stricter, a `rejected` verdict is likelier there. Does "keep going" also hold for a blocking `plan-wrong`, or does the planner amend first? (c3-07)
- OQ3: For S62, is a pick every unstated value or choice, or only one that changes behaviour or a value the user would see (the saved example: enemy step 0.1 s to 0.06 s)? (c1-13)
- Carried, untested, already post-landing checks: may the orchestrator write `<run-dir>/asks/<n>.md` (`scope-writes.sh:292-316` does not list it); does any hook refuse artifact-tool calls from the main session. (c1-c5)
- Checked and closed: an adopted older plan that relied on a "deliberate" record re-blocks after its first `plan-wrong` kickback (`build.md:27`); all four members who raised it read this as the intended effect of S61. `adopt` itself is not affected (`plan-lifecycle.sh:525`, `build.md:11`). (c1-10, c3-06, c4-08, c5-08)

## Round 9 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

High-rigor committee round (5 of 5 members). It is a short round, scoped to the edits made after round 8, as the user asked: "approve after one more review of the last edits". Committee files: `.artifacts/committees/review-plan/accepted.md`, `reverify.md`, `claims-c1.md` to `claims-c5.md`. Cites were checked against main at 08cd789.

Structural scripts: `validate-plan.sh` → `OK: plan is structurally valid (15 subphases)`. `plan-lifecycle.sh check --plans-dir project-plans` → `FAIL: unrecognized filename in proposals/: dae-simplify-12-20-26.questions.md`. That FAIL is expected until 2.2 is built (user's choice 12-24-26) and is not counted as a defect. (c1-c5)

### Four questions

- Do we understand the ask: yes. The four 12-29-26 answers are in the Ask of record verbatim (S:214, S:216), and the S61, S62 and S56 rows and their Rounds rows match them (S:277, S:282-283, S:387-389). (c1-c5)
- Is this what was asked for: yes. S61 follows "Save my corrections with my words, like any other answer (Recommended)" and "Yes, each left-out part is put to me as a question (Recommended)". S62 follows "Only choices that change what I get (Recommended)". S56 and 3.4 follow "Stop and ask me (Recommended)" (P:112-114, P:348-351, P:403-404). Two parts are the planner's reading, not the user's literal words: "a bare approve is not an answer" and "an answer already given is not re-asked". Both follow from the answers and contradict nothing. (c1-07, c2-02, c3-01, c4-01)
- Is there drift: no new pick. The edits are consistent across 1.1, 3.2, 3.4, 4.1, 4.4, the spec rows and the Rounds table. Each old text at 08cd789 has an owner: `planner.md:13` belongs to 1.1, dae `SKILL.md:148` to 3.2, `review-plan/SKILL.md:33` to 4.1, and `docs/architecture.md:147` to the documenter list (P:544). A positive-control `git grep` finds no other copy. (c1-c5)
- Is anything asked for missing: one route is unwritten (NB1). (c1-c5; re-verified)

### Checks asked for

- **`Not planned:` quotes:** every quote exists verbatim in the Ask of record: S:59, S:67, S:103, S:132, S:174, S:190 (P:51, P:70-78). Every spec that no subphase proves is on a line. (c1-c5)
- **N4:** the stale wording is fixed (P:67, P:527, S:214). (c1-c5)
- **Lanes:** no two lanes share a file without an `after:` edge.
  - dae `SKILL.md` is edited only by 3.1, 3.2 and 3.3, all in lane 3 and in order.
  - `live.md`, `diagnose.md` and `sync.md` are shared between 3.1 (lane 3) and 3.4/3.5 (lane 5). 3.4 is after 3.1, and 3.5 is after 3.4.
  - `review-plan/SKILL.md` is edited by 4.1 and then 4.4 (after 4.1).
  - `planner.md` is in lane 1 only.

  (c1-c5)
- **Append-only and who writes `spec.md`:** no collision. A gate correction is a new dated entry appended at the end, the planner writes it, and the orchestrator writes only the ask file (P:114, P:272). (c1-c5)
- **Deadlock:** none.
  - A plan-less run has no plan check.
  - An adopted plan is not re-checked (S:152; `plan-lifecycle.sh:525`).
  - A diagnose report has no `Not planned:` lines.
  - A planner that cannot ask returns `needs-input` with its questions file, and the caller asks the user (P:113, P:272).
  - A missing answer becomes a question for the user, not a stop.

  (c1-c5)
- **Guard-hook list:** complete. Only 2.2 (`plan-lifecycle.sh`) and 4.3 (`validate-report.sh`) edit hook scripts. (c1-c5)

### Findings

- [non-blocking] NB1: no subphase owns how a gate correction reaches the planner word for word.
  - 1.1 has the planner append a gate correction to the Ask of record verbatim (P:114), and 4.1 counts it as a dated answer (P:403).
  - At 08cd789, `rework` "collects the user's corrections and routes them to the warm planner" (dae `SKILL.md:130`). The sync confirm gate says "corrections → message the warm planner" (`sync.md:11`).
  - 3.1's step copies "each answer" into the ask file and sends its path (P:272). It does not name gate corrections, and no subphase edits `:130` or `sync.md:11`.
  - Risk: a paraphrased correction would be saved, which is the failure S61 exists to end.
  - Fix: add one clause to 3.1. A correction given at a plan gate (`rework`) or at the sync confirm gate is copied verbatim into the run's ask file, and its path goes to the planner, the same as an answer.

  (c1-16, c2-14, c3-13, c4-14, c5-09; re-verified)
- [non-blocking] NB2: 4.1 says each `Not planned:` line "needs a dated user answer" (P:403) but not what a missing answer does. Fix: add the clause the departure sentence already has ("blocking `plan-wrong`, or an open question when unsure"). (c1-19; re-verified)
- [non-blocking] NB3: several `Not planned:` lines cite "One small PR per piece (Recommended)" (S:132). That quote settles that each piece is its own PR, but not which piece each spec goes to. "As listed" (S:103), "The closed shell next, then the one-file plan" (S:174) and the Rounds rows (S:341-368) settle that. The lines are settled. Optional fix: cite the direct answers beside the quote. (c1-06, c2-07, c3-09, c4-08, c5-11)

### Open questions

- OQ1: Sync reports. 4.4 needs a dated answer for each `dropped` or `diverged` item (P:487). 3.1 puts answers in the sync request's ask file (P:272), and 3.5 hands that file to `review-plan` (P:369). 4.4 does not say the reviewer reads answers from there. There is also no rule that the confirm-the-diff gate skips items already answered, so the user could be asked about the same item twice. (c5-14, c2-17; re-verified)
- OQ2: Does a spec already marked `dropped` by a dated Rounds row count as the dated answer for its `Not planned:` line? P:403 does not say. This plan passes either way. (c2-21)
- Rejected after re-verification: "`plan-lifecycle.sh:371` is one line off". At 08cd789, :371 is the allow-list `case` line, so P:224's cite is correct. (c4-16)
