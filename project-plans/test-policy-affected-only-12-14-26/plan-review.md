# test-policy-affected-only-12-14-26.plan-review

## Round 1 — 12-14-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

Structural: `validate-plan.sh` returned `OK: plan is structurally valid (12 subphases)`. `plan-lifecycle.sh check project-plans` returned `OK: plans dir layout is conformant` (the script takes a plans dir, not a file path).

### Findings

- [non-blocking] Reuse rule vs lane records. Builder exit reports record a lane-child commit sha. After merge-back (merge commits), `git diff --name-only C..HEAD` includes other lanes' files, so a gate citing a per-lane record would re-run over a large diff. Only the integration-pass record at the parent head gives the S4 "run nothing" case. 2.4 should say gates prefer the newest record whose sha is an ancestor of HEAD (normally the integration-pass record). Evidence: plan 2.4 change block; `build-dispatch.md` merge-back flow.
- [non-blocking] The plan's "Verified facts" says a grep of `tests/` for `full.suite|integration pass|affected` found none. Re-run: one hit, `tests/l6-role-escalation-e2e.test.sh:179`, the substring "unaffected" in an unrelated case. The conclusion stands (no test pins a phrase this run removes); the stated result was loosely worded.
- [non-blocking] 1.3 is marked `after: 1.2` but edits only `run-artifacts.md`, with no file or vocabulary dependency on 1.2. Harmless serialization inside lane 1.

### Verified

- Every cited line checked against `3be7876`: `builder.md:29,33,63`, `build.md:15,17`, `diagnose.md:13`, `live.md:64`, `SKILL.md:131,134`, `build-dispatch.md:30-36`, `review-code/SKILL.md:23,28,58`, `review-pr/SKILL.md:37`, `smart-test.sh:123` (default `focused`), `validate-report.sh:27-30,134-150`, `vitest-changed-tests.md:3,16`, `component-testing.md:19`.
- Exit-report parsers bound `## Files touched` at the next `## ` heading: `verify-scope.sh:49`, `verify-run-scope.sh:53`, `base-race-check.sh:404`. A `## Tests` section cannot leak into claimed files.
- `progress-log.sh --set/--append` create a new `##` section on demand, so `Test command` and `Tests` need no script change.
- Only `validate-report-exit.test.sh` builds exit reports for `--kind exit` (`lane-artifact-shell-guard.test.sh:188` checks the command string, not a report). The new `## Tests` requirement breaks no other suite. Its `mk` helper (lines 27-43) has no Tests parameter, as the plan says.
- Docs counts: `docs/conventions.md:102` and `docs/architecture.md:47` say 16; `ls agent-agnostic/rules` gives 16. `tool-based/godot/AGENTS.md` has a Rules list; `tool-based/AGENTS.md:32` has the Godot row.
- Lane disjointness: file scopes in the Lanes section are disjoint. Shared indexes (two `AGENTS.md`) and the docs root are hoisted to 4.1 and 5.1. Lanes 2 and 3 cite `test-scope` by name only, so no hidden edge to lane 1. Each lane owns its own test file.
- Spec diff: S1-S10 cover the ask's six requests and none is inverted. S8 and S9 trace to request 6; S10 is the run's own affected-only check. Every spec is cited by a subphase, and 4.2 has steps that can fail.
- Guard-hook warning: 1.2 is the only hook-script edit (`validate-report.sh`, under `hooks/`). It is listed and exists in the syllabus. No `settings.json` edit.

### Open questions

- A1 (UNCERTAIN, not verified by this gate): gdUnit4 CLI has no changed-files mode, and `-a <path>` runs a directory or suite. I did not query its docs. The plan flags it, and 3.1 names the selector fallback. The builder should recheck before shipping the rule.
- A2 (UNCERTAIN): Vitest `--changed` and `related --run` come from the existing rule and were not re-verified. This run only keeps them.
