# Questions: checksum lock on the always-read rule files

## Read-back

Second version, 12-31-26.

Confirmed by the user 12-31-26: "yes but to be clear i want hooks listed as part of the "cant edit" list to... and really anything dae related in ~/.claude (not all agentic but dae specifically)"

To the split of what is locked: "yes PERFECT". To the moment of the question (lines 7 and 8): "Yes, one question then (Recommended)". To two PRs (line 9): "Yes, two PRs (Recommended)". Line 3 now covers every locked file, not only rules: see Q1.

**What you get**

1. **Agents can't edit the locked files in `~/.claude` directly.** The only way in is a change in agentic. ("i want ~/.claude to be virtually locked in terms of direct edits, we can only edit it through agentic", 12-31-26)
2. **Only code on GitHub's main gets copied to `~/.claude`.** Today the copy step checks that you are on main, but it would also copy unsaved or unpushed edits. It will refuse those. ("which requires the code to be on main before it moves to ~/.claude", 12-31-26)
3. **A change to a rule file waits for one question, asked before its PR is marked ready to merge.** Example: an agent shortens the push rule on its branch. The PR stays a draft. You see the old and new text, and say yes or no. ("a change can wait until a PR is made before asking", 12-31-26)
4. **Any changed letter counts, longer or shorter.** ("like what if yuu change it by making it smaller?", 12-29-26)
5. **The wrong sentences left from PR 36 get fixed.** ("Yes, start planning (Recommended)", 12-30-26)
6. **This is about agentic and its copies in `~/.claude`.** No other project's files are locked. The lock on `~/.claude` holds no matter which project an agent works in.

**My readings, please confirm**

7. "Until a PR is made" means before the PR is marked ready. The draft PR opens before any work exists, so there is nothing to show you then.
8. One PR gets one question, covering all its rule changes. If the text changes after your yes, you are asked again.
9. This is now two small PRs, not one. First the lock on `~/.claude`, with the sentence fixes. Then the question before a rule change is marked ready.

**What is locked in `~/.claude`**

- The rules, skills, hooks and agents folders.
- The two settings files. Claude's own menus still work, such as picking a model or "always allow". An agent asked to change a setting must go through agentic.
- The records of your approvals, and the saved chat logs that prove them.
- The new list of checksums that the lock uses.
- Your own `CLAUDE.md` and `commands` folder: see Q2.

**What is not locked in `~/.claude`, and why**

- Agents' memory notes: agents are meant to write them.
- Claude's own working files, such as plans, job folders, logs, caches, history, uploads, backups and login. Claude writes them all the time.
- Plugins: Claude's plugin manager updates them.
- Skills your Claude account adds by itself: agents can't edit them, but Claude can still update them, so no checksum is kept.
- Two old leftovers, `README.md` and `install-yq.sh`. Agentic does not install them.

**What the lock can and can't stop, until the closed shell**

- An agent using the edit tool is refused. So is a simple command that writes to a locked file.
- A copy command, or a script the agent runs, can still change a file. It is noticed afterwards: see Q3.
- Your own edits in a text editor are not blocked. They are noticed the same way.
- A faked yes gets harder, because agents can't edit the approval records with their edit tool. An agent that sets out to fake one with a script still could.

**Addition, 12-31-26 and 01-01-27: "code over context".**

Line 11 confirmed by the user 01-01-27: "Yes, blocks count (Recommended)". Line 10 in the user's own words, 01-01-27: "specifically "code over context" anything hooks/code enforced over written things you have the power to not do."

10. **Code over context.** Each protection in this plan is held by code: a hook, a block in the settings, a script that refuses, or GitHub's own protection. Written text only backs it up. Where no code holds something, the plan marks it "text only" and says why. ("We should be using hooks whenever possible and only rules as a backup or fail safe", 12-31-26)
11. **Blocks count too.** A block is a line in Claude's settings that Claude itself enforces. An agent can't skip it by not reading it. ("Yes, blocks count (Recommended)", 01-01-27)
12. **Later agentic work follows the same order.** Your words are copied into four saved plans: the script that checks agentic plans, the builder lane lock, the PR question and the closed shell. ("for both this run and future runs where we build out agentic", 12-31-26)

## Open questions

None.

## Answered: F1

### F1: Should a script refuse later agentic plans that don't say what enforces each promise? (not blocking)

You want hooks first, also in later work. Writing that in a rule file would be only a suggestion again. A script can check it when you approve a plan.

Example: a later plan says "agents never delete a branch" and has no table of what enforces that. You click approve, and the script refuses to start the work until the table is there.

What it can't do: it sees that the table is there and that no line is empty. It can't tell if a promise is missing from the table, or if the named hook really works. The plan reviewers still judge that.

It would not be part of this PR.

Options:
- **Yes, as its own tiny PR, before the next agentic plan.** The next plans, such as the builder lane lock, are then checked too. (current guess) (recommended)
- **Yes, but inside the later PR about rule changes.** One PR less. Until then only the reviewers look for it.
- **No.** Your words are in the three saved plans, and the reviewers look for it.

Status: answered 12-31-26: "Yes, its own tiny PR next (Recommended)". Saved as `enforcement-table-01-01-27.md`.

## Answered after plan review round 2

- **Turn the GitHub tools that change branches off for the main chat too?** Answered 12-31-26: "Yes, off for everyone (Recommended)".

## Answered: E1, E2 and E3

### E3: Claude starts while your settings file is damaged. How should the repair start? (not blocking)

The lock keeps a good copy of your settings and can put it back. But Claude learns about the lock from that same settings file. If the file is already damaged when Claude starts, the lock does not start either.

Example: your computer crashes and half the file is gone. You open Claude again. It may show "Settings Error", and it runs without your hooks and block lists.

Options:
- **You start the repair.** You ask Claude to run one command, and your own settings come back. The command will be in the docs. The next install of agentic repairs it too. (current guess) (recommended)
- **Your computer does it by itself.** A small timer outside Claude looks at the file every few minutes. You do nothing, but one more thing always runs in the background, and this PR gets bigger.

Status: answered 12-31-26: "I start it (Recommended)"

### E1: Your settings file gets damaged. What should the lock do? (not blocking)

Claude keeps your settings in one file. If a program stops halfway while saving it, half the text is missing. Claude can't read the file then, and neither can the lock.

Example: your computer crashes while the file is being saved. Your "always allow" clicks and model pick are somewhere in the damaged text.

Options:
- **Leave the file alone and tell you.** Nothing is lost, and you or an agent can repair it. Until then the lock can't protect your settings, and new versions of agentic won't install. (current guess) (recommended)
- **Put in a fresh copy from agentic and tell you.** Protection is back at once. Your own clicks and choices are gone from the live file. The damaged file is kept on the side.

Status: answered 12-31-26: "can  you not take the origional (the nothing was lost version) and add the settings from there? like both a and b basically...?" The main session reads this as both: the lock keeps one good copy of the file and puts it back, so protection returns and your own settings stay. First asked 12-31-26 as "What if your settings file gets broken and can't be read"; the answer was "what?"

### E2: Keep each builder in its own work folder: as its own small PR? (not blocking)

You asked "how do we lock a builder agent to its parent?" Each builder gets its own folder and branch. Today nothing stops its edit tool from changing another builder's folder. It is only told not to.

Example: two builders work at the same time. One edits a file in the other one's folder by mistake, and it gets merged with the other one's work.

This PR already stops builders and their helpers from pushing anything to GitHub.

Options:
- **Its own small PR, right after this one.** This PR stays small and lands sooner. Until the next one lands, a builder can still reach another builder's folder. (current guess) (recommended)
- **Put it in this PR.** Both come together. This PR gets bigger and needs another round of planning first.

Status: answered 12-31-26: "Own small PR, right after (Recommended)". Saved as `lane-lock-12-31-26.md`.

## Answered after plan review round 1

- **Turn off the three GitHub tools that change files straight on main?** Answered 12-31-26: "i dont want agents pushing to other agents branches. how do we lock a builder agent to its parent?" Helper agents can't push at all, and every GitHub tool that writes to a branch is off. The second half is E2.
- **Protect agentic's main on GitHub itself?** Answered 12-31-26: "Yes, set it up with me (Recommended)". The main session does this with the user, outside the plan.
- **Undo "turn all hooks off" and "always skip every permission prompt", even if you set them?** Answered 12-31-26: "Yes, undo both (Recommended)".

## Answered decisions on the first draft

### D1: You or a script changes your `CLAUDE.md`. What should happen? (not blocking)

Agents' edit tools are refused either way. The lock sees that the file changed, but it can't see who did it.

Example: you add a line to your `CLAUDE.md` in a text editor.

Options:
- **Only tell me.** Your line stays. You get one message, and the older version is kept, in case it was not you. The same goes for your three commands. (current guess) (recommended)
- **Put it back, like the other files.** Your line is undone when the next turn ends. You would need a separate step to change your own file.

Status: answered 12-31-26: "Keep it, tell me once (Recommended)"

### D2: A new file shows up in a locked folder. What should happen? (not blocking)

Example: a script drops a new rule file into `~/.claude/rules`. Every session would read it from then on.

Options:
- **Move it out and tell me.** It goes to a side folder, so nothing is lost. A skill you put there by hand moves too. Files that are there today stay. (current guess) (recommended)
- **Only tell me.** It stays and works until you remove it.

Status: answered 12-31-26: "Move it aside and tell me (Recommended)"

### D3: Switch off two other ways for agents to merge? (not blocking)

Agents' normal merge command will check where the PR goes. It is refused for main and dev, and works for other branches. Two other tools can't show where the PR goes: the GitHub merge tool, and the app's "merge when ready" switch.

Example: you tell an agent "turn on merge when ready for this PR".

Options:
- **Switch both off for agents.** The agent says no, and you click it yourself. (current guess) (recommended)
- **Leave both on.** An agent could then merge into main that way.

Status: answered 12-31-26: "Yes, turn both off (Recommended)"

### D4: You change a setting in Claude's own menu that agentic also sets. What should happen? (not blocking)

Your model picks and "always allow" clicks always stay. This is about the few other settings agentic sets, such as full screen display or phone notifications.

Example: you turn off full screen display in the menu.

Options:
- **Put it back.** It returns when the turn ends. To change it for good, you change it in agentic. Today the same thing happens, but only at the next install. (current guess) (recommended)
- **Only protect the safety settings.** The permission lists and hooks are put back. Display and other choices you make stay, also after an install.

Status: answered 12-31-26: "Only guard the safety parts". Corrected 12-31-26: this file first said "until the next install". The question the user saw said "display and other choices you make stay", with no such limit.

## Answered questions of the second round

### Q1: Which changes in a PR get their own question to you? (blocking)

You merge every PR yourself, so nothing reaches `~/.claude` without that. This is about the extra question that shows you old and new text.

Example: a PR changes one rule file and three scripts.

Options:
- **Only the rule files.** You are asked about the rule file. The scripts go in with your merge. This covers the 19 shared rules and agentic's own publishing rule. (current guess) (recommended)
- **The rule files and agentic's guide, `AGENTS.md`.** Agents read that guide in every agentic session. You also get asked when it lists a new folder.
- **Everything that gets copied to `~/.claude`.** You are asked about the scripts too. Nearly every agentic PR would ask.

Status: answered 12-31-26: "It should give me a brief outline of everything (pre message prompt) then ask a yes no message prompt". Goes to the second PR, `rule-change-question-12-31-26.md`.

### Q2: What about your own files in `~/.claude`? (blocking)

Your `CLAUDE.md` and your three old commands (`/check`, `/next`, `/prompt`) are not in agentic. Agentic is a public project on GitHub.

Example: you tell an agent "add a line to my CLAUDE.md".

Options:
- **Lock them where they are.** The agent gives you the line, and you paste it in yourself. The files stay private. (current guess) (recommended)
- **Move them into agentic.** The agent makes a PR, you merge it, and it is copied over like the rules. Anyone on GitHub can read them.
- **Leave them open.** The agent adds the line right away. So could any agent that was not asked to.

Status: answered 12-31-26: "Lock them in place (Recommended)". What happens after a change by hand is D1.

### Q3: A command changes a locked file anyway. What should happen? (blocking)

Example: a script an agent runs overwrites the push rule in `~/.claude`. The lock notices when the agent finishes its turn, or when the next session starts.

Options:
- **Put the right version back and tell you.** The changed copy is kept in a side folder, so nothing is lost. If you edited the file by hand, your edit moves there too. (current guess) (recommended)
- **Only tell you.** You see which file changed and decide. Agents use the changed rule until you do.

Status: answered 12-31-26: "Put it back and tell you (Recommended)"

### Q4: Should agents be blocked from merging PRs? (blocking)

This is the simple part of an answer to "agents could fake a yes". Even with a faked yes, the change only counts once the PR is merged.

Example: an agent runs GitHub's merge command on its own PR.

Options:
- **Yes, block it.** The merge command and the GitHub merge tool are refused, in every project. You merge, as you do now. A script using your saved GitHub login could still get around it. (current guess) (recommended)
- **No, leave it as it is.** An agent's merge is not blocked by a fixed rule. Whether you get asked first depends on the mode the session runs in.

Status: answered 12-31-26: "Merging which prs? Child agens can merge and its really about blocking merges tk whatever we say are restricted branches (usually main/dev)". So only merges into main, dev or the project's base branch are blocked.

## Answered

**First read-back** (12-31-26): "i think so but explain 1 better". Explained by the main session; the new read-back above replaces it.

**Day-to-day points** (12-31-26): "woah, 4 is a big one... what do you mean?" Explained by the main session. See the last block of the read-back and Q4.

**First Q1, which files are locked** (12-31-26): "to be clear we are talking about fpecifically locking agentic/~/.claude (post install) files so that edits to them would require approval? or is this about other projects?" Settled: agentic and its installed copies. The rest is the new Q1 and Q2.

**First Q2, when a change is stopped** (12-31-26): "what?", then "a change can wait until a PR is made before asking". Settled: at the PR. Read-back line 7 confirms the exact moment.

**First Q3, what one yes covers:** never put to the user. Now read-back line 8.

**First Q4, direct edits to the live copies** (12-31-26): "i want ~/.claude to be virtually locked in terms of direct edits". Settled: refused, not only reported. What a command changes anyway is the new Q3.
