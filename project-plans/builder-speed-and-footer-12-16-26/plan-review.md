# builder-speed-and-footer-12-16-26.plan-review

## Round 1 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] Settings merge claim VERIFIED: `sync-install.sh` `merge()` returns `src` for lists ("source wins on scalars and lists"); only `permissions.allow` is unioned (lines 181-207). Live ask/deny will be replaced by source lists as the plan says.
- [non-blocking] The Monitor PreToolUse firing is UNVERIFIED (plan already says so, with a post-landing check). Wiring a `Monitor` matcher is harmless if it never fires, but the Monitor half of S5 is then unproven.
- [non-blocking] 4.1 acceptance: after the swap, the no-limits case prints `ctx 12%` then `Sonnet 4.6`; matches `row1`/`row2` split in statusline.py (lines 296-355) and the three check_eq lines (60, 113, 146). Test labels at those lines say "stacks row 1 (model+branch)..." and must be renamed, as the plan says.

### Verified

- Warning block lists every hook-editing subphase (2.1, 3.1, 3.2, 4.1); 1.x edit agent files and tests only. Every listed ID exists in the syllabus.
- Lane scopes are disjoint (lane 1: agents, build.md, two tests; lane 2: guard, README, both settings, hooks.json, three tests; lane 3: statusline files). 1.1/1.2 share builder.md and are serial.
- Existing tests named exist: agent-shell-rules, test-scope-wiring (P3 block at line 134), hook-registrations (Bash count 6, TABLE), agy-port, statusline. New ones (pgrep-loop-guard, settings-permissions) are created by 2.1/3.1. `no-attribution-guard.sh` and `guard-run.sh` exist as patterns.
- agy-permissions.sh line 45 holds the four in-place strings in ASK_PREFIX; settings.json lines 104-107 hold them in ask.
- No private measurements appear in the plan or spec.
- validate-plan.sh: OK (6 subphases). `plan-lifecycle.sh check` needs a plan directory, so it does not apply to a proposal file.

### Open questions

- None blocking. User picks D1 to D5 at the gate.

## Round 2 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] S10 says "2.8 or later" but 5.1 lets the builder drop the number if release notes do not confirm it, with the spec row unchanged. The plan records this as a deliberate, reasoned departure (Assumptions), so it is not a silent inversion; the builder's exit report must say which way it went, and the spec row should be edited at Record if the number is dropped.
- [non-blocking] S13 operational gap. 5.1 and 5.2 say `turbo run test` / `pnpm --filter ... run test` apply "for packages that do not use Vitest", but a turbo or pnpm filter selects packages, not test runners; the command also runs the package `test` script of Vitest packages. 5.3 should say how the filter run is scoped (e.g. Vitest packages run only through the 5.3 `--changed` command, so the filter run covers typecheck and lint, plus `test` only in non-Vitest packages via an extra `--filter` exclusion or per-package naming). Otherwise the "which wins" line is not executable. Also S11 names one combined `turbo run test typecheck lint` command while 5.1 splits typecheck/lint from test; fine if the test script checks the key strings, not the exact command.
- [non-blocking] Consistency: `vitest-changed-tests.md` uses `<ref>`, the new rules `<parent>`; 5.3 states the mapping in Phase 5 intro but the Vitest edit should say it inside the rule too.

### Verified

- Layout: `tool-based/<tech>/{AGENTS.md,rules/}` matches vitest, godot, svelte layers; frontmatter `name`/`description`/`domain` matches `vitest-changed-tests.md` and `typescript/rules/package-manager.md`; `domain: turbo` and `domain: typescript` fit `tool-based/AGENTS.md` "Adding a tech layer". The layers table and `typescript/AGENTS.md` Rules list exist to extend. No turbo layer exists yet (grep for turbo outside hooks smart-lint/smart-test and tests: none in tool-based).
- Lane 4 scope (`tool-based/turbo/**`, `tool-based/AGENTS.md`, `typescript/rules/pnpm-workspace-affected-checks.md`, `typescript/AGENTS.md`, `tool-based/vitest/**`, new `tests/tool-based-affected-checks.test.sh`) shares no file with lanes 1-3. `tests/test-scope-stack-rules.test.sh` scans the vitest rule and AGENTS for forbidden phrases and is only run, not edited, by lane 4.
- S10, S11, S13 are testable by key-string checks with positive controls (5.3 test list); S13 hand-off checks (rules name each other) can fail.
- The user's D4/D5 answers appear verbatim in the spec and map to 5.1/5.2/5.3 without extra scope (no turbo added where absent, no pnpm replacement).
- No private measurements: grep for sizes, timings and costs in plan and spec returned nothing. validate-plan.sh: OK (9 subphases).
- Guard-hook warning still lists exactly 2.1, 3.1, 3.2, 4.1; Phase 5 edits no hook.

### Open questions

- None blocking.
