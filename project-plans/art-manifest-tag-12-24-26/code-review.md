# code-review

## Round 1 — 12-26-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings
- [non-blocking] agent-agnostic/hooks/art-preview.py:72 reads the list with `text.splitlines()`, which also splits on `\r`, `\x0b`, `\x0c`, `\x1c-\x1e`, `\x85`, `\u2028`; the approval recorder (agent-specific/claude/hooks/ line 126) and the guard split on `\n` only. A path holding one of those characters would show a different picture than what is approved. Use `text.split("\n")`.
- [non-blocking] agent-agnostic/hooks/art-preview.py:319-322 embeds every sheet as base64 in one page. A non-variant list of about 20,000 images makes about 128 sheets, which may exceed the artifact size cap. Variant lists (the stated use case) stay small. Not reproduced.
- [non-blocking] Named deviations judged acceptable: 6.2 proves approval by the push verdict passing (commit and push share the same per-file `approved()` check; scale test 9/9); case 06b now reads the notes file (the original-pointer text moved there by design under S15); l3 colour parsing for an unpaired sprite json is approximate (affects only the picture, not approval). The l1 leftover `.copy` files are in the run dir only, not in the diff.

### Verified
- Recorder: S1 one-tag gate, S2 blank-line skip and per-line report, S3 pin check, S4 gates unchanged, S5 no cap, S6 short message (first 20 failures named). The `files=` form is untouched (S10).
- Guard: always the list form; `files=` fallback only for a newline path, an in-store path or a failed write (S8, S9); S15 notes file has no cap and sits beside the list; the printed message names the picture command and the exact tag.
- settings.json and tests/hook-registrations.test.sh both moved 30 to 300 (S6). Always-on cap 66300 checked by the neutral-wording test.
- Tests: cited the integration record at 25169143 (ancestor of HEAD; HEAD differs only by plan.md and spec.md). All six test files pass there, including the 100,000-image scale run (guard 7.1s, list approval 9.7s). Nothing re-run.

### Open questions
- None.
