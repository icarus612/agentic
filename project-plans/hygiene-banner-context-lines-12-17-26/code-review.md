# code-review

## Round 1 — 12-17-26

```
verdict: ready
next: proceed
blocking: 0
non-blocking: 1
```

### Findings
- [non-blocking] agent-agnostic/hooks/check-diff-hygiene.sh (comments block): context lines now add a None entry to `lines`, so the "near added-line N" index counts unchanged lines as well. Rough number, plan says it stays rough; no behavior impact.

### Verified
- Diff is 10 lines in the hook (context entries recorded as (' ', text); each emits a run break and is never counted in `tot` or `ncom`, so density numbers are unchanged; reword pairing `rc` is per hunk and untouched).
- Cited record: check-diff-hygiene.test.sh 52/0 @ b2e468e, old hook fails cases 23-25 only. Not rerun.
- Probe in scratchpad hbc-cr (real script, `git diff main...HEAD`): a blank context line (single space) breaks runs; separated one-line comments pass; `\ No newline at end of file` lines start with `\`, match no branch, and are ignored; 3 added comments in a row still FAIL as COMMENT BANNER.
- Context line that is itself a comment: breaks the run, same as before (was ignored, now a separator). Correct.
- Combined/merge headers: the scanner only ever reads `git diff BASE...HEAD` (two-dot-free merge-base diff, never `-c`/`--cc`), so combined headers cannot occur. Header checks run before the new branch and context lines start with a space, so no collision.
- pr-mode: `--pr` only fetches title/body via gh; the diff path is the same local `git diff`. `--remote` is attribution only and never reaches the comments block.
- Skipped tests/pr-ready-hygiene-guard.test.sh: the guard (pr-ready-hygiene-guard.sh:440) only invokes check-diff-hygiene.sh as a black box and the test file has no banner or context fixtures. The gap does not matter for this change.

### Open questions
- None.
