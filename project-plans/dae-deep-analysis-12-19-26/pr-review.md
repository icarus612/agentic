# pr-review

## Round 1 — 12-19-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
base: 88d24e9721ed260b5cce4d2a5ac4a957b2191116
head: 6c18d14516c9dd54a9af73b3824943893fb432a4
```

Severity profile: none applied. Rigor low (solo). Spec: question as asked plus the three reports; build asks are out of scope for this analyze run.

### Findings
- [non-blocking] docs/reports/run-speed-12-19-26.md:73 vs :89 — the stage table gives "orchestrator idle, nothing logged" as 605 min, while the prose says the bucket "totals 552 min over 54 slices" (267 + 285 = 552). The explore map carries the same two numbers (map lines 70 and 85), so the report copied them faithfully, but a reader sees two totals for one bucket. Reconcile (likely the table includes slices under 2 min) or state the difference.
- [non-blocking] docs/reports/run-speed-12-19-26.md:85 — the added note says rows sum to 3,418 min (102.3%) against 3,342 and "some time is counted in two stages". Arithmetic verified (1512+605+350+335+145+133+97+95+62+46+21+17 = 3418). The cause is left open, which is honest. Row 2 (605 vs 552) may be part of it.

### Checked
- Earlier-pass issues all fixed at 6c18d14: stage overshoot disclosed (and the "slices are exclusive" claim removed); 3.2% corrected to 3.7% (258/3342 = 7.7% total, matches 4.0%+3.7%; no 3.2% remains); slow Stop hook now stated as "hook 3, inferred" in headline, section 8, ranking row and section 10.
- Hook mapping verified against source: agent-specific/claude/settings.json Stop list opens at line 324; entries at lines 330/335/340/345/350 match the report's order (ntfy-notifier, parent-tree-guard, workflow-diff-check, prose-question-guard, guard-audit).
- agent-agnostic/hooks/workflow-diff-check.sh runs vitest related (line 99), matching the report's claim. Every `*.sh` name cited in the rundown and spec-flow reports exists in the source tree.
- Scope: git diff main...HEAD touches only the three files under docs/reports/. verify-run-scope.sh: OK, no UNCLAIMED lines.
- Tests: docs-only change, none run; none applicable.
- Not verified: the transcript-derived numbers (no access to the raw transcripts here). I checked internal consistency and the explore maps only.

### Unfinished items
- none

### Open questions
- Does the 605 min table row include the sub-2-min slices that the 552 min prose figure excludes?
