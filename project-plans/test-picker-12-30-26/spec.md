# Spec: test-picker-12-30-26

### Ask of record

**12-29-26 — wizard answer, which tests the stop-check-base run should use; this repo has no command that picks tests by changed file** (the tests the plan names for each step, recommended / the full suite), typed answer: Is that something that can be added? Would it be a major lift?

**12-29-26 — wizard answer, after the reply (yes; a small script that returns the test files that mention the changed files; an estimate, not measured)** — a script that picks this repo's tests from the changed files, when should it be built (save it as its own small PR after this one, recommended / add it to this PR / do not build it): "Save it as its own small PR after this one (Recommended)"

**12-30-26 — typed message** — do a and b

**12-30-26 — typed message** — ask me the origional quesion again and let me pick multiple

**12-30-26 — wizard answer, what should I start next, pick as many as you want, done in the order listed** (the test-picker script, small PR: a script that picks this repo's tests from the changed files; it ends the 'which tests' question in every run here; I also save the two PR 35 leftovers in it / the session status page offer, small PR / the hook rebuild / stop here for now): "The test-picker script, small PR,The session status page offer, small PR"

**12-30-26 — wizard answers, the planner's read-back and Q1 to Q3** — Read-back (1 a small script that takes the changed files and prints the test files that mention them, it only prints the list, it does not run tests; 2 the repo's AGENTS.md names the script, so dae runs here find it and stop asking you which tests to run; 3 the two PR 35 leftovers are written down as known issues, not fixed; 4 all of it is one small PR): "Yes, that is what I asked for". What should the script do when no test mentions a changed file (say so and carry on / stop and ask me / run every test), typed answer: what do you mean? Should changed docs and plan files pick any tests (no, they pick nothing: docs/ and project-plans/ are left out, and the script says so, a docs-only change runs no tests / yes, treat them like any other file): "No, they pick nothing (current guess) (Recommended)". Some tests check a whole folder and never name the files in it; should the script pick those too (yes / no, names only), typed answer: again.. what?

**12-30-26 — wizard answers, the two questions asked again with examples** — Example: a run edits the rule file 'push-policy.md'; the script looks for tests that have 'push-policy.md' written in them and finds none; what should happen then (a: print 'no test covers push-policy.md' and keep going: the run notes that this file had no test, runs the tests found for the other files, and does not stop to ask you / stop and ask me which tests to run / run all 108 tests to be safe), typed answer: a but i want the auditor to get this somehow so it/i can decide if tests should be made or not. Example: one test, 'agent-headers', opens every rule file and checks its top lines are well-formed; it never has 'push-policy.md' written in it, so a name search misses it; if a run edits push-policy.md, should that test run too (yes, run it too / no, only tests that name the file), typed answer: wait so this is an agent/rule specific question?

**12-30-26 — typed message** — what do you need from me?

**12-30-26 — wizard answer, the folder question asked a third time** — when a file changes, should the script also pick the tests that scan that file's whole folder, even though they never name the file; example: a test that checks every file in the rules folder runs when any rule file changes (yes, pick them too: a few more tests run per change, a mistake those folder-wide tests would catch is caught during the run / no, only tests that name the file): "Yes, pick them too (Recommended)"

**12-23-26 — wizard answers, closed shell and how planning is done** — When a builder needs a command that is not on the list (ask me once then remember / fixed list only): "No you’re commands are to complex/specific for this. Look at the bash command history of yours. Im not aproving blanket bash commands, and specific bash commands tend to be hyper specific one offs. Everything allowed is managed via prebuilt python and bash scripts (lets make pyrhon our default script language too) things can take in params and be flexible there but 95% of tasks you are asking about are repetitive things that may need flexible parameters and thats it". Planner asks first, then details only the next phase group (yes / no, detail the whole plan): "In my head planning is done in a sort of divide and concore sort if way. All tasks are broken into the smallest peices possible and then re merged together into non blocking lanes…"

**12-30-26 — wizard answer, the plan gate** (approve / rework / disapprove; the question listed the three steps, the plan check result, and that this repo has no CI that runs the tests): "approve"

**12-30-26 — wizard answer** — open the draft pull request for the test picker (approve / not now): "Approve"

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | Given changed files, the script prints the path of each `tests/*.test.sh` that names any of them, one per line, each once, and runs none of them. A changed test file is printed too. | `met` |
| S2 | The script also prints each test that scans a changed file's whole folder without naming the file. It works this out from the test files themselves. | `met` |
| S3 | For each changed file that no test names, outside docs and plans, the script prints a line `skipped: <path> -> <reason>`, prints the tests found for the other files as usual, asks nothing and exits `0`. The line is printed even when folder-wide tests were picked for that file. | `met` |
| S4 | Changed files under `docs/` and `project-plans/` pick no tests, and the script says so. A docs-only change prints no test. | `met` |
| S5 | The repo's `AGENTS.md` names the script as the command that picks this repo's tests, and says to copy its `skipped:` lines into the run's test record. | `met` |
| S6 | Both PR 35 leftovers are written in `docs/known-issues.md`, and neither is fixed: the wrong sentence in `docs/pipeline.md`, and the guard that refuses a harmless `check-diff-hygiene.sh` command. | `met` |
| S7 | `unfinished-items.md` has a line for the auditor piece: it collects the "no test names this file" records, so the auditor or the user can decide whether tests should be made. | `met` |
| S8 | It ships as one PR that holds only this work, with nothing of the session status page. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-30-26 | S1 to S8 written after the user confirmed the read-back and answered Q1 to Q3 | S1 to S8 open |
| 12-30-26 | Plan check round 1 (rejected, 2 blocking). Plan 1.1 rules A and C rewritten: variables are filled in before names are matched, and a test that uses a folder covers the files in it. No spec row changed | S1, S2 open |
| 12-30-26 | Plan check round 2 (rejected, 1 blocking). Plan 1.1 amended: the script's own test does not count as naming a file, except for the script and `AGENTS.md`. No spec row changed | S3, S7 open |
| 12-30-26 | Record pass, PR 37: subphases 1.1, 1.2 and 2.1 done; code review round 1 tentative, proceed | S1 to S8 met |
