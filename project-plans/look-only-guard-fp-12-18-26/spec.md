# Spec: look-only-guard-fp

### Ask of record

**12-18-26** — The user answered a question. The question was: "The audit's PR review passed but can't save its review file: PR #25's look-only guard blocks the reviewer from creating the folder for it, so the audit PR (#26) can't be marked ready. How do you want to handle it?" The user's answer: "Fix the guard first (Recommended)". That option's text: "Leave PR #26 as a draft, start a bugfix run for the look-only guard (it also blocked mkdir, xargs, for, awk, python3 here), then come back and finish PR #26."

**12-18-26** — Fix order, the user's answer: "Look-only guard first". The other fix (pr-ready-hygiene-guard false blocks on the word "ready") is a SEPARATE later run and is out of scope here.

### What was observed (complexity-audit analyze run, ship: publish, 12-17/18-26)

- In the explore committee, the look-only shell guard (`agent-agnostic/hooks/look-only-shell-guard.sh`, added by PR #25) refused `mkdir`, `xargs`, `for`, `awk`, `python3` and `find -exec`. The committee had to create its folder with the Write tool, and some counts stayed approximate.
- review-pr could not write its verdict: the guard denied a shell redirect to the report path, and refused `mkdir` of `project-plans/<slug>-MM-DD-YY/`. `report-verdict.sh` on the literal path then failed because the dir did not exist. With no `pr-review.md`, `push-pr --stage finalize` cannot run, so a published analyze run cannot finish at all.

### PR #25 post-landing check that failed (from `project-plans/completed/type-binding-12-17-26.md`)

"Run one `analyze` (published) run to its PR and confirm no step is refused by the look-only shell list. A failure is a new ask."

### Reference

- The intended contract, `docs/pipeline.md` "What each type can change": "Look-only, published: writes only inside its own run worktree, where the existing role rules decide, and the memory folder; the shell list also allows any `git`, any `gh` and the installed dae scripts."
- Every step a published look-only run's own pipeline needs (explore/committee, documenter, push-pr, review-pr with report-verdict.sh/validate-report.sh, the gate's plans-dir record folder) must work without a refused step.

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | In a published look-only run, `mkdir` (with or without `-p`) is allowed when every target is inside the run dir (`<run worktree>/.artifacts/`) or is a record folder directly under the run worktree's plans dir; a target anywhere else, including any other path in the run worktree, is denied. | `met` |
| S2 | In a published look-only run, a shell redirect (`>`, `>>`) or `tee` is allowed into the run dir, and into a `*-review.md` file inside a record folder directly under the run worktree's plans dir; a redirect or `tee` to any other path, including any other file in the run worktree, is denied. | `met` |
| S3 | In a published look-only run, a `for NAME in WORDS; do BODY; done` loop is allowed when every command in BODY passes the guard, and denied when one does not; `while`, `until`, `if` and arithmetic `for ((...))` stay denied. | `met` |
| S4 | In a published look-only run, `xargs` is allowed when the command it runs passes the guard (bare `xargs` runs `echo` and passes), and denied when that command does not (for example `xargs rm`). | `met` |
| S5 | In a published look-only run, `find ... -exec CMD ... ;` (or `+`) and `-execdir` are allowed when CMD passes the guard, and denied when it does not; `-delete`, `-ok`, `-okdir`, `-fprint`, `-fprint0`, `-fprintf` and `-fls` stay denied. | `met` |
| S6 | In a published look-only run, `awk` and `python3` are allowed (the trust published runs already give `git` and `gh`). | `met` |
| S7 | In a published look-only run these stay denied: `bash -c`, a pipe into `sh`, `env`, `eval`, `rm`, `cp`, `mv`, `touch`, `sed -i`, `pnpm install`, and any `mkdir`, redirect or `tee` outside the folders S1 and S2 allow. | `met` |
| S8 | Look-only chat runs judge exactly as before: every chat-record case already in `tests/look-only-shell-guard.test.sh` and `tests/dae-run-matrix.test.sh` keeps its result, and the commands S1-S6 newly allow stay denied in a chat run. | `met` |
| S9 | Replayed under a published look-only record, the shapes the audit run saw refused all pass: `mkdir -p` of a committee folder in the run dir, an `xargs` pipeline, a `for` loop, an `awk` program, a `python3` program, a read-only `find -exec`, `mkdir -p` of the plans-dir record folder, a heredoc redirect into its `pr-review.md`, and `report-verdict.sh` writing Round 1 into that folder. | `met` |
| S10 | `docs/pipeline.md` ("What each type can change") and `docs/known-issues.md` (run-record section) describe the published look-only shell list as it now is, and `docs/changelog` has an entry for this fix. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-18-26 | Record pass: all subphases ticked, S1-S10 set met from exit report and test record | S1-S10 met; tests 429/0, 103/0, 148/0, 69/0 |
