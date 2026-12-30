# Questions: hook rebuild (the closed-shell piece)

The read-back is confirmed and the first small PR is drafted in `hook-rebuild-12-29-26.md`. Nothing is open for the first PR. Q6 and Q7 can wait for their later pieces.

Changed on 12-30-26, by the user's pick "Ship the sound parts now; move the closed shell up (Recommended)": the first PR is only the worktree removal and the test hook fix. The approval check was part of it until the plan gate, where the user moved it to its "Own small PR, before the old guards go (Recommended)"; that replaces the timing in the answer to Q12. This replaces "some in the first PR, the rest in the last" in read-back point 9, and the order in point 10, in "Proposed split" and in Q1. The false refusals of the three command-reading guards end with the closed shell. PR numbers in older text below are the old order.

## Read-back

Second version, after the user's 12-29-26 answers. They said yes to points 1, 3, 5, 6, 7, 8 and 9 of the first version ("everything else is a yes"). Points 2, 4 and 10 are reworded, and point 11 is new. "This piece" is the whole hook rebuild, all PRs together.

1. **Simpler guards, same behaviour.** The point is fewer and simpler hooks, not new features. (12-19-26: "the goal is not to change functionallity... the goal is to simplify the underling structure....")
2. **Each agent's own file says what that agent may read, write and run.** One small guard reads the list from the file of the agent that is acting. There is no separate table file. (12-29-26: "this can be built into the agent itself yes?" and "In each agent's own file (Recommended)")
3. **A closed shell.** Agents get Claude's own read and write tools plus our prebuilt scripts. One shell step is one plain call to one script. Anything else is refused. (12-23-26: "default claude items read/write ONLY and approved commands"; 12-27-26: "One plain call to one of our scripts (current guess) (Recommended)")
4. **Guards that guess go away; guards that check stay.** Some guards read the words of a command and guess what it will do. Once only listed scripts can run, there is nothing to guess, so they are deleted. Guards that look at the result, such as "did a forbidden file change", stay. (12-27-26: "Remove their command reading; keep their result checks (current guess) (Recommended)")
5. **Every bash script is dropped or rewritten in Python.** You say yes or no to each one first, existing scripts in one list, then new ones in a second. (12-28-26: "Yes, all inside the closed-shell piece"; "Two lists: existing scripts first, then new ones (current guess) (Recommended)")
6. **The starting scripts come from commands agents really ran, reaching far back.** You get a yes/no on each, in plain words with no code. (12-27-26: "a, but make "recent" pretty far back (ask me for each though as a list to yes/no on. give me the basics of what each command will do not the code itself, this is all python now yes?)")
7. **The always-read rule files are locked by a checksum.** They cannot get longer or shorter without your permission. (12-29-26: "can we not have a checksome to make sure they dont CHANGE without permission....")
8. **No more prompt for each finished lane's worktree.** The run's main worktree still asks once, after its PR merges. (12-29-26: "Why are tou having to ask me each time you want to remove a worktree.... wtf us this shit?" and "Finished builder worktrees only (current guess) (Recommended)")
9. **The guards' false refusals stop.** Some stop in the first PR, the rest in the last. (12-29-26: "Yes, stop it now (current guess) (Recommended)" and "All wait for the last PR (current guess) (Recommended)")
10. **Several small PRs, smallest first.** None of them changes the files the fork's two PRs are built on. A few shared pages, such as the changelog, are touched by both, and whichever merges second takes in the other's changes first. (12-23-26: "One small PR per piece (Recommended)"; 12-29-26: "Seven small PRs, needless stops first (current guess) (Recommended)" and "keep in mind the fork is doing the other 2 (the small pr's)")
11. **No bash by the end.** Agents type no shell commands of their own. The Bash tool stays only as the way to start a listed script, and those scripts are Python. (12-29-26: "to be clear we are going no bash at all by the end of this right?")

Not in this piece: the sandbox (12-22-26: "Drop it entirely (Recommended)").

Point 11 was checked against your older words. On 12-23-26 you said "Everything allowed is managed via prebuilt python and bash scripts (lets make pyrhon our default script language too)", which left room for some bash scripts. Your later words close that: 12-27-26 "this is all python now yes?" and 12-29-26 "no bash at all". One thing is still unsaid, the test files; that is Q9.

Confirmed by the user <12-29-26>: "Yes, that is what I asked for"

Added by the user in the same round, and now part of points 5 and 6: the Python scripts should be simpler and need not copy the bash structure. They must give the same end result, not work the same way inside. (12-29-26, in the answer to Q9)

## What I found

- **Why the worktree prompt appears.** Our settings file has a rule that says "always ask" for `git worktree remove` (`agent-specific/claude/settings.json:108`). A helper hook tries to approve it, but Claude Code's permissions page says: "a matching ask rule still prompts even when the hook returned `"allow"`". So the helper can never work. On 12-29-26 the five commands that removed lanes l1, l2, l3, l4 and l6 were in exactly the form the helper approves. The helper's other half approves `git branch -d`, which the settings already allow. The whole hook can go.
- **How often guards refuse.** Counted from this machine's session logs since 12-18-26, all projects. Some of these refusals are right, so this is the total, not the number of false ones:

| Guard | Refusals | Main reasons |
|---|---|---|
| Look-only runs | 215 | harmless looking commands: `sed` in a pipe (28), `for` (28), `awk` (14), `du`, `od`, `comm` |
| Lane files and progress log | 145 | 64 only named the confirmation record; about 30 were code or notes holding a protected file's name |
| File writes per role | 61 | mostly working as meant |
| Art approval | 52 | 27 only named the approvals store; 14 were real unapproved images |
| PR ready flip | 28 | 9 because a script's text holds the words; others were a real flip piped to `tail`, or notes quoting it |
| Builder launch | 15 | missing lane id |

- **The 64 confirmation refusals.** Corrected 12-30-26: the first version said they protect nothing extra. That was wrong. `confirm-check.sh` catches an approval you never gave, but not an old one used again. The first PR now closes that in the check itself (Q12).
- **The art guard is different.** It trusts its store without a second check (`art-approval-guard.sh:149`), so its name check cannot just be deleted.

## Proposed split, in order

1. **Stop the needless stops.** The worktree prompt, and the false refusals that go away by deleting guard code.
2. **Checksum lock** on the always-read rule files.
3. **Write lists in each agent's own file**, with one small Python guard on the file-writing tools that reads the acting agent's list. It replaces the per-role write guard. It comes with a checklist so no protection is lost, refuses when it crashes, and has the start-up off switch.
4. **Read lists** in the same agent files, read by the same guard: coders cannot read their lane's tests, testers cannot read the code.
5. **Existing scripts:** your keep / drop / merge list, then the kept ones become Python.
6. **The agents' new scripts:** your yes/no list from the command history, including the one that runs a project's test, build or install step.
7. **Close the shell.** Only those scripts run, and the old command-reading guards are deleted.

## Q1. Is this split right, and which PR comes first?

Blocking. You said on 12-23-26 "One small PR per piece", and on 12-28-26 that the Python rewrite is "all inside the closed-shell piece". I read that as: all inside this rebuild, but spread over several small PRs. A yes also means PRs 2 to 7 above are left out of the first PR.

- a. Seven small PRs in the order above, needless stops first. Every run gets relief at once, and the change mostly deletes code. (current guess) (recommended)
- b. Seven small PRs, but the per-agent lists (3) first. The base for the rest lands sooner. The prompts and false refusals stay until later.
- c. One PR for the whole rebuild. Nothing lands until all of it is done, and it is very large to review.

Status: answered 12-29-26: "Seven small PRs, needless stops first (current guess) (Recommended)".

## Q2. Which worktree removals should stop asking you?

Blocking. A small Python script would do the removal, and would refuse if the work is not merged or files are unsaved.

- a. Finished lanes only. After a PR merges, you are still asked once for the run's main worktree. (current guess) (recommended)
- b. Finished lanes, and the run's main worktree once GitHub says its PR is merged. You are not asked for either.

Status: answered 12-29-26: "Finished builder worktrees only (current guess) (Recommended)".

## Q3. May two guards stop reading inside scripts and code snippets?

Blocking. The lane-files guard and the PR-ready guard open every script or snippet an agent runs, and refuse it if certain words appear, even when it only reads. This is behind many false refusals.

- a. Stop reading inside them. A plain command that writes those files, or flips a PR, is still checked. The cost: until the shell is closed (PR 7), a script that writes the progress log or a lane's file, or that hides a PR flip, would not be caught by these guards. (current guess) (recommended)
- b. Keep reading, and try to tell reading from writing. Fewer false refusals, but the guards get longer, and PR 7 deletes that work.
- c. Leave both as they are until PR 7. No new gap, and the false refusals stay.

Status: answered 12-29-26: first "what?", then, after a plain explanation that named the gap, "Yes, stop it now (current guess) (Recommended)".

## Q4. What should happen now with the look-only guard, the one that refuses most?

Blocking. PR 7 replaces it.

- a. In the first PR, allow the easy harmless ones: `sed` used in a pipe, simple loops, `awk`, and small viewers such as `du`, `od` and `comm`. Commands that write or run other programs stay refused. (current guess) (recommended)
- b. Leave it until PR 7. Map and analyze runs keep hitting it until then.

Status: answered 12-29-26: "a but to be clear we are going no bash at all by the end of this right?" (the second half is read-back point 11).

## Q5. May these known problems wait for later PRs?

Blocking, because each one is left out of the first PR.

- The art guard refuses commands that only name its store, and it misses a commit hidden inside `<( )`.
- The guard that checks the main worktree after each command has open gaps, for example its own record file can be edited, and a second session can be blamed.

Options:

- a. Both wait for PR 7. The closed shell refuses `<( )` outright and removes most of what these guards do. (current guess) (recommended)
- b. Fix the art guard's name check in the first PR, and leave the rest for PR 7. The first PR grows by one guard.
- c. Fix all of them in the first PR. It is no longer small, and part of the work is deleted later.

Status: answered 12-29-26: "All wait for the last PR (current guess) (Recommended)".

## Q6. Who writes the three PR review records before the review is split? (old L12)

Not blocking. It belongs to the later "PR review in three parts" piece, not to this one.

- a. Today's single PR review writes all three, and the docs part waits until the docs are done. (current guess) (recommended)
- b. Do that whole piece together with the auditor instead.

Status: open.

## Q7. Does the auditor replace the first part of the PR review? (old L15)

Not blocking. It belongs to the later auditor piece. The first part compares the plan with your words, and so does the auditor.

- a. Keep both. (current guess)
- b. The auditor's last report before "ready" counts as the first part. One check fewer.

Status: open.

## Q8. The test hook also stops agents over throwaway scripts. Fix it in the first PR?

Blocking, because it changes what the first PR holds. When an agent writes a small script in the session's temporary folder, the test hook (`smart-test.sh`) says a test file is missing and calls it a failure. It happened twice while preparing these questions.

- a. Yes, in the first PR. Scripts in the temporary folder no longer need a test. Scripts in a project still do. The first PR grows by one hook. (current guess) (recommended)
- b. No, save it for PR 5, when that hook is kept, dropped or rewritten anyway. The needless stops go on until then.

Status: answered 12-29-26: "Yes, in the first PR (current guess) (Recommended)".

## Q9. Does "no bash at all" include this repo's own test files?

Not blocking; it is needed before PR 5. The hooks and skill scripts all become Python or go away. This repo's tests for them are bash scripts too, 108 of them.

- a. Yes. When a script is rewritten in Python, its tests are too, and the tests of dropped scripts are deleted. Nothing in bash is left, and PR 5 is much bigger, so it may need splitting. (current guess)
- b. No. The tests stay in bash. They can then prove, unchanged, that each Python script does the same as the bash one it replaces.
- c. Both, in order. The bash tests first prove the Python scripts, then a last small PR turns the tests into Python. (recommended)

Status: answered 12-29-26, typed: "a but the python scripts should be simpiler/not be afraid to not copy bash structure. having the same end result and working the same way are not the same thing.."

Which option "a" means: the wizard showed the options in another order than this file. The first one shown was "Both, in order (Recommended)", which is c here. The main session read "a" as that one and told the user so.

New requirement from this answer, for PRs 5 and 6: the Python scripts are simpler and need not copy the bash structure. Same end result, not same inner workings.

## Q10. May the lane-files guard let through commands that only read or name the approval record?

Asked twice. The first wording (12-29-26) wrongly said a forged record is always caught. Its answer, "Yes (current guess) (Recommended)", is replaced by the one below.

- a. Yes, reading and naming only. Running the script that writes the record, and any write to the record, stay refused. (recommended)
- b. No. Every such command stays refused until PR 7.

Status: answered 12-30-26: "Yes, reading and naming only (Recommended)".

## Q11. May one always-read rule file get one more line?

Not blocking, but it is part of the first PR (step 1.2). `claude-runtime.md` lists the scripts agents may run without a prompt. The new lane-removal script joins that list, so "These six" becomes "These seven" and one line is added. You asked that these files never change without your permission, so this asks for it.

- a. Yes, make that change. (current guess) (recommended)
- b. No. The rule file stays as it is, and the script is not put on the no-prompt list, so removing a finished lane may still prompt.

Status: answered 12-29-26: "Yes (current guess) (Recommended)".

## Q12. A script could reuse one of your old approvals until the last PR. How should that be handled?

- a. Close it now: the approval check itself refuses old or used approvals. (recommended)
- b. Keep the guards opening scripts, only for approval records.
- c. Accept the gap until the last PR.

Status: answered 12-30-26: "Close it now: the approval check itself refuses old or used approvals (Recommended)".

## Q13. May the PR-ready guard stop checking `bash -c '...'`, `eval '...'` and text piped into a shell?

- a. No, keep checking those three forms. The guard only stops opening script files. (recommended)
- b. Yes, leave them unchecked until the last PR.

Status: answered 12-30-26: "No: keep checking those three forms (Recommended)".

## Q14. Until the last PR, a script can write the progress log without being caught. You accepted that. May the same hold for the builders' own files?

Blocking for step 2.1. The files are each builder's contract, its final report, the file that says which agent owns which lane, and the hand-off notes. The earlier question did not name them. The new lane-removal script trusts the report and the ownership file.

- a. Yes, the same gap for all of them, until the last PR. Scripts are never opened. (current guess)
- b. No, keep opening scripts for these files only. More code stays, and a script that only names such a file is still refused until the last PR.

Status: answered 12-30-26: "Yes, same gap for those files (Recommended)".

## Q15. Should the lane-files guard also catch forbidden writes hidden in `eval`, in `bash <<< '...'`, or in text piped into a shell?

Blocking for step 2.1. It does not see these three today. It does see `bash -c '...'`, and that stays. Your earlier answer was about the PR-ready guard.

- a. Yes, catch them here too. Reading in these forms still passes. (current guess)
- b. No, leave them as they are today until the last PR.

Status: answered 12-30-26: "Yes, refuse those hidden writes now (Recommended)".

## Q16. You moved the closed shell to the next PR. How should it land?

Not blocking for the first PR; needed before the next one is planned. The shell can only be closed when the scripts agents need are there. So it must bring your two yes/no lists (existing scripts, new scripts), the new scripts, and the list of what each agent may run. The checksum lock, the write and read lists, and turning the old scripts and tests into Python follow after it.

- a. All in the next PR. The shell closes with it and the false refusals end there. It is by far the biggest PR of this piece. (current guess)
- b. Two PRs, one right after the other. The next one adds the scripts and refuses nothing new. The one after it closes the shell and removes the old guards, so the false refusals end there. Each is smaller, and the scripts are tried out first. (recommended)
- c. One kind of run at a time. The next PR closes the shell only for look-only runs (map, analyze, prove), where most refusals happen. All other agents follow in the PR after. Until then the old and the new way run side by side.

Status: answered 12-30-26: "Two PRs, one right after the other (Recommended)".

## Q17. When should the checksum lock on the always-read rule files land?

Not blocking for the first PR; needed before the next one is planned. On 12-29-26 you put it "With the hook rebuild (the closed-shell part), which is next (Recommended)". The closed shell is now two PRs: first the scripts, then the closing.

- a. In the PR that closes the shell. Closest to what you said; that PR grows a little. (current guess)
- b. As its own small PR right after the first one. The rule files are locked soonest; the two closed-shell PRs start one PR later.
- c. As its own small PR after the closed shell. The closed shell comes soonest; the rule files stay unlocked longest.

Status: answered 12-30-26: "Its own small PR right after PR 1 (Recommended)" (b here).

## Coming later, with the piece each belongs to

- Closed shell: the keep / drop / merge list of existing scripts, and the yes/no list of new scripts.
- Closed shell: where the run list lives for those that have no agent file of ours: the main session (the orchestrator) and Claude's built-in helpers such as Explore.
- Checksum lock: which files count as always-read, and how you give permission for a change.
