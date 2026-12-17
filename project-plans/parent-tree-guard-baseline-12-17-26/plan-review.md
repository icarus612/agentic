# parent-tree-guard-baseline-12-17-26.plan-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings
- [non-blocking] Case (e) is claimed red against the current tree, but it cannot be. With no baseline today, the guard already exits 2 on `art/hero.png`, and there is no baseline file to append to. Evidence: `parent-tree-guard.sh:282-330` flags every dirty path outside `.artifacts/` in the scratch role. Fix: have (e) first assert exit 0 after the seed (that part is red now), then tamper and assert exit 2. Drop (e) from the red list otherwise.
- [non-blocking] 1.1 says new cases are appended "after case 25" in `tests/parent-tree-guard.test.sh`. The file runs to `case81` (line 2312). Case 25 (line 1076) is only the pattern to copy. Append after the last case.
- [non-blocking] Two cited lines are off. `find_parent_worktree`'s marked-root test is at `parent-tree-guard.sh:74`, not 72. The scratch rule in `role_allows` is at 171-175, not 162-165 (those lines are the builder-lane arm). The cited facts themselves hold: 66, 112-115, 145-150, 203-211, 221-233, 282, `resolve-scratch.sh:87-91` and 170-183, `scope-writes.sh:30` and 227-236. `dae_main_marker` is the last function in `dae-run-detect.sh`.
- [non-blocking] The comment at `parent-tree-guard.sh:64-65` says the helpers are "copied verbatim between scope-writes.sh and parent-tree-guard.sh". It is stale, since both source `dae-run-detect.sh`. 2.1 touches that file, so drop that comment while there.
- [non-blocking] Test (b)/(c)/(d) named-only-new-file assertions and (e)/(f) depend on finding the baseline file by "the one new non-report file". The contract-tester is blind, and 2.1 fixes the name `scratch-baseline` only in the implementation block. Put the exact path `<repo>/.artifacts/scratch-baseline` in the 1.1 contract text so the tests do not have to guess.

### Open questions
- D1 (owner scoping) needs the user's decision at the gate. Reviewer recommends (a) defer, as the plan does. It is a real follow-up, since a live scratch marker still blocks unrelated sessions that dirty the main checkout during the run.
