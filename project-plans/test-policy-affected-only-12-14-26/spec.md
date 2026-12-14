# Spec: test-policy-affected-only

### Ask of record

**12-14-26** — copied verbatim from the ask file `/home/icarus64/.cache/dae/asks/test-policy-affected-only-12-14-26.md` (its first two entries are the user's words; its "Evidence and requested changes" section is the relaying session's, labeled so in the file):

```text
# Ask of record: dae test-run policy (affected-only)

**12-14-26** — relayed from the daedalus-games session (c9121d) as the user's verbatim ask:

"is there a way to clean up tests to take less time. i want good coverage but it seems like we are doing the same steps repeatedly that dont need to be. also i would like for testing to be more focusted. save a full test suite run for merging dev->main and do tests only on what was touched for everything else."

**12-14-26** — the user confirmed in this session, answering "Start that as a dae feature run in agentic now?": "Start it now (Recommended)". The question summarized the requested changes as: full suite only for dev→main merges; every dae stage (builders, integration pass, review gates, base-sync) tests only what was touched; gates reuse a green result for the same commit; stacks name an affected-only command or a project selector; runs record what ran and what was skipped.

## Evidence and requested changes (from the relaying session, not the user's own words)

Evidence from daedalus-games run PR #64:
- Builder lanes ran full per-game suites. builder.md phase 3 says affected-only via the stack's rule, but Godot/gdUnit4 has no import-graph affected mode and no stack rule names one, so builders fell back to the full suite. One lane's two full runs hung about 1h40m unnoticed.
- build.md stage 4 integration pass ran the full suite (as designed).
- review-code re-ran the full BoP suite (2463 tests) on the same tree the integration pass had just run green.
- The base-sync lane, following SKILL.md "re-run the integration gates", ran every game's full suite though the incoming base touched 2 of 5 games.

Requested changes (keep skills tech-agnostic; Godot is an example only):
1. Full suite ONLY for a dev -> main merge (the user merges that; CI runs the full suite there). No dae stage runs the full suite: not builders, the integration pass, review-code, review-pr, base-sync or race lanes. Includes the SKILL.md race-window line "run the full test suite in the parent".
2. build.md integration pass: affected-only over the whole run diff (parent vs base); the cross-lane acceptance criteria still run.
3. Base-sync lane: affected-only over files the incoming base changed plus files its conflict resolutions touched.
4. review-code and review-pr never re-run a suite that already ran green on the same tree sha; cite the recorded result (exit report or progress log) and test only files changed since that sha.
5. The stack rule names the affected-only command. With no native affected mode, fall back to a project-provided selector mapping changed files to test dirs, never the full suite. A project with no selector: flag it to the user once, never silently run everything.
6. Each run records which suites ran, which were skipped, and why, in the exit report and progress log, so a gate can trust it.

Out of scope: the daedalus-games selector itself (the relaying session runs that separately in its repo).
```

**12-14-26 — appended, plan-gate answers (verbatim option labels)** — Guard-hook edit 1.2: "authorize". D1-D5: "Accept all (Recommended)".

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | No dae stage instruction directs running the project's full test suite: not the builder (packets, rework, exit gate), the integration pass (`build`, `diagnose`, `live` middles), `review-code`, `review-pr`, the base-sync lane, or the race path. The full suite is named only as CI's job at the user's merge into `main`. | `met` |
| S2 | The integration pass runs affected-only tests over the whole run diff (merge-base of base and parent, to the parent head), and still runs the plan's cross-lane acceptance criteria. | `met` |
| S3 | After a base-sync lane (normal or race variant) merges back, tests run affected-only over the files the incoming base changed plus the files its conflict resolutions touched, never the full suite. | `met` |
| S4 | `review-code` and `review-pr` never re-run tests already recorded green at the commit they review; they cite the recorded result (exit report or progress log) and run affected-only tests only over files changed since the recorded commit. `review-code` receives the run dir so it can read those records. | `met` |
| S5 | The affected-only test command is resolved in this order: the stack rule's native affected-only command; else a project-provided selector that maps changed files to tests; else the user is asked once per run through the wizard. No path silently falls back to the full suite. | `met` |
| S6 | Every changed universal file (`agent-agnostic/`) stays tech-agnostic: no stack-specific test command or runner name appears in it; tech-specific commands live in `tool-based/<tech>/` rules. | `met` |
| S7 | A Godot stack rule states that gdUnit4 has no import-graph affected mode, names the project-selector fallback, and shows gdUnit4's path-targeted run as the way to run the selected test dirs; the Vitest rule and the Svelte component-testing rule no longer say a dae stage runs the full suite. | `met` |
| S8 | A builder exit report carries a `## Tests` section listing what ran (command, commit sha, result) and what was skipped (and why); `validate-report.sh --kind exit` fails a report whose `## Tests` section is missing, empty, or has a malformed line. | `met` |
| S9 | The orchestrator records every test run it performs (integration pass, post-base-sync run, race-path run) and the resolved test command in the progress log, in the same ran/skipped line shape as the exit report. | `met` |
| S10 | This run's own verification runs affected-only: only the test files that reference a file the run changed, plus the run's new test files, and it records what ran and what was skipped. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-14-26 | S1: no dae stage runs the full suite | met: builder.md, build/diagnose/live/SKILL.md, review-code/review-pr, base-sync and race text reviewed; test-scope-wiring 89 passed, 0 failed; the full suite is named only as CI's job at the dev to main merge (code-gate finding 1 fixed in l2 rework, builder.md:11) |
| 12-14-26 | S2: integration pass affected-only over the run diff | met: build.md/diagnose.md/live.md wiring checked by test-scope-wiring; 4.2 ran 24 of 77 test files at 49b0453, all pass |
| 12-14-26 | S3: base-sync and race tests affected-only | met: build-dispatch.md changed-file set plus conflict resolutions, checked by test-scope-wiring and build-dispatch-verify-scope (9 passed, 0 failed); a live base-sync run is a post-landing item |
| 12-14-26 | S4: gates reuse a recorded green result | met: review-code/review-pr reuse rule (merge-base --is-ancestor, git diff --name-only) and run dir input checked by test-scope-wiring and review-gates-spec; code-gate finding 2 kept per user (Keep it); a live gate run is a post-landing item |
| 12-14-26 | S5: resolution order, no silent full-suite fallback | met: build-dispatch.md three-step order with once-per-run wizard question, checked by test-scope-wiring and test-scope-rule (38 passed, 0 failed); live wizard behavior is a post-landing item |
| 12-14-26 | S6: universal files stay tech-agnostic | met: tech-agnostic sweep over changed agent-agnostic files, 0 hits, positive control tool-based/vitest/rules/vitest-changed-tests.md hit |
| 12-14-26 | S7: Godot, Vitest and Svelte stack rules | met: test-scope-stack-rules 39 passed, 0 failed with positive controls; gdUnit4 has no affected mode per context7 docs (--help-advanced text unverified) |
| 12-14-26 | S8: exit report ## Tests section enforced | met: validate-report-exit 26 passed, 0 failed including t01-t16; all four lane exit reports carry a ## Tests section |
| 12-14-26 | S9: orchestrator records test runs in the progress log | met: build-dispatch.md progress-log.sh Test command and ran/skipped shape checked by test-scope-wiring; this run's progress log Tests section is the worked example |
| 12-14-26 | S10: this run verified affected-only | met: 4.2 selected 24 of 77 test files at 49b0453, all pass, plus bash -n, check-diff-hygiene and the tech-agnostic sweep; the other 53 skipped and recorded in the progress log Tests section |
