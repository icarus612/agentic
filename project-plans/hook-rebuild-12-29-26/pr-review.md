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

## Round 2 — 12-30-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 12
base: 1f5283757846d96ddb31922c7ef370d8123ff469
head: d5dfdc3975d255aa0bcb83d4de648812c4fe5bf3
```

Reviewed: the whole branch diff against `main` (36 files), with the reading effort on `474246e..d5dfdc3`: five files in `docs/`, three in `project-plans/proposals/`, and the round 1 report. Three new members, all three reported. Severity profile: none.

Round 1 findings: 1, 5, 6, 7, 8, 9 and 10 are fixed. 2 and 3 are fixed as asked, but each fix added a sentence that is not true (first two findings below). 4 waits for finalize.

### Findings

- [non-blocking] `docs/known-issues.md:667`: the new "A plain one is refused." is wrong for two of the three forms the line names. `p=<log>; echo x > $p` and `cd <run>/.artifacts && echo x > /proc/self/cwd/progress-log.md` are plainly typed and not seen (`lane-artifact-shell-guard.sh:310-318,454-466`). Refused are a typed file name after `cd` and `$DIR/progress-log.md`. Round 1 finding 3 caused this: it was too broad about variables. The entry now hides part of a hole, so this is the fix most worth making. Fix: name the two refused forms, or drop the sentence.
- [non-blocking] `docs/antigravity-port.md:48`: a test file that only names the recorder script, or the approval record without its `.artifacts/` path, is not refused. The guard looks for those words in the typed command only (`lane-artifact-shell-guard.sh:257`). In a script's text it looks for `.artifacts/...` paths (`:312-313,338-342`). Example: `tests/confirm-check.test.sh`. `docs/architecture.md:195-199` is loose in the same way. Fix: say "names a run file's path under `.artifacts/`".
- [non-blocking] `docs/antigravity-port.md:48` and `docs/architecture.md:198-199` say `art-approval-guard.test.sh` "also" needs the runner, the first one "for a second reason". It names no run file, so the PR ready command is its only reason. Fix: drop "also" and "second".
- [non-blocking] `closed-shell-12-30-26.spec.md:96` (S22) lost part of its source, old S28 (`completed/dae-simplify-12-20-26.spec.md:271`): "and the rest of the existing suite passes", and "a new test" became "a test". Nothing says why. Fix: put both back.
- [non-blocking] `closed-shell-12-30-26.spec.md:95` (S21) says an agent with no write list can write nothing. The main session and Claude's built-in helpers have no agent file of ours. Open question 1 (`closed-shell-12-30-26.md:175`) asks about them for the run list only. Read literally, the main session could then not write the ask files and reports it writes today. Fix: widen question 1 to the write list.
- [non-blocking] `closed-shell-12-30-26.spec.md:104` says rows were added "so no ask is held only by a bullet". Two still are (`closed-shell-12-30-26.md:91-92`): one script runs a project's named test, build or install step and never falls back to everything, and a missing script is listed in the plan and usable in the same run. Both are the user's answers of 12-27-26. They are saved, not lost. Fix: add two rows.
- [non-blocking] `closed-shell-12-30-26.spec.md:91` (S17) holds the numbers 26, three and five as an `open` requirement, while the proposal says the user never picked them (`closed-shell-12-30-26.md:55,178`). `spec-format` has the status `OPEN, user to pick` for that. The row also says "the hooks that limit what an agent may touch" where old S38 named a fixed family of ten files, so it can be read as a tighter limit. Fix: change the status and name the family.
- [non-blocking] `closed-shell-12-30-26.md:57` says `builder-launch-guard.sh` does what S19 asks today. S19 wants "the run's own `run-dir:`". The guard accepts any absolute folder that has a progress log and an approved plan (`builder-launch-guard.sh:59-63,86-87`). It does not check that it is this run's. The row itself matches old S45 word for word.
- [non-blocking] `closed-shell-12-30-26.spec.md:88` (S14) lets a base-sync lane launch without an approved plan. `builder-launch-guard.sh:86-87` refuses that today. S14 is linked only to step 3.1, whose file scope (`closed-shell-12-30-26.md:142`) does not name that guard. The scope is marked as still to be planned.
- [non-blocking] `closed-shell-12-30-26.md:177` speaks of the recorder's own test file, `tests/confirm-record.test.sh`. There is no such file. `tests/confirm-check.test.sh` and `tests/push-pr-confirmation.test.sh` run the recorder. Older than this round's changes.
- [non-blocking] `docs/changelog:13` lists the docs this PR changed. `docs/antigravity-port.md` is now one of them and is missing.
- [non-blocking] The PR 36 body still ends "The draft holds only the plan for now." Finalize rewrites it.

### The closed-shell rows S13 to S23

- S14 and S19 are old S23 and S45 word for word.
- S13 matches the user's 12-29-26 answer "In each agent's own file (Recommended)".
- S15, S16, S18, S20 and S23 keep the meaning of old S24, S25, S43, S2 and S36. S16 leaves out `{ }` groups and loops; S4 still holds loops. S23 covers every guard that runs before a call, where old S36 covered one, and the proposal says so.
- S17, S21 and S22: see the findings.
- All twelve older rows have a new row or a stated reason. No row brings back the sandbox or the table file. Every row is linked to at least one step.

### Verified

- `474246e..d5dfdc3` changes no code, test, hook or settings file. What round 1 verified about them stands, the guards and approvals included.
- Specs: S1 to S4 and S10 `met`, the other 15 `dropped` and saved.
- `verify-run-scope.sh`: `OK: all 36 changed files claimed by 2 exit report(s) or harness-owned`.
- `check-diff-hygiene: OK - no attribution, no comment-budget violations`. Docs scope: `OK - no doc files added or changed outside the docs root`.

### Tests

Cited: `ran:` @ 6f4a286 (22 files), @ c11aa37 (8 files) and @ 474246e (3 files, round 1), all pass and all ancestors of the head. The changes since reach no test: they are in `docs/` and `project-plans/`, and tests use made-up copies of those files. This rests on searches, not on reading all 110 files.

skipped: all test files -> 474246e..d5dfdc3 changes only docs/ and project-plans/, which no test reads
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
- Questions to the user are hard to read, and two open questions on the PR review and the auditor: `project-plans/proposals/unfinished-items.md`

### Open questions

- None bars the verdict.
- S23 asks that a guard that times out refuses the call. Nobody checked whether Claude Code allows that. The planner of that PR should check first.
- Whether `~/.claude/hooks/remove-lane.py <path>` runs with no prompt can only be seen after the install.

## Round 3 — 12-30-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 11
base: 1f5283757846d96ddb31922c7ef370d8123ff469
head: 3e58cbb9b7a16878f9f17d2f8c1d28cd46b3a740
```

Reviewed: the whole branch diff against `main` (36 files), with the reading effort on `d5dfdc3..3e58cbb`: four files in `docs/`, the closed-shell proposal pair and the round 2 report. Three new members, all three reported. Severity profile: none.

Round 2 findings: 1 to 11 are fixed as asked. Four of the fixes or older lines still say something untrue (first four findings). 12 waits for finalize.

No finding blocks. None touches code, tests, guards or settings, no ask is lost, and every wrong sentence is in a limits list or a proposal that gets planned again. The first one also stands beside a sentence that names one of the writes it leaves out.

### Findings: false statements

- [non-blocking] `docs/known-issues.md:667`: "Two writes to the progress log are not seen" is too few. The guard looks at redirects, `tee`, `cp`/`mv`/`install`/`ln`/`rsync`, `sed -i`, `perl -i`, `truncate` and `dd` (`lane-artifact-shell-guard.sh:520-575`). `sort -o <log>`, `curl -o <log>` and `git diff --output=<log>` never reach a check. For the same reason "After that `cd`, a write to `progress-log.md` is refused" holds only for the forms the guard looks at. The two named forms themselves are right. Fix: "Among the writes to the progress log that are not seen:" and "a redirect to `progress-log.md` is refused".
- [non-blocking] `closed-shell-12-30-26.md:63`: "nobody has checked whether Claude Code lets a guard that timed out refuse the call." It was checked in Claude Code's docs on 11-05-26: a timed-out guard lets the call through unless its entry sets `onFailure: "block"` (`completed/hook-timeouts-and-if-scoping-11-05-26.md:46-47`). `agent-specific/claude/settings.json:171` sets it on the look-only guard, and `docs/known-issues.md:234` lists it as the open option for the others. The mistake comes from this report's round 2 open question. Fix: name `onFailure: "block"`, and say no live timeout test is on record.
- [non-blocking] `closed-shell-12-30-26.md:179`: the plan reviewer did not suggest a match "by its exact path". The words were "a path that ends in `tests/confirm-record.test.sh`" (`plan-review.md:184,202`). "The recorder's test" also points at no file, now that two are named. Fix: quote the reviewer and say that file does not exist.
- [non-blocking] `closed-shell-12-30-26.spec.md:106`: "so no ask is held only by a bullet" is still untrue. Two user answers have no row: a sneaky command becomes a permanent test (`closed-shell-12-30-26.md:79`, 12-27-26), and test files are found by common name patterns that cover the user's stacks (`:153`, 12-21-26). Both are saved, in the bullets and in the Ask of record. Round 2 finding 6 named two others and missed these. Fix: add two rows.

### Findings: wording only

- [non-blocking] `closed-shell-12-30-26.spec.md:99` (S25) leaves out "a missing script never stops a run", part of the option the user picked (`:41`). It can be tested, and no row holds it. Fix: add it to S25.
- [non-blocking] `closed-shell-12-30-26.spec.md:91` (S17): "No other hook counts toward the three and five" is not in old S38. Read literally, the new guards that replace the family would not count. Fix: "Only these hooks and what replaces them count."
- [non-blocking] `closed-shell-12-30-26.md:57`: "today the user's yes/no list decides that (S8)" is not the whole story. S11 already deletes the guards that read command text and S6 replaces `scope-writes.sh`, as `:67` says.
- [non-blocking] `closed-shell-12-30-26.md:57`: the rest of old S38 is not only in S11. "Each rule is a table line rather than nested code" is there too, and S20 carries it.
- [non-blocking] `docs/antigravity-port.md:48`: "needs the runner for this reason:" can be read as the reason just before it. `docs/architecture.md:198-199` says it clearly with "because".
- [non-blocking] `docs/changelog:13` lists the docs this PR changed but not the root `README.md`, which loses the `allow-workflow-cleanup.sh` setup part.

### Finding for finalize

- [non-blocking] The PR 36 body still ends "The draft holds only the plan for now." That is no longer true. Finalize rewrites it.

### The closed-shell rows S13 to S25

- S14 and S19 are old S23 and S45 word for word. S22 has both lost phrases back.
- S13, S15, S16, S18, S20, S21 and S23 keep the meaning of their sources.
- S24 matches the user's two answers of 12-27-26. S25 and S17: see the findings.
- The user quotes and the old values in the Rounds rows are word for word. Every row is linked to at least one step, and the warning block names the launch guard.

### Verified

- `d5dfdc3..3e58cbb` changes no code, test, hook or settings file. What rounds 1 and 2 verified about them stands.
- Specs: S1 to S4 and S10 `met`, the other 15 `dropped` and saved.
- `verify-run-scope.sh`: `OK: all 36 changed files claimed by 2 exit report(s) or harness-owned`.
- `check-diff-hygiene: OK - no attribution, no comment-budget violations`. Docs scope: `OK - no doc files added or changed outside the docs root`.

### Tests

Cited: `ran:` @ 6f4a286 (22 files), @ c11aa37 (8 files) and @ 474246e (3 files, round 1), all pass and all ancestors of the head. The changes since reach no test: they are in `docs/` and `project-plans/`, and tests use made-up copies of those files. This rests on searches, not on reading all 110 files.

skipped: all test files -> d5dfdc3..3e58cbb changes only docs/ and project-plans/, which no test reads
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
- Questions to the user are hard to read, and two open questions on the PR review and the auditor: `project-plans/proposals/unfinished-items.md`

### Open questions

- None bars the verdict.
- Whether `onFailure: "block"` really stops a call on this machine when a guard times out rests on Claude Code's docs. No live test was found.
- Whether `~/.claude/hooks/remove-lane.py <path>` runs with no prompt can only be seen after the install.
