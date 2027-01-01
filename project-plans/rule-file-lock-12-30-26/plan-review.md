# rule-file-lock-12-30-26.plan-review

## Round 1 — 12-31-26

```
verdict: rejected
next: plan-wrong
blocking: 7
non-blocking: 8
```

Reviewed by five independent readers; disputed and single-reader claims were read again against the source. Claim files and trace: `.artifacts/committees/review-plan/`. `plan:N` is a line of `rule-file-lock-12-30-26.md`.

### Structural check

`validate-plan.sh`:
```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (5 subphases)
```
`plan-lifecycle.sh check`: `OK: plans dir layout is conformant`

Lanes: the two lanes share no file, and the `after:` edges are right.

### Four questions

- Do we understand the ask: yes — read-back confirmed 12-31-26 ("yes but to be clear i want hooks listed..."); the ask file and the spec's Ask of record agree word for word; S1 to S10 trace to dated entries.
- Is this what was asked for: yes — lock, main-only install, put back and tell, restricted-branch merge block; S5 is `Not planned:` with the dated "Yes, two PRs (Recommended)".
- Is there drift: yes — one pick has no dated answer: removing `disableAllHooks: true` and a bypass default mode (plan:60-64), see open question 1. Settled picks: own files told once (D1), new files moved aside (D2), both merge tools off (D3), deny and ask lists go back (D4 "permission lists and hooks go back"), choices survive an install (D4 "display and other choices you make stay", see open question 3), whole folders ("yes PERFECT"), restricted means main, dev and the base ("usually main/dev").
- Is anything asked for missing: no — every answer maps to a spec, and every spec to a step or a dated `Not planned:`.

### Findings

- [blocking] 1. **A check that is already running can undo an install.** Only `check` takes the lock (plan:123-128). `begin` and `finish` are not said to wait for it. Example: another session ends its turn just as the install starts. Its check still holds the old commit, so it puts old files back over new ones and moves new files aside. `finish`'s own check can also stop quietly and report success. Fix: the install holds the same lock for its whole run and waits for it first; `check` reads its notes only once it has the lock; `finish` never skips its check. Add the test "an install starts while a check runs". (c1-c5)
- [blocking] 2. **The lock can install code that is not on main.** The main-only test sits in the sync alone (plan:166). `finish --repo <dir>` records any folder's current commit (plan:124), and `check` then copies that commit into `~/.claude` and defends it. One mistaken run from a worktree during the build is enough. This breaks S4. Fix: `finish` refuses unless the commit is GitHub's main as last fetched, and `check` does nothing for a recorded commit that is not part of it. Add a test. (c3, c4)
- [blocking] 3. **Agents can still write to GitHub's main without a PR, and the plan does not say so.** GitHub reports no protection and no rules on this repo's main. The GitHub tools `push_files`, `create_or_update_file` and `delete_file` can commit straight to a branch, and no guard sees them. The next install accepts the result, because it is GitHub's main. Fix: close it or list it under "What stays open"; the choice is open question 2. (c1-c5)
- [blocking] 4. **The merge check can look at the wrong PR, or not finish, and let a merge into main through.** (plan:190-199) The plan does not say how the PR is found in the command. `gh pr merge -t 7 --squash 12` could look up PR 7 and merge 12. It does not say what happens when the folder is unknown (`cd "$X" && gh pr merge ...`). Several merges in one command can outlast the guard's 30 seconds, and Claude Code then lets the command run. Also, `gh pr merge --help` is listed as allowed, but today's guard refuses it. Fix: one merge per command; skip options that take a value; refuse an unknown option, more than one PR, or an unknown folder; exempt `--help` explicitly or drop that line. One test each. (c1-c5)
- [blocking] 5. **Step 3.1 cannot pass its own check.** plan:246 says the old hook's name appears nowhere outside a short list. The root `README.md:42` names it too, and the plan gives that line to the documenter, after the build. Fix: add `README.md` to the exceptions. (c1-c5)
- [blocking] 6. **"What stays open" has one wrong line and misses several.** (plan:76-81) Wrong: `disableAllHooks: true` is "removed only at the next install". The plan itself says it works from any settings file; in a project's own settings file, nothing ever removes it. Missing: `env` in the settings (it holds the base branch the merge block uses) and the `statusLine` command can be changed unnoticed; a turn that is interrupted or ends in an API error is not checked; `gh -R <repo> pr merge` and "change the PR's base, then merge" in one command are not caught; a sourceless file already there can be rewritten unnoticed; `skills/synced` is not checked. Fix: text only, no new machinery. (c1-c5)
- [blocking] 7. **The rule text put up for approval leaves two false sentences in the same rule.** Approval covers "exactly these changes" (plan:237), so the builder may not fix them. "If `python3` is unavailable the sync REFUSES this one unit" becomes wrong, because the whole Claude install will refuse (plan:169). "a key only the INSTALL has is PRESERVED, at any depth" becomes wrong, because the two off switches are removed. Fix: put both corrected sentences in the quoted text. (c1)
- [non-blocking] 8. **A rule deleted from agentic can stay installed for good.** An install without a range deletes nothing, and a range can miss the commit. `finish` then records the leftover as "no source", which protects it. In the same way, a display setting agentic changed outside the range looks user-changed afterwards and never updates. Fix: at `finish`, move aside any file that was in the last recorded commit and is not in the new one; always merge `settings.json`. (c1-c5)
- [non-blocking] 9. **After a failed install, the plan says two things.** The check "puts nothing back" (plan:148), but the next `begin` runs a check against the old commit (plan:123), which would undo the half install and report it as tampering. Fix: `begin` skips that check after an unfinished install. One test. (c3, c5)
- [non-blocking] 10. **The user may never see the message.** Claude Code's docs say `systemMessage` is shown to the user, but also that some events discard it or show it elsewhere, and say nothing specific for the turn end. The message is sent once. For `CLAUDE.md` nothing repeats it. The plan only checks this after landing. Fix: keep each notice in `install-lock/` and repeat it once at the next session start, through Claude. (c1, c3, c4, c5)
- [non-blocking] 11. **`CLAUDE.md` and `commands/` need three more sentences.** Say what happens to a new command file and to a deleted one, when the first private copy is made, and where the older copy goes before the new text replaces it. Without the last one, the older version can be lost (S7). (c3, c5)
- [non-blocking] 12. **Two cases where the sweep could move too much.** A linked folder inside a locked folder: move the link, never look inside. An unreadable or empty file list from git: write nothing and move nothing, or every installed file looks new. Neither has a test line. No such link exists on this machine today. (c1, c4)
- [non-blocking] 13. **Broken or missing `settings.json` during an install.** Today's merge treats a broken file as empty and overwrites it (`sync-install.sh:192-197`). The code moves, so say that `merge` fails and the install writes nothing, and test it through the install. Also say that a deleted file comes back without the user's own keys. (c1, c3)
- [non-blocking] 14. **S2's step does not prove S2.** 2.2 only removes dead test lines. The sentences are fixed at Record, and nothing checks them. Fix: name the PR gate as the place that compares them word for word. The quoted old texts all match the current docs. In `known-issues.md:667`, also change the sentence's end, "and so is a write to `$DIR/progress-log.md`", to "and so is one to ...". (c2, c3, c4)
- [non-blocking] 15. **The base branch is a machine-wide value here.** `CLAUDE_BASE_BRANCH` is `dev` in the user's settings, so a repo whose base is `develop` and has no setting of its own is not covered. Put that in the Record limits, and say that main and dev stay refused when the lookup of the base fails. Tests need a throwaway home. (c2)

### Where the plan could be plainer

- **One lock instead of three states.** If the install holds one file lock for its whole run, the process number, the "is it alive" test and the live mark go away. The system frees the lock when the install dies. One "unfinished" note stays. This also fixes finding 1 and a reused process number.
- **The old-value comparison for settings** is the most intricate part. It is only needed because choices must survive an install. If they need not (open question 3), the sync keeps its merge as it is, one test stays unchanged and the rule edit shrinks.
- **One path list, not two.** The plan copies the sync's source-to-install mapping into Python. The sync could hand `finish` the list it already has.
- **One merge per command** is plainer than sharing out a time budget.

### Verified

- First run on this machine is clean: all 129 installed files match main; the only sourceless one is `hooks/no-pr-merge-guard.sh`, which would be recorded and left alone. No links in the locked folders. The deny, ask, allow and hook parts already match, so no user setting changes.
- Deny patterns: 23 today plus 13 is right. They start at the home folder, so worktree and project `.claude` folders do not match. Memory notes, plans, jobs and plugins do not match. The docs confirm redirects, `tee` and recognised `sed`; `cp` and `mv` are not covered, as the plan says. The docs do not say whether menu saves are affected; the post-landing check covers that.
- The merge check leaves local `git merge` of child lanes alone, and refuses when GitHub gives no answer.
- Turn-end cost: a read-only compare took 6 ms here, plus starting Python. Small next to the existing turn-end hooks.

### Open questions

1. Should the lock undo "turn all hooks off" and "skip all permission prompts" when they show up in your settings, even if you set them yourself? The plan says yes, as its own reading. Your answer was "Only guard the safety parts".
2. Agents can write to GitHub's main with three other GitHub tools, without a PR. What should happen: refuse those tools for main and dev only, if Claude Code's newer rule form proves to work for them; turn them off completely; or leave them on and only list it? You can also protect main on GitHub yourself, which covers every tool.
3. For the caller first: which text did the D4 question show? The Ask of record says choices "stay"; the questions file says "stay until the next install". If it was the second, ask the user, because the old-value comparison can then be dropped.
4. If `settings.json` is unreadable, is "tell only" enough? The plan does that. The other way is to put agentic's copy back and keep the broken one aside.

### Not checked

- Whether the desktop app shows the message at a turn end or a session start.
- Live behaviour of any guard or deny rule; no probes and no tests were run.
- The docs pages behind plan:92-93 and plan:95.
- One member's folder listing that named the art approvals folder was refused by `art-approval-guard`; it stopped there. The text is in `claims-c5.md`.

## Round 2 — 12-31-26

```
verdict: rejected
next: plan-wrong
blocking: 4
non-blocking: 10
```

Reviewed by five new independent readers; disputed and minority claims were read again against the source. Claim files and trace: `.artifacts/committees/review-plan/`. `plan:N` is a line of `rule-file-lock-12-30-26.md` as amended.

Blocking findings by origin: 3 new, 0 left over from round 1, 1 caused by the fixes.

### Structural check

`validate-plan.sh`:
```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (6 subphases)
```
`plan-lifecycle.sh check`: `OK: plans dir layout is conformant`

Lanes: the two lanes share no file. One scheduling fault, finding 10.

### Round 1 fixes

- Fixed: 2, 3, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15.
- Fixed as asked, with a small new wording fault beside it: 1 (see finding 7 below) and 6 (see finding 8 below).
- Fixed as asked, but the fix refuses normal commands: 4 (see finding 1 below).

### Four questions

- Do we understand the ask: yes — read-back confirmed 12-31-26; the ask file's entries are word for word in the spec's Ask of record; S11 to S14 trace to dated entries.
- Is this what was asked for: yes — lock, main-only install, put back and tell, safety parts only, last good settings, restricted-branch merge block, no helper pushes; S5 and S13 are `Not planned:` with dated answers.
- Is there drift: yes — one pick has no dated answer in the user's own words: the five branch-writing GitHub tools are off for the main session too (S12), see open question 1. Settled picks: D1 to D4, both off switches ("Yes, undo both"), own settings come back from a saved copy (E1, E3 "I start it"), the lane lock as its own PR (E2), whole folders ("yes PERFECT"), restricted means main, dev and the base ("usually main/dev").
- Is anything asked for missing: no — every dated answer maps to a spec, and every spec to a step or a dated `Not planned:`.

### Findings

- [blocking] 1. **The new push and merge rules refuse normal commands that end in `2>&1` or `> file`.** (Caused by the fixes.) The guard keeps a redirect as an ordinary word: `git push origin b:b 2>&1` ends in the word `2>`. Step 2.3 sees "any other target" (plan:271) and 2.1 sees "a second such word" (plan:235), so both refuse. Publishers often push this way, so publishing would fail at some stage of most runs. Fix: both checks drop redirects and their file names first. Add allowed cases with `2>&1`, `2>&1 | tail`, `2>/dev/null` and `> file`. (c1, c2, c4, c5)
- [blocking] 2. **The one-branch rule can refuse the publisher's own push.** (New, step 2.3.) plan:273 says `push-pr` always pushes from the run's worktree. Its three push lines are plain `git push origin <branch>:<branch>`, and a helper's folder can go back to the main checkout between commands. Three readers found past pushes made that way. Today they work. With the rule they are refused, and `push-pr` must stop at a refusal. Fix: add `push-pr/SKILL.md` to 2.3 and write all three as `git -C <worktree> push ...`; name that form in the refusal message. Or drop the one-branch rule: see Size. (c1-c5)
- [blocking] 3. **The `Monitor` tool runs shell commands, and the guard never sees them.** (New.) A builder can push through it, and any agent can merge into main, in one ordinary call. Then S8 and S11 do not hold, and "What stays open" does not say so. The guard is connected to `Bash` only and ignores every other tool name. Fix: connect it to `Monitor` in 3.1, accept that name in the guard, one test each for a push and a merge. (c1, c5)
- [blocking] 4. **An emptied but valid `settings.json` wipes the last good copy.** (New, S14.) Only unreadable files count as damaged. A script that writes `{}`, or copies agentic's file over the user's, leaves a readable file. The check repairs the safety parts and then saves that file over the only copy (plan:154). The user's model, `env` and "always allow" lines are then gone from both places. That is exactly what S14 is meant to prevent. Fix: move the older copy to `install-lock/changed/<date-time>/own/` before replacing it, as plan:163 already does for `CLAUDE.md`. One test. (c1-c5)
- [non-blocking] 5. **A main session started with `--agent` would count as a helper and lose the right to push.** Claude Code's docs say `agent_type` is also set there. Only `agent_id` marks a helper. plan:269 and plan:272 disagree about this case. Fix: decide by `agent_id`, then read the type. One test. (c1, c2, c3, c5)
- [non-blocking] 6. **The repair command may do nothing after a broken-off install.** plan:147 says the check changes nothing then; plan:153 and plan:352 say it brings the settings back. Installing again does repair it. Fix: one sentence: a damaged or missing `settings.json` is restored first, whatever the notes or git say. Also say that a file is saved as last good only after the safety parts were checked on it. One test. (c1-c5)
- [non-blocking] 7. **`finish` runs its check while its own "unfinished" note still says "change nothing".** (plan:142, 147) Say that this check ignores the note. Also, `finish` asks for `HEAD` to equal the last fetched main: if another session fetches a newer main during the install, it fails for no good reason. "Is part of main" is enough there. (c1)
- [non-blocking] 8. **"What stays open" is close, but still not complete.** Wrong: plan:85 says every changed locked file is noticed at the next check. `settings.local.json`, `art-approvals/`, the chat logs and `install-lock/` are never checked. Missing: after a broken-off install nothing is checked until an install succeeds; a general helper can push another run's branch by naming that run's folder (`git -C`); `gh pr update-branch`; `export GH_REPO=...` earlier in the command; the app's terminal tool, its "move to cloud" and a signed-in browser can also push or merge. Text only. (c1-c5)
- [non-blocking] 9. **"Base sync" will meet uncommitted files.** The closed-shell fixes, the two saved proposals and `unfinished-items.md` are not committed, and approving moves only this plan's own files. main also changed `unfinished-items.md`, so git refuses the merge. Fix: one line: commit these files first. (c2, c3)
- [non-blocking] 10. **Lane 1 cannot start before lane 2 is done.** 3.1 is in lane 1 and waits for 2.1 and 2.3. The dispatcher starts a lane only when everything outside it is merged, so 1.1 and 1.2 wait too. Fix: make 3.1 its own lane 3. Round 1 missed this. (c2)
- [non-blocking] 11. **The new rule text is loose on the allow list.** "any other key the SOURCE defines follows the repo until the user changes it" (plan:313) also covers `permissions.allow`, where a removed agentic line returns. Fix: "any other key except `permissions.allow`". (c3)
- [non-blocking] 12. **Some ways to delete a branch have no test.** `git push origin :feature/x` and `-d` are deletions too; the guard reads the first as a push to `feature/x`. Add both to 2.3's refused cases. (c5)
- [non-blocking] 13. **`settings.json` as a fixed install unit needs "when the commit has one".** The sync deletes the installed file of any unit without a source (`sync-install.sh:219-221`), and plan:188 expects commits without one to work. (c2)
- [non-blocking] 14. **Two small text pointers.** main's changelog now has two entries under 12-30-26; name the `hook-rebuild-12-29-26` one (plan:349). The new last line of `unfinished-items.md` says "Saved from: rule-file-lock-12-30-26 ask 12-31-26", but the spec holds no such entry; say that the words were relayed. (c3, c4, c5)

### Size

The large parts each answer something the user said, and none needs to go: the one lock, the old-value comparison (the user saw "stay", with no time limit), the last good copy, the repeated message. These could be smaller:

- **The publisher's one-branch rule** (second bullet of 2.3). It causes finding 2 and part of finding 1, and protects little: naming another folder gets around it. "Helpers other than `general-purpose` never push" stays and is the part the user asked for. Lost: a general helper that names a wrong branch from its own folder is no longer stopped. The second sentence of S11 would change.
- **The three reads of a damaged file.** One second read after a second, plus the read just before the swap, is enough. Lost: a save that stays half-written for more than a second could be put back too early, with the damaged copy kept. It also makes the tests simpler: a file arriving "just before the swap" is hard to stage from outside.
- **Step 2.2.** It only tidies a test. Lost: nothing for the user. It is harmless to keep.

### Verified

- PR 37 (`8e16595..524f5a8`) breaks nothing here. `pick-tests.py --since <ref>` exists as described. It touches no hook or test this plan edits; only `AGENTS.md` and `unfinished-items.md` overlap, in separate places.
- A forked skill with no `agent:` line runs as `general-purpose` (Claude Code's skills page), and `push-pr` has none. That hooks see the same word stays a post-landing check.
- The deny list: 23 lines today plus 18. No dae skill needs a tool that is turned off. Memory notes, plans, jobs and plugins are not matched.
- `cleanup-merged` and a builder's normal work need no push that 2.3 refuses.
- S14 otherwise holds: a save in progress is read again, a good file that arrives is kept, copies are private (0600 in a 0700 folder), one session works at a time, and a last good copy without a deny line gets it back.
- GitHub shows main as protected: pull request required, no force-push, no deletion.

### Open questions

1. The five GitHub tools that write to branches are also turned off for your main chat, not only for helpers. Is that right? Your words were "i dont want agents pushing to other agents branches". `git push` still works there.

### Not checked

- Live behaviour of any hook, guard or deny rule; no probes and no tests were run.
- Whether the desktop app shows the message at a turn end.
- The docs say a redirect to a path starting with `~` "needs your approval", and do not say whether a deny rule wins. A post-landing check with such a redirect would settle it.
- The counts of past pushes come from the readers and were not counted again.

## Round 3 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 15
```

Reviewed by five new independent readers; minority and uncertain claims were read again against the source. Claim files and trace: `.artifacts/committees/review-plan/`. `plan:N` is a line of `rule-file-lock-12-30-26.md` as amended for this round.

Blocking findings: 0. None new, none left over, none caused by a fix. All five readers said so independently.

Non-blocking: 15. By origin: 10 new, 1 left over, 4 caused by a fix. Findings 1 to 8 could touch the user; 9 to 15 are wording.

### Structural check

`validate-plan.sh`:
```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (6 subphases)
```
`plan-lifecycle.sh check`: `OK: plans dir layout is conformant`

Lanes: three lanes, no shared file. 3.1 alone in lane 3 is right, and lanes 1 and 2 can start together.

### Round 2 fixes

All 14 are fixed in the plan text. Findings 7, 9, 10 and 11 below are small faults beside four of them.

- **Finding 3, Monitor: round 2 was wrong, the plan is right.** Claude Code's page says a `PreToolUse` hook on `Bash` "also runs on shell commands Claude starts with the Monitor tool", from 2.1.314. This machine has 2.1.353. No settings entry is needed.
- **Step 2.2 stays: agreed.** The Record removes the known-issues line about those dead test lines. That is only true once they are gone.
- **`git push origin 2>/dev/null` on main gets refused: right.** It is a real push of main that slips through today. The same change also refuses `git checkout -b x 2>&1` from main in a project with a `dev` base, which is the existing branch rule now working. No reader found a wrong refusal from dropping redirects.

### Everyday flows

- **Publisher's push with `2>&1 | tail`:** works.
- **Install while another session ends its turn:** works. The other check finds the lock taken and stops quietly. If that check started first, the install waits for it.
- **"Always allow":** the line stays, with no message, and survives an install.
- **Read-only git by a helper:** unchanged, no lookup.
- **A builder's commit and a lane merge:** unchanged. A builder's push is refused, as wanted.
- **A games project with a `dev` base:** the publisher's push of its branch works. `dev` and `main` are refused, and an agent's merge into `dev` too.

### Four questions

- Do we understand the ask: yes — the main read-back is confirmed 12-31-26 and the ask file matches the spec's Ask of record; lines 10 to 12 of the read-back, on "hooks over rules", wait for the user (open question 1).
- Is this what was asked for: yes — lock, main-only install, put back and tell, safety parts only, last good settings, restricted-branch merge block, no helper pushes, branch tools off; S5 and S13 are `Not planned:` with dated answers.
- Is there drift: yes — one pick has no dated answer yet: a block in the settings counts as good as a hook (plan:106, open question 1). Settled picks, all 12-31-26: D1 to D4, both off switches ("Yes, undo both"), E1 and E3 ("I start it"), E2 (lane lock as its own PR), whole folders ("yes PERFECT"), restricted branches ("usually main/dev"), branch tools off for the main chat ("Yes, off for everyone").
- Is anything asked for missing: no — every dated answer maps to a spec, and every spec to a step or a dated `Not planned:`.

### Findings

- [non-blocking] 1. **Nothing reminds anyone that an install is owed, and the new hook could.** (New; could touch the user.) plan:99-101 says no hook does this cheaply. That reason does not hold: `install-lock.py check` already runs at session start, knows the repo and the recorded commit, and looks at `origin/main`. After a merged PR, sessions could keep running the old hooks with no word. This is the one clear miss against "hooks whenever possible". Fix: at session start only, if `agent-agnostic/` or `agent-specific/` differ between the recorded commit and `origin/main` as last fetched, say one line. One test, then take it off the "only by text" list. (c1-c5)
- [non-blocking] 2. **A line with `<<<` hides every later line of the same command from the guard.** (New here; the fault is in today's guard.) The word splitter (`branch-squash-guard.sh:649`) reads the last two arrows as the start of a text block and swallows what follows. So `read x <<< "a"` and then, on the next line, a push of main or `gh pr merge` is not checked at all. Step 2.1 rewrites exactly this part. Fix: treat `<<<` and its word as one redirect; one refused push and one refused merge on the line after it. (c1, c4)
- [non-blocking] 3. **A merge that names no PR can check the wrong one.** (New.) `gh pr checkout 5 && gh pr merge --squash`: the guard looks before the command runs, so it looks up the PR of the old branch. If that one goes into a feature branch, PR 5 can go into main. Fix, and simpler than now: refuse a merge that does not name its PR. (c5)
- [non-blocking] 4. **The merge check does not say which project's base branch it reads.** (New.) plan:278 calls the resolver without `--root`, so it reads the hook's own folder (`resolve-config.sh:83`). A merge into another project's `develop`, or from a worktree whose setting sits only in the main checkout, could pass. `main` and `dev` stay refused. Fix: pass the main checkout of the command's folder, as the guard does today (`:147`, `:151`), and drop a leading `origin/` from the fallback answer. Test it with the hook started in another folder. (c1-c5)
- [non-blocking] 5. **A `#` comment is read as extra words.** (New.) `git -C <wt> push origin b:b # publish` and `gh pr merge 7 --squash # lane` would be refused, and both pass today. An apostrophe in a comment sends the command to the older, cruder split, which keeps redirects. Rare: none of 1,422 past helper pushes has one. Fix: skip an unquoted `#` at the start of a word up to the end of the line; one allowed case each. (c2, c3, c4, c5)
- [non-blocking] 6. **The publisher's check looks at where a push goes, not at what it sends.** (New.) `git push origin feature/y:feature/x` from `feature/x` may pass, and puts another branch's commits on this run's PR. Fix: both sides must be the checked-out branch or `HEAD`; one refused case. (c1, c4)
- [non-blocking] 7. **The guard's "right form" message does not help the publisher, because it must stop at a refusal.** (Caused by a fix.) `push-pr` says STOP when a hook refuses. A push written with a variable, such as `git -C "$WORKTREE"`, is refused too, because the guard can't read it. The run then waits for the main session. Rare: none of the 1,422 past pushes used one. Fix: one sentence in the skill: write the path and the branch out in full, and a push refused with the right form in the message may be run once in that form. (c1-c5)
- [non-blocking] 8. **Interrupted and failed turns could be checked too.** (New.) plan:85 leaves them open. Claude Code has events for both: `Interrupt` (from 2.1.335) and `StopFailure`. Two settings entries with the same command would close that gap. Their output is not shown, but the kept notice still arrives at the next session start. Optional. (c2, c4)
- [non-blocking] 9. **The redirect sentence can be built wrongly in three ways.** (Wording; caused by a fix.) plan:272. Say that the number must be a whole word touching the arrow (`--squash 12 > out` keeps 12, `b2>log` keeps `b2`), that backticks and `>( )` in the file name are still looked at, as today, and that the file name ends where a word ends. One test each. (c1-c5)
- [non-blocking] 10. **The table "What holds each promise" misses rows and overstates one.** (Wording; caused by a fix.) Missing: the user's own choices, model picks and "always allow" survive a check and an install; settings copies stay private. A script holds both. "The publisher pushes only its own branch" should read "only the branch checked out in the folder it names", as plan:97 says. (c1-c5)
- [non-blocking] 11. **"Base sync" names two different committers.** (Wording; caused by a fix.) plan:388 says all planning files go in with the promote commit, and then that they are named to `push-pr`, which runs after main is merged in. Promote takes only this plan's files. Fix: the main session commits the others itself, before the merge. (c1, c2, c3)
- [non-blocking] 12. **Options written with `=` are not named.** (Wording; new.) `--body=x`, `--repo=o/r` and `--squash=true` would be refused as unknown. That is safe, but needless. (c2, c3, c4, c5)
- [non-blocking] 13. **The file list needs two small exceptions.** (Wording; new.) plan:196 would move `settings.json` aside after a commit without one, and plan:259 wants it kept. Also, the sync copies skill and agent folders whole, but its list leaves out `AGENTS.md` and `.gitkeep`; such a file added later would be moved aside as new. None exists today. (c1, c2)
- [non-blocking] 14. **S6 promises a little more than is built.** (Wording; left over.) "A locked file that gets changed anyway is put back" is not true for the approval records, the chat logs, `settings.local.json` and the lock's notes, as plan:85 says. Fix: "A locked file that came from agentic". (c1)
- [non-blocking] 15. **Three more limits for "What stays open".** (Wording; new.) With `-R` or a URL, the base branch comes from the local folder, not from the other project; `gh pr -R <repo> merge` and `xargs` forms are not recognised; cloud and scheduled agents run without these hooks. (c3, c4, c5)

### Size

Nothing large needs to go. Each big part answers something the user said. One thing can go with no loss: the guard accepting `Monitor` as a tool name (plan:273), with its tests (plan:292, 331), because Claude Code sends those commands as Bash. Finding 3's fix also removes a case instead of adding one. Findings 1, 2, 5 and 6 add a few lines and a test each, and no new hook or file.

### Open questions

1. Lines 10 to 12 of the read-back are not confirmed. The one that matters here: does a block in Claude's settings count as good as a hook for you? Example: agents can't edit `~/.claude/rules` because of a line in the settings that Claude Code itself enforces, not because of a hook script.
2. F1 (a script that refuses later agentic plans which don't say what enforces each promise) is still open. It is outside this PR. Until it is answered, the "future runs" half of the user's words stands only in the three saved plans.

### Not checked

- Live behaviour of any hook, guard or deny entry; no probes and no tests were run.
- Whether the log entries of the Monitor trial came from Monitor: the log does not name the tool. The docs are enough.
- Whether `push-pr` reports `general-purpose` to hooks, and whether the desktop app shows the message at a turn end. Both are post-landing checks.
- Whether the art guard accepts the `git -C` push; the plan says the same.
