# Spec: checksum lock on the always-read rule files

### Ask of record

Copied word for word from the spec of `hook-rebuild-12-29-26`. Only the entries that concern this piece are copied.

**12-29-26 — wizard answers, the size checks on the always-read rules (found by code review round 1)** — Code review found a second, older size limit on the always-loaded rules in another test (agent-headers): 66,000; already failing before this PR (66,259); this PR makes it 66,498; what should happen to it (raise it to match / remove the duplicate / leave it failing), typed answer: Why are we checking size? What is this accomplish even? Then: given that, what should this PR do with the size checks (keep one, delete the duplicate / remove both / leave both), typed answer: this makes no sense.... Then: do you want a test that fails when the always-read rule files get longer (no, delete it, both copies / yes, keep one copy), typed answer: these seems like the dumbest way to handle this. can we not have a checksome to make sure they dont CHANGE without permission.... like what if yuu change it by making it smaller? this rule was so porly thought through... Then: your idea, always-read rule files are locked by checksum and cannot change without your permission; where should that be built (with the hook rebuild, the closed-shell part, which is next, recommended / in the small bug-fix PR right after this one / in this PR): "With the hook rebuild (the closed-shell part), which is next (Recommended)". Until the checksum lock exists, what happens to the two length tests in this PR (delete both now, recommended / keep them until the lock replaces them): "Delete both now (Recommended)".

**12-29-26 — wizard answers, the planner's read-back and Q1 to Q3** — Is this what you asked for in the hook rebuild (1 simpler, fewer guards, same behaviour; 2 one table of who can touch what per kind of agent: read, write, run; 3 a closed shell: Claude's read/write tools plus our prebuilt scripts, one plain call per step; 4 old guards stop reading command text and keep only their result checks; 5 every bash script is dropped or rewritten in Python, after your yes/no on each; 6 starting scripts come from commands agents really ran, with your yes/no on each; 7 a checksum lock on the always-read rule files, no change, bigger or smaller, without permission; 8 no more prompt for each finished lane's worktree; 9 the guards' false refusals stop; 10 small PRs, smallest first, clear of the fork's two PRs; not in this piece: the sandbox), typed answer: is 2 needed? this can be built into the agent itself yes? or is the table just for me? explain 4 as well. what is 10? everything else is a yes. How should the hook rebuild be cut, and what goes first (the seven PRs: 1 stop the needless stops; 2 checksum lock; 3 who-can-touch-what table + Python write guard; 4 read blocks; 5 existing scripts to Python; 6 new scripts from real commands; 7 close the shell, delete old guards): "Seven small PRs, needless stops first (current guess) (Recommended)". Which worktree removals should stop asking you: "Finished builder worktrees only (current guess) (Recommended)". Two guards (the lane-files guard and the PR-ready guard) cause false refusals because they read inside scripts and code snippets for forbidden text; may they stop reading inside them, typed answer: what?

**12-29-26 — wizard answers, Q10 and Q11 as first asked (Q10's description was wrong: it said a forged record is still caught; the main session corrected this and re-asked on 12-30-26, so the Q10 answer here is superseded)** — The lane-files guard refuses any command that merely names the confirmation record, even to read it; 64 of its 145 refusals were this; may it stop refusing those: "Yes (current guess) (Recommended)". To remove a finished builder worktree without a prompt, agents call one new script, and one always-read rule file must list it (the line 'these six scripts run without a prompt' becomes seven); may that rule file get this one-line change: "Yes (current guess) (Recommended)"

**12-30-26 — wizard answer, where the checksum lock goes** — Where does the checksum lock on the always-read rule files go in the new order (order now: PR 1 the sound parts; then the scripts PR that refuses nothing new; then the PR that closes the shell and removes the old guards) (its own small PR right after PR 1: it does not depend on the closed shell, so it can land early and alone, the scripts PR and the closing PR follow, recommended / inside the PR that closes the shell / after the closed shell): "Its own small PR right after PR 1 (Recommended)"

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | The always-read rule files are locked by a checksum: they cannot change, longer or shorter, without the user's permission. | `open` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-30-26 | Saved from hook-rebuild-12-29-26 S11, wording unchanged. | saved, not planned |
