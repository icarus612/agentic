# Spec: one question before a PR that changes locked files is marked ready

### Ask of record

Copied word for word from the spec of `rule-file-lock-12-30-26`. Only the entries that concern this piece are copied.

**12-29-26 — wizard answers, the size checks on the always-read rules (found by code review round 1)** — Code review found a second, older size limit on the always-loaded rules in another test (agent-headers): 66,000; already failing before this PR (66,259); this PR makes it 66,498; what should happen to it (raise it to match / remove the duplicate / leave it failing), typed answer: Why are we checking size? What is this accomplish even? Then: given that, what should this PR do with the size checks (keep one, delete the duplicate / remove both / leave both), typed answer: this makes no sense.... Then: do you want a test that fails when the always-read rule files get longer (no, delete it, both copies / yes, keep one copy), typed answer: these seems like the dumbest way to handle this. can we not have a checksome to make sure they dont CHANGE without permission.... like what if yuu change it by making it smaller? this rule was so porly thought through... Then: your idea, always-read rule files are locked by checksum and cannot change without your permission; where should that be built (with the hook rebuild, the closed-shell part, which is next, recommended / in the small bug-fix PR right after this one / in this PR): "With the hook rebuild (the closed-shell part), which is next (Recommended)". Until the checksum lock exists, what happens to the two length tests in this PR (delete both now, recommended / keep them until the lock replaces them): "Delete both now (Recommended)".

**12-31-26 — wizard answers, the planner's read-back, day-to-day points, Q1 and Q2** — Is this what you asked for (1 the rule files every session reads can't change, longer or shorter, without your permission; 2 a checksum does the checking, any changed letter counts, no size limit comes back; 3 its own small PR; 4 the same PR fixes the few wrong sentences left from PR 36), typed answer: i think so but explain 1 better. The lock would work like this day to day, is that OK (1 your own edits need your yes too; 2 undoing an old change also needs a yes; 3 if the text changes after your yes, you are asked again; 4 it stops mistakes and careless changes, it can't stop an agent that sets out to fake your yes, because agents run under your own computer account), typed answer: woah, 4 is a big one... what do you mean? Which files should be locked, typed answer: to be clear we are talking about fpecifically locking agentic/~/.claude (post install) files so that edits to them would require approval? or is this about other projects? When should a rule change without your yes be stopped, typed answer: what?

**12-31-26 — chat, after the main session explained all four in plain words (it said: only the agentic files and their installed copies, no other project; it recommended asking once, before the PR is marked ready)** — i want ~/.claude to be virtually locked in terms of direct edits, we can only edit it through agentic which requires the code to be on main before it moves to ~/.claude, and because of that we can make it so that a change can wait until a PR is made before asking

**12-31-26 — wizard answers, the second read-back** — Is this what you want for ~/.claude and the rules (1 agents can't edit the locked files in ~/.claude, the only way in is a change in agentic; 2 only code that is on GitHub's main gets copied to ~/.claude; 3 if a PR changes a rule file, you see the old and new text and say yes or no; 4 any changed letter counts, longer or shorter), typed answer: yes but to be clear i want hooks listed as part of the "cant edit" list to... and really anything dae related in ~/.claude (not all agentic but dae specifically). When a PR changes rule files, is just before it is marked ready the right moment, one question showing every rule change, asked again if the text changes after the yes: "Yes, one question then (Recommended)". Is this the right split of what gets locked in ~/.claude (locked: rules, skills, hooks and agents; settings, own model picks and "always allow" clicks still work; the records of your approvals and the chat logs. Not locked: agents' memory notes; plugins, and skills your Claude account adds by itself; Claude's own working files, such as caches, history and login), typed answer: yes PERFECT. Can this be two small PRs (1 the lock on ~/.claude with the few sentence fixes left from PR 36; 2 the question you get when a PR changes a rule file): "Yes, two PRs (Recommended)"

**12-31-26 — wizard answers, the planner's second Q1 to Q4** — Which changes in a PR should get their own question before you merge (only rule files, recommended / rules, hooks and dae / rules and AGENTS.md), typed answer: It should give me a brief outline of everything (pre message prompt) then ask a yes no message prompt. What about your own CLAUDE.md and your three commands: "Lock them in place (Recommended)". If a locked file gets changed anyway, what should happen: "Put it back and tell you (Recommended)". Should agents be blocked from merging PRs, in every project, typed answer: Merging which prs? Child agens can merge and its really about blocking merges tk whatever we say are restricted branches (usually main/dev)

**12-31-26 — chat, while the plan was being amended for round 3** — Also i want it to be clear for both this run and future runs where we build out agentic, hooks over rules you keep saying "rule" but rules are just fancy suggestions for Claude code. We should be using hooks whenever possible and only rules as a backup or fail safe.

**01-01-27 — wizard answer, read-back of hooks over rules** — Does a block in your Claude settings count as just as good as a hook (yes, blocks count, simplest, a hook still checks afterwards and puts back anything that got changed, recommended / no, I want a hook too): "Yes, blocks count (Recommended)"

**01-01-27 — chat, the general form of hooks over rules** — specifically "code over context" anything hooks/code enforced over written things you have the power to not do.

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | A change to a locked file may be written and pushed on a branch without a question; the user is asked just before the PR is marked ready. | `open` |
| S2 | Before the question, the user gets a chat message with a brief outline of everything the PR changes in locked files: rules, hooks, dae and the rest. | `open` |
| S3 | After the outline comes one yes/no question for the whole PR. Without a yes the PR is not marked ready. | `open` |
| S4 | If any letter of a locked file changes after the yes, longer or shorter, the user is asked again. | `open` |
| S5 | Code over context: each protection here is held by code, meaning a hook, a block in the settings, a script that refuses or GitHub's own protection. Written text is only a backup. Where no code holds it, the plan marks it as text only, with the reason. | `open` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-31-26 | Saved from rule-file-lock-12-30-26 S5, split into four rows. | saved, not planned |
| 12-31-26 | S5 added from the user's "hooks over rules", which covers future agentic runs. | saved, not planned |
| 01-01-27 | S5 changed from the user's "code over context". Old value: "Each protection here is held by a hook, a deny entry or a refusing script, with rule files only as a backup. Where only text can hold it, the plan says so with the reason." | saved, not planned; after enforcement-table-01-01-27 |
