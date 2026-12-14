# code-review

## Round 1 — 12-14-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

### Findings
- [non-blocking] agent-agnostic/agents/builder.md:11 still says "running all tests is your verification duty"; contradicts phase 3/5 affected-only wording. Reword to "running the affected tests".
- [non-blocking] agent-agnostic/skills/dae/build-dispatch.md:38 offers "run the full suite for this run only" as a wizard option; matches test-scope ("only if the user picks it") but is the one place a stage instruction names the full suite as runnable. Acceptable given S5; confirm intent.

### Verified
- HEAD is 49b0453, the commit the progress-log Tests record names; working tree clean. No file changed since the record, so cited it and ran no suite (24 selected test files, all pass).
- Positive control: validate-report.sh --kind exit passes l1-l4 exit reports (each has a valid `## Tests` section).
- S1/S2/S3/S4/S5/S9: build.md, diagnose.md, live.md, dae SKILL.md base-sync, build-dispatch.md, review-code and review-pr SKILL.md all state affected-only plus the reuse rule; review-code now receives the run dir.
- S6: no vitest/gdunit/godot/jest/pytest/pnpm/npm token in added lines under agent-agnostic/ (grep exit 1; same pattern hits 11 added lines under tool-based/, so the check can fire).
- S7: godot-affected-tests.md (frontmatter ok, domain godot), vitest and svelte rules updated.
- S8: validate-report.sh enforces `## Tests` ran/skipped line shape.

### Open questions
- None.
