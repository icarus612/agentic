# Plan: unchanged lines break a comment run in check-diff-hygiene

> [!WARNING]
> **This plan edits a script in the hooks folder.**
> - **1.2** `agent-agnostic/hooks/check-diff-hygiene.sh`: the comment scan's diff collector and run counter. The script is called by the wired guard `pr-ready-hygiene-guard.sh` (it blocks `gh pr ready`) and at builder teardown, so a wrong change either blocks every PR flip or lets real comment banners through.

## Phase syllabus

- [ ] Phase 1: Regression tests, then the fix
  - [ ] 1.1: Failing regression tests for separated comments
  - [ ] 1.2: Unchanged lines break a comment run   (after: 1.1)

## Goal & scope

**Goal.** In `check-diff-hygiene.sh`, an unchanged (context) line inside a file's diff section ends a comment run, the same way a hunk boundary already does. Separate one-line comments with unchanged code between them then stop adding up to a false `COMMENT BANNER`. Reword pairing stays per hunk, and the density numbers do not change.

**Cause (observed).** In the comments scope, the collector loop at `agent-agnostic/hooks/check-diff-hygiene.sh` lines 182-192 keeps only `+` lines, `-` lines and `@@` breaks. A context line (it starts with a space) matches no branch and is dropped, so the run counter at lines 218-230 sees the separated comments back to back. Reproduced in a scratch repo on 12-17-26 with the installed copy (byte-identical to the source, checked with `diff -q`): a file moved with `git mv` and given six one-line comments, one above each function, gave `COMMENT BANNER in new/f.go: 6 consecutive added comment lines (limit 2)` and exit 1. The diff had one hunk, and git showed blank context lines as a single space.

**In:** new cases in `tests/check-diff-hygiene.test.sh`; a context-line entry in the collector and a run break for it in `check-diff-hygiene.sh`, plus a one-line update to the comment above the collector; the changelog line at Record.

**Out:**
- The `near added-line N` number in the finding. It indexes a list that also holds break markers and leaves out paired reword lines, so it is already approximate. Each context break adds one more marker, so the number moves further from the true added-line. No test checks it. See decision D2.
- Removed (`-`) lines between added comments. They do not break a run today and still will not.
- The attribution scope and remote-mode plumbing. Neither changes.

## Stack & MAJOR versions

- Bash, with `set -uo pipefail` (shebang `#!/usr/bin/env bash`, `check-diff-hygiene.sh` line 1). The scan logic is an embedded Python 3 heredoc (lines 92-269). Local `python3 --version`: 3.11.7.
- git 2.34.1 (`git --version`). Rename detection is on by default for `git diff` on this version: the scratch repro showed `similarity index 63%`, `rename from`, `rename to` with no extra flags.
- No package manifest applies; the repo is shell and markdown (`AGENTS.md`).

## Conventions to enforce

- `minimal-code-comments`: at most one or two comment lines in the change, in the hook and in the tests. Test cases follow the file's `# <n>` header style with no prose above them. `check-diff-hygiene.sh` itself runs over this lane's diff at builder teardown.
- `source-push-sync` (this repo): edit only the repo copy under `agent-agnostic/hooks/`, never `~/.claude/hooks/`. The install happens after the merge with `sync-install.sh`.
- Change files with Write or Edit only. No `sed -i`, `awk -i`, `perl -i` (denied in `agent-specific/claude/settings.json`).
- Tests follow the existing harness in `tests/check-diff-hygiene.test.sh`: `new_repo`, `start_feature`, `commit_all`, `expect_hunks`, `expect_clean`, `expect_violation`, `expect_out`, `expect_not_out` (lines 29-100, 301-322). Numbering continues after case 22.
- Public repo: test fixtures and code use generic names only (`f.go`, `F1`, `note`), never a private project's names or paths.
- Affected-only tests (`test-scope`): the affected test file is `tests/check-diff-hygiene.test.sh`. `tests/pr-ready-hygiene-guard.test.sh` calls the same script and is also affected.

## Phase 1: Regression tests, then the fix

### 1.1: Failing regression tests for separated comments

- **File scope:** `tests/check-diff-hygiene.test.sh`.
- **Specs:** S1, S2, S3, S4, S5
- **Pattern to follow:** cases 3 and 10 (lines 135-145, 259-273): build a base file, `start_feature`, rewrite it, `commit_all`, check the hunk count with `expect_hunks`, then `expect_clean` or `expect_violation`. Use `expect_not_out` (line 315) for "no `COMMENT BANNER`".
- **Reproduction (observed, scratch repo, installed hook):** base `old/f.go` holds six functions `F1`..`F6`, each `func Fn() int {` / `return n` / `}` plus a blank line. On `feat`, `git mv old/f.go new/f.go`, then add `// Fn returns n.` above each function. Run `check-diff-hygiene.sh --base main --repo-dir <repo> --scope comments`. Observed: exit 1, `COMMENT BANNER in new/f.go: 6 consecutive added comment lines (limit 2)`. Expected: exit 0.
- **New cases** (append after case 22, before the summary lines):
  - **23, S1:** a `.ts` file. The base has lines `a`, `b`, `c` of code. The feature adds a one-line comment above each, so three comments are separated by unchanged lines. `expect_hunks 1`, then `expect_clean`. Red today: the three comments form a run of 3. Two comments would not be red, because the limit is 2.
  - **24, S2:** the rename repro above, with generic names. The fixture also asserts that `git diff main...HEAD` holds `rename from`, and fails the case as a fixture error when it does not (the same shape as case 11, lines 287-297). Then `expect_hunks 1` and `expect_clean`. Red today.
  - **25, S3:** one hunk with two separated one-line comments plus one block of three consecutive added comment lines. `expect_violation "COMMENT BANNER"`, and the output names `3 consecutive`. Green today only if the reported length is already 3. Check it red against the expected `3 consecutive` text: today the run is 5.
  - **26, S4:** base: one code line `x`, then `// o1`, `// o2`, `// o3`, then two code lines `a1` and `a2`. Feature: `x`, `a1`, `// n1`, `// n2`, `// n3`, `a2`. The comments are reworded, not moved verbatim, so the hunk reads `-o1 -o2 -o3`, ` a1`, `+n1 +n2 +n3`: three removed and three added comment lines in one hunk with `a1` unchanged between them. `expect_hunks 1`, then `expect_clean`. Green today. It guards against a fix that splits the hunk at context lines for pairing.
  - **27, S5:** base: 12 blocks of 3 code lines. Feature: before each block, add `// note i` and one new code line. That is 24 added lines, 12 of them comments, with 36 context lines in one hunk. `expect_violation "COMMENT DENSITY"`, the output holds `12/24`, and `expect_not_out "COMMENT BANNER"`. Green today. It fails a fix that counts context lines in the total (12/60 = 20%, under the 25% limit), so it pins the density numbers.
- **Acceptance:** cases 23, 24 and 25 fail against the unfixed script, and the builder records the failure output before 1.2 starts. Cases 26 and 27 pass against it. Cases 1-22 are untouched. Every fixture passes `check-diff-hygiene.sh` itself (the lane diff is scanned at teardown), so no case header carries prose.
- **Test approach:** `bash tests/check-diff-hygiene.test.sh` and read the `PASS`/`FAIL` lines for 23-27. Assert on the output text, not only the exit code.
- **Test oracle:** `new contract tests`.

### 1.2: Unchanged lines break a comment run

- **File scope:** `agent-agnostic/hooks/check-diff-hygiene.sh`.
- **Specs:** S1, S2, S3, S4, S5, S6
- **Pattern to follow:** the existing `@@` break. The collector appends `None` at a hunk header (line 188), and the run counter resets on `None` (lines 220-223). Make the context line a second kind of break that only `lines` sees:
  - In the collector (lines 182-192), add a branch for a line that starts with a space while `cur is not None`, and record it as a context entry in `added[cur]`. Headers (`diff --git`, `index`, `similarity index`, `rename from/to`, `new file mode`) and `\ No newline at end of file` never start with a space, so they are still skipped.
  - In the hunk split (lines 198-203), the context entry stays inside its hunk. Only `None` splits hunks, so pairing stays per hunk (S4).
  - In the pairing loop (lines 207-217), a context entry appends one `None` to `lines` and adds nothing to `tot`. `rc` already counts only `-` comment lines. The run counter then breaks on it, and `real` (line 232) drops it, so `ncom`, `tot` and `pct` are unchanged (S5).
  - Change the comment at lines 178-180 to say that a hunk boundary or an unchanged line breaks a run. Keep it to one or two lines.
- **Acceptance:** cases 23-27 from 1.1 pass. Cases 1-22 still pass (S6). The diff touches only the collector, the pairing loop and that one comment. `tests/pr-ready-hygiene-guard.test.sh` still passes.
- **Test approach:** `bash tests/check-diff-hygiene.test.sh` and `bash tests/pr-ready-hygiene-guard.test.sh`, both affected-only per `test-scope`. Then rerun the scratch repro from 1.1 against the edited source script: it must exit 0.
- **Test oracle:** `existing suite` (cases 1-22 and the guard test), plus the 1.1 regression cases going green.

## Lanes

Serial, one lane (lane 1): 1.2 depends on 1.1 being observed red first, and both work on the same behaviour. The file scopes do not overlap, but there is nothing to run in parallel.

## Risks, open questions, decision points

### Settled by the user (plan gate, 12-17-26)

- **Guard-hook edit in 1.2:** authorized ("authorize").
- **D1. Which unchanged lines break a run:** every context line ("Every unchanged line (Recommended)"). Accepted gap: an added comment, then an existing comment line, then two more added comments gives no run of 3. The rejected option was to break only on context lines that are not comments.
- **D2. The `near added-line N` number:** left as it is. It already counts break markers, and each context break adds one more, so it only points a reader near the spot. No follow-up was asked for.
- **D3. Private details in the spec:** removed ("Remove them (Recommended)"). The Ask of record was copied from a redacted ask file that the user approved before the first commit. The redacted file replaces the project name, the PR number and local paths with bracketed placeholders and says so in its redaction note. The plan text and test fixtures use no private names.
- **Plan:** approved ("approve").

### Risks

- A diff tool that strips trailing whitespace would show a blank context line as an empty line, not a single space. That empty line would still be dropped, so the old false positive would come back for blank separators only. `git diff` and `gh pr diff` both emit the single space; the scratch repro showed ` $` under `cat -A`.
- Cases 26 and 27 are guards, not regressions: they pass before and after the fix. Their value is that they fail the two likely wrong fixes (splitting hunks at context lines, or counting context lines in the total). Case 26 depends on git aligning the removed and added blocks into one hunk. `expect_hunks 1` checks that.

### Assumptions not yet verified

- That `git diff main...HEAD` in the test sandbox detects the rename (case 24). It depends on the user's global git config, which was not read (`git config` is denied). Case 24 asserts `rename from` itself, so a missing rename shows up as a fixture failure, not as a silent pass.

## Skill mapping

| Work | Who |
|---|---|
| 1.1, 1.2 | one `builder` lane, with `contract-tester` for 1.1 and `coder` for 1.2 |
| Changelog line in `docs/changelog` | `documenter`, at Record |
| Gates | `review-plan`, `review-code`, `review-pr` |
| Install after merge | the user's merge, then `sync-install.sh <old>..<new>` from the main checkout (`source-push-sync`) |

## Post-landing checks

- After the merge and `sync-install.sh`, confirm that `~/.claude/hooks/check-diff-hygiene.sh` matches the merged source (`diff -q`).
- Rerun the reproduction command from the Ask of record, read-only, in the reporting project's worktree. The `COMMENT BANNER` for the moved file named there must be gone. If any other finding remains, it is that project's own to fix, not a regression here. If the banner is still there, the case becomes a new ask.
