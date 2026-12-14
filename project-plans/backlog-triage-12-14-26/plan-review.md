# backlog-triage-12-14-26.plan-review

## Round 1 — 12-14-26

```
verdict: rejected
next: plan-wrong
blocking: 3
non-blocking: 4
```

### Structural
- validate-plan.sh: OK, plan is structurally valid (42 subphases). plan-lifecycle.sh check on the plans dir: OK, layout conformant. Check 12 of the planned validator (guard-hook warning) was hand-checked against this plan's own warning block: every hook-editing subphase is listed and every listed ID exists.

### Findings
- [blocking] 7.3 closed-lane backstop contradicts how builders write their run-dir files. The backstop denies any Write-family call by builder/coder/contract-tester whose target is not under a lane worktree root. But a builder writes its own contract and exit report into the PARENT worktree's run dir (`<parent>/.artifacts/contracts/l<n>.md`, `reports/l<n>-exit.md`; run-artifacts rule; scope-writes.sh:282 handles exactly these paths by lane binding). As worded, the backstop denies both, so no builder could hand back. 7.3 must carve out the bound lane's own two files, and its acceptance must include "builder writes its own contract and exit report: allowed".
- [blocking] 6.2 file scope omits `agent-agnostic/skills/dae/build-dispatch.md`, which still says `--worktree none` at line 9. 6.2's acceptance greps all of `agent-agnostic/skills/dae` for the string and expects nothing, so it cannot pass from the listed scope. build-dispatch.md is edited later by 6.5 (same lane): add it to 6.2, or move the line removal into 6.5 and adjust the acceptance.
- [blocking] 6.3 acceptance (every `plan-lifecycle.sh promote` hit under `agent-agnostic/skills` carries `--commit`) also hits `agent-agnostic/skills/review-plan/SKILL.md:50`, which is not in 6.3's scope (6.4 edits that file later, so 6.3 would fail its own acceptance). Add review-plan/SKILL.md to 6.3, or narrow the grep.
- [non-blocking] `worktree-modes.md` is in the repo-wide hit list for `set-role`/`dae-role` but is assigned to 6.2 only for the none section; 7.7's scope does not list it. Confirm 6.2's rewrite removes those mentions or add the file to 7.7.
- [non-blocking] 7.1 removes none-mode branches, but `--worktree none` also appears in comments at scope-writes.sh:31,90,170,185 and parent-tree-guard.sh:170,185. S24 says gone from the hooks. Add a grep to 7.1's acceptance.
- [non-blocking] A3 (`PostToolUseFailure`) is cited only from `docs/reports/last-5-plans-landed-09-01-26.md:282`; nothing in the repo uses it. The plan has the 9.1 builder confirm it and drop the bullet if absent, but S20 names that event. Say what happens to that S20 clause if dropped (mark it dropped with a Rounds row).
- [non-blocking] DP-1: the user asked for "a no push to main or dev directly skill"; the plan builds a rule clause plus a guard and records why. Recorded, reasoned departure, not a silent inversion, but the user must pick at the gate. Same for DP-6 (yellow cannot be produced by chat markdown) and DP-4 (loosens four commands the auto-mode deny list blocks today; keep it an explicit authorization choice in the 6.4 gate question).

### Verified
- plan-lifecycle.sh:132-144: every value flag does `shift 2` with no value check (spins on a trailing flag). workflow-setup.sh:101-104 same (also the set-role root flag at :75).
- confirm-record.sh:23-24 exits when `tool_input` has an `answers` key, as 5.1 states.
- branch-squash-guard.sh header and :347-366: Mode B allows pushing main, Mode A denies unless hotfix; matches 2.2.
- cleanup-merged/SKILL.md step 2 runs the remote branch delete itself; settings.json deny list holds the four delete patterns; matches 2.5/9.1.
- `.agents` is a symlink to `.claude`; `.claude/skills` holds only push-main; matches 2.4.
- install-caveman.sh `setup_ran()` checks a dict `modules`; matches 8.3.
- pixel-art-review worktree exists with the untracked proposal (`??`); matches 1.1. The three proposals and the deep-analysis plan-review exist in proposals/; 9.3 targets are real.
- `--worktree none` sits at SKILL.md:142, build.md:33, build-dispatch.md:9; dae-role/set-role hits are in smart-test, scope-writes, parent-tree-guard, workflow-setup, resolve-scratch, dae skill files, documenter.md and the listed tests, matching 7.5-7.7.
- Lane disjointness: no file appears in two lanes without an `after:` edge (checked smart-test.sh, workflow-setup.sh and its test, scope-writes/parent-tree-guard and tests, dae SKILL.md/build.md, builder.md, plan-lifecycle tests; hook-registrations only in 9.1).

### Open questions
- cleanup-merged/SKILL.md: the plan says a later line states `-d` not `-D`, contradicting step 2. Not observed in the part read (UNCERTAIN); the 2.5 builder should re-read the file.
- Observed while reviewing: the installed pr-ready-hygiene-guard blocked a plain `cat >>` heredoc whose text contained the words "pr" and "ready" near each other, which is item 12's false positive (live evidence for 4.3).

## Round 2 — 12-14-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 3
```

### Structural
- validate-plan.sh: OK, plan is structurally valid (42 subphases). plan-lifecycle.sh check project-plans: OK, layout conformant.

### Round 1 fixes
- 7.3 carve-out: fixed. The bound builder's own contract and exit report in the parent run dir stay allowed, and the acceptance tests it. Matches scope-writes.sh:273-300 (lane binding check on `lanes/l<n>.agent`).
- 6.2 scope: fixed. build-dispatch.md is now in scope. Ran the 6.2 grep: every hit is in the four listed files (SKILL.md:27,142; build.md:33; build-dispatch.md:9; worktree-modes.md:13).
- 6.3 scope: fixed. review-plan/SKILL.md is in scope. Ran the grep: hits are live.md:40, diagnose.md:15, build.md:19, review-plan/SKILL.md:50, SKILL.md:146, all in scope.
- 7.1 grep acceptance: added. Ran it: it returns exactly the six comment lines the plan names.
- A3/S33: handled. S33 is split out; the plan says it is dropped with `mark-spec.sh dropped S33` plus a Rounds row if the event is absent. `PostToolUseFailure` still appears in the repo only at docs/reports/last-5-plans-landed-09-01-26.md:282.
- cleanup-merged contradiction: now VERIFIED. SKILL.md:29 prescribes `git branch -D` for squash merges and :42 says "`-d` not `-D`".

### Findings
- [blocking] 2.4 acceptance cannot pass from its own file scope. It expects `grep -rn 'push-main'` outside `project-plans/`, `docs/` and `.git/` to return only branch-squash-guard.sh verb uses, or nothing. I ran that grep. It also returns `agent-agnostic/AGENTS.md:203` ("this repo's `push-main` runs it directly"). That file is owned by 9.2, which runs long after 2.4, and 2.4's scope does not list it. Same defect class as round 1's 6.2 and 6.3. Add `agent-agnostic/AGENTS.md` (line 203) to 2.4, or exempt it in 2.4's acceptance. The other hits are in scope: README.md:170, sync-install.sh:8, the push-main skill and its test (deleted), source-push-sync.md. branch-squash-guard.sh:58 also matches, and the acceptance already allows it.
- [non-blocking] 7.7 acceptance reads "`grep -rn 'set-role\|dae-role' agent-agnostic` returns only test fixtures that assert absence". `agent-agnostic/` holds no tests, so it must return nothing. Today it also hits hook comments outside 7.7's scope: scope-writes.sh:167,184,188; parent-tree-guard.sh:68,82,167,184,188; resolve-scratch.sh:124-138; workflow-setup.sh header lines. 7.3 and 7.6 will probably reword these as a side effect, but neither acceptance says so, and 7.6 only says "update the comment". Add the same grep, limited to `agent-agnostic/hooks`, to 7.3 and 7.6, or state that 7.7 expects an empty result.
- [non-blocking] 6.3 acceptance says every `plan-lifecycle.sh promote` hit shows `--commit`. Two hits, live.md:40 and SKILL.md:146, have no `<proposal-path>` argument (the text is "`plan-lifecycle.sh promote`, then ..."). The change text says "`promote <proposal-path>` becomes ... `--commit`", which does not describe them. Say that those two prose mentions also gain `--commit`.
- [non-blocking] Decisions still standing for the user at the gate, all recorded and reasoned, none a silent inversion: DP-1 (rule and guard in place of a skill), DP-4 (moving four remote-delete patterns from `deny` to `ask`) and DP-6 (yellow text cannot be produced in chat markdown). Keep DP-4 as its own authorization choice in the 6.4 gate question.

### Verified
- Spec diff: S1-S33 each trace to a subphase `Specs:` line, and the plan states `Not planned: none`. The S20/S33 split is recorded in the spec's Rounds table. The Ask of record entries are verbatim and dated.
- Lane disjointness re-checked after the edits: 6.2 now touches build-dispatch.md, and 6.5 edits it later in the same lane (after: 6.4). Lane 5 is serial through 6.2-6.5. smart-test.sh (4.4 then 7.5) and workflow-setup.sh (3.1/3.3 then 7.6) are ordered by `after:` edges.
- The guard-hook warning block lists every hook-editing subphase and every listed ID exists in the syllabus.

### Open questions
- None blocking. A1, A2, A3, A5 and A6 stay unobserved assumptions with post-landing checks and a degrade path.

## Round 3 — 12-14-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Structural
- validate-plan.sh: OK, plan is structurally valid (42 subphases). plan-lifecycle.sh check project-plans: OK, layout conformant.

### Round 2 fixes
- 2.4 scope: fixed. I ran the acceptance grep. Every hit is in 2.4's scope or cleared by 2.2: README.md:170, sync-install.sh:8, agent-agnostic/AGENTS.md:203 (now listed), source-push-sync.md:6-7, the push-main skill and test (deleted), branch-squash-guard.sh:58 (2.2). The `no PRs` grep returns only source-push-sync.md:6 and the skill.
- 7.7 grep: fixed. It now lists eleven files and states which earlier subphase clears each hook file. Ran it: exactly those eleven files. 7.3, 7.5 and 7.6 each carry their own hook grep.
- 6.3 prose mentions: fixed. Per-occurrence grep shows five hits (live.md:40, SKILL.md:146, diagnose.md:15, build.md:19, review-plan/SKILL.md:50), all in scope. `--commit` count is 0 today, so the check can fail.
- Other sweeps re-run: 6.2 hits are all in its four files; 7.1 returns the six named comment lines; 9.2 returns only AGENTS.md:203, removed by 2.4; 2.2 returns branch-squash-guard.sh:15 and :58.
- Tests naming `dae-role` or `set-role` are all covered: none-mode-marker (7.1 delete), push-main test (2.4 delete), builder-launch-guard, scope-writes, parent-tree-guard (7.1/7.3), smart-test-role-scope (7.5), workflow-setup-reuse (7.6), l6-role-escalation (7.8). resolve-scratch-marker only asserts `dae-role` is absent, so "passes unchanged" holds.

### Findings
- [non-blocking] 6.3 acceptance's first grep counts `promote <word>`, which also matches "promote" in prose with no argument, so the two counts equal only once all five hits gain `--commit`. This is the intended result, but `<[a-z-]+>` would not match a bare prose "promote" with no `<...>`; the builder should read the hits, not rely on the count alone.
- [non-blocking] 8.1 and 9.1 still depend on A3 (`PostToolUseFailure`). The plan says S33 is dropped with a Rounds row if absent. That is a recorded path; nothing to fix.
- [non-blocking] Gate decisions the user must make, all recorded and reasoned: DP-1 (rule and guard instead of a skill), DP-4 (four remote-delete patterns from `deny` to `ask`, a separate authorization choice), DP-6 (yellow text cannot be produced in chat markdown), DP-11 (confirm or strike 6.1). The guard-hook authorization question comes first.

### Verified
- Spec diff: S1-S33 trace to subphases; `Not planned: none`; the S20/S33 split is recorded in Rounds.
- Lane disjointness holds with the `after:` edges (smart-test 4.4 -> 7.5; workflow-setup 3.1/3.3 -> 7.6; dae build.md/SKILL.md/build-dispatch.md serial within lane 5, then 7.7).
- The warning block lists every hook-editing subphase.

### Open questions
- None blocking. A1, A2, A3, A5, A6 stay unobserved assumptions with post-landing checks.
