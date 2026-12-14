# code-review

## Round 1 — 12-14-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

- [non-blocking] agent-agnostic/hooks/scope-writes.sh:61-68 (resolve_role): a `documenter`, `planner` or `committee` agent_type inside a LANE child keeps its own role, so it is not forced to builder. Plan 7.3 says agent_type and structural lane derivation "must agree or the more restrictive wins". Repro (fixture, real hook): `documenter` Write to `<lane-child>/docs/a.md` exits 0; `builder` exits 2. A builder that spawned a documenter could write the docs root inside its lane. No test covers it. Fix: when is_lane=1, resolve non-builder roles to builder.
- [non-blocking] agent-agnostic/hooks/lane-artifact-shell-guard.sh:98-110 (item a, 4.1): built differently from the plan, justified. `.artifacts/` is required only for the broad `lanes/` and `confirmations/` var forms. Redirects to `$X/progress-log.md`, `$X/contracts/l1.md` and `$X/reports/l1-exit.md` (no `.artifacts/`) are still denied. The fd cases (`2>&1`, `>&2`, `1>&2`) and `$TMP/lanes/x` are fixed and tested. Spec S13's deny clause holds; its allow clause is only partly met. Accepted because the plan's own must-stay-green cases 10a-10i, 11c, 11i and 16b-16l require those denies.
- [non-blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (item e, 4.3): the flip with `-R x` before or after `pr`, and with `--repo x`, is still blocked ("unresolvable invocation/PR"). Verified by running the guard from this branch and from main: identical, so not a regression. The block's own HINT recommends the `-R` form. Lane 3 removed the case-28 clean-diff assertions for the -R/--repo forms, so that path now has no passing-case test.
- [non-blocking] Red-first proof (items c, d): only the l2 and l8 exit reports mention a red run. Checked retroactively: I copied seven new tests (agent-shell-rules, plan-gate-warning, review-gates-spec, build-dispatch-verify-scope, cleanup-merged-contract, push-policy-rule, plan-format-rule) into a tree of main's code and ran them. All fail there (2 to 28 FAIL lines each), so they do detect the change. The lane 5 gap is process only. The lane 6 tests pass; item c (2.4 finished by the builder itself) has no defect I could find, its greps are clean.
- [non-blocking] agent-agnostic/hooks/branch-squash-guard.sh:2 (item f): the header still says "two-mode branch policy". Modes A and B still exist, so it is accurate. The old push-main wording is gone from the file.

### Verified

- Full suite: every `tests/*.test.sh` exits 0 (loop over all files, no failures).
- Item b, scope-writes test shrink (2080 to 602 lines, 109 to 233 passes): new PASS output covers the Antigravity alias, malformed and empty stdin, Edit and NotebookEdit, documenter roots, committees, explore-map, lookalike paths, trailing-space binding, lane binding. The old file ran each case under several dae-role values (none-mode and role-file forms), which accounts for the loss. No non-none-mode, non-dae-role behavior found missing; label counts match for committees, lookalike, explore-map, NotebookEdit.
- 2.4: grep for the retired skill name outside project-plans, docs, .workflows is empty (positive control: main has 10 hits). The no-PR grep is also empty.
- 9.1: settings.json has the 10 allow entries, the four remote-delete patterns now in `ask`, guard-run wrapping on PreToolUse guards, guard-audit on 4 event matchers, plan-gate-warning unwrapped, `PostToolUseFailure` present. The sync-install-settings-merge test passes.
- validate-plan.sh on the plan: OK. check-diff-hygiene.sh --base main: exit 0. No `set-role` or `dae-role` text under agent-agnostic. Working tree clean.
- 5.1: confirm-check.sh refuses when the transcript tool_use input has `answers`, and when the tool_use is not found (fail closed).

### Open questions

- Should S13 be tightened so `$X/progress-log.md` and `$X/reports/l1-exit.md` (no `.artifacts/`) are allowed, which means dropping the pre-existing deny cases, or is the current split final?
- Should the documenter-in-lane gap be fixed in this PR or recorded as a known issue at 9.5?

## Round 2 — 12-14-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

### Findings

- [non-blocking] Round 1 resolve_role finding is fixed. scope-writes.sh:77-90 and parent-tree-guard.sh:110-125: `documenter|planner|committee` resolve to `builder` when is_lane=1 and keep their own role otherwise. is_lane is set before the call in both files (scope-writes.sh:166-174, parent-tree-guard.sh:270-279). Fixed in d2ad4ef, red-first in 764c958.
- [non-blocking] S13 stays partly met by the user's decision; the remaining VAR-path redirect block goes to a known issue at Record (9.5).

### Verified

- New scope-writes tests (documenter/planner/committee in a lane child: docs and plans paths deny, product allow; bound builder control allows contracts and exit report) pass: scope-writes 253/0.
- parent-tree-guard 84/0 (case 62 flipped deny->allow for product paths, matching builder). l6-role-escalation-e2e 51/0.
- The change touches only the two hooks and tests; outside a lane child behavior is unchanged (non-lane branch prints agent_type as before).

### Open questions

- None.
