# pr-review

## Round 1 — 12-30-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 10
base: 1f5283757846d96ddb31922c7ef370d8123ff469
head: 474246e8308abe19ac2dd90f58150c9c41bed2a9
```

Reviewed: the whole diff of `feature/hook-rebuild` against `main` (34 files), docs and saved proposals included, against `plan.md` and `spec.md`. Three members, all three reported. Severity profile: none.

### Findings

- [non-blocking] `docs/architecture.md:78` still says 108 test files. `:194` in the same file and `docs/README.md:49` say 110, and 110 is right. Fix: change line 78.
- [non-blocking] `docs/architecture.md:195` and `docs/antigravity-port.md:48` say the sealed runner serves 15 test files. `tests/remove-lane.test.sh` does add one: it names the progress log (`:66`, `:250`), which the guard's text check matches (`lane-artifact-shell-guard.sh:312,338-342`). The number was already too low. Counted the way 15 was counted, it is 20 now and was 19 on `main`: agy-port, base-sync-docs-conflict, builder-launch-guard, changelog-in-docs, dae-run-record-helpers, docs-outside-root, l6-role-escalation-e2e, lane-artifact-shell-guard, lane-bind-on-launch, lane-binding-e2e, mark-syllabus-guard-e2e, parent-tree-guard, push-pr-confirmation, remove-lane, resolve-scratch-marker, scope-writes, workflow-diff-check, workflow-diff-check-base, workflow-diff-check-go-modules, and art-approval-guard for its own reason. The guard also skips a script that is unchanged from the base branch (`trusted()`, `:177-213`), so most of these are refused only when new or changed. Fix: drop the number and say that. Settled by reading, not by running the guard.
- [non-blocking] `docs/known-issues.md:667` says a write to the progress log "through a variable, after `cd`" is not seen. A plain one is seen and refused: `lane-artifact-shell-guard.sh:459-464,547-549`, and `tests/lane-artifact-shell-guard.test.sh` case 16g expects it. The source, `plan-review.md:187`, says "a hidden write". Fix: put "hidden" back. The entry overstates a hole; it hides none.
- [non-blocking] PR 36 body ends "The draft holds only the plan for now." That is no longer true, and the squash message is made from the body. Fix: rewrite it at finalize.
- [non-blocking] `project-plans/proposals/closed-shell-12-30-26.spec.md:80-85`: no row says that each agent's own file lists what it may run. S6 covers write, S7 covers read, and the proposal's step 2.1 (`closed-shell-12-30-26.md:93`) cites "S6, run part only". Old rows S23, S24, S25, S38, S43 and S45 are only bullets under "Still to be weighed" (`:48-55`), and old S4 and S5 are named without saying what they ask. All of it is saved in a file that stays, so nothing is lost. But the unfinished-items check reads rows only, so a later run could drop these unseen. Fix: add a row for the run list and rows or a clear note for the rest.
- [non-blocking] `docs/pipeline.md:467-469` says a test beside a throwaway file "still runs". For JavaScript that is true only when a `package.json` sits above it (`smart-test.sh`, `run_javascript_tests`, the `pkg_dir` branch). The behaviour is old; the sentence is new.
- [non-blocking] `docs/known-issues.md:640,671` name `code-review.md` and `plan-review.md` of this plan as sources. Finalize keeps only `plan.md` and `spec.md`, so both paths will be missing on `main`. Older entries do the same.
- [non-blocking] `project-plans/proposals/unfinished-items.md:8` still lists work on `allow-workflow-cleanup.sh`, which this PR deletes.
- [non-blocking] `docs/pipeline.md:464-466` says `smart-test.sh` also classifies `bash/sh` files. `shebang_runtime` knows only python and node. Older than this PR, next to a changed sentence.
- [non-blocking] `docs/README.md:47` says the only executable code besides `tests/` is under `agent-agnostic/hooks/`. `agent-specific/claude/hooks/` holds eight scripts. Older than this PR, but the sentence was edited here.

### Verified

- **Specs.** S1 to S4 and S10 are `met`, with code and tests that show it. The other 15 rows are `dropped`, each with a Rounds row that names it and the reason. The syllabus has 4 of 4 steps ticked.
- **Guards and approvals.** `lane-artifact-shell-guard.sh`, `pr-ready-hygiene-guard.sh`, `look-only-shell-guard.sh` and everything in `agent-specific/claude/hooks/` equal `main`. `branch-squash-guard.sh` changes two comments only. No text says otherwise.
- **Code review findings.** 1 is fixed (`build-dispatch.md:21`). 4 is fixed (`tests/remove-lane.test.sh` cases 08 and 17c, `tests/smart-test-session-tmp.test.sh` case 13). 2 and 3 are in `docs/known-issues.md`. 5 is in the progress log.
- **`remove-lane.py`.** It checks everything before it changes anything, and uses neither force nor `-D`. The settings `allow` list holds it and `ask` keeps `Bash(git worktree remove:*)`.
- **Scope.** `verify-run-scope.sh`: `OK: all 34 changed files claimed by 2 exit report(s) or harness-owned`.
- **Hygiene.** `check-diff-hygiene: OK - no attribution, no comment-budget violations`. Docs scope: `OK - no doc files added or changed outside the docs root`.

### Tests

Cited: progress log `Tests`, `ran:` @ 6f4a286 (22 files) and `ran:` @ c11aa37 (8 files), both pass. c11aa37 is an ancestor of the head. Only `docs/` and `project-plans/` changed after it, and no test reads those real files. The c11aa37 record missed two tests that search every skill file and so are reached by the `build-dispatch.md` change after 6f4a286. They were run now, with one more that turned out not to read it.

ran: bash tests/run-isolated.sh over dae-asking, review-gates-spec, dae-spec-wiring (one file each) @ 474246e8308abe19ac2dd90f58150c9c41bed2a9 -> pass
skipped: the 22 files @ 6f4a286 and the 8 files @ c11aa37 -> no file they read changed since their green run
skipped: full suite -> test-scope: affected-only

### Doc files outside the docs root

- agent-agnostic/hooks/README.md (older, not touched here)
- scripts/README.md (older, not touched here)
- tool-based/confluence/ci/README.md (older, not touched here)

### Unfinished items

`check-unfinished.sh`: `OK: 15 dropped, 15 saved, 0 declined`

- S5 to S9 and S12 to S18: `project-plans/proposals/closed-shell-12-30-26.md`
- S11: `project-plans/proposals/rule-file-lock-12-30-26.md`
- S19, S20 and the user's question about them: `project-plans/proposals/version-tied-approval-12-30-26.md`
- Questions to the user are hard to read (12-30-26): `project-plans/proposals/unfinished-items.md`
- Two open questions on the PR review and the auditor: `project-plans/proposals/unfinished-items.md`

The four entries this run took from `unfinished-items.md` are gone at the head. Three are in the proposals above. The fourth, the worktree prompt, is delivered here.

### Open questions

- None bars the verdict.
- Whether `~/.claude/hooks/remove-lane.py <path>` runs with no prompt can only be seen after the install. The plan's post-landing checks cover it.
- The holes that `docs/known-issues.md` lists for the PR-ready and look-only guards rest on the plan checks. Only the `printf -v` one was traced again here.
- The progress log says the sibling session saves two leftovers of PR 35. Its pushed branch `feature/test-picker` does not hold them yet. They are not part of this run's asks.
