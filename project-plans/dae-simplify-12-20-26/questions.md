# Questions: dae-simplify-12-20-26 (piece 0, the planner asks)

Marks: (current guess) is the option the plan is drafted on today. (recommended) is the planner's advice. They are different marks and one option may carry both.

## Read-back

Confirmed by the user 12-23-26: "Yes, that is it". Twelve lines, one per thing piece 0 delivers:

1. The planner asks instead of guessing; a guess is never built in silently. (12-22-26; 12-23-26 "making sure we ask over assume")
2. Asking is easy: one question shape, plain words, 2 to 3 options, what the planner would do if it did not ask. (12-23-26 "making asking easy")
3. Questions are kept in one file, in the plan's own folder, and the reply points to it. (12-23-26)
4. A guess reaches the user as a question, shown as one option with its own mark. (12-23-26)
5. The planner may ask at any step; a blocking question is asked at once, others at the end of the step. (12-23-26)
6. When a draft fixes little, the planner comes back with questions instead of another draft. (12-22-26)
7. Questions come in a wizard, never in chat text; a written answer returned as "skipped" is asked again. (12-22-26, 12-23-26)
8. Before drafting, and when the ask changes, the planner writes "here is what I think you asked" for the user to confirm. (12-23-26)
9. A fresh reviewer checks every plan, live plans included, with four questions: do we understand the ask, is this what was asked, is there drift, is anything missing. (12-22-26; 12-23-26)
10. Plan, code and PR reviews come to the user after 3 rounds, or sooner if the blocking count did not go down; any time something comes to the user the count starts again at 3. (12-22-26; 12-23-26)
11. Plans are built from the smallest pieces, joined into lanes that do not block each other, every piece detailed; phases only when too big. (12-22-26, 12-23-26)
12. The asked / done / open table is a progress page kept up to date through the run, seen on a phone, local file as fallback, deleted after the PR merges. (12-23-26)

## Q1 (answered 12-24-26: "Teach the plan tool the questions file (current guess) (Recommended)"). The questions file needs a small script change. Which way?

`plan-lifecycle.sh` knows a fixed list of files a plan may have beside it. A questions file is not on it, so today `plan-lifecycle.sh check` fails on this very file and `promote` leaves it behind with a warning.

- a. Add `questions` to that fixed list (two lines in `plan-lifecycle.sh`, plus its test). Plan subphase 2.2 does this and is listed in the guard-hook warning. (current guess) (recommended)
- b. Keep the questions as a fourth block at the end of the spec file instead. No script change, but the spec rule gains a block and the plan check must skip it.

## Q2 (answered 12-24-26: "Yes but they should be more focused on making sure the structure and content of the report is correct. A hyper detaild report that doesnt have the info layed out the ewaey i want or that is missing what i want alltogether is useless, no mater how acurate or detailed it is. Recently at work this exact issue cam up. Your analysis report was very acurate and deteailed but it missed the point and theirfore was missing key info that was being asked for."). Which plans get the four-question check?

- a. Every plan that has a plan gate today: the build types and live (live at the lowest rigor gets the check for the first time). (current guess)
- b. Also the diagnose report and the sync reconcile plan, whose gates do not run the plan check today.

## Q3 (answered 12-24-26: "A script also refuses (Recommended)"). Should a script make sure the four answers are there?

- a. Text only: the plan check's instructions require the four answers in its report. (current guess)
- b. Text, plus `validate-report.sh` refuses a plan review round that lacks the four answers (a script change).

## Q4 (answered 12-24-26: "dae and the planner only (current guess) (Recommended)"). Where do the "current guess" mark and the "skipped means ask again" rule live?

- a. In the dae orchestrator and the planner only, where you asked for them. (current guess) (recommended)
- b. In the universal ask-via-wizard rule, so every agent and skill follows them.

## Q5 (answered 12-24-26: "Leave it saved (current guess)"). The saved P1 item "planner can narrow an ask through an assumption" overlaps piece 0: today the plan check passes a change from the ask if the plan calls it deliberate. Take it into piece 0?

**Changed 12-29-26:** the user chose "Yes, prove it in this first PR (Recommended)" (N2), so this item is now closed inside piece 0 (S61).

- a. No, leave it saved for its own run. (current guess)
- b. Yes: the plan check turns such a change into a question for you instead of passing it.

## Q6 (answered 12-24-26: "The state file piece (current guess)"). The forced ask on an unanswered auditor report (spec S35) needs plan C's auditor. Which later piece carries it?

- a. Piece 3, with the state file. (current guess)
- b. Plan C, with the auditor itself.

## Q7 (answered 12-25-26: "Later, saved as its own item (current guess)"). Your Q2 answer named an analysis report. Analyze, map and prove runs write reports with no planner and no plan check today. Should piece 0 give them the four questions too?

- a. Not in piece 0: save it as its own later item, planned with the improved planner. (current guess)
- b. Yes, in piece 0: a cold check asks the four questions of the report (answers the point, laid out as asked, nothing missing) before it reaches you. This adds a check step to the report and proof flows.

## Q8 (answered 12-25-26: "Added to the existing plan review record (current guess)"). A sync run checks a plan that already has a folder, often with a plan review record from its first run. Where do the sync check's rounds go?

- a. Appended to that folder's existing `plan-review.md`, as new numbered rounds after the old ones. (current guess)
- b. A separate record just for the sync check. This needs one more record kind taught to the plan tool.

## Q9 (answered 12-25-26: "No, it was checked in its own run (current guess)"). A `--plan` adoption reuses a plan that was already approved in another run and skips the plan gate. Should it still get the four-question check?

- a. No: it passed a plan gate in its own run, and the check runs again if a later round sends it back. (current guess)
- b. Yes: run the plan check, with the four questions, on every adopted plan before building.

## Q10 (answered 12-25-26: "Yes, every new ask (current guess)"). In a live run every new message from you is a new ask. Should each one get a read-back stop before the planner adds its phase?

- a. Yes, every new ask, as the read-back rule says. (current guess)
- b. Only when the planner is unsure what the new ask means.

## Q11 (answered 12-25-26: "Keep them (current guess)"). The plan uses three small names you have not seen. Each copies a pattern the repo already has. Are they fine?

- `- Do we understand the ask: yes|no — <evidence>` (and the same for the other three questions), under a `### Four questions` heading, in every plan review round
- `progress-page-delete-pending`, the cleanup's note that the progress page still needs deleting (same shape as today's `remote-delete-pending`)

- a. Keep these names. (current guess)
- b. Change them (say how).

## Q12 (answered 12-26-26: "Check it, show me the result, keep going (current guess)"). In a live run, phases 2 and up have no approve step today. The plan now runs the plan check on every phase. Does each later phase also stop for your approval?

- a. No new stop: run the check and show its verdict, then go on. You have not asked for a new stop. (current guess)
- b. Yes: every phase stops for your approval, like the first one.

## Q13 (answered 12-26-26: "Four checks plus 'has the parts this report needs' (current guess) (Recommended)"). Diagnose and sync reports are not plans, so the plan-shape check would fail every one. The plan adds a switch: for a report, skip the plan-shape check and instead check the parts each report must have (the ranked causes for a diagnosis; every item sorted as done, partial, dropped, diverged or unverified for a sync). Is that fine?

- a. Yes, the switch with the parts check. Without it the check fails every report. (current guess)
- b. No switch: reports get only the four questions, with the plan-shape check skipped and no parts check.

## Q14 (answered 12-26-26: "Your words in the sync request (current guess) (Recommended)"). A sync report is checked against what you asked for. Which words are those?

- a. The sync request's own ask file. The old plan's spec holds the old ask, may be missing, and gets nothing new when every item is done or dropped. (current guess)
- b. The old plan's `spec.md`.

## Q15 (answered 12-27-26: "Shortest wording, raise the limit by just the overflow (current guess) (Recommended)"). Two always-on rules (plan-format and run-artifacts) must name the new questions file. All always-on rules together have a size limit, checked by a test. Since the image fix landed, only 41 bytes are free under it (66,259 of 66,300). Naming the file in both rules needs more than that. What should give?

- a. Keep the new wording as short as it can be, and raise the limit by just the overflow, as you chose for the image fix. (current guess) (recommended)
- b. Keep the limit, and shorten other text in those two rules to make room.

---

# Part 2: questions for the work after piece 0

These are for the pieces planned after piece 0. Nothing in piece 0 waits on them. They are here, not in a separate file, because the plan tool rejects any extra file name beside a plan. A name like `<plan-id>.later-questions.md` would still be rejected after piece 0 teaches it the `questions` name.

How to read them:
- They are grouped by piece. Within the whole list, the ones that change the most design come first.
- **Ask first** marked the first four asked. Answers are recorded under each heading.
- "Depends on" means the question only makes sense after another one is answered.
- "If not asked" is what the planner would do without your answer.
- Where you already decided something nearby, your answer is quoted and not asked again.

Already decided, not asked again: the order of the pieces ("As listed", 12-22-26); scripts only in the shell, Python by default ("Everything allowed is managed via prebuilt python and bash scripts", 12-23-26); looking follows the same pattern ("default claude items read/write ONLY and approved commands", 12-23-26); a guard that crashes or times out refuses ("Refuse the action", 12-21-26); a start-up off switch ("Yes, a start-up switch", 12-21-26); only testers and the builder's end-to-end step write test files ("Yes, in plan A", 12-21-26); coders see pass or fail only ("Both together", 12-21-26); freeze at merge, merged phase text locked; the auditor reports straight to you and forces a stop; the plan order A, C, B, D.

## Across all pieces

### L1 (ask first). Which piece goes next?

**Answered 12-27-26 (b):** "The closed shell next, then the one-file plan (Recommended)".
You chose the pieces "As listed" on 12-22-26. Piece 1 is the completed plan as one file; piece 2 is the who-can-touch-what table and the closed shell. Since then, three guard bugs came up in one day, all in guards that read the text of a shell command:
- the art guard read `2>&1` as a file name;
- a `;` with no space hid a commit;
- another repo reported a block on the last "mark ready" step, cause not yet known.

The closed shell in piece 2 would remove most of that command reading.
- a. Keep the order as listed, piece 1 next. (current guess)
- b. Piece 2 next, then piece 1. Piece 1 is small and touches no guard, and the guard bugs are what cost you time now. (recommended)

If not asked: keep the order as listed.

### L2 (ask first). What happens to today's guards when the closed shell lands?

**Answered 12-27-26 (a):** "Remove their command reading; keep their result checks (current guess) (Recommended)".
Several of today's guards each read command text in their own way: the art guard, the attribution guard, the branch guard, the look-only guard and the lane shell guard. Once the shell runs only our scripts, most of that reading is no longer needed.
- a. Each guard's command reading is removed and the closed-shell check takes its place. What a guard checks about the result stays, for example the art guard checking the bytes of the images being committed. (current guess) (recommended)
- b. Keep every old guard as it is, and add the closed-shell check on top.

If not asked: a. Depends on L3.

### L3 (ask first). What exactly may a shell step look like?

**Answered 12-27-26 (a):** "One plain call to one of our scripts (current guess) (Recommended)".
Today's bugs came from extra shell pieces around the command: `2>&1`, a glued `;`, a command wrapped inside another. This decides how simple the closed-shell check can be.
- a. One plain call to one of our scripts per step, with its arguments. No chaining (`&&`, `;`, `|`), no redirects (`>`, `2>&1`), no `$( )`. Anything else is refused. Output handling lives inside the script. (current guess) (recommended)
- b. As in a, but also allow `2>&1` and one pipe into a short read-only filter such as head or grep.

If not asked: a.

### L4. Who writes a new script, and when may agents use it?

**Answered 12-27-26 (a):** "Planner lists it in the plan; usable in the same run (Recommended)".
You said a task with no script gets a script written (12-23-26). This decides whether a missing script stops a run.
- a. The planner lists any new script in the plan, so your plan approval covers it. It is built first in that run and can be used in the same run. (recommended)
- b. A new script is normal work. It lands by PR and can only be used after the merge and install. (current guess)
- c. You approve each new script on its own, through a question.

If not asked: b. Depends on L3.

### L5. Which scripts does each kind of agent start with?

**Answered 12-27-26 (a, with a change), typed:** a, but make "recent" pretty far back (ask me for each though as a list to yes/no on. give me the basics of what each command will do not the code itself, this is all python now yes?)
The 12-26-26 wizard on "the closed-shell list" was closed before you answered. I cannot rebuild its exact wording or options from the records, so this is my restatement of what is still open, not a copy.
- a. Start from the commands agents actually ran in recent runs, turned into scripts. The piece 2 plan shows the list per kind of agent for you to check. (current guess) (recommended)
- b. Start with no scripts and add them as tasks need them.

If not asked: a.

### L6. How do agents run a project's own test, build and install commands?

**Answered 12-27-26 (a, with a follow-up), typed:** option a... but how do we make sure tests can be run with presision instead of blanket tests. Follow-up answered 12-27-26: "Each tech names its own 'affected only' command; a project adds its own only where it differs (current guess) (Recommended)".
Those commands differ per project, and you said you will not approve blanket shell commands.
- a. One script runs a named step (test, build or install) and reads the actual command from the project's own instruction file. (current guess) (recommended)
- b. Each project gets its own small script for each step.

If not asked: a. Depends on L3.

### L7. Does the planner write full detail for only the next phase group?

**Answered 12-27-26 (a):** "The whole piece (current guess)".
This is my restatement of the second item in the 12-26-26 wizard that was closed unanswered. Its 12-23-26 form was "the planner asks its questions first, then writes full detail for only the next phase group and gets that approved; later groups stay a short outline". You answered that with the divide-and-conquer way of planning, which piece 0 builds (1.4). Whether the rest of a piece stays an outline is still open. I cannot confirm the exact 12-26 wording.
- a. No. Each piece is already one small PR, so the planner details the whole piece. (current guess)
- b. Yes. Full detail and review for the next phase group only; the rest stays an outline until its turn.

If not asked: a.

### L8. How a guard's "try to break it" cases are run, from now on

**Answered 12-27-26 (a), after "what?" on the first wording:** "Always added to the guard's test file (Recommended)".
On 12-27 the machine's own safety check refused a reviewer's script that tried to break the art guard. For PR #32 the tricky commands became normal tests in the guard's test file instead.
- a. Make that the standing rule for every guard change. Reviewers hand their tricky commands to the builder as permanent tests, run the same approved way as all guard tests, and never run probe scripts of their own. (current guess) (recommended)
- b. Decide each time.

If not asked: a.

### L9 (ask first). The six P1 items: where do they get fixed?

**Answered 12-27-26 (a):** "Each inside the piece it touches (Recommended)".
You said to save them for later, flagged P1 (12-20-26). Each one touches a piece that is coming anyway:
- a plan narrowing your ask through an assumption: piece 0's ask-over-assume, plus plan C;
- planner picks never reaching you: piece 0;
- a change to shared code not being reported: piece 5's merge check;
- stale builder reports passing: piece 5;
- records claiming an approval you did not give: piece 3's recorder;
- requirements marked met on tests that skip the real path: piece 6.

- a. Fold each item into the piece it touches; that piece re-checks the item first and closes it. (recommended)
- b. Keep them as one separate run of their own, after the pieces. (current guess)

If not asked: b.

## Piece 1: completed plan as one file

### L10. Do the planner's questions go into the finished plan too?

**Answered 12-28-26 (a), typed:** i think a, but i cant tell whats being said. to clarify as long as they are saved SOMEWHERE post merge thats fine. i dont need them twice though, if thats what b emplies.
You chose one file at the end: the plan with its spec appended (12-21-26). The questions file holds the questions as they were put to you, with your answers.
- a. No. Your answers are already copied word for word into the spec, which is appended. The questions file is removed at the end, as piece 0 sets up. (current guess) (recommended)
- b. Yes. Append the questions file as another last section.

If not asked: a.

## Piece 3: the state file and the two-screen ask

### L11. The forced stop on an auditor report comes before the auditor exists

**Answered 12-28-26 (b), after asking "why is a recommended over b?" on 12-27-26:** "Together with the auditor (Recommended)".
You put the forced stop in the state file piece ("The state file piece (current guess)", 12-24-26). The auditor itself is plan C, which comes after the pieces.
- a. Build the stop in piece 3 so that it fires when an auditor report file appears. Test it with a made-up report; it does nothing real until plan C. (current guess) (recommended)
- b. Move the forced stop into plan C, built with the auditor.

If not asked: a.

## Piece 4: PR review in three parts

### L12. Who writes the three review records before the review skill is split?

**Not yet asked.**
You chose "Block in A, skill split in C": piece 4 blocks part 3 (docs) until the documenter is done, and plan C splits the skill.
- a. Until plan C, today's single PR review writes all three part records in one pass, with part 3 refused until the docs are done. (current guess) (recommended)
- b. Move piece 4 into plan C whole.

If not asked: a.

## Piece 6: test rules

### L13. When a coder thinks a test is wrong, what happens?

**Replaced by the user's own rule.** 12-27-26, typed: this is why i dont want coders seeing current tests... coders may break fixed items trying to solve for incorrect tests. i think coders should only be able to see older tests. modifying older tests is a bigger deal anyway as they were proven correct at some point. 12-28-26 answers:
- an older test that fails or seems to need changing: "Nobody changes it without my yes (Recommended)";
- who works out whether the code or the new test is wrong: "The builder checks both against the written requirement; if it cannot tell, it comes to me (Recommended)";
- what the builder may pass back to the coder: "Which requirement is not met and what it saw happen, in its own words (Recommended)".

The rule as recorded: coders never see the new tests for their change, only older tests. The builder runs the new tests at the end of its round and decides whether the coder or the test writer is wrong. If it cannot tell, the question comes to the user. It tells the coder which requirement is not met and what it saw happen, in its own words, with no test code and no quoted expected values. Nobody changes an older test without the user's yes.
Coders may not change tests and see only pass or fail. You asked "when are tests modified and by whom?" (12-21-26). The general rule is settled (only testers write tests); this case is not.
- a. The coder reports it. The builder sends it to the contract-tester, who fixes it from the contract text, never from the code. (current guess) (recommended)
- b. It comes to you each time.

If not asked: a.

## Plan C: auditor and phase groups

### L14. Does the auditor replace the plan check's four questions?

**Answered 12-27-26 (a):** "Keep both (current guess) (Recommended)".
Piece 0 makes the plan check answer four questions about your words. The auditor would also compare your words with what was made.
- a. Keep both. The plan check stays as it is and the auditor also looks, reporting straight to you. (current guess) (recommended)
- b. The auditor takes over the four questions, and the plan check drops them.

If not asked: a.

### L15. Is the auditor part 1 of the PR review?

**Not yet asked.** L14 is answered, so it can be asked now.
Part 1 of the three-part PR review is "the plan against your words", the same comparison the auditor makes. Depends on L14.
- a. Keep both, as now planned. (current guess)
- b. The auditor's last report before "ready" becomes part 1.

If not asked: a.

### L16. Reports from analyze, map and prove runs: their own run, or part of the auditor?

**Answered 12-28-26 (b):** "Built into the auditor, so it checks those reports before they reach you (Recommended)".
You chose "Later, saved as its own item" (12-25-26). This only asks where it lands.
- a. Its own small run after piece 0. (current guess)
- b. Built into plan C, so the auditor checks those reports before they reach you.

If not asked: a.

## Plan B: speed and trusted scripts

### L17. Build speed: shared tech tools, or each repo on its own?

**Answered 12-27-26 (a), through the precise-tests follow-up to L6:** "Each tech names its own 'affected only' command; a project adds its own only where it differs (current guess) (Recommended)".
You asked this as an open idea (12-19-26: "maybe we lean on each repo to manage this part on its own(?)").
- a. Shared: each tech's skill names its fast "only the affected tests" command. A repo adds its own only where it differs. (current guess) (recommended)
- b. Each repo manages it in its own instruction file.

If not asked: a.

## Plan D: text trim

### L18. How the either-way cuts reach you

**Answered 12-28-26 (a):** "One batch per file, each cut shown before and after with the reason (current guess) (Recommended)".
You asked that every cut that could go either way comes to you (12-21-26).
- a. One question batch per skill or rule file, each cut shown as before and after, with the reason. (current guess) (recommended)
- b. One list for the whole pass, answered in one go.

If not asked: a.

## Art approval

### L19. Is the "sprite names only" item done?

**Answered 12-28-26 (a), keep open:** "Keep it open until I see a real approval question (current guess) (Recommended)".
The image fix (PR #31) now always shows you a picture and never asks you to judge art by path names. Your 12-23-26 words asked for the sprite name, not the path.
- a. Close it; the picture covers it. (current guess)
- b. Keep it open: the question text should also list each sprite by name, with the path hidden.

If not asked: keep it open until you look at one real approval question. I cannot tell from the files alone whether it meets your words.

## Decisions taken outside L1 to L19

- **Every bash script is dropped or rewritten in Python, all inside the closed-shell piece.** 12-27-26, typed: i want them all done together because we need to cull the un needed, and get things stable asap (which means moving to python). 12-28-26: "Yes, all inside the closed-shell piece" (the option read: planned as several small lanes, with a keep / drop / merge list of every script for you to yes/no first).
- **Session status page.** 12-28-26: "A Claude artifact page, deleted when this session's work is done (Recommended)". That is a page for the whole session, across runs. It is NOT piece 0's progress page (3.3, 4.2), which covers one run and is deleted after that run's merge; 3.3 is not widened. The session page is saved as its own item. N4 answered 12-29-26: dae offers it only when a session gets big, with yes recommended.

## New questions raised by the 12-27-26 and 12-28-26 answers

The ones that change the most design come first. L12 and L15 above are still open and are repeated at the end.

### N1. Which tests count as "older" tests a coder may see?

**Answered 12-28-26, typed:** tests from current base branch (we branch off dev not main most of the time)
Your rule: coders see only older tests, never the new tests for their change. This decides where the line is drawn.
- a. Tests that were already on the main branch when the run started. Every test written in this run is hidden from coders, in every lane. (current guess) (recommended)
- b. Tests that existed when that coder's step started. A test written earlier in the same run by another lane counts as older.

If not asked: a.

### N2. Two P1 items touch piece 0, where you chose to leave them out. Where do they go?

**Answered 12-29-26, asked again in plainer words after "what?" on 12-28-26:** "Yes, prove it in this first PR (Recommended)". Piece 0 closes both items: 1.1 and 4.1, specs S61 and S62. This replaces Q5's "Leave it saved (current guess)" for the first item.
You chose "Each inside the piece it touches" for the six P1 items. Two of them, "a plan can narrow your ask through an assumption" and "the planner's own picks never reach you", touch the planner and the plan check, which is piece 0. For one of them you chose on 12-24-26 "Leave it saved (current guess)". Both also touch the auditor in plan C.
- a. Plan C. After piece 0 lands, plan C first checks how much piece 0's "ask over assume" already fixed, then closes what is left. (current guess) (recommended)
- b. Add them to piece 0 now. That changes piece 0 at its plan check.

If not asked: a.

### N3. The two yes/no lists in the closed-shell piece: one list or two?

**Answered 12-28-26 (a):** "Two lists: existing scripts first, then new ones (current guess) (Recommended)".
You want a yes/no list of every existing script (keep, drop or merge) and a yes/no list of the new scripts made from commands agents ran.
- a. Two lists: first the existing scripts (keep, drop, merge), then the new scripts grouped by kind of agent. Each line is one plain sentence of what the script does. (current guess) (recommended)
- b. One combined list, grouped by kind of agent.

If not asked: a.

### N4. The session status page: when is it built?

**Answered 12-29-26, after the user asked back:** "Only when a session gets big, with yes marked recommended (Recommended)". The session page is its own small PR after piece 0; piece 0 does not change for it.
Piece 0's progress page covers one run and is deleted after that run's merge. The page you chose covers the whole session across runs, and is deleted when the session's work is done. That is not covered yet, so it is saved as its own item.
- a. Its own small change, right after piece 0 and before the closed shell. (current guess)
- b. Add it to piece 0 now, by widening its progress page to the whole session. That changes piece 0 at its plan check.
- c. Later, with plan C, beside the auditor's reports.

If not asked: a.

### L12 (repeated). Who writes the three PR review records before the review skill is split?
- a. Until plan C, today's single PR review writes all three part records in one pass, with part 3 refused until the docs are done. (current guess) (recommended)
- b. Move piece 4 into plan C whole.

### L15 (repeated). Is the auditor part 1 of the PR review?
You chose to keep both the auditor and the plan check's four questions (L14). Part 1 of the PR review is "the plan against your words", the same comparison the auditor makes.
- a. Keep both. (current guess)
- b. The auditor's last report before "ready" becomes part 1.

## Answers after plan gate round 8 (12-29-26)

- Gate corrections: "Save my corrections with my words, like any other answer (Recommended)". Built into 1.1 and 4.1 (S61).
- Left-out parts: "Yes, each left-out part is put to me as a question (Recommended)". Built into 1.1, 4.1 and 4.4 (S61); an existing dated answer counts, with no re-ask.
- What a pick is: first "what?", then, asked again with an example: "Only choices that change what I get (Recommended)". Built into 1.1 and 4.1 (S62).
- Live later phases with a blocking verdict: "Stop and ask me (Recommended)". Built into 3.4 (S56).

## Later notes from plan gate round 9 (not asked; for later work)

- OQ1: 4.4 needs a dated answer for each sync `dropped` or `diverged` item, but does not say the reviewer reads those answers from the sync request's ask file. Nothing stops the confirm-the-diff gate from asking about an item the user already answered.
- OQ2: it is not written down whether a spec already marked `dropped` by a dated Rounds row counts as the dated answer for its `Not planned:` line. This plan passes either way.
