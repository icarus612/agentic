# stop-check-base-12-29-26.plan-review

## Round 1 — 12-29-26

```
verdict: rejected
next: plan-wrong
blocking: 3
non-blocking: 5
```

Judged: `plan.md` sha256 `32fde30fc9e2…`, spec sha256 `2a34feea297c…` (last written 12-29-26 13:38). The planner rewrote both while this round was running (2.4 and S16 to S20 were added); this round judges the final text.

`validate-plan.sh`: `OK: plan is structurally valid (11 subphases)`. `plan-lifecycle.sh check <plans dir>`: `OK: plans dir layout is conformant`.

### Findings

- [blocking] **2.3 cannot pass its own test before PR 34 lands.** `tests/neutral-wording.test.sh` on this worktree prints `always_on rules total 66259 bytes, at most 66300` (41 bytes free). The new `doc-format.md` bullet, as quoted in 2.3, is 274 bytes, so the total becomes about 66533 and the test fails. 2.3 lists that test. PR 34's copy of the test has no total cap, so "Phases 1 and 2 do not depend on PR 34" is wrong for 2.3. Fix: put 2.3 (or only its `doc-format` bullet, and the matching 2.1 text check) `after: 3.1`, and correct "Order with PR 34". Trimming other always-on rules or editing the cap is not in this plan.
- [blocking] **2.4 rejects a file that the builder is not allowed to fix.** 2.4 runs at builder teardown (`builder.md` exit report: "A non-zero exit is a defect in YOUR lane: fix it"; no `success` with a failing scan) and tells the builder to move the file into the docs root and leave a link. A builder cannot write the docs root: `scope-writes.sh` builder branch refuses Write and Edit, and `parent-tree-guard.sh:171-179` flags a shell write there. So a lane that changes or adds a project README (real file, run adds or changes it) can never pass. The documenter, who may move it, runs only after every builder has passed. "None of those callers has to change" is therefore wrong. The plan must say who moves the file and how the builder reports it, with the needed files in scope and a test of that path. If the fix changes when a file is rejected (the Q8 answer), ask the user.
- [blocking] **2.4 step 3 contradicts S20.** S20: the check "prints a warning that lists them". Step 3 prints only a count above 10 files, and the 2.4 test locks that in ("11 such files give one line with the count 11"). The user said "a but warn when b"; no dated answer allows dropping the names. Fix: list them, or put the cap to the user as a question.
- [non-blocking] **A second saved entry is left behind.** On PR 34's branch `unfinished-items.md` also holds "12-29-26, the stop check compares against main, not the repo's real base", which this run fixes. The plan names only the CHANGELOG entry under "Taken from the saved list" and "Saving step". After 3.1 the stop-check entry is on the branch and stays listed as unfinished. Name both.
- [non-blocking] **2.2 and 2.4 use a narrower changelog name list than the specs.** S13 and S16 say any changelog. The list is `changelog`, `.md`, `.txt`, `.rst`. `base-race-check.sh` `is_changelog` accepts any extension, so `CHANGELOG.markdown` or `CHANGELOG.adoc` would pass both new checks. State the choice or widen it without catching `changelog.ts`.
- [non-blocking] **1.3 tests need their own run-record store.** `dae_run_store` is `${XDG_RUNTIME_DIR:-/tmp}/dae-run`. The plan sets only `HOME` to a scratch folder. 1.3 should set `XDG_RUNTIME_DIR` too, so its records never land in the real store.
- [non-blocking] **Q4 is met another way.** The user picked "Yes, the setting can name several (current guess) (Recommended)"; the plan builds no setting. The reason is written down (all changelogs are under the docs root, so none is needed). Say this to the user at the plan gate.
- [non-blocking] **Post-landing gap for S4 and S20 readers.** `comment-pr` renders the PR report through its own script; the plan does not check that the new `### Doc files outside the docs root` section survives into the report the user reads. Name that check or a test for it in 2.4.

Verified against the code: the wrong base at `workflow-diff-check.sh:64-66`, and the installed copy has the same checksum; `verify-run-scope.sh` accepts the docs root and links into it; the builder exclusion and merge-conflict exception in `scope-writes.sh` and #20 (`9af633e`); the orchestrator branch does not allow `asks/<n>.md`; a look-only run record survives `resolve-type.sh --end` (`dae-run-record.sh:128-134` clears only building runs), so S4 holds at the final stop; PR 34 is not on `main` (head `b934cb8`), touches no file of lanes 1 and 2, and its copies of `review-plan/SKILL.md` and `unfinished-items.md` hold the two quoted texts; lanes 1 and 2 share no file; the guard-hook warning lists every hook-editing subphase. The last two Ask of record entries match the ask file word for word.

Not verified: no new test was written or run; the game repo was not read.

### Open questions

None for the user. All three blocking items are plan fixes.

## Round 2 — 12-29-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 3
```

Judged: plan sha256 `dfed5e6e652d…`, spec sha256 `3ee1c5fa3c81…`. `validate-plan.sh`: `OK: plan is structurally valid (12 subphases)`. `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — read-back confirmed 12-29-26, "Yes, that is what I asked for"; S1 to S21 match the Ask of record.
- Is this what was asked for: yes — each of the nine confirmed points has a subphase (1.1 to 1.3, 2.1 to 2.5, 3.2 to 3.4).
- Is there drift: no — picks found: the docs agent moves a builder's README later (read-back answer, 12-29-26); no changelog setting is built although Q4 named one ("changelogs live in docs" and the confirmed point 4, several allowed; the plan tells the user at the gate); "README below the top folder" (Q7 answer). The changelog extension list is a build choice.
- Is anything asked for missing: no — S14 is logged as sent to six sessions, S15 is declined ("No claim needed", 12-29-26). The finding below is a plan defect in S21, not a missing item.

### Round 1 findings, checked in the current text

- 2.3 vs the size test: fixed. Every other subphase now follows 3.1, and `tests/neutral-wording.test.sh` on `origin/main` has no total size limit (only 24000 bytes per runtime translation file). No other test on main limits a file that this plan edits.
- Who moves a rejected file: fixed for the builder and the docs agent (2.5, S21). The write guards allow the docs agent's move-and-link (`dae_porcelain_abs` follows the link into the docs root). The code check in between is not covered, see below.
- Warning list vs S20: fixed. 2.4 step 3 names every file, and the test case has 12 files.
- Round 1 non-blocking: both saved entries are named (both are on `origin/main`); the name list is wider; 1.3 sets `XDG_RUNTIME_DIR`; Q4 is listed for the plan gate; 2.5 step 4 prints the warnings in the PR comment, and the extra section does not change `validate-report.sh` counts.

### Findings

- [blocking] **S21 fails at the code check.** 2.5 takes the README change out of the lane, and it lands only at Record. The integration pass (`dae/build.md` stage 4) and `review-code` (stage 5) both run before Record (stage 6). `review-code/SKILL.md` step 3 confirms each planned item shipped and routes missing code or tests as `impl-wrong`; it reads exit reports only for `## Tests`. So a run whose plan asks for a README change is judged incomplete, the lane is sent back, and the builder takes the change out again. Neither `review-code` nor `build.md` is in 2.5's file scope, and no 2.5 case covers this step. A builder criterion or test that reads the moved text has the same problem, because 2.5 step 1 lets the lane report `success` without saying how that criterion is evidenced. Fix: in 2.5, tell `review-code` and the integration pass to count a `## Docs to move` note as the delivered change, tell `builder.md` how to report a criterion that depends on the moved text, and add the files and text checks.
- [non-blocking] **`documenter.md` says the opposite of the new step.** It says the documenter writes only inside the docs root and the plan files, and reports anything else as a scope gap. 2.5 has it remove `apps/web/README.md` and put a link there, and `documenter.md` is not in scope. The guards do allow it. Add one line to `documenter.md` for the move-and-link.
- [non-blocking] **2.5 step 2 can overwrite docs.** "Put each note's text in the mirrored docs file" does not say what happens when `docs/apps/web/README.md` already exists with other text than the real `apps/web/README.md`, which is possible for any file that was outside docs. Say that the docs agent merges the two and names it in its report.
- [non-blocking] **A README in a skill folder is undecided in the text.** S17 excludes skill files; 2.4's cases list only `skills/x/SKILL.md`. This repo has three `agent-agnostic/skills/*/README.md` (vendored), and the plan's risk list of READMEs leaves them out. State whether they count and add one case.

Verified: the quoted texts of 3.1 are on `origin/main`; lanes 1 and 2 share no file; the guard-hook block lists every hook-editing subphase (1.2, 1.3, 2.2, 2.4, 3.2); the callers of `check-diff-hygiene.sh` are `builder.md`, `push-pr` and the ready guard, as the plan says; the three 2.3 to 2.5 report and write paths were read in code. Not verified: no new test was written or run; the game repo was not read.

### Open questions

None for the user.

## Round 3 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 1
```

Judged: plan sha256 `39f2d38eaeb9…`, spec sha256 `415f88b4d6d4…`. `validate-plan.sh`: `OK: plan is structurally valid (12 subphases)`. `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — read-back confirmed 12-29-26, "Yes, that is what I asked for"; S1 to S21 match the Ask of record.
- Is this what was asked for: yes — each of the nine confirmed points has a subphase (1.1 to 1.3, 2.1 to 2.5, 3.2 to 3.4).
- Is there drift: no — picks found: the docs agent moves a builder's README later (read-back answer, 12-29-26); no changelog setting although Q4 named one ("changelogs live in docs" and confirmed point 4; the plan tells the user at the gate); a README in a skill folder does not count (Q7 answer, "skill ... files", 12-29-26). The changelog name list is a build choice.
- Is anything asked for missing: no — S14 is logged as sent, S15 is declined ("No claim needed", 12-29-26).

### Round 2 findings, checked in the current text

- `## Docs to move` counts as delivered: fixed. 2.5 step 2 adds it to `build.md` stage 4 and `review-code` step 3; step 1 tells `builder.md` how to report a criterion and a test that depend on the moved text; both files are in scope with text checks. `diagnose.md` and `live.md` point at `build.md` stage 4 and call `review-code`, so they are covered. An extra exit-report section does not trip `validate-report.sh --kind exit`.
- `documenter.md` allowance: fixed (2.5 step 3, file in scope, text check).
- Merge, not overwrite: fixed (2.5 step 4, text check).
- README in a skill folder: fixed (2.4 bullet, step 2 skip, pass case). The three READMEs named as counting are real files on `origin/main`.
- Lane file scopes: no overlap. Lane 2 has `dae/build.md`, `review-code`, `review-pr`, `documenter.md`; lane 4 has `dae/SKILL.md` and `review-plan`. The one shared file, `scope-writes.sh`, has the `after: 2.2` edge.

### Findings

- [non-blocking] **A test skipped for the move may still run at the integration pass.** 2.5 step 1 has the lane report such a test as `skipped`, but the test stays in the branch, and `build.md` stage 4 runs affected tests before the docs agent moves the file. The planned sentence speaks of "the file itself" being unchanged, not of a failing or skipped test (`review-code` step 3 also asks that "their tests prove it"). Add to the step 2 sentence: a test listed as skipped for the move is not a failure or missing evidence, and it is run after the move. Narrow case: only a lane that adds a test on the text of a README or docs page.

Not verified: no new test was written or run; the game repo was not read.

### Open questions

None for the user.
