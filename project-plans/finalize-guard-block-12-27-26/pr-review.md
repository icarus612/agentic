# pr-review

## Round 1 — 12-28-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
base: 022cd2abeb025908170ab2a87d4ee291ded34fab
head: 7104e8b54c2cc6d005b35485e25322cf7984e213
```

Severity profile: none supplied; default policy applied.

Evidence:
- Diff: `git diff main...HEAD`, 13 files, head 7104e8b (contains origin/main 022cd2a).
- `verify-run-scope.sh`: `OK: all 13 changed files claimed by 4 exit report(s) or harness-owned` (no UNCLAIMED lines).
- `check-unfinished.sh`: `OK: 0 dropped, 0 saved, 0 declined`.
- Tests (test-scope reuse): newest green records are at 7104e8b = HEAD, so the diff since the record is empty and nothing was run. Cited: `plan-lifecycle.test.sh` 117/0, `parent-tree-guard.test.sh` 129/0 (sealed runner), `art-approval-guard.test.sh` 269/0. No probe scripts were written or run against any guard.

### Findings
- [non-blocking] `project-plans/finalize-guard-block-12-27-26/spec.md` S5 (set `met`) rests on wording in `agent-agnostic/skills/dae/SKILL.md` (Ship bullet) and `agent-agnostic/skills/document-local/SKILL.md` step 2 only. No test reads the new wording (the wiring tests cited in the changelog, `dae-spec-wiring` 53/0 and `test-scope-wiring` 115/0, are not in this diff), and the plan's "dry walk" acceptance was not run. The spec's own Rounds row says the real finalize walk shows only at the next run with such a row. Suggest listing it as a post-landing check; it does not bar the merge.
- [non-blocking] `docs/changelog` (12-28-26 Tests bullet) lists `parent-tree-guard-run-record` 11/0, `dae-spec-wiring` 53/0 and `test-scope-wiring` 115/0. The progress log records no run of these at 7104e8b; they come from lane exit reports at earlier heads. The wiring files did not change after a82e792, so the numbers are probably still right, but they are not tied to the head.

### Docs claims checked against code
- "A denied plans-dir change is forgotten once the path is gone or has the same bytes as HEAD": matches `path_equals_head` and `clear_resolved_denies` in `agent-agnostic/hooks/parent-tree-guard.sh`; `ledger_verdict` reads only lines after the last `clear <path>` (`ledger_tail`).
- "Hiding a file from git does not clear it": `path_equals_head` reads the real file and the HEAD tree, never `git status` or index flags; cases 86-90 cover hide/unhide, other path, rename, deletion, stash.
- "Mode-only change or a symlink with equal text counts as back at HEAD": true of `hash-object` comparison; listed under Still open in `docs/known-issues.md`. Also true: unused status argument, forged `clear` line possible, post-gate commit not re-reviewed.
- `plan-lifecycle.sh` `need_value` now refuses a next word starting with `--` for all eight value flags; matches the changelog and S4. Orchestrator and unknown roles keep their denial (the role check is unchanged).
- `docs/pipeline.md` diagram and ledger paragraph match the dae Ship wording.

### Open spec rows
- None. S1 to S6 are all `met`, so `plan-lifecycle.sh archive --commit` at finalize needs no `--force-incomplete`. No row exists that only this gate can prove, so the new post-gate documenter pass is skipped for this run. S5 is the one row whose `met` is not a walked result (see first finding).

### Unfinished items
- `docs/known-issues.md`: forged `clear` line (ledger not protected by name), post-gate documenter commit not re-reviewed, symlink/mode compare, unread status argument, no rename-source case. Reviewer-raised, not asked for by the user; recorded as limits.
- `project-plans/proposals/unfinished-items.md`: the run-scope CHANGELOG false flag (user: "Save it; fix it with the next small agentic bug run (Recommended)"), saved as one line, this run's own.

### Open questions
- None.
