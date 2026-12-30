# Questions: test-picker-12-30-26

## Read-back

What I understand you asked for:

1. A small script in this repo that takes the changed files and prints the test files that mention them. It only prints the list; it does not run the tests. (12-29-26, on "a script that picks this repo's tests from the changed files": "Save it as its own small PR after this one (Recommended)")
2. The repo's `AGENTS.md` names the script, so dae runs in this repo find it and stop asking you which tests to run. (12-30-26, you picked "The test-picker script, small PR", described as "it ends the 'which tests' question in every run here")
3. The two leftovers from PR 35 are written down in `docs/known-issues.md`, not fixed: a wrong sentence in `docs/pipeline.md`, and a guard that refuses a harmless command. (12-30-26, the same pick, described as "I also save the two PR 35 leftovers in it")
4. All of it is one small PR. The session status page is a separate PR after it. (12-29-26: "its own small PR"; 12-30-26: "The test-picker script, small PR,The session status page offer, small PR")

The script is written in Python, from your words on 12-23-26, saved in `unfinished-items.md`: "lets make pyrhon our default script language too".

Confirmed by the user 12-30-26: "Yes, that is what I asked for"

## Answered questions

### Q1. What should the script do when no test mentions a changed file? (blocking)

**Answered 12-30-26** (asked again with an example): "a but i want the auditor to get this somehow so it/i can decide if tests should be made or not". (a = say so and carry on)

This will happen. Today 9 of the 18 shared rule files and 6 of the 45 files in the shared hooks folder are mentioned by no test.

- **Say so and carry on** (current guess) (recommended): it prints "no test mentions <file>", and the run records that file as skipped. You are not asked.
- **Stop and ask you**: the run asks you which tests to use for that file. Nothing is skipped quietly, but the question you wanted gone comes back sometimes.
- **Run every test**: one such file makes the run use all 108 tests. Nothing is missed, but runs get slow.

### Q2. Should changed docs and plan files pick any tests? (blocking)

**Answered 12-30-26:** "No, they pick nothing (current guess) (Recommended)"

I found no test that reads this repo's real docs or plans. Some tests only use the same file names in made-up examples: a change to `docs/changelog` alone would pick 11 tests that do not check it. Almost every PR changes the changelog.

- **No, they pick nothing** (current guess) (recommended): files under `docs/` and `project-plans/` are left out, and the script says so. A docs-only change runs no tests.
- **Yes, treat them like any other file**: nearly every PR runs those 11 extra tests, with no real gain.

### Q3. Some tests check a whole folder and never name the files in it. Should the script pick those too? (blocking)

**Answered 12-30-26** (third time asked): "Yes, pick them too (Recommended)"

Example: one test checks the header of every rule file, and another checks the wording of every rule, skill and agent file. Matching on file names alone can miss both.

- **Yes, pick them too** (current guess) (recommended): changing a rule, skill or agent file also runs the tests that check its whole folder. A few more tests run, and fewer mistakes get through.
- **No, names only**: the script stays simpler, but a broken rule header could pass a run unseen.
