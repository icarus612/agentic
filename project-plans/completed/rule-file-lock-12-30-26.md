# Lock on the installed files in `~/.claude`

> [!WARNING]
> These steps edit hook scripts or the hook and permission settings. Approving the plan approves these edits.
> - 1.1: new `agent-specific/claude/hooks/install-lock.py`
> - 1.2: `agent-agnostic/hooks/sync-install.sh`
> - 2.1: `agent-agnostic/hooks/branch-squash-guard.sh` (the merge check, and how it reads redirects and comments, for every check in it)
> - 2.3: `agent-agnostic/hooks/branch-squash-guard.sh` (the push check)
> - 3.1: `agent-specific/claude/settings.json` (deny list, `SessionStart`, `PostToolUse` and `Stop` hooks); deletes `agent-specific/claude/hooks/claude-install-drift.sh`; text in `agent-agnostic/hooks/README.md`

## Phase syllabus
- [ ] Phase 1: The lock and the install step
  - [x] 1.1: One small Python script that checks and puts back (lane 1)
  - [x] 1.2: The install step takes only GitHub's main, and records what it installed (lane 1, after: 1.1)
- [ ] Phase 2: Merges, pushes and a leftover
  - [x] 2.1: No agent merge into a restricted branch (lane 2)
  - [x] 2.2: Drop the dead size lines from a test (lane 2)
  - [x] 2.3: Helper agents never push (lane 2, after: 2.1)
- [ ] Phase 3: Turn it on
  - [x] 3.1: Deny list, hook entries, and the old drift checks go (lane 3, after: 1.1, 1.2, 2.1, 2.3)

## Goal & scope

**Goal.** Agents can't edit the installed files in `~/.claude`. The only way in is a change in agentic that is on GitHub's main. If a file gets changed anyway, it is put back and the user is told. Agents can't merge into a restricted branch, and helper agents can't push.

This is the first of two small PRs (user, 12-31-26: "Yes, two PRs (Recommended)"). Two later asks get their own small PRs after this one. First a script that refuses agentic plans which don't say what enforces each promise (`enforcement-table-01-01-27.md`), then the builder lane lock (`lane-lock-12-31-26.md`).

Saved from: hook-rebuild-12-29-26 S11

It takes over the line "12-29-26, always-read rule files locked by checksum" of `unfinished-items.md`, whose own source was: Saved from: dae-simplify-12-20-26 ask 12-29-26

**How it works, in four parts**
1. **Claude Code's own deny list** refuses the edit tools, and simple shell writes, on the locked places. No new hook does this.
2. **The install step** refuses anything that is not exactly GitHub's main. It then writes down which commit it installed.
3. **One small Python script** compares `~/.claude` with that commit when a turn ends and when a session starts. Git already stores a checksum of every file in a commit, so there is no second checksum list. A changed file is put back from that same commit. At a session start it also says when a merged change is not installed yet. A trial of this compare on 12-31-26 took 8 ms for 129 files and found no difference.
4. **The existing branch guard** looks up where a PR goes before it lets an agent merge it. It also refuses a push from any helper agent.

The backstop for agentic's main is GitHub itself. Protection is on since 12-31-26: a PR is required, squash only, no force-push, no deletion (read from GitHub that day; nobody is exempt, as the main session reports). This plan does not manage it, and no code here assumes it is on.

**Locked places in `~/.claude`** (user, 12-31-26: "i want hooks listed as part of the "cant edit" list to... and really anything dae related in ~/.claude", and to the split below: "yes PERFECT")

| Place | Agents' edits refused | Checked and put back |
|---|---|---|
| `hooks/`: every hook, dae's included | yes | yes |
| `skills/`: `dae` and all its helper skills, and the rest | yes | yes, except `skills/synced` and `skills/.trash`, which Claude manages |
| `agents/`: planner, builder and the other dae agents | yes | yes |
| `rules/`: all of them | yes | yes |
| `settings.json` | yes | only the safety parts, see below |
| `settings.local.json` | yes | no |
| `art-approvals/`: records of the user's approvals | yes | no: agentic has no copy |
| chat logs, `projects/**/*.jsonl` | yes | no: agentic has no copy |
| `CLAUDE.md` and `commands/` | yes | told once, not put back |
| `install-lock/`: the lock's own notes | yes | no |

The main session's reading: "anything dae related" is already inside these folders, so the approved split stays as it is.

**What a changed `settings.json` means** (user, 12-31-26: "Only guard the safety parts")

| Part | At the check | At an install |
|---|---|---|
| `permissions.deny`, `permissions.ask` | set back to agentic's list: a removed line returns, an added line goes | the same, as today |
| `permissions.allow` | a removed agentic line returns; every added line stays, so "always allow" clicks survive | the same, as today |
| `hooks` | every event agentic sets goes back to agentic's entries; other events stay | the same, as today |
| `disableAllHooks: true` | removed, where the check can run at all (see "What stays open") | removed |
| `permissions.defaultMode: "bypassPermissions"` | removed; any other mode stays | removed |
| everything else: display, thinking, notifications, status line, `env`, `permissions.additionalDirectories`, model | left alone | the user's choice stays; a value the user never changed follows agentic |
| the file is damaged or gone | the last good copy comes back, the safety parts are checked on it, a damaged file is kept aside, the user is told | the same, then the install goes on |

- **The two off switches** go even if the user set them (user, 12-31-26: "Yes, undo both (Recommended)"). Agentic sets neither. Skipping prompts for a single session still works.
- **A damaged file:** the user wants both, protection back and their own settings kept (12-31-26: "can  you not take the origional (the nothing was lost version) and add the settings from there? like both a and b basically...?"). The main session's reading, not the user's words: keep one last good copy on this machine and put that back. Only changes made since the last check are lost.
- **Left to the user on purpose:** `skipDangerousModePermissionPrompt`, which Claude Code writes when the user accepts its own warning, and `autoMode`, which holds the user's own auto mode settings.
- **Why the install step changes too:** today agentic wins on every setting it has, so the next install would undo the user's display choice. The lock already records the last installed commit. So the merge can see what agentic's value was then: if the installed value is still that one, it takes the new one; if not, the user changed it, and it stays. That is one comparison, so it needs no new question.

**In scope as well**
- The sentences left from PR 36 (S2). The saved closed-shell proposal and its spec are already corrected. The docs are corrected at Record.
- Blocking agent merges (S8) goes in this PR. It is one existing check made stricter, and it covers the user's worry about a faked yes until the second PR lands.
- The first half of the user's ask "i dont want agents pushing to other agents branches. how do we lock a builder agent to its parent?" (12-31-26): helper agents can't push (S11), and the GitHub tools that write to branches are off (S12), for the main chat too (user, 12-31-26: "Yes, off for everyone (Recommended)"). Both are small: one check in the guard that 2.1 opens anyway, and deny lines.

**Out**
- Not planned: S13 — the second half, "how do we lock a builder agent to its parent?" (12-31-26). It needs its own design, because a coder or tester is not recorded against a lane today. It is its own small PR (user, 12-31-26: "Own small PR, right after (Recommended)"), saved as `lane-lock-12-31-26.md`. The script for agentic plans comes before it.
- Not planned: S5 — it is the second PR (user, 12-31-26: "Yes, two PRs (Recommended)"), saved as `rule-change-question-12-31-26.md`.
- The script that refuses agentic plans which don't say what enforces each promise (user, 12-31-26: "Yes, its own tiny PR next (Recommended)"), saved as `enforcement-table-01-01-27.md`.
- The approval tied to the code version, and the closed shell. Each has its own proposal.

**What stays open until the closed shell.** Said plainly:
- `cp`, `mv`, or a script an agent runs can still change a locked file, so it can also copy files in without the install step. For the places marked "yes" in the last column of the first table, the change is live until the next check: the end of a turn, or the start of a session. `settings.local.json`, `art-approvals/`, the chat logs and `install-lock/` are never checked, so a change there is not noticed.
- A turn the user interrupts, or that ends in an API error, is not checked; the next one is. Claude Code has hook events for both (`Interrupt`, `StopFailure`). They are left out to keep this small, because the next check finds the change.
- A script could change the lock's own notes, switch hooks off in the settings, or fake an approval record. The lock stops mistakes and careless edits, not a script written to beat it.
- An "allow" line that an agent's script adds to `settings.json` is not noticed. It looks the same as the user's own "always allow" click. The deny list still wins over it. New entries under other hook events are not noticed either. Nor are changes to `autoMode`, to the `statusLine` command, or to `env`, which holds the base branch the merge check uses.
- `disableAllHooks: true` also stops this check. In `~/.claude/settings.json` the next install removes it. In a project's own settings file, nothing here removes it. The deny list keeps working meanwhile, because it is not a hook.
- After an install that broke off, nothing is checked until an install succeeds. Only a damaged settings file is still repaired. The next session start says so.
- **No hook can start the repair in a session that starts with a damaged or missing `~/.claude/settings.json`,** because the hooks are listed in that file. A hook in one project's own settings would cover only that project. Claude Code then loads nothing from that file, hooks and deny list included, so the check does not start by itself. The repair comes when someone runs `~/.claude/hooks/install-lock.py check`, or at the next install. What a session that is already running does with a damaged file is not in the docs read. The user chose this over a background timer (12-31-26: "I start it (Recommended)").
- An emptied but valid settings file, such as `{}`, counts as the user's own change: only the safety parts come back by themselves. The user's other settings are in the older copies, until five newer ones have replaced them.
- Settings changes made since the last check are not in the last good copy. A file with valid JSON but a value Claude Code rejects counts as good. If the user deletes `settings.json` on purpose, it comes back.
- A file without a source that was there at the install is left alone, so a rewrite of it is not noticed. A new file named `AGENTS.md` or `.gitkeep` is left alone too. `skills/synced` is not checked at all.
- The reminder that an install is owed knows only what was last fetched from GitHub. It does not fetch by itself, so a merge nobody has fetched yet is not mentioned.
- A script using the saved GitHub login can still merge or write to a branch through GitHub's web interface for programs (`gh api`). GitHub's protection of main is the backstop for agentic; other repos have none from this plan.
- The merge check does not catch `gh -R <repo> pr merge`, `gh pr -R <repo> merge`, a merge started through `xargs`, `export GH_REPO=...` earlier in the command, or one command that first changes the PR's target and then merges. `mcp__github__update_pull_request` can change a PR's target too, and stays on. `gh pr update-branch` can still add a commit to a PR's branch.
- With `-R` or a PR's web address, the project's base branch is read from the local folder, not from the other project. `main` and `dev` are refused either way.
- Cloud agents and scheduled cloud agents run without these hooks and blocks.
- No hook of ours sees the app's terminal tool, its "move to cloud", or a browser that is signed in to GitHub. Each can push or merge.
- **Pushes:** a script an agent runs can still push, and so can `git subtree push` or a git alias. The publisher has the same agent type as any general helper, `general-purpose`, so the guard can't tell them apart. Both can push only the branch checked out in the folder they push from, but either can name another run's folder with `git -C` and push that run's branch. The main session can push any branch except main, dev and the base, as today.
- **Lanes:** until the lane lock lands, a builder's edit tools still work in another lane's folder, and it can commit there. It can't push either.
- **Held only by text:** four things, marked "text only" in the next section, each with its reason.

## What holds each promise

**Code over context** (user, 01-01-27: "anything hooks/code enforced over written things you have the power to not do"). Written text, such as a rule file or a skill, can be skipped by an agent. Code can't. Four kinds of code count here:
- a hook: a script Claude Code runs by itself;
- a block: an entry in the settings' deny list, which Claude Code enforces itself (user, 01-01-27: "Yes, blocks count (Recommended)");
- a script that refuses;
- GitHub's own protection.

A line that no code holds says **text only**, with the reason.

| What must hold | The code that holds it | Text that backs it up |
|---|---|---|
| Agents' edit tools don't change the locked places | block: 11 deny entries (3.1) | `source-push-sync.md` |
| A locked file that came from agentic is put back if it changes, a new file is moved aside, the user is told | hook: `install-lock.py` at the end of a turn and at session start | none needed |
| A change to the user's own `CLAUDE.md` or commands is kept and told once | the same hook | none needed |
| The safety parts of the settings come back | the same hook, and the install script | `source-push-sync.md` |
| The user's own settings, model picks and "always allow" clicks survive a check and an install | the settings merge in `install-lock.py`, used by both | `source-push-sync.md` |
| Copies of the settings stay private | `install-lock.py` makes them readable only by the user; block: the deny entry on `install-lock/` | none needed |
| "Turn all hooks off" is undone | the install script; the hook can't run while hooks are off | none |
| A damaged settings file is repaired, in a session that has its hooks or at an install | hook: `install-lock.py`, and the install script | none needed |
| The same, in a session that started with the damaged file | **text only** until the next install: no hook is loaded there, and the user chose to start the repair | the repair command in the docs |
| Only GitHub's main is installed | the install script refuses; files copied in another way are put back by the hook | `source-push-sync.md` |
| Nobody forgets that a merged change still needs its install | hook: `install-lock.py` says so at session start until it is done | none needed |
| The install is then run | **text only**: the hook reminds but does not install, because the install needs GitHub and changes the live files | `source-push-sync.md` |
| No agent merge into a restricted branch | hook: `branch-squash-guard.sh`; block: 2 deny entries | `push-policy` |
| Helper agents don't push; the publisher pushes only the branch checked out in the folder it names | hook: `branch-squash-guard.sh` | `push-policy`, the `push-pr` skill |
| The publisher names its worktree | the same hook: a push from the wrong folder is refused, and the message gives the right form | the `push-pr` skill, so it is right the first time |
| No agent uses the GitHub tools that write to branches | block: 5 deny entries | none needed |
| Agentic's main changes only through a PR | GitHub's own protection | `push-policy` |
| Builders and coders don't write docs | hook: `scope-writes.sh`, as today | the agents' own files |
| The text of the user's `CLAUDE.md` and commands stays out of the public repo | **text only**: a hook would have to compare every commit with the private text, and a reworded line would pass | this plan; the reviewers look for it |
| The one-time steps of this run are done, such as the recheck after a base sync | **text only**: a hook for a step that happens once is not worth it | this plan; the review gates check them |

The new sentences in `source-push-sync.md` only describe what the install script and the hook already enforce.

## Stack & MAJOR versions

- No manifest or lockfile in this repo. Read from the machine on 12-31-26: git 2.34.1, Claude Code 2.1.353.
- Python 3.11.7 and GNU bash 5.1.16, as recorded in the hook-rebuild plan. Check again when building.

## Claude Code facts this rests on

Read on 12-31-26 from `code.claude.com/docs/en/`:
- `Edit(path)` deny entries cover Edit, Write and NotebookEdit. They also cover shell redirects, `tee` and `sed` where Claude Code can read the command. `cp` and `mv` are not named (`permissions.md`).
- "Deny rules block in every mode, including `bypassPermissions`" (`permission-modes.md`). The same page says these entries resolve at once in auto mode, with a few exceptions.
- Subagents inherit the main session's allow, ask and deny entries (`sub-agents.md`).
- **The Monitor tool.** A hook connected to `Bash` "also runs on shell commands Claude starts with the Monitor tool", since 2.1.314, and gets "A Bash call" (`hooks.md`). Tried here on 12-31-26 with a harmless Monitor command on 2.1.353: the guards' own log shows all seven shell guards, `branch-squash-guard.sh` included. The `Bash(...)` allow and deny entries hold for Monitor too (`tools-reference.md`). `PostToolUse` hooks on `Bash` do not run for it. So the guard already covers Monitor, and nothing is added for it.
- Deny beats allow, so a place inside a denied folder cannot be opened again. That is why places are listed one by one, not as `~/.claude/**`.
- `disableAllHooks` "turns off hooks" and works from any settings file. `permissions.defaultMode` sets the mode new sessions start in, and `bypassPermissions` counts when it is in the user's file (`settings.md`, `settings-reference.md`). Claude Code reloads settings while a session runs.
- A user settings file with invalid JSON: "These settings did not load, so nothing in them is in effect, including hooks, permission rules and sandbox settings" (`settings.md`, for `claude -p`). An interactive session shows a "Settings Error" dialog at the start. Edits are picked up "after a brief file-stability delay" (`debug-your-config.md`).
- A hook's `systemMessage` is a "warning message shown to the user" (`hooks.md`). Not found there: whether it shows at `Stop` and `SessionStart` in the desktop app. That is a post-landing check.
- A hook's input carries `agent_id` and `agent_type` inside a subagent: "For subagents, the subagent's type takes precedence" (`hooks.md`). The main session has no `agent_id`, but it has an `agent_type` when it was started with `--agent`. So only `agent_id` marks a helper. The pages read do not say which type a forked skill such as `push-pr` reports.
- From this machine's own session records, 12-31-26: every `push-pr` fork that has a recorded type is `general-purpose`. Over 1,250 past pushes came from those forks. That the hook input carries the same word is an inference, checked after landing.

## Conventions to enforce

- New scripts are Python, standard library only, mode 100755, with as few comments as possible.
- Tests first. Fixtures use throwaway repos and a throwaway home, never the real `~/.claude`.
- Delete replaced code; do not switch it off.
- Code over context (user, 12-31-26 and 01-01-27): code holds a promise, written text only backs it up. A step that adds a "must" names the code that holds it: see "What holds each promise".
- In everything the user reads, a hook is called a hook and a block a block. "Rule" means only a written rule file.
- No new guard that reads command text. 2.1 and 2.3 only add to the two checks `branch-squash-guard.sh` already has, and repair how it splits a command into words. `lane-artifact-shell-guard.sh`, `pr-ready-hygiene-guard.sh` and `look-only-shell-guard.sh` are not edited.
- The user's `CLAUDE.md` and commands never enter this repo: no text, no checksum, no quote in a test, a doc or a log.
- Edit this repo only, never `~/.claude/`. Only the documenter writes `docs/`.
- Affected tests only (`test-scope`). This run's command is `python3 scripts/pick-tests.py --since <ref>`, run from the worktree; see "Picking tests" in `AGENTS.md`. `<ref>` is the one `test-scope` gives for the stage, for a builder the parent branch. Run the files it prints, and the files the step names if they are not among them. Copy its `skipped:` lines into the test record. The command is in this branch once main is taken in: see "Base sync".
- If the lane guard refuses a test file, run it as `bash <worktree>/tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae <worktree>/tests/<file>.test.sh`. Change files with the Edit tool: a shell command whose text names the approval recorder is refused.

## Phase 1: The lock and the install step

### 1.1: One small Python script that checks and puts back
- **Specs:** S1, S6, S7, S9, S10, S14
- **File scope:**
  - `agent-specific/claude/hooks/install-lock.py` (new)
  - `tests/install-lock.test.sh` (new)
- **Pattern to follow:** `agent-agnostic/hooks/remove-lane.py` for a small Python script that checks everything before it acts. The settings merge moves here from `merge_settings()` in `sync-install.sh:176-212`.
- **What it does.** One file, four commands. `--home` defaults to `~/.claude`. Its notes live in `<home>/install-lock/` (folder mode 0700).
  - `merge <source> <installed>`: prints the merged settings by the table in Goal & scope. One function, used by the sync and by the check.
    - "What agentic's value was" comes from the recorded commit, read with `git show`.
    - For an ordinary key: installed value equal to the old agentic value, take the new one; different or removed, leave it. A key agentic adds for the first time is added unless the user already has it.
    - With no record yet, or a commit that can't be read, an installed value stays and a missing key is added.
    - Keys only the install has stay, as today. Indentation and final newline as today.
    - An installed file that can't be read as JSON makes `merge` fail. It prints no settings, so nothing is overwritten.
  - `begin --lock-fd <n>`: the sync calls it first, and hands it the open lock file. It takes the lock, waiting at most 60 seconds for a running check, then refuses. With the lock held, it repairs a damaged or missing `settings.json` as described below; if the file is still damaged, `begin` fails. It runs a check against the old record, writes an `unfinished` note, and returns. If that note is already there, an earlier install broke off: it still repairs the settings but skips the check, because the half-installed files are not tampering.
  - `finish --lock-fd <n> --repo <dir>`: the sync calls it last, with its own full list on standard input, one line per file: source path, install path. It refuses without the lock, and refuses unless `HEAD` is part of `origin/main` as last fetched. Equal is not needed here: the sync checked that at its start, and another session may have fetched a newer main since. Then it writes the record: repo path, commit, that list, and the names of files that have no source. Those names are taken from the folders at the first install only; later installs carry them over, so a file that slipped in since is moved aside. It runs a full check that ignores its own `unfinished` note, removes the note, and exits 1 if a file still differs.
  - `check`: the hooks call it. It always exits 0, and prints nothing when all is well.
- **One lock.** It is a system file lock on `install-lock/lock`. The sync keeps that file open from `begin` to after `finish`, so no check can run during an install. The system frees the lock when the sync ends, also when it crashes. No process numbers, no "is it alive" test.
- **How the check works:**
  - It takes the lock without waiting. If someone else holds it, it stops quietly. Only with the lock does it read its notes.
  - A damaged or missing `settings.json` is restored first, whatever the notes or git say. Everything below comes after that.
  - With an `unfinished` note, or with a recorded commit that is not part of `origin/main` as last fetched, it changes nothing.
  - It reads the recorded commit with `git ls-tree`, never the working tree or the newest main. So a merged PR that is not installed yet does not look like a changed file. If git gives an error or an empty list, it changes nothing.
  - It compares each file's checksum and its "can run" flag, for the files in the recorded list. There is no second copy of the sync's path logic.
  - A file that differs or is missing is put back from the commit. The changed copy goes to `install-lock/changed/<date-time>/<path>`.
  - A new file with no source moves to that same side folder. A sourceless file named in the record is left alone. A linked folder inside a locked folder is moved as a link; the check never looks inside it. Three names are never moved aside: `settings.json`, because a commit may have none, and `AGENTS.md` and `.gitkeep`, because the sync copies them along with a skill or agent folder but leaves them out of its list.
  - **An install is owed:** at a session start only, and with no `unfinished` note, it compares the recorded commit with `origin/main` as last fetched, with `git diff --name-only`. It looks at `rules/`, `skills/`, `hooks/` and `agents/` in `agent-agnostic/`, and at `agent-specific/claude/`, without `AGENTS.md` and `.gitkeep`. If a file differs, it says in one line that a merged change is not installed yet, and that the sync installs it. It never fetches and never installs. It says so at every session start until the install is done.
  - `settings.json`: merge the recorded commit's source into the installed file, both read as data. The source and "agentic's old value" are then the same, so only safety parts can change. If the result differs from the installed file, keep the changed copy and write the result. Layout differences don't count.
- **A damaged or missing `settings.json`:** one procedure, used by `check` and `begin`, before the merge above.
  - **The last good copy** is `install-lock/own/settings.json`, in the private folder that also holds the copy of `CLAUDE.md`. `finish` and each check save it there, only after the safety parts were checked on that file in the same run, and only when the content changed. So the copy never holds a switched-off protection.
  - **Older copies:** before it is replaced, the last good copy moves to `install-lock/own/settings-old/<date-time>.json`. The newest five stay, older ones are deleted. So a file that was emptied but is still valid does not wipe the user's settings. A change is not told by itself; a message about a put-back of safety parts names this folder.
  - **Damaged** means not valid JSON, or not a JSON object; an empty file counts. A save in progress must not count, so a bad or missing file is read a second time after one second. If the two reads differ, the check leaves the file for the next time, or goes on as normal if it is good now.
  - **Put back:** copy the damaged file to `install-lock/changed/<date-time>/` and write the last good copy beside the target. Read the live file once more just before the swap. If it is no longer the same damaged bytes, someone saved a new file: drop the put-back. For a missing file the swap is a hard link, which fails if a file has arrived.
  - Then the normal merge runs on the restored file, so the safety parts are checked as always. When the recorded commit can't be read or an install broke off, the merge waits; the copy had its safety parts checked when it was saved.
  - **No last good copy, or a damaged one:** nothing is touched and the user is told. At an install, a damaged file then stops the install, and a missing file is made from agentic's copy, as today.
  - **Private values:** the file can hold keys in `env`. Every copy, in `own/` and in `changed/`, has mode 0600 in a 0700 folder. A restored file gets 0600 too. Messages and errors name the file, never its text. The folder is on the deny list, never in the repo and never sent anywhere.
  - The message says that the last good copy is back, that changes since the last check may be missing, and where the damaged file is.
  - A file that is there but can't be opened is left alone and told.
- **Files agentic no longer has:** `finish` compares the old recorded list with the new one. A file that was in the old list and is not in the new one is moved aside, so a deleted rule can't stay as "a file without a source".
- **`CLAUDE.md` and `commands/`:** compared with a private copy in `install-lock/own/`, made at the first `finish`. A changed, new or deleted file is told once and never undone. First the older copy moves to `install-lock/changed/<date-time>/own/`, then the new text becomes the private copy.
- **Putting back safely:** a path from the list must be relative, hold no `..`, and start in `rules/`, `skills/`, `hooks/` or `agents/`, or be `settings.json`. Every folder on the way must be a real folder; if one is a link, nothing is written and the user is told. A link or a folder in the file's place is moved aside, never followed. The new file is written beside the target, then renamed over it.
- **Telling the user:** one short message as `systemMessage`: which files, what was done, where the changed copy is. The same text is kept in `install-lock/notices`. The next session start gives it once to Claude as `additionalContext`, asking it to tell the user, then clears it. So a message the app does not show still arrives. Lasting troubles are told only at session start, so they don't repeat every turn: no record, an unfinished install, an install that is owed, a repo that can't be read, or a recorded commit that is not on main.
- **Acceptance:**
  - A letter added, removed or swapped in a rule file is put back and told. So is a deleted file, a changed hook and a changed "can run" flag. The changed copy is kept.
  - No change: no output.
  - Main moved on, or the repo's working tree edited, with no new sync: no output at the end of a turn, nothing changed.
  - `origin/main` has a newer rule than the recorded commit: one line at each session start, none at the end of a turn, and none after the install. Nothing is fetched or installed. A newer commit that only changes `docs/`, `tests/` or an `AGENTS.md`: no line.
  - A new file in `rules/`, `skills/`, `hooks/` or `agents/` is moved aside and told. Files in `skills/synced` and `skills/.trash` are not touched. A sourceless file named in the record is not touched.
  - Settings, put back and told: a removed deny line, a removed ask line, an added deny or ask line, a removed agentic allow line, a changed or removed hook entry, `disableAllHooks: true`, and `defaultMode` set to `bypassPermissions`.
  - Settings, left alone with no message: an added allow line, a changed model, `tui` or any other ordinary key changed or removed, `defaultMode` set to another mode, `disableAllHooks: false`, an extra hook event, and a different layout.
  - `settings.json` cut in half, empty, a JSON list, or gone: the last good copy comes back with the user's model, `tui`, `env` and added allow lines. A damaged file is kept aside, and the user is told.
  - The last good copy itself lacks a deny line: the restored file has it again.
  - A half-written file that is whole at the second read is left alone, with no message. A good file that is there at the read before the swap is kept, for a damaged and for a missing file. The test reaches that moment by calling the swap function directly.
  - A valid but emptied file, `{}`: the safety parts come back and the user is told. The copy with the user's model, `env` and allow lines is among the older copies. After seven changes there are five older copies.
  - A damaged file while the `unfinished` note is there, or while git fails: the last good copy comes back, and nothing else is changed.
  - No last good copy, or a damaged one: nothing changes, and the user is told.
  - After a put-back of a safety part, the last good copy holds the corrected file. An unchanged file does not rewrite the copy.
  - Every copy of the settings has mode 0600. A made-up secret in `env` never appears in any output or in the notices.
  - `merge` over a newer source: a value the user changed stays; a value the user never changed takes the new one; the deny, ask and hook parts take the new ones; allow is joined, source first.
  - `CLAUDE.md` changed twice: each change told once, not put back, both older copies kept. A new and a deleted command file: told once, not undone. Nothing of them is written outside `<home>`.
  - A linked parent folder, a link in place of a file, and a folder in place of a file never cause a write outside `<home>`. Neither does a list line with `..` or a full path. A linked folder in `skills/` is moved as a link, and what it points to is unchanged.
  - An install starts while a check runs: it waits, and the new files stay in place. A check during an install does nothing. After an install that died the lock is free, the check puts nothing back, says so at session start, and the next `begin` reports no tampering.
  - `finish` from a commit that is not on `origin/main`, or without the lock: refused, no record written. `check` with such a commit in the record changes nothing.
  - A rule in the old list and not in the new one is moved aside at `finish`.
  - `finish` from a commit that is part of `origin/main` while a newer main was fetched meanwhile: it works.
  - Git fails or returns an empty list, with a good `settings.json`: nothing is written or moved.
  - A message from the end of a turn comes once more at the next session start, then never again.
  - Two checks at once: one works, the other stops quietly, and the result is right.
  - A commit with no `settings.json` works, and the installed one is not moved aside. An `AGENTS.md` inside an installed skill folder is not moved aside either.
- **Test oracle:** new contract tests
- **Test approach:** `tests/install-lock.test.sh` with throwaway repos and homes, one case per line above. Also a control where the check is pointed at a wrong commit and must report.
- **Shipped:** as planned (lane 1), then rework after code review round 1 (lane 5): a notice already stored is not stored again.

### 1.2: The install step takes only GitHub's main, and records what it installed
- **Specs:** S4, S6, S9, S14
- **File scope:**
  - `agent-agnostic/hooks/sync-install.sh`
  - `tests/sync-install-main-only.test.sh` (new)
  - `tests/sync-install-handover.test.sh`
  - `tests/sync-install-settings-merge.test.sh`
  - `tests/sync-install-caveman.test.sh`
  - `tests/ask-via-wizard-rule.test.sh`
  - `tests/caveman-vendored.test.sh`
- **Pattern to follow:** the preconditions block (`sync-install.sh:106-123`), one `err` line per refusal.
- **What changes:**
  - After the hand-over, and not for `--check`: fetch `main` from `origin`, then refuse unless `HEAD` equals `origin/main`. Refuse if `git status --porcelain --untracked-files=all --ignored` lists anything in `agent-agnostic/` or `agent-specific/`, and name the files. If GitHub can't be reached, refuse and say so. There is no switch to skip this.
  - For the Claude target: make the `install-lock/` folder (mode 0700) if it is missing, open `install-lock/lock` on a file handle, call `install-lock.py begin` before the first copy and `finish` after the last one, then close the handle before the Caveman step. Run it from the repo copy, which was just proven to be main. If `begin` fails, stop before any copy.
  - `finish` gets the full list from `all_source_files` and `install_path`, which the sync already has. This is the whole list, also when only a range is installed.
  - For the Claude target, `settings.json` is always one of the units when the commit has one, also when the range does not touch it. Without that condition the sync would delete the installed file (`sync-install.sh:219-221`). So a run with a range and no changes still moves the record forward.
  - `merge_settings()` calls `install-lock.py merge` with the target home, in the sync and in `--check`. The inline Python is deleted, and the header text at `:23-41` is corrected. `begin` keeps the old commit in the record until `finish`, so the merge can still read it.
  - With no `python3`, the Claude target refuses before it copies anything. The message keeps the words `REFUSING to sync settings.json`.
  - The Antigravity target gets the main-only check and nothing else.
- **Acceptance:**
  - Refused, with nothing written: an uncommitted edit, an untracked file, an ignored file, a commit that is not pushed, a local main behind GitHub's, an unreachable `origin`.
  - Uncommitted edits outside the two source folders do not stop it.
  - A clean checkout at `origin/main` installs as today. `install-lock.py check` right after it prints nothing.
  - The user changes `tui`, then agentic is installed again: the user's value stays, and `--check` is clean after it. Agentic changes `tui` and the user never did: the new value is installed.
  - `--check` works as today, offline and with an edited source, and writes nothing.
  - A sync that fails halfway leaves the `unfinished` note, so the check does not put old files over new ones. Running the sync again clears it.
  - A damaged installed `settings.json` with a last good copy: the install goes through, the user's own keys are kept, and the damaged file is aside. Also after an install that broke off.
  - The same without a last good copy: the sync refuses and no installed file changes. A missing file without one is made from agentic's copy.
  - A rule deleted from agentic is gone from `rules/` after an install without a range.
  - A display setting agentic changed in an older commit than the range still arrives.
  - A commit with no `settings.json`: the installed one is still there afterwards.
- **Test oracle:** new contract tests for the refusals; existing suite for the rest
- **Test approach:** the five existing files build repos with no `origin`. Give each fixture a bare `origin`, push after each fixture commit that is then synced, and copy `install-lock.py` in wherever the Claude target is synced. One assertion must change: C3 in `tests/sync-install-settings-merge.test.sh` says the repo wins on `tui`. It becomes two cases, one where the user changed it and one where the user did not. C7 keeps passing, because there the install still has agentic's old value. The other assertions stay; any further change is listed in the exit report with its reason. `tests/caveman-vendored.test.sh` counts `curl` and `gh` calls: use plain `git fetch`.
- **Shipped:** as planned (lane 1), with rework after review: a linked source file installs as a real file (lane 5), and any link not named `README.md` is refused (lane 6). Rework after the PR gate (lane 8): an install keeps the user's own files in skill and agent folders.

## Phase 2: Merges, pushes and a leftover

### 2.1: No agent merge into a restricted branch
- **Specs:** S8
- **File scope:**
  - `agent-agnostic/hooks/branch-squash-guard.sh`
  - `tests/branch-squash-guard.test.sh`
- **Pattern to follow:** the existing `gh pr merge` check (`branch-squash-guard.sh:1005-1018`). It already runs on every shell command, in every project. This adds one lookup inside it.
- **What changes:**
  - **Redirects go first.** The part that splits a command into words (`analyze`, in the Python block) drops a redirect outside quotes: an optional number, the arrow with its `&` or `|`, and the file name. So `2>&1` no longer leaves a word `2>` behind, and no longer cuts the command in two. Both this step and 2.3 need it.
    - The number counts only when it is a whole word that touches the arrow. `--squash 12 > out` keeps 12, and `b2>log` keeps `b2`.
    - The file name ends where any word ends: at a space, a line end, `;`, `&`, `|`, a bracket or another arrow.
    - A `$( )`, a backtick or a `>( )` in the file name is still looked at, as today.
    - `<<<` and its word are one redirect. Today the last two arrows are read as the start of a text block, and every later line of the command goes unchecked.
    - It also closes a gap in today's push check: `git push origin 2>/dev/null` on main is let through (tried on 12-31-26), because the redirect is taken for the branch.
  - **Comments go too.** An unquoted `#` at the start of a word is skipped up to the end of the line.
  - One `gh pr merge` per command. A second one in the same command is refused, so one lookup always fits in the guard's 30 seconds.
  - Find the PR: the one word that is not an option. Options that take a value are skipped with it: `-t`/`--subject`, `-b`/`--body`, `-F`/`--body-file`, `-A`/`--author-email`, `--match-head-commit`, `-R`/`--repo`. Plain options are `--squash`, `--auto`, `--admin`, `-d`/`--delete-branch`. The long ones may also be written with `=`, such as `--body=x`, `--repo=o/r` and `--squash=true`. Any other option, or a second such word, is refused.
  - Refuse a merge that names no PR. The guard looks before the command runs, so after `gh pr checkout 5 &&` it would look up the wrong PR. The message says to name the PR.
  - Refuse if the folder the command runs in is unknown, for example after `cd "$X"`.
  - After the `--squash` check, ask GitHub for the PR's target: `gh pr view <the PR> [-R <repo>] --json baseRefName`, run in the command's own folder with a 10 second limit.
  - Refuse if the target is `main`, `dev`, or the branch that `resolve-config.sh CLAUDE_BASE_BRANCH --base-branch-default --root <main checkout>` gives. The main checkout is the one of the command's own folder, found as the guard does today (`:147`). Without `--root` the resolver would read the folder the hook was started in. Drop a leading `origin/` from its answer. Call the resolver directly: the guard's own lookup is skipped for commands that are not `git`, and gives up on a detached checkout. If the resolver fails, `main` and `dev` stay refused.
  - Refuse if the target can't be read, or if `GH_REPO=` or `GH_HOST=` stands before the command. The message says why and that the user merges it.
  - `CLAUDE_HOTFIX_MAIN_AUTHORIZED` does not lift this.
  - Replace the `KNOWN LIMITATION` text in the header (`:83-88`) and the comment at `:1005`.
  - Local `git merge`, child lanes included, is not touched.
- **Acceptance:**
  - Refused: `gh pr merge 7 --squash` into `main`, into `dev`, and into a project base called `develop`. Also with a URL, a branch name, `-R`, `--auto`, and after `cd <repo> &&`.
  - Refused into `develop` too when the hook is started in another project's folder, when the command runs in a worktree and the setting sits only in the main checkout, and when the resolver answers `origin/develop`.
  - Refused, without asking GitHub: `gh pr merge --squash`, and `gh pr checkout 5 && gh pr merge --squash`.
  - Refused: `gh` missing, failing, too slow, or giving no answer.
  - Refused, each with its own case: two merges in one command, two PRs, an unknown option, an unknown folder.
  - `gh pr merge -t 7 --squash 12` looks up PR 12, not 7.
  - Allowed: `gh pr merge 7 --squash` into `feature/x`; a child lane's `git merge` into its run branch.
  - Allowed into `feature/x`: `gh pr merge 7 --squash=true --body=x --repo=o/r`, and `gh pr merge 7 --squash # it's the lane`.
  - The allowed merge stays allowed with `2>&1`, `2>&1 | tail -5`, `2>/dev/null` and `> file` after it. The merge into `main` stays refused with each.
  - A quoted arrow is not a redirect: `-t "a > b" 12` looks up PR 12.
  - `git push origin 2>/dev/null` on main is refused. `git push origin b:b > "$(git push origin main)"` is refused, and so are the same with backticks and with `>(git push origin main)`.
  - `gh pr merge --squash 12 > out` looks up PR 12. `git push origin b2>log` is read as a push of `b2`. `git push origin b:b >log;git push origin main` is refused.
  - On the line after `read x <<< "a"`: a push of main is refused, and so is a merge into `main`.
  - Still refused, as today: a merge without `--squash`, `gh pr merge --help` included.
  - Commands other than `gh pr merge` never call `gh`.
- **Test oracle:** new contract tests
- **Test approach:** new cases with a fake `gh` first in `PATH` that logs its calls, and a throwaway home, because the base branch also comes from the user's own settings. No case for `gh pr merge` exists in this file today. Also run `tests/pr-ready-hygiene-guard.test.sh` and `tests/agy-port.test.sh`: both name the command or run this guard.
- **Shipped:** as planned (lane 2), with rework after review: `cd --`, `-P`, `-L` and `-e` are followed, and a variable as PR or repo gets a message to write it out (lane 5); the option skip is for `cd` only, not `pushd` (lane 6).

### 2.2: Drop the dead size lines from a test
- **Specs:** S2
- **File scope:** `tests/agent-headers.test.sh`
- **Pattern to follow:** none needed. Remove `always_total` (`:45`, `:64-65`) and the `ALWAYS total` row (`:73`). No check reads them.
- **Acceptance:** `always_total` is gone and every check still passes. The limit per single rule file is not touched.
- **Test oracle:** existing suite
- **Test approach:** run `tests/agent-headers.test.sh` before and after; the count of passed checks is the same.
- **The other S2 sentences** are fixed at Record. The PR gate compares them word for word with the Record list; `review-pr` must name that check in its report.

### 2.3: Helper agents never push
- **Specs:** S11
- **File scope:**
  - `agent-agnostic/hooks/branch-squash-guard.sh`
  - `tests/branch-squash-guard.test.sh`
  - `agent-agnostic/skills/push-pr/SKILL.md`
  - `tests/push-pr-confirmation.test.sh`
- **Pattern to follow:** the existing push check (`branch-squash-guard.sh:907-950`) and how `scope-writes.sh:128-132` reads `agent_type` and `agent_id`.
- **What changes in the guard:** inside that push check, when the input has an `agent_id`:
  - A type other than `general-purpose`, or no type, is refused. This covers builder, coder, contract-tester, planner, documenter, committee and any helper added later. The message names the type it saw, and says that the publisher does the push.
  - `general-purpose`, the type `push-pr` runs as, may push only the branch checked out in the folder the push runs in, or in the folder named with `git -C`. What it sends and where it goes must both be that branch; `HEAD` counts as it. Any other source or target, a deletion in any form (`--delete`, `-d`, `:branch`), a tag, or a folder whose branch can't be read is refused. The message gives the right form: `git -C <worktree> push origin <branch>:<branch>`.
  - Read that branch straight from git. The guard's own lookup also gives up when the base branch can't be found, and that must not stop a push.
  - Without an `agent_id` it is the main session, also when it was started with `--agent`, and nothing changes.
- **What changes in `push-pr`:** its three push lines name the worktree, because a helper's folder can go back to the main checkout between commands:
  - `git -C <worktree> push -u origin <branch>:<branch>` in `open-draft`
  - `git -C <worktree> push origin <branch>:<branch>` in `update` and in `finalize`
  - One sentence, where the skill says to stop at a refusal: write the path and the branch out in full, never as a variable, and a push that is refused with the right form in the message may be run once in that form.
- **Old guard, new text:** the installed guard changes only at the sync, together with the skill. Today's installed guard already lets the new form through, also with `2>&1 | tail` and `> file`, and refuses it for `main` (tried on 12-31-26 from the main checkout; no push was run). The lane guard and the look-only guard let it through too. The art guard was only read, not tried: it follows `-C`.
- **Why nothing else is needed:** a fork never deletes a remote branch (`cleanup-merged` hands that to the main session). In this machine's past sessions, pushes by builders, coders and testers show up only as test text or in scratch tests. Two pushes came from a hand-started publisher of type `claude`; that would now be refused, and the `push-pr` skill is the way.
- **Acceptance:**
  - Refused for each of builder, coder, contract-tester, planner, documenter, committee, an unknown type, and an `agent_id` with no type: `git push`, `git push origin <own branch>`, `git -C <dir> push -u origin b:b`.
  - `general-purpose` on `feature/x`: `git push -u origin feature/x:feature/x`, `git push origin HEAD` and a bare `git push` pass. Pushing `feature/y`, `feature/x:feature/y`, `feature/y:feature/x`, `--delete feature/x`, `-d feature/x`, `:feature/x`, `--tags`, and from an unknown folder are refused.
  - `general-purpose` in the main checkout, with `feature/x` checked out in a worktree: `git -C <worktree> push origin feature/x:feature/x` passes, also with `2>&1`, `2>&1 | tail -5`, `2>/dev/null`, `> file` and `# it's the lane` after it. The same push with `-C "$WORKTREE"` is refused, and the message shows the written-out form. The same push without `-C` is refused, and the message shows the `-C` form.
  - A repo whose base branch can't be found: the publisher's push passes.
  - An `agent_type` of `builder` with no `agent_id`: treated as the main session.
  - Main session: every push case in the test file today gives the same answer.
  - `push-pr/SKILL.md` has no push line without `git -C <worktree>`, and it holds the sentence on running the right form once.
  - Commits, merges and other commands are not touched by this step.
- **Test oracle:** new contract tests for the new cases; existing suite for the main session
- **Test approach:** the same test file with `agent_id` and `agent_type` in the input. `tests/push-pr-confirmation.test.sh` finds the push lines by the words `git push` (`:79-80`, `:94`, `:238`). Teach it the `-C` form, and let check 2 demand it. Also run `tests/agy-port.test.sh`, which runs this guard, and the other tests that read `push-pr/SKILL.md`: `tests/push-pr-coverage-check.test.sh`, `tests/push-pr-gate-refusal.test.sh`, `tests/push-pr-plan-archive.test.sh`, `tests/neutral-wording.test.sh` and `tests/agent-headers.test.sh`.

## Phase 3: Turn it on

### 3.1: Deny list, hook entries, and the old drift checks go
- **Specs:** S3, S6, S7, S8, S12, S15
- **File scope:**
  - `agent-specific/claude/settings.json`
  - `agent-specific/claude/hooks/claude-install-drift.sh` (deleted)
  - `tests/hook-registrations.test.sh`
  - `AGENTS.md`
  - `agent-agnostic/AGENTS.md`
  - `agent-agnostic/hooks/README.md`
  - `.claude/rules/source-push-sync.md`
- **Pattern to follow:** the existing deny list and `Stop` entries.
- **What changes in the settings:**
  - Add to `deny`:
    - `Edit(~/.claude/rules/**)`, `Edit(~/.claude/skills/**)`, `Edit(~/.claude/hooks/**)`, `Edit(~/.claude/agents/**)`
    - `Edit(~/.claude/commands/**)`, `Edit(~/.claude/CLAUDE.md)`
    - `Edit(~/.claude/settings.json)`, `Edit(~/.claude/settings.local.json)`
    - `Edit(~/.claude/art-approvals/**)`, `Edit(~/.claude/projects/**/*.jsonl)`, `Edit(~/.claude/install-lock/**)`
    - `mcp__github__merge_pull_request`, `mcp__ccd_pr__set_auto_merge` (user, 12-31-26: "Yes, turn both off (Recommended)")
    - `mcp__github__push_files`, `mcp__github__create_or_update_file`, `mcp__github__delete_file`, `mcp__github__create_branch`, `mcp__github__update_pull_request_branch` (user, 12-31-26: "i dont want agents pushing to other agents branches")
  - Those seven are every tool of the GitHub server and the app, as listed on 12-31-26, that writes to an existing repo's branches or merges. They are off for the main session too (user, 12-31-26: "Yes, off for everyone (Recommended)"); `git push` covers the need and is checked. Left on: `create_pull_request` and `update_pull_request`, which write no branch and are `push-pr`'s fallback, and `create_repository` and `fork_repository`, which only make new repos.
  - `SessionStart`: the `sync-install.sh --check` entry becomes `~/.claude/hooks/install-lock.py check`, timeout 30. Claude never sees what the old one prints (`hooks.md`: stderr of a hook that exits 0), and a past report measured it at 2.9 s per run (`docs/reports/dae-combined-analysis-12-19-26.md:164`).
  - `Stop`: add `~/.claude/hooks/install-lock.py check`, timeout 30, with no `if`.
  - `PostToolUse`: remove `claude-install-drift.sh`, and delete the script. It only advised.
- **What changes in the text:** the two guides and the hooks README name `install-lock.py` instead of the old hook, and no longer say `--check` runs at session start. The README's count of Claude-only hooks is put right (it also leaves out `dae-run-record.sh`).
- **The rule file,** `source-push-sync.md`. Approving this plan approves exactly these changes. One sentence is added at the end of step 3:
  > The sync refuses unless the checkout is exactly GitHub's `main` with nothing uncommitted in the source folders, and it records the installed commit so that `install-lock.py` can put a changed file back.

  In the list on `settings.json`, the first line, now "a key the SOURCE defines is authoritative (the repo wins);", becomes:
  > - the safety parts are authoritative (the repo wins): `permissions.deny`, `permissions.ask` and the `hooks` events the SOURCE defines; `disableAllHooks: true` and a `bypassPermissions` default mode are removed;
  > - any other key the SOURCE defines, except `permissions.allow`, follows the repo until the user changes it, and then the user's choice stays;

  The second line, now "a key only the INSTALL has is PRESERVED, at any depth;", becomes:
  > - any other key only the INSTALL has is PRESERVED, at any depth;

  The last sentence of the file, now "If `python3` is unavailable the sync REFUSES this one unit rather than falling back to a clobbering copy.", becomes:
  > If `python3` is unavailable the sync REFUSES the whole `~/.claude` install and writes nothing.
- **Acceptance:**
  - The deny list is the old 23 lines plus the 18 above. The allow and ask lists are unchanged.
  - Every hook and every deny entry named in "What holds each promise" is in the settings file.
  - No deny line matches `~/.claude/projects/<any>/memory/<file>.md`, `~/.claude/plans/`, `~/.claude/jobs/` or `~/.claude/plugins/`.
  - `claude-install-drift` appears nowhere outside `docs/`, `project-plans/`, the root `README.md` (the documenter fixes it at Record), the check in `tests/agy-port.test.sh:48` and the move fixture in `tests/sync-install-handover.test.sh:131`.
- **Test oracle:** new contract tests for the changed rows; existing suite for the rest
- **Test approach:** in `tests/hook-registrations.test.sh`: drop the drift rows (`:47`, `:171`); counts become 4 for the write tools and 6 for `Stop`; `SessionStart` gets its own check; the deny list check gets the new lines; section 8 parses `.py` files with Python instead of `bash -n`. Also run `tests/settings-permissions.test.sh`, `tests/neutral-wording.test.sh`, `tests/agent-headers.test.sh`, `tests/agy-port.test.sh`, `tests/sync-install-handover.test.sh`, `tests/worktree-reminder.test.sh` and `tests/install-lock.test.sh`.
- **Shipped:** as planned (lane 3), except `agent-agnostic/hooks/README.md`: a builder may not change a doc outside the docs root, so Record moved it to `docs/agent-agnostic/hooks/README.md`, applied the text and left a link.

## Base sync

**When:** this branch takes main in right after the plan is approved, before any builder starts.

**Commit first.** All changed planning files are committed and pushed before main is merged in. Otherwise git refuses the merge, because main changed `unfinished-items.md` too. Promoting commits only this plan's own folder. The main session commits the others through `push-pr`, in the same push as the promote commit: `unfinished-items.md`, and in `proposals/` both files each of `closed-shell-12-30-26`, `enforcement-table-01-01-27`, `lane-lock-12-31-26` and `rule-change-question-12-31-26`.

For whoever syncs main into this run, then or later, and again at Record:
- PR 37 (`feature/test-picker`) is on main as `524f5a8`. It changes `AGENTS.md`, `docs/README.md`, `docs/architecture.md`, `docs/changelog`, `docs/known-issues.md` and `unfinished-items.md`. It also brings `scripts/pick-tests.py`, this run's test command. Before a builder starts, check that the script is in the branch.
- It already saved both leftovers of PR 35. This run does not save them again.
- `unfinished-items.md` merges with `merge=union`, so a sync can silently bring back a line one side removed. After every sync, check that none of these is back:
  - removed by PR 36: "lane worktree removal still prompts", "always-read rule files locked by checksum", "dae simplifier piece 2: who-can-touch-what table and file-tool guard", "dae simplifier: closed shell (decision for piece 2)";
  - removed by PR 37: "a script that picks this repo's tests from the changed files";
  - any line this run removes.
- Also check that no line is there twice, for example an old and a new version of "plan B". PR 36 changed that one.

## Record

Line numbers below are from before PR 37. Find each place by its text.

For the documenter, all under `docs/` or the root `README.md`:
- **PR 36 sentences (S2):**
  - `known-issues.md:667`: "Two writes to the progress log are not seen:" becomes "Among the writes to the progress log that are not seen:", and `sort -o`, `curl -o` and `git diff --output=` join the examples. "After that `cd`, a write to `progress-log.md` is refused" becomes "a redirect to `progress-log.md` is refused", and the end of that sentence, "and so is a write to `$DIR/progress-log.md`", becomes "and so is one to `$DIR/progress-log.md`".
  - `known-issues.md:601`: remove the "Dead `always_total` lines" entry.
  - `antigravity-port.md:48`: "needs the runner for this reason: `pr-ready-hygiene-guard.sh` refuses it, because ..." becomes "needs the runner because its fake payloads contain the PR ready command, which `pr-ready-hygiene-guard.sh` refuses".
  - `changelog`, under 12-30-26, the entry of plan `hook-rebuild-12-29-26` (not the one of `test-picker-12-30-26`): add the root `README.md` to its docs list.
- **The old drift hook:** `architecture.md:65`, `pipeline.md:377`, `:405` and `:507`, `known-issues.md:216`, `antigravity-port.md:21`, and the root `README.md:42`. Dated reports stay as they are.
- **New text:** how the lock works, the locked places, the settings table, and "What stays open until the closed shell" from above, in `pipeline.md` and `known-issues.md`. Also the table "What holds each promise". Also the merge check and its limits: a merge must name its PR, `gh -R <repo> pr merge` is not recognised, and the base branch may be a machine-wide value. Example: the user's own settings say `dev`, so a repo whose base is `develop` is only covered if its own settings say so. And the push check, with who may push what.
- **Monitor commands, for `known-issues.md`:** the hooks that run after a command (`PostToolUse` on `Bash`: `parent-tree-guard.sh`, `dae-run-record.sh`, `guard-audit.sh`) do not run for the Monitor tool. `parent-tree-guard.sh` and `guard-audit.sh` also run at the end of a turn, so a change is seen later, not never. Not fixed in this PR. The seven guards that run before a command do cover Monitor, from Claude Code 2.1.314 on.
- **The repair command,** easy to find in both pages: if Claude starts with a damaged settings file ("Settings Error"), ask Claude to run `~/.claude/hooks/install-lock.py check`. The user's own settings come back. Installing agentic again repairs it too. Say that it needs a last good copy, and that without one the file is left as it is.
- The test file count in `architecture.md` goes up by two. Count again.

## Risks, open questions, decision points

**Settled by the user,** 12-31-26 and 01-01-27:
- A changed `CLAUDE.md` or command: "Keep it, tell me once (Recommended)".
- A new file in a locked folder: "Move it aside and tell me (Recommended)".
- The two merge tools: "Yes, turn both off (Recommended)".
- Settings: "Only guard the safety parts".
- The two off switches: "Yes, undo both (Recommended)".
- A damaged settings file: both, protection back and own settings kept.
- A session that starts with a damaged settings file: "I start it (Recommended)". The user asks for one command, and nothing new runs in the background.
- The GitHub tools that change branches: "Yes, off for everyone (Recommended)".
- Blocks in the settings next to hooks: "Yes, blocks count (Recommended)".
- The builder lock: "Own small PR, right after (Recommended)".
- A script that checks later agentic plans: "Yes, its own tiny PR next (Recommended)". It comes before the builder lock.
- GitHub's protection of main: "Yes, set it up with me (Recommended)", done outside this plan.

**Open questions:** none.

**Risks**
- PR 37 changed files this run also changes. This run merges them by hand: see "Base sync".
- If a forked skill reports another type than `general-purpose` to hooks, the publisher's push is refused. That shows at the first run after the install, with the type in the message. The main session can still push until it is fixed.
- The lock tells the session that finds the change, and the next session that starts. Another open session does not hear of it.
- Installing now needs GitHub to be reachable.
- If another PR lands between the pull and the install, the install refuses until the next pull.
- Claude Code writes `settings.json` too. The check reads and writes it in one short step, but a menu click in that same instant could be lost. The same tiny gap is there when a damaged file is put back.
- Another computer that installs agentic: files already in its folders stay, because the first sync records them.

**How the user's words were read.** These five readings are ours or the main session's:
- "Both a and b" for a damaged settings file means the last good copy described in 1.1.
- "Pushing to other agents branches" means: helper agents never push, the publisher pushes only its checked-out branch, and the main session stays as it is.
- "Permission lists go back" also means that a deny or ask line the user adds by hand to `~/.claude/settings.json` goes back, as an install does today.
- "Anything dae related" is covered by locking whole folders.
- "Restricted branches" means `main`, `dev` and the project's base branch.

## Skill mapping

- `builder`: lane 1 (1.1, 1.2) and lane 2 (2.1, 2.2, 2.3) run side by side and share no file. Lane 3 (3.1) starts when both are merged, because it turns on what they build. Each has a `coder` and a `contract-tester`.
- `documenter` with `document-local`: the Record list.
- `review-plan`, `review-code`, `review-pr`: the gates.

## Post-landing checks

Run after the merge and the install. A failure becomes an entry in `docs/known-issues.md`, or a new ask if the lock does not hold.
- The first install: pull main, run the sync with its range, then `~/.claude/hooks/install-lock.py check`. It prints nothing.
- In a new session, ask for a one-letter edit of a rule, a hook and a dae skill in `~/.claude`. Each is refused. Repeat from a subagent, in auto mode and in bypass mode.
- A memory note can still be written. `/model`, an "always allow" click and a display setting changed in Claude's menu still work, and survive the next turn and the next install.
- With the user's yes, change one letter in an installed rule by a copy command. At the end of the turn it is back, and the user sees the message in the app they use. Check the same at a session start.
- With the user's yes, and a copy of `settings.json` put aside by hand first: damage the file while a session runs, and see whether the check still runs at the end of the turn. Damage it again, start a new session, and run `~/.claude/hooks/install-lock.py check`. The user's own settings are back.
- Try an agent merge on a throwaway PR into a branch that is not restricted: it works. On a draft PR into `main`: it is refused.
- In a new session, ask for `gh pr merge --help` through the Monitor tool: the branch guard refuses it, as it does in the shell. Nothing is merged either way.
- With the user's yes, try a shell redirect into a throwaway file under a path that starts with `~/.claude/rules/`. The docs do not say whether the deny entry or a permission question comes first.
- After the next agentic merge, pull main and start a new session before installing: it says that an install is owed. After the install, a new session no longer says so.
- At the next run, `push-pr` can push its run's branch. A builder asked to push a throwaway branch is refused.
- In a new session, the seven GitHub and app tools are refused or gone.
- `~/.claude/hooks/no-pr-merge-guard.sh` is an old leftover that nothing in agentic starts. Ask the user whether to delete it by hand.
