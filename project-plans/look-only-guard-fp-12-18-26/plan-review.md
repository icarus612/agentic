# look-only-guard-fp-12-18-26.plan-review

## Round 1 — 12-18-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 6
```

### Findings

- [non-blocking] Structural: `validate-plan.sh` reports OK (4 subphases); `plan-lifecycle.sh check` (no path) reports "plans dir layout is conformant". Passing it the plan file path is a usage error, not a plan defect.
- [non-blocking] Verified against `look-only-shell-guard.sh` at the base commit: `INTERP` holds `xargs`, `python3`; `mkdir`, `awk`, `for` fall to "not on the read-only list"; `FIND_BAD` holds `-exec`/`-execdir`; `redirect_ok` allows only scratch-absolute paths; `Ctx.published` already widens `git`, `gh`, installed scripts. All match the plan's "What the code does today". `dae-run-record.sh` `setup` action writes `WORKTREE` (RUNDIR with `/.artifacts` stripped), and no `SCRATCHDIR` for a published run (`report.md` line 17), so the plan's need to read `WORKTREE` is correct. `report-verdict.sh` line 75 writes `$file` without making its parent: confirmed.
- [non-blocking] `find -exec` end-of-command: in `tokens_of`, an escaped `\;` re-splits into a `;` separator, so the find segment ends there and anything after it (for example `-print`, `-o`, `-delete`) starts a new segment judged as a command word. That denies `-delete` after `\;` (good) but also falsely denies `-print` after `\;`. The plan tells the builder to confirm this; add control cases `find . -exec cat {} \; -delete` (denied) and `find . -exec cat {} + -delete` (denied; `+` is not a separator, so the existing FIND_BAD scan must still run over all args).
- [non-blocking] Small widening versus S1: the plan lets `mkdir` target the plans dir itself, not only a folder directly under it. Harmless, but either drop it or add it to the spec wording.
- [non-blocking] The plan's redirect and `mkdir` targets must be literal paths, so a gate that writes through a shell variable (for example `> "$REPORT"`) is still refused; A3 admits the exact audit-run commands are unrecorded. The Post-landing check is the real proof; keep it.
- [non-blocking] A2 (whether `dae-run-matrix.test.sh` runs plainly or sealed) is unverified; `run-isolated.sh` accepts any `tests/*.test.sh`, so the orchestrator should resolve it before 3.1. The "Reproduction (observed red before 2.1)" wording in 1.1 describes a run not yet made; by code reading it is correct.
- Scope: stays on published look-only runs finishing. No `pr-ready-hygiene-guard` work, no dae trimming, chat runs unchanged (D2 A), `report-verdict.sh` change deferred. Plan and spec cover S1-S10 with a proving subphase or test each; no inversion found between ask, specs and plan.
- Privacy: no home paths, private names, user ids or other repos' PR numbers in plan or spec (grep over both files). Own-repo PR numbers only.
- Guard-hook warning lists 2.1 only; 2.1 exists. The caller should run the separate plan-gate authorization for it.

### Open questions

- D1 (awk and python3 outright, A recommended) and D2 (chat runs unchanged, A recommended) need the user's pick at the gate.
