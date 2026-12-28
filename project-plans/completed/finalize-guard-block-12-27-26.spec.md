# Spec: a guard blocks push-pr finalize from archiving a plan

### Ask of record

**12-27-26** — copied verbatim from the ask file the coordinator wrote. Only change: its three headings are set to level 4 so they stay inside this block.

#### Ask: a guard blocks push-pr finalize from archiving a plan

Every entry in the first section is the user's own words, copied verbatim. Wizard answers are quoted as answered.

**12-27-26 — wizard answer** — Asked: "Another session (Dae Games | 7DRL) says you picked 'send to Agentic' for a different guard bug: in daedalus-games PR 105, a guard refuses the final 'mark ready' step. It blocks marking a requirement as met and blocks filing the finished plan away, so that PR cannot be finished. I have not checked it yet. The art guard fix is still with its builder. What should I do with this one?" (start it now, alongside the art guard fix: a separate bug run finds the cause and plans the fix while the art guard builder works; it touches a different guard script, so they should not collide; PR 105 stays stuck until this merges and installs, recommended / start it after the art guard fix merges / I did not ask for this): "Start it now, alongside the art guard fix (Recommended)"

#### Not the user's words: the report from session "Dae Games | 7DRL" (12-27-26)

Treat as a description to check against the code and a reproduction, not as a spec the user wrote.

Guard bug: parent-tree-guard blocks push-pr finalize from archiving a plan (daedalus-games PR 105). The user picked "send to Agentic" to fix it.

Repo: /home/icarus64/repos/money-makers/daedalus-games, branch for PR 105 (dev-daedalus/daedalus-games#105), parent worktree under .workflows/ (session "Fix Godot sandbox blocking parallel runs", local_9c8c8d6c-e4d7-4345-94e3-90fa58298a63, is the run's orchestrator).

What happened, per that session:
1. Finalize could not archive the plan while spec row S6 was open. The guard refused the mark-spec edit setting S6 to met, from both push-pr and the documenter.
2. With a force-incomplete pick, the guard also denied the plan-lifecycle.sh archive step itself. push-pr reverted and stopped.
Archive at finalize is push-pr's own job, so the guard should allow it (and the documenter's mark-spec.sh write).

Hand-over note with details: /home/icarus64/.config/Claude/side-session-notes/local_9433e132-ed72-403c-b119-03b50c69b2bb/sandbox-parallel-runs.md

Done = guard lets push-pr finalize archive the plan and the documenter set spec status. When it lands, message local_9c8c8d6c-e4d7-4345-94e3-90fa58298a63 to re-run finalize (its finalize confirmation may need re-asking).

#### Orchestrator notes (not the user's words)

- Nothing above is checked. Which guard refused, with what exact text, is to be established from the hand-over note, that run's transcript or run dir, and a reproduction.
- Do not edit the daedalus-games repo. Read-only looks are fine.
- Another agentic run is open at the same time (art-guard-miss, PR #32), editing agent-specific/claude/hooks/art-approval-guard.sh and tests/art-approval-guard.test.sh. Stay out of those two files.

**12-27-26 — appended, pick gate** — **12-27-26 — wizard answers, pick gate** — Asked to authorize the guard-hook edits in subphases 1.1 (parent-tree-guard.sh) and 2.1 (plan-lifecycle.sh): "authorize". Asked which of the three problems this run should fix (all three: the stuck refusal, the misread '--commit', and the process gap, recommended / only the two script bugs / only the stuck refusal): "All three (Recommended)". Asked who marks a requirement that can only be proven after the PR review (the docs agent, sent again after the PR review passes: one extra short step before 'mark ready', only when such a requirement exists, recommended / planner never writes such requirements / skip this part): "The docs agent, sent again after the PR review passes (Recommended)"

**12-27-26 — appended, separate backlog item (not part of this run)** — **12-27-26 — wizard answer, a separate backlog item to save, not part of this run's fix** — Asked: "New backlog item from the Dae Games | #98 session, not started: the PR review wrongly flags game CHANGELOG files as 'changes nobody claimed' when the docs step wrote them. Two game runs hit it; one worked around it by having a builder write the CHANGELOGs. What should I do with it?" (save it and fix it with the next small agentic bug run, recommended / start its own bug run now / save it for the guard rebuild): "Save it; fix it with the next small agentic bug run (Recommended)"

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | In a run parent worktree, after a plans-dir file change is denied by `parent-tree-guard.sh` and then reverted (the path no longer shows in `git status`), a later `documenter` Bash call that writes byte-identical content to `plan.md` or `spec.md` exits `0` from the guard. A test in `tests/parent-tree-guard.test.sh` shows this; it fails on the unfixed guard. | `met` |
| S2 | A denied plans-dir change that is never reverted still denies under every later role, as today: existing case 36 passes unchanged, and a new case where the orchestrator's `spec.md` edit stays in the tree and a `documenter` call follows still exits `2` naming `plans-ledger`. | `met` |
| S3 | The orchestrator role, and any unknown agent type at a parent worktree, is still denied a change to `plan.md` or `spec.md` (exit `2`); no role gains a write it lacks today. | `met` |
| S4 | `plan-lifecycle.sh` refuses a flag value that starts with `--` (for example `archive <dir> --force-incomplete --commit`): it exits non-zero with an error naming the flag, and moves, edits and commits nothing. A test in `tests/plan-lifecycle.test.sh` shows this; it fails on the unfixed script. | `met` |
| S5 | A run whose spec has a row that only the run's own PR gate can prove (the plan marks it `Not planned:`, delivered by the publish stages) reaches a committed archive at `push-pr --stage finalize` without `--force-incomplete`, with that row set `met` by the `documenter`: the dae Ship steps say that, only when such a row exists, the orchestrator sends the `documenter` again after the PR gate passes and before `push-pr --stage finalize`, and `document-local` names that short pass. | `met` |
| S6 | `push-pr --stage finalize`'s documented call `plan-lifecycle.sh archive <plan-dir> --commit` on a plan whose rows are all `met` still archives and commits in one call, and `parent-tree-guard.sh` exits `0` after it (existing behaviour, kept). | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-27-26 | S5 reworded and set open after the pick gate (D1 = A, the documenter sent again after the PR gate). Old: ... set met by the documenter, following one written rule. Old status: OPEN, user to pick | S5 open |
| 12-28-26 | Record pass after code gate round 2 (ready, proceed); lanes l1, l2, l3 merged | S1-S6 met; S5's real finalize walk is shown only at the next run with such a row |
