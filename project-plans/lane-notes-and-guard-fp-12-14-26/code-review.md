# code-review

## Round 1 — 12-15-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] S15 (docs/pipeline.md, docs/conventions.md, docs/changelog, docs/known-issues.md) has no diff yet; `git grep notes -- docs` finds no notes-folder text. Expected to land in the record stage (plan phase 4); the documenter must cover it, including the three known-issues gaps.
- [non-blocking] Unverified: the subagent PostToolUse Bash payload carries `tool_input.command` and the subagent's own `cwd` (plan risk, post-landing check 2). If false, the named-worktree scan in parent-tree-guard.sh:`scan_named_parents` silently does nothing.
- [non-blocking] l4 saw an unconfirmed report from l3 that running `bash tests/parent-tree-guard.test.sh` is blocked by lane-artifact-shell-guard on "progress-log.md" text. Not reproduced; no fix needed in this run.

### Open questions

- None blocking.

### Verified

- HEAD is 60ee725, the commit the l4 integration record names; no tests re-run (test-scope reuse). Cited: l4 17-file affected-only record, all pass; parent-tree-guard 98 passed; shellcheck -S error on the 3 hooks pass.
- 1.3 doc edits checked against real files: run-artifacts.md has the `notes/<lane-id>/` bullet (writer = bound agent via Write, shell denied, readers, never committed, removed with worktree, not under Files touched, not exit-report evidence); builder.md phase 1 says read `after:` lanes' notes and write own with Write only; build-dispatch.md names `<run-dir>/notes/l<n>/` beside the two lane files. All match the exit report (S5, S6).
- scope-writes.sh (S1-S3): notes regex runs after `realpath -m`, requires l<n>/ plus a file; run dir must be a linked parent worktree, agent_type builder, binding check unchanged. Bare notes/l<n>, notes/<non-lane>, other roles all fall to existing denies; `..`/symlink to lanes/*.agent judged by resolved path.
- lane-artifact-shell-guard.sh (S4): `notes/l\d+/.+` added to TARGET, VAR_BROAD, VAR_BROAD_ARTIFACTS; `notes/` to TEXT_TARGET. Reads are untouched.
- parent-tree-guard.sh (S7-S13): cwd scan refactored into scan_root; planner/documenter naming W credit only (no deny, no ledger deny); orchestrator (no agent_type) judges W in full; other roles skip; names_path enforces path boundary for abs, ~/ and $HOME/ forms; unreadable command or no python3 returns without change. Existing deny wins in ledger_verdict (S10).
- No duplication of existing helpers found; shared helpers unchanged (case 19 passes).
