# Plan: a script that picks this repo's tests from the changed files

## Phase syllabus
- [ ] Phase 1: The script
  - [x] 1.1: Write `scripts/pick-tests.py` and its test
  - [x] 1.2: Name it in `AGENTS.md`                          (after: 1.1)
- [ ] Phase 2: Record
  - [x] 2.1: Save the leftovers and the auditor item         (after: 1.2)

## Goal & scope

The spec is `test-picker-12-30-26.spec.md`. The read-back and the three answers are in `test-picker-12-30-26.questions.md`.

This repo has 108 test files and no command that picks tests by changed file, so each run asks the user. `test-scope` (rung 2) already accepts "a project-provided selector, named in the project's own instruction file (AGENTS.md / CLAUDE.md)", and `build-dispatch.md` ("Test command") already looks there before asking. So the work is one script and one short section in `AGENTS.md`.

In scope: the script, its test, the `AGENTS.md` section, two known-issues entries, one saved line for the auditor.

Out of scope:
- Any hook or guard script. A hook rebuild is running in `.workflows/hook-rebuild`.
- `agent-agnostic/skills/dae/`. Nothing there needs a change; a sibling run edits it.
- The auditor itself. It does not exist yet and is a saved item (plan C).
- Fixing the two leftovers, and the session status page.

This run takes the 12-29-26 entry "a script that picks this repo's tests from the changed files" from `unfinished-items.md`.

## Stack & MAJOR versions

- Python 3.11.7 on this machine (`python3 --version`), standard library only. No manifest in the repo. Python is the user's choice for scripts (12-23-26, in the Ask of record of `project-plans/completed/dae-simplify-12-20-26.spec.md:118`): "lets make pyrhon our default script language too".
- Bash for the test, like every file in `tests/`.

## Conventions to enforce

- Few comments: `minimal-code-comments`. No attribution of any kind in commits or the PR.
- Tests are `tests/<name>.test.sh`, print `PASS`/`FAIL` lines, exit non-zero on a failure and clean up their temp folder (`tests/test-scope-wiring.test.sh:17-24`).
- Python scripts start with `#!/usr/bin/env python3` and are executable, as `agent-agnostic/hooks/art-preview.py` is.
- Lanes do not write under `docs/`. The `documenter` does. The planner writes the plans dir.

## Phase 1: The script

**1.1: Write `scripts/pick-tests.py` and its test**
- File scope: `scripts/pick-tests.py` (new), `tests/pick-tests.test.sh` (new)
- Specs: S1, S2, S3, S4
- Why `scripts/`: it is not a hook and only serves this repo, so it must not sit in a folder that installs to `~/.claude`.
- **Calls.**
  - `python3 scripts/pick-tests.py --since <ref>`: the changed files are everything that differs from the merge-base of `<ref>` and `HEAD`: committed, uncommitted and untracked (not ignored) files. A rename counts as both names, a deleted file by its old name.
  - `python3 scripts/pick-tests.py <file>...`: exactly those files. Paths are relative to the repo root; `./x` and absolute paths inside the repo also work.
  - The repo is the one that holds the script (its parent folder's parent), wherever it is called from. Each lane worktree so uses its own copy.
- **Output.** Standard output: test paths relative to the repo root, sorted, one per line, each once, nothing else. Standard error: the `skipped:` lines and notes. Exit `0` for any normal result, also when no test is picked. Exit `2` with a message and empty standard output for: no arguments, `--since` together with files, an unknown ref, a path outside the repo.
- **Which files are tests.** `tests/*.test.sh`, directly in `tests/`, that exist now. The script reads them and never runs them.
- **Reading a test.** Both rules below read each test twice: its plain text, and an expanded text where variables are filled in. To expand, go through the lines from top to bottom. A line that is only `NAME=value` sets a variable: the value has no spaces, may be in quotes, and `local`, `readonly` or `export` may come first. In every line, replace `$NAME` and `${NAME}` with the value set earlier in the same test, repeated until nothing changes. `"$NAME"/x` reads as `"$NAME/x"`. A variable with no known value stays as written.
- **Rule A, by name.** A test is picked when its plain or expanded text, comments included, holds the changed file's name as a whole word: not touching a letter, digit, `_` or `-` on either side, nor a `.` before it. `SKILL.md`, `AGENTS.md` and `README.md` are too common alone, so they must appear with their folder (`dae/SKILL.md`). The expanded text makes `DAE_DIR="$REPO_ROOT/agent-agnostic/skills/dae"` plus `"$DAE_DIR/SKILL.md"` a match (`tests/dae-spec-wiring.test.sh:93-94`). At the top of the repo these three match only as `$REPO_ROOT/<name>` or `$ROOT/<name>` in the plain text.
- **Rule B, by itself.** A changed test file picks itself, plus any test that names it.
- **Rule C, by folder.** A test that uses a folder of this repo as a folder covers every file in it. It is worked out fresh from the test files on each call, so there is no list to keep current.
  - Take the expanded text, without comment lines, lines that only set a variable, and `mkdir` lines.
  - Find each path that starts with one of the repo's top folders, except `tests`, `docs` and `project-plans`. The path may start anywhere in the line, as long as the character before it is not a letter, digit, `_`, `-` or `.`. So the text before it does not matter: `"$root/agent-agnostic/rules"`, `"$1/agent-agnostic"` and Python's `root + "/agent-agnostic/rules/*.md"` all give a path starting at `agent-agnostic`. It ends at a space, quote, round or curly bracket, backtick, `;`, `|`, `:` or `,`.
  - First, before a path is cut out of the line, each variable still unknown (`$n` or `${n}`) is replaced by `*`. So `agent-agnostic/skills/$n` and `agent-agnostic/skills/${n}/x` become `agent-agnostic/skills/*` and `agent-agnostic/skills/*/x`, and the `}` does not end the path.
  - Keep the path only if it holds a `*` or names a folder that exists. A path to one file is rule A's work.
  - A kept path covers a changed file when each of its parts fits the matching part of the file's path, from the left. Parts the file has beyond that do not matter, so a path that ends on a folder covers everything below it: `agent-agnostic/skills/*` covers `agent-agnostic/skills/explore/SKILL.md`, and `agent-agnostic/rules/*.md` covers a rule file and not a hook.
- **Why rule C does not look for scan commands.** The first draft looked for `find`, `grep -r` and similar lines. That needs a list of commands and misses other forms. The rule above needs no such list, and it also catches a test that loops over names (`"$SKILLS/$n/UPSTREAM"`). A declared table was the other choice; it needs upkeep, and the test that guards it would need this same rule to find a missing entry. The cost is a few extra tests (see the counts below), for example one that only searches for the text `agent-agnostic/`.
- **The script's own test does not count.** `tests/pick-tests.test.sh` has to write the names of real files to check the results, so rules A and C would pick it for those files and hide their "no test names this file" line. Rules A and C therefore ignore `tests/pick-tests.test.sh`, except for the two files it really checks: `scripts/pick-tests.py` and `AGENTS.md`. Rule B still picks it when it changes itself.
- **Other tests that only use a name in made-up examples.** The rules cannot tell these from a real check: both are just the name in the text. No rule is added for them. Such a test is picked, and the file counts as named, so it does not reach the auditor. Looked for in today's tests: `.gitkeep` files (`push-pr-plan-archive` creates its own), and `.gitignore` and `.gitattributes` (no test opens the repo's own copy). `docs/changelog` was the big one and is left out with all docs. Of the other named files, all but 15 have a test that writes their real path. Those 15 look meant from the tests that name them (art guards, `confirm-check.sh`, the vendored caveman files, hooks listed in the settings test), but each was not traced. A test that writes a real path only as an example still looks real; that cannot be ruled out.
- **Files no test names.** For each changed file that rules A and B do not match, print `skipped: <path> -> no test names this file`. When rule C picked tests for it, print `skipped: <path> -> no test names this file; <n> folder-wide tests picked`. This is the existing `skipped: <suite or path> -> <reason>` shape of `test-scope`, which `validate-report.sh:170` accepts with a leading `- `. No new record is needed. It is printed even when folder-wide tests run, because the user's own example (12-30-26) is a rule file whose name no test holds, and they want to decide whether to write a test for it.
- **Docs and plans.** Changed files under `docs/` and `project-plans/` are left out of all rules. Print one line: `skipped: docs/ and project-plans/ (<n> files) -> docs and plans pick no tests`. No line when there are none.
- Pattern to follow: `agent-agnostic/hooks/art-preview.py` for the script's shape; `tests/art-preview.test.sh` for a bash test of a Python script.
- Measured with a trial of exactly these rules on this repo at `1f52837` (read-only, run inline, not kept). "Must be there" lists tests checked by hand to really read the file or its folder:

| Changed file | Named by | Must be there by folder | Folder-wide picks in all |
|---|---|---|---|
| `agent-agnostic/rules/push-policy.md` | `push-policy-rule` | `agent-headers`, `neutral-wording`, `test-scope-wiring` | 8 |
| `agent-agnostic/rules/no-unrequested-art.md` | none | `agent-headers`, `neutral-wording`, `test-scope-wiring` | 8 |
| `agent-agnostic/hooks/common-helpers.sh` | none | `agy-port`, `neutral-wording`, `test-scope-wiring` | 13 |
| `agent-agnostic/skills/explore/SKILL.md` | none | `agy-port`, `caveman-vendored`, `dae-asking`, `neutral-wording`, `review-gates-spec`, `test-scope-wiring` | 12 |
| `agent-agnostic/skills/dae/SKILL.md` | `dae-asking`, `dae-spec-wiring`, `push-pr-confirmation`, `push-pr-gate-refusal`, `review-gates-spec`, `test-scope-wiring` | `agy-port`, `caveman-vendored`, `neutral-wording` | 9 |

  The last column leaves out tests already in "Named by". For `dae/SKILL.md`, plan check round 3 counted 10, not 9 (13 with the three that are also named). The extra one is `report-middle-contract`, which writes `"$DAEDIR"/map.md`. The rule reads that as one file path, not as the folder, so it gives 9. No acceptance depends on this number.

  Checked again with a simulated `tests/pick-tests.test.sh` that names all five files. Without the exemption it counts as naming all five. With it, the table is unchanged, the middle three are named by no test, and it is still picked for `scripts/pick-tests.py` and `AGENTS.md`.

  Tests picked for the last six merged PRs that changed code, out of 108: `1f52837` 43, `85bcc11` 36, `08cd789` 32, `022cd2a` 6, `f42eff0` 38, `88d24e9` 16. The scan-command rule gave 39, 32, 26, 3, 29 and 5. By rule A, 9 of 18 shared rule files and 6 of 45 files in `agent-agnostic/hooks/` are named by no test.
- Acceptance, in a made-up git repo in a temp folder that holds a copy of the script:
  1. A changed file named by two tests prints both, sorted, each once. A third, unrelated test is not printed.
  2. A test that, when run, would create a marker file is picked, and the marker does not appear.
  3. `foo.sh` does not match a test that only holds `my-foo.sh` or `foo.sh-old`.
  4. A changed `skills/a/SKILL.md` picks the test that holds `a/SKILL.md` and not the one that holds `b/SKILL.md`. A test with `D="$REPO_ROOT/skills/a"` and then `"$D/SKILL.md"` is picked too, and its file is not reported as unnamed.
  5. A changed test file prints itself. A deleted one is not printed, and tests that name it are.
  6. Rule C, one made-up test for each form:
     - `find "$DIR"` with `DIR="$REPO_ROOT/lib"` is picked for `lib/deep/x.md`.
     - `find "$root/lib/rules"` and `grep -r x "$1/lib/rules"`, where `root` and `$1` have no known value, are picked for `lib/rules/x.md`.
     - Python `glob.glob(root + "/lib/rules/*.md")` is picked for `lib/rules/x.md` and not for `lib/hooks/x.sh`.
     - `cd "$d" && find .` with `d="$LIB/$n"` is picked for `lib/any/deep/x.md`.
     - The same path in a comment, only in a `NAME=value` line, or in a `mkdir` line picks nothing. A path to one other file in the same folder picks nothing.
     - `"$LIB/${n}/x.md"` with an unknown `n` is picked for `lib/any/x.md`.
  7. The script's own test: the made-up repo gets a `tests/pick-tests.test.sh` that names `lib/lonely.md`, uses the folder `lib`, and names `scripts/pick-tests.py` and `$REPO_ROOT/AGENTS.md`. For `lib/lonely.md` it is not printed and the "no test names this file" line is. For `scripts/pick-tests.py` and for `AGENTS.md` it is printed. When it changes itself it is printed.
  8. A changed file that no test names prints its exact `skipped:` line, with the folder-wide count when there is one. The tests of the other files are still printed and the exit code is `0`.
  9. A change to files under `docs/` and `project-plans/` only prints nothing on standard output and the one docs line on standard error, even when a test names one of those files.
  10. `--since` sees a committed, an uncommitted, an untracked and a renamed file (both names), and not an ignored one. It gives the same list when called from another folder.
  11. Each exit-`2` case gives a message and empty standard output.
- Acceptance, on this repo's real files:
  12. For every row of the table, each test in "Named by" and "Must be there by folder" is printed (more is allowed). The first and last rows print no plain "no test names this file" line; the middle three print it with a count.
  13. `docs/changelog` prints no test.
- Test oracle: new contract tests.
- Tests: `tests/pick-tests.test.sh`.

**1.2: Name it in `AGENTS.md`**
- File scope: `AGENTS.md`, `tests/pick-tests.test.sh`
- Specs: S5
- Change: a short section `## Picking tests` that says:
  - This is this repo's selector for `test-scope`: `python3 scripts/pick-tests.py --since <ref>`, or with file paths in place of `--since <ref>`.
  - It prints test files. Run each printed file with `bash <file>`. For one the shell guard refuses, see `docs/conventions.md` (the sealed runner).
  - Copy each `skipped:` line it prints, as a bullet (`- skipped: ...`), into the run's test record (the exit report's `## Tests` section, or the progress log's `Tests` section).
  - In the folder tree, the `scripts/` line also names `pick-tests.py`.
- Pattern to follow: `tool-based/vitest/rules/vitest-changed-tests.md` for how a command is named; keep it to a few lines, since every session loads this file.
- Acceptance: `tests/pick-tests.test.sh` checks that `$REPO_ROOT/AGENTS.md` holds the word `selector`, the command `python3 scripts/pick-tests.py --since` and `- skipped:`, and that the script it names exists. The script then picks this test when `AGENTS.md` changes.
- Test oracle: new contract tests.
- Tests: `tests/pick-tests.test.sh`.

## Phase 2: Record

**2.1: Save the leftovers and the auditor item**
- File scope: `docs/known-issues.md`, `docs/architecture.md`, `docs/changelog`, `docs/scripts/README.md` (new), `scripts/README.md` (becomes a link), `project-plans/proposals/unfinished-items.md`
- Specs: S6, S7, S8
- Done at the record stage, not by a builder: lanes may not write `docs/` or the plans dir.
- **The `documenter` writes:**
  - `docs/known-issues.md`, leftover 1: `docs/pipeline.md` ("Changelogs and doc files live in the docs root") lists files identical to the base as "skipped". They are not rejected, but they still get a `WARNING:` line (`check-diff-hygiene.sh:329-343`).
  - `docs/known-issues.md`, leftover 2: `lane-artifact-shell-guard.sh` refused `bash <path>/check-diff-hygiene.sh ...`, because it reads the script's text and finds the progress log named there. In the same run (`stop-check-base-12-29-26`) it also refused a reviewer's scan command and a documenter heredoc. The entry says this comes from that run's report and was not reproduced here.
  - `docs/known-issues.md`, the script's limits, as listed under Risks below.
  - `docs/pipeline.md` is not changed. The user asked for the sentence to be written down, not fixed.
  - `docs/architecture.md`: the test count and the new script. `docs/changelog`: one entry.
  - `scripts/README.md` says the folder holds one entry, which stops being true. `docs/known-issues.md:622` says the next run that changes this file must move it into the docs root and leave a link. So it moves to `docs/scripts/README.md` with the new entry added, and `scripts/README.md` becomes a link to it. The entry at `docs/known-issues.md:622` then drops `scripts/` and says two READMEs, not three.
- **The `planner` writes** `unfinished-items.md`: the auditor line (already added with this plan), and at the saving step it removes the 12-29-26 entry this run takes.
- Acceptance: both leftovers are in `docs/known-issues.md`. `git diff main...HEAD` shows no change to `docs/pipeline.md`, to any `hooks/` folder or to `agent-agnostic/skills/`. `scripts/README.md` is a link that resolves, and `docs/known-issues.md` no longer lists it as a file to move. `unfinished-items.md` holds the auditor line and no longer the taken one.
- Test oracle: existing suite.
- Tests: none. `docs/` and `project-plans/` pick no tests. Check with `~/.claude/skills/review-pr/scripts/check-unfinished.sh <plan-dir> <docs-root>/known-issues.md`.

## Risks, open questions, decision points

**Settled by the user, 12-30-26:** a file no test names is reported and the run carries on; docs and plans pick nothing; folder-wide tests are picked too.

**Open questions:** none.

**Risks:**
- **What the script still misses:**
  - A test that goes to the repo's top and takes everything, so no folder is written down for that step. Two do this today: `tests/caveman-vendored.test.sh:96` and `tests/ask-via-wizard-rule.test.sh:55` copy the whole repo and run the full install sync on the copy. They are picked only when their names or folders match. A change under `tool-based/`, for example, does not pick `caveman-vendored`.
  - A file name put together in a way the script cannot fill in, such as output of a command, when no folder is written either.
  - A script used only by another script. If `a.sh` calls `b.sh`, a test of `a.sh` is not picked for a change to `b.sh` unless it names `b.sh` or its folder.
- **What it picks too often:** a test that only uses the file's name or folder in a made-up example or as search text. Such a file also counts as named, so the auditor does not hear about it (1.1 lists the ones found today).
- **No CI net today.** The full suite is meant to run in CI, but this repo's only workflow is `publish-docs.yml`, so nothing else catches a missed test.
- **Large PRs still run many tests:** up to 43 of 108 in the trial. Naming is a loose match on purpose, as the user agreed ("the test files that mention the changed files").
- **Acceptance 12 is tied to today's file and test names.** If one of them is renamed or removed, `tests/pick-tests.test.sh` fails. The script does not pick that test for such a change, because its own test does not count, and no CI runs it. Whoever renames one updates the test.
- **The records go away with the run.** The `skipped:` lines sit in the run's exit report and progress log, which cleanup removes after the merge. The auditor is planned to look while the run is live (after each builder, and before the PR is ready), so it can read them. The saved line says this.
- **This run cannot use its own script to pick tests** before 1.1 is done. It runs the tests named above.

## Skill mapping

- 1.1, 1.2: one `builder` (`coder` and `contract-tester`). One lane: both subphases touch the same test file.
- 2.1: `documenter` for `docs/` and the `scripts/README.md` move; `planner` for `unfinished-items.md`.

## Post-landing checks

- In the next dae run in this repo, the progress log's "Test command" names `scripts/pick-tests.py` and the user is not asked which tests to run. If they are asked, add a known-issues entry.
