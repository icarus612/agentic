# hygiene-banner-context-lines-12-17-26.plan-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

### Findings

- [non-blocking] Case 26 as written does not exercise reword pairing across a context line. Probed in the scratch dir: base `x, // c1, // c2, // c3, a1, a2`, feature `x, a1, // c1, // c2, // c3, a2` gives a diff that adds `a1` and removes it later. It has no removed or added comment lines, so a hunk-splitting fix would still pass. Fix: use reworded comments (`// o1..o3` in base, `// n1..n3` in feature). Probed: that gives one hunk (`-o1 -o2 -o3`, ` a1`, `+n1 +n2 +n3`), exits 0 today, and would exit 1 if hunks split at context lines.
- [non-blocking] `plan-lifecycle.sh check` only accepts a directory under the plans dir, so it could not run on a proposal file. `validate-plan.sh` returned OK (2 subphases, no FAIL).

Verified against `agent-agnostic/hooks/check-diff-hygiene.sh`:
- Cause: collector lines 182-192 has no branch for a line starting with a space, so context is dropped (VERIFIED). All line numbers cited in the plan (92-269, 178-180, 182-192, 198-203, 207-217, 218-230, 232) match.
- Case 23, 24: red today (run of 3 and 6 with context dropped). Case 25: red today; probed a fixture of two separated comments then a 3-line block gives `5 consecutive`, expected `3 consecutive` after the fix, so the plan's "today the run is 5" holds only when the separated comments sit right before the block, as in the probe. Case 27: green today and after, and fails a fix that counts context in the total (12/60 = 20%). Case 26 see above.
- Fix design: context entry as a 2-tuple kept inside the hunk is safe, because the pairing loop skips non-`+` entries and `rc` counts only `-`. A `None` in `lines` is dropped by `real`, so `ncom`, `tot` and `pct` are unchanged.
- Guard-hook warning: complete. The only hook-path edit is `agent-agnostic/hooks/check-diff-hygiene.sh` (1.2). `tests/check-diff-hygiene.test.sh` is not under a hooks dir or wired. No antigravity copy of the script exists. Baseline `bash tests/check-diff-hygiene.test.sh`: passed=43 failed=0.

### Open questions

- D1 (which context lines break a run), D2 (the `near added-line` number), D3 (private names in the verbatim ask) go to the user. None blocks a verdict.
