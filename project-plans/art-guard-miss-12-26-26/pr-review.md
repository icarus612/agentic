# pr-review

## Round 1 — 12-27-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
base: f42eff073683790baa489c0c782faacf3b89177f
head: ebc04e4b742bbd9833f07f9f2b2752e61861b617
```

### Findings

- [non-blocking] Process substitution gap (`cat <(git commit -m x art/b.png)` not judged) is logged in docs/known-issues.md:21. Checked against code: in `Shell.feed` a `<(` or `>(` token matches the redirect branch with an empty prefix, so `skip` swallows the next word (`git`), and `commit ...` reaches `)` with a non-git head. The docs claim matches the code. It is not covered by a test; a builder follow-up case: that command, unapproved image staged, expected BLOCK. Not run by me (no probe scripts, per the user's constraint). Older than this change, and the miss was the fd redirect, so it does not bar the merge.
- [non-blocking] Docs say expected verdicts for the new shell forms were derived by reading shell rules, not run against bash (docs/changelog, docs/known-issues.md). Disclosed, and the review-code round 3 re-derived them. Residual risk is a wrong expectation, not a hole in the guard.

### Unfinished items

- none

### Spec coverage

- S1: test case 50 (tests/art-approval-guard.test.sh:373-374) uses the exact miss command (`-m "$MSG" 2>&1; echo "exit $?"; git diff --cached --name-only | wc -l`) in a linked worktree and asserts BLOCK with needle `new.png`. Met.
- S2: cases 50b..50m, 52..52g, 63a..63f cover the numbered redirect forms, after `git -C` and `cd &&`. Met.
- S3: cases 51, 53, 53b (ready flip views PR 7, not the fd number). Met.
- S4: exit report table (sealed runner): main 243 pass / 26 fail, final 269/0, no case blocked by main and passed by final. Met.
- S5: `ls-files` match check before narrowing in `check_commit`; falls back to the whole staged set when no path matches. Met.
- Scope: `git diff main...HEAD` touches only agent-specific/claude/hooks/art-approval-guard.sh, tests/art-approval-guard.test.sh, docs/changelog, docs/known-issues.md, and the plan dir (plan.md, spec.md, code-review.md). Inside the cited file scopes plus docs and records.

### Checks run

- `verify-run-scope.sh` over the run dir: `OK: all 7 changed files claimed by 1 exit report(s) or harness-owned`.
- `check-unfinished.sh`: `OK: 0 dropped, 0 saved, 0 declined`. Ask of record has two entries (the ask and the pick-the-causes answer); both are covered by S1-S5. No entry in unfinished-items.md changed.
- Tests: cited, nothing run. Newest green record e908b58 (guard test 269/0, art-list-approval 24/0, art-approval-scale 9/0); `git diff --name-only e908b58..HEAD` lists only docs/changelog, docs/known-issues.md and plan-dir records, so the record stands. CI on PR 32 reports no checks.
- Severity profile: none supplied; default policy.

### Open questions

- None.
