# pr-review

## Round 1 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
base: 85bcc11e9e2af9d7ffb98803c89128695e4b0f3a
head: 6444b40a54b10bb5fe9268e538d008de9b79838a
```

Reviewed `git diff origin/main...bug/stop-check-base` (31 files), PR #35 (draft, no CI checks, no comments). Rigor low, solo. No severity profile was supplied. Spec of record: `spec.md` and `plan.md` in this dir.

Scripts run:
- `verify-run-scope.sh` (installed copy): `OK: all 31 changed files claimed by 4 exit report(s) or harness-owned`.
- `check-unfinished.sh` (this branch's copy): `OK: 1 dropped, 0 saved, 1 declined`.
- **The new doc-file scan was not run in this review.** A guard refused the command (`bash <worktree>/agent-agnostic/hooks/check-diff-hygiene.sh --base origin/main --scope all --repo-dir <worktree>`): `lane-artifact-shell-guard: BLOCKED - shell write to the run progress log`. It was not reworded or retried. The last scan on record is code review round 1 at `fc5d61a` (OK, three README warnings); the script changed after that, at `da54aa5`, so it is not a result for this head. Read by hand: no changed file on the branch is a changelog, a project README, or a page in another `docs/` folder outside the docs root.

Tests: cited the progress log `Tests` records, integration pass `@ fc5d61a` (23 files, pass) and affected files `@ da54aa5` (6 files, pass). `git diff --name-only da54aa5..HEAD` lists only docs and plans-dir files, so no test was run.

Verified:
- All 12 subphases are in the diff. S1 to S13 and S16 to S21 have code or text and a test or check. S14 is recorded only in the progress log. S15 is dropped, with its Rounds row and the user's words.
- Hook edits are only in `workflow-diff-check.sh`, `scope-writes.sh` and `check-diff-hygiene.sh`, the three files the user authorized. The relaxations are the planned ones: a look-only session runs no tests; with no resolvable base, committed files are not listed; the main session may write `asks/<n>.md`. Attribution and comment checks are unchanged.
- Both taken entries are gone from `unfinished-items.md` at `HEAD`. The one entry added is this run's own.
- No attribution text in any commit on the branch or in the PR title or body. The draft body is old ("building starts next"); `finalize` rewrites it before the flip.
- The installed copies checked (the three hooks, `review-pr/SKILL.md`, `doc-format.md`, `builder.md`) still match `origin/main`.
- The point from code review round 2 (a lane can name its own base) and the other open code review findings are recorded in `docs/known-issues.md`.

### Findings

- [non-blocking] `docs/pipeline.md:109-111` says of the doc-file check: "Skipped: ... and files identical to the base". A file identical to the base is skipped only for rejection; it is still listed in the warnings (`agent-agnostic/hooks/check-diff-hygiene.sh`, `warnings = sorted(p for p in real if p not in rejected)`; plan 2.4 step 3). Read literally, untouched files would never be warned about, against S20. Fix: say they are not rejected.
- [non-blocking] `agent-agnostic/hooks/check-diff-hygiene.sh:49` adds the text `.artifacts/progress-log.md` to the script. `lane-artifact-shell-guard.sh` scans a script run as `bash <script>` or `./<script>` when it differs from its merge base or sits outside the repo, and blocks on that text. Seen once in this review (above). By reading the guard, the documented calls by bare name, and the ready guard's subprocess call, are not scanned; `bash ~/.claude/hooks/check-diff-hygiene.sh` would be refused after install. Belongs with the known lane shell guard false blocks.

### Doc files outside the docs root

Listed by hand from `git ls-files`, not from the scan, which was not run. These real files sit outside the docs root, are untouched by this branch, and do not block:

- `agent-agnostic/hooks/README.md`
- `scripts/README.md`
- `tool-based/confluence/ci/README.md`

No exit report has a `## Docs to move` list.

### Unfinished items

- A script that picks this repo's tests from the changed files: `project-plans/proposals/unfinished-items.md`.

### Open questions

- none
