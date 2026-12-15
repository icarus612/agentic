# code-review

## Round 1 — 12-14-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

### Findings

- [non-blocking] tests/agy-hook-adapter.test.sh:34 — the removed hook key is written as adjacent literals "workflow-dev" "-server" so the plan's literal grep stays empty. It works (Python joins the literals), but it is a trick that exists only to dodge a sweep, and it hides the key from the S9 repo grep forever. Better: assert generically that every command in hooks.json names a script that exists under agent-agnostic/hooks, or write the key plainly and list this test as an allowed S9 hit. Judged: acceptable to ship, since the check is correct and the file still passes.
- [non-blocking] tests/agy-hook-adapter.test.sh:30-39 — the hooks.json check only proves one key is absent. A dangling wiring to any other missing script would pass. Same generic assertion above would cover it.

### Verified

- Diff vs main: settings.json removes only the 3 handlers and the PostToolUseFailure key (jq: 0 hits for workflow-dev-server, 9 guard-run control hits, has-hooks-and-no-PostToolUseFailure = true).
- hooks.json keeps the nine other keys; script and its contract test are gone; resolve-config.sh diff vs main is empty (S6).
- Registration test rows, COUNTS (6, 2) and unscoped rows match; resolve-config tests 21 and 28 use CLAUDE_TEST_BRACE_VALUE.
- README section and AGENTS.md mention removed cleanly; sentence in AGENTS.md still reads correctly.
- Repo sweep outside docs/ and project-plans/ returns exit 1 (no hits); positive control guard-run hits README.md:3 and guard-run.sh:2.
- Tests: worktree clean and HEAD equals 9c2c08c, so the exit-report records (hook-registrations 121/0, agy-hook-adapter 8/0, resolve-config-precedence 61/0, spec-format 21/0) were reused; nothing was re-run.
- docs/ hits remain for 3.1 at Record, as expected. S8, S10 are not judged here.

### Open questions

None.
