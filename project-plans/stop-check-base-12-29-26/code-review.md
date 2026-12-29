# code-review

## Round 1 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

Reviewed `git diff 85bcc11..fc5d61a` (rigor low, solo). `HEAD` is `fc5d61a`, the tree was clean before this report.

Tests: cited the integration-pass record in the progress log `Tests` section (23 files, pass, `@ fc5d61a`). `fc5d61a..HEAD` is empty, so no test was run. Ran the branch's own `check-diff-hygiene.sh --base 85bcc11 --scope all --repo-dir <parent>`: OK, plus the three expected README warnings.

Verified:
- Every built subphase (1.1 to 3.4) is in the diff. S1 to S13 and S16 to S21 have code or text and a test or check. S14 was done outside the build; only the progress log records it. S15 is dropped.
- `workflow-diff-check.sh`: two relaxations, both planned (look-only sessions are skipped; with no resolvable base, committed files are not listed and there is no `main` fallback).
- `scope-writes.sh`: one new refusal (changelog outside docs, lanes) and one new allowance (`asks/<n>.md`, linked parent worktree, orchestrator role, no `agent_id`). Nothing wider. In a marked main checkout the older `scratch` role already allows any writer under `.artifacts/`.
- `check-diff-hygiene.sh`: adds the `docs` scope. Attribution and comment checks are unchanged; an empty diff under `all` now also runs the doc listing and still exits `0` when it succeeds.
- Existing test files only gain lines. Comment budget passes.
- 3.4 also adds the test-picker saved item, which the user's plan-gate answer asked for. The two taken entries are still in `unfinished-items.md`, owed at the saving step.

### Findings

- [non-blocking] `agent-agnostic/skills/review-pr/SKILL.md:36`: the doc-file scan has no `--repo-dir <parent-worktree>`, unlike `verify-run-scope.sh` in step 3, which takes the worktree. The script defaults to `.` (`check-diff-hygiene.sh:25`). Run from a clean main checkout it prints "nothing to scan", exits `0`, and reports no rejected file (`:81-88`, `:338-340`), so the S18 finding at the PR review can be silently missed. The `gh pr ready` guard passes `--repo-dir`, so the flip is still refused. Lane l2 noted the standalone case. Fix: add `--repo-dir` to that line.
- [non-blocking] `agent-agnostic/hooks/check-diff-hygiene.sh:105-112`: the "file already on the base" skip resolves only `CLAUDE_BASE_BRANCH`, with `--root` set to the worktree. It reads no run `- Base:` line, unlike `workflow-diff-check.sh:67-85`. Two cases go wrong: a run started with its own `--base`, and a base set only in an untracked `.claude/settings.local.json` (absent from a lane worktree). In either, a base-sync lane can be rejected for a real doc file that came in from its base, against S19. Read from the code, not run. This repo sets its base in the tracked `settings.json`, so it is not hit here. Fix: resolve the base the way `run_base` does, or take it from the parent's progress log.
- [non-blocking] `agent-agnostic/hooks/workflow-diff-check.sh:67-85` repeats the base lookup of `dae_base_merge_running` in `dae-run-detect.sh` (the `- Base:` read, then the resolver). One shared function there would also serve the finding above. Lane l1 noted it.
- [non-blocking] `agent-agnostic/hooks/check-diff-hygiene.sh:345-348`: a docs-only failure, including `--scope docs`, still prints "Rules: no-attribution-trailers, minimal-code-comments" and the attribution and comment advice before the docs line. The reader is pointed at rules that did not fail.
- [non-blocking] `tests/changelog-in-docs.test.sh:2`: the header and the `[RED]`/`[GREEN]` labels describe the state before the change. After the merge they are stale.

### Open questions

- none

## Round 2 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 4
```

Judged only `git diff fc5d61a..da54aa5` (rigor low, solo), against Round 1 findings 1 and 2 and plan 2.4. `HEAD` is `da54aa5`.

Tests: cited the progress log `Tests` record `@ da54aa5` (`docs-outside-root` 130, `docs-outside-root-handoff` 27, `check-diff-hygiene` 52, `pr-ready-hygiene-guard` 671, `review-gates-spec`, `neutral-wording` 68; pass). `da54aa5..HEAD` is empty, so no test was run.

Round 1 findings:
- 1, fixed. `review-pr/SKILL.md:36` now passes `--repo-dir <checkout of the reviewed branch>`, the parent worktree when there is a run dir. With no checkout, the round must say the scan was not run.
- 2, fixed. `run_base` (`check-diff-hygiene.sh:47-66`) reads the run's `- Base:` line, then the resolver with the main checkout as root. New cases in `tests/docs-outside-root.test.sh` cover both Round 1 situations, the log winning over settings, and a lane edit after the merge still being rejected.
- The skip itself is unchanged: a file is skipped only when its `HEAD` entry is identical to the copy on the resolved base (`check-diff-hygiene.sh:298-300`). Settings in the lane worktree no longer choose that base.

### Findings

- [non-blocking] `agent-agnostic/hooks/check-diff-hygiene.sh:48-49`: new with this fix. A lane's own `.artifacts/progress-log.md` is read before the parent's. `workflow-diff-check.sh` and `dae_base_merge_running` read only the parent's. The builder branch of `scope-writes.sh:217-245` does not refuse that path to the Write tool, and the file is gitignored. A lane that wrote `- Base: <its own branch>` there would have every doc file it changed skipped at its exit check. The shell guard refuses shell writes to it. The review-pr scan and the `gh pr ready` guard run from the parent, so they still reject. This takes a deliberate write; the old code had a similar route through the lane's own `.claude/settings.local.json`. Read from the code, not run. Fix: in a `-l<n>` worktree read the parent's log, never the lane's own, and add that case to the test.
- [non-blocking] (Round 1 finding 3, open for known issues) The base lookup now exists three times: `check-diff-hygiene.sh:46-66`, `workflow-diff-check.sh:67-85` and `dae-run-detect.sh`. The known-issues entry should say three.
- [non-blocking] (Round 1 finding 4, open for known issues) `check-diff-hygiene.sh`: a docs-only failure still prints the attribution and comment advice.
- [non-blocking] (Round 1 finding 5, open for known issues) `tests/changelog-in-docs.test.sh:2`: header and `[RED]`/`[GREEN]` labels are stale after the merge.

### Open questions

- none
