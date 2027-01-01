# pr-review

## Round 1 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
base: 524f5a8a97a22e4a52d827b57c3dc9613e2f10a6
head: 834bcf4a2ba6e84245afeeac1ab397609dbd285d
```

Reviewed `origin/main` (524f5a8) to `834bcf4`, draft PR 39. Solo, rigor low. Severity profile: none.

### Tests

Cited, nothing run: `ran: integration pass, 43 test files @ 56a306b -> pass` and `ran: pick-tests.py --since 56a306b, 17 test files @ 49516fa -> pass`. `pick-tests.py --since 49516fa` picks no test (`skipped: docs/ and project-plans/ (10 files) -> docs and plans pick no tests`). Nothing was tried live: no artifact database, no publish, no phone view, no popup-free save.

### Checked

- `verify-run-scope.sh`: `OK: all 26 changed files claimed by 4 exit report(s) or harness-owned`.
- `agent-specific/claude/settings.json`: the only change is the authorized allow line (and the comma before it).
- No file under a `hooks` path changed.
- This repo: `.claude/settings.json` has no `CLAUDE_STATUS_PAGE`, and the diff adds no page link or "Agent work page" line to a readme.
- l4 fixes (`49516fa`): `status-page` header is `model: sonnet`; the current Claude Code docs say a skill Claude runs itself keeps the session's model. The diagnose ask-file wording now matches the ask-file rule.
- `page.html` database calls match the `db` capability at contract 0.2.114; no `innerHTML`.
- Specs: every `met` row (S1 to S11, S14, S15, S19) has code in the diff; live behaviour is left to Post-landing checks. Every `dropped` row has a Rounds row and a saved entry.
- `unfinished-items.md`: adds five lines, all this run's (S12, S13, S16, S17, S18); the taken 12-28-26 line is gone at HEAD.
- Commit messages in the range carry no attribution marker.

### Doc files outside the docs root

`check-diff-hygiene: OK - no doc files added or changed outside the docs root`

- WARNING: real doc file outside the docs root (not blocking): agent-agnostic/hooks/README.md
- WARNING: real doc file outside the docs root (not blocking): tool-based/confluence/ci/README.md

No `## Docs to move` path to check.

### Unfinished items

`check-unfinished.sh`: `OK: 5 dropped, 5 saved, 0 declined`

- none

### Findings

- [non-blocking] `agent-agnostic/skills/dae/scripts/save-setting.sh:26-29` — in a git submodule the script says it saved, but the value is never read. `git worktree list` names `<super>/.git/modules/<name>` there, the line 28 check passes, and the file is written to `<that dir>/.claude/settings.local.json`. Reproduced on a throwaway repo: exit 0, then `resolve-config.sh CLAUDE_STATUS_PAGE --root <submodule>` gave `unset`. dae would ask again on every run. A `--separate-git-dir` checkout has the same shape (not tried). Fix: also refuse unless `git -C "$main" rev-parse --is-inside-work-tree` prints `true` (it prints `false` in that directory), or find the checkout another way.
- [non-blocking] `agent-agnostic/skills/status-page/SKILL.md:61` — `parts[]` is "the paths the run changes", without saying repo-relative. Overlap compares whole path segments, so a session that writes absolute worktree paths (use by hand) never matches another run (S6, S7). Fix: say "paths relative to the repo root".
- [non-blocking] `docs/known-issues.md:606` and the `**Status.**` line under that section — the rewritten "artifact-tool calls" question is still counted among the three that the `dae-simplify` post-landing checks cover. That check (`project-plans/completed/dae-simplify-12-20-26.md:582`) tests the per-run progress page, which this PR removes. This plan's post-landing checks cover the question now. Fix: say so on the line.

### Open questions

None.
