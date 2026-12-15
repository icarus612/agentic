# lane-notes-and-guard-fp-12-14-26.plan-review

## Round 1 — 12-15-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 4
```

### Findings

- [non-blocking] Unverified assumption: the subagent PostToolUse Bash payload carries `tool_input.command` and the subagent's own `cwd`. I could not check this from the repo. The plan already records it in Risks and in post-landing check 2. If it is false, 2.1 does nothing, and the failure is silent.
- [non-blocking] The credit-only scan can still credit an orchestrator-written plans file. This happens when the orchestrator wrote it through a path built at run time, which 2.1 does not see as naming W. A later planner call naming W then credits it. This is narrower than the D2-A hole, and 4.1 should list it in the known-issues entry.
- [non-blocking] 1.3's test oracle is thin. The checks are greps in the exit report, and no new test is added for the rule or agent text. This is acceptable, but a reviewer should check the greps against the actual files.
- [non-blocking] D1 changes the path from the user's chosen `lanes/<lane-id>/` to `notes/<lane-id>/`. The plan flags it as D1, but the gate must present it. Choosing B means editing S1-S6 and adding a Rounds row.

### Open questions

- D1: use `notes/<lane-id>/` (A, recommended) or the literal `lanes/<lane-id>/` (B)?
- D2: should the orchestrator also fully judge run parents named in its command (A, recommended), or only credit planner and documenter (B)?
- D3: confirm that shell writes to notes stay denied (Write tool only).

### Verified

- `validate-plan.sh`: OK, 6 subphases. `plan-lifecycle.sh check` on the plans dir: layout conformant. (`check` on the proposal file path itself is a usage error, because it takes a dir.)
- `scope-writes.sh`: the lane-file block, `realpath -m` at path entry, and the builder-at-parent, planner, documenter and orchestrator denials all behave as the plan says. A notes path from any non-bound agent falls to a deny, and a symlink is judged by its resolved path.
- `lane-artifact-shell-guard.sh`: the `TARGET`, `VAR_BROAD`, `VAR_BROAD_ARTIFACTS` and `TEXT_TARGET` regexes exist at the cited lines, and `lanes/` is covered in each.
- `parent-tree-guard.sh`: the Bash path scans only the cwd root. The Write branch credits by `file_path`. `ledger_verdict` makes `deny` win, so credit cannot override it.
- Shared helpers: case 19 is at line 842 of `tests/parent-tree-guard.test.sh`. The last case is 68, so new cases start at 69. Case 55i is at `tests/scope-writes.test.sh:467`. The binding fixture is at line 220.
- `verify-scope.sh:134-136` drops `.artifacts` paths. `verify-run-scope.sh` is run-dir based.
- The plan's `git grep` list of affected tests matches the real result exactly (17 files).
- Hook wiring: `scope-writes` is in both `settings.json` and the Antigravity `hooks.json`. `parent-tree-guard` is in `settings.json` only, so the warning block's wording holds.
- Lanes: the file scopes of lanes 1, 2 and 3 are disjoint. No `after:` edge is missing. Lane 3 depends on lane 1 only through case 19, and the plan addresses that.
- Spec faithfulness: S1-S15 cover both ask items. The path divergence is recorded as D1 with reasoning, so it is not a silent inversion.
