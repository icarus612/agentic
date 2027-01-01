# Three gaps in the lock on `~/.claude`

> [!WARNING]
> These steps edit hook scripts or the permission settings. Approving the plan approves these edits.
> - 1.1: `agent-specific/claude/settings.json`, not edited by hand: PR 39's one allow line, for `save-setting.sh`, comes in through the merge
> - 2.1: `agent-specific/claude/hooks/install-lock.py`
> - 2.2: `agent-specific/claude/hooks/install-lock.py`, `agent-agnostic/hooks/sync-install.sh`

## Phase syllabus
- [ ] Phase 1: Take in PR 39
  - [ ] 1.1: Merge main into this branch (lane 9)
- [ ] Phase 2: Close the gaps
  - [ ] 2.1: Put a linked source file back like any other (lane 10, after: 1.1)
  - [ ] 2.2: Copy a changed or unknown file before an install replaces it (lane 10, after: 2.1)

## Goal & scope

**Goal.** Close the three gaps the user saw when asked to mark PR #38 ready, in code. The work lands on the same branch and PR, `feature/rule-file-lock`. The lock's own plan, `project-plans/completed/rule-file-lock-12-30-26.md`, stays closed.

**In:**
1. The hooks README is put back like every other installed file (S1).
2. After an install that broke off, a hand edit is copied before the next install replaces it, `settings.json` included (S2).
3. A user's own file or link with a name agentic later ships is copied before it is replaced (S3). The same holds for a file at a name agentic drops.
4. Main, with PR 39 in it, comes into the branch first (S4).

**Out:**
- Findings 3, 4 and 5 of PR gate round 2. They are written down at Record. None of them falls out of this work for free.
- A "not installed yet" line when only a link's target changed. It stays in `docs/known-issues.md`.
- The Antigravity target. It gets no copies today and none here.

**The design in short.**
- For gap 1, the check looks up the link's target in the recorded commit's own file list. It then treats the installed copy like any other file.
- For gaps 2 and 3, one test decides. Before an install replaces or deletes a file, it compares the file with the recorded version and with the new one. If it is neither, a copy goes to `install-lock/changed/` and the user is told. This extends the `keep` step that skill and agent folders already have.
- `settings.json` needs no comparison. If the check could not vouch for it just before the install, the whole file is copied first and the user is told. Step 2.2 lists the cases.

## What holds each promise

| Promise | Held by | Text behind it |
|---|---|---|
| a changed or deleted hooks README comes back (S1) | hook and install script: `install-lock.py` | none |
| a hand edit made after a broken-off install is copied (S2) | install script: `sync-install.sh` calls `install-lock.py keep`, and a unit whose copy fails is not installed. For `settings.json`: `install-lock.py begin`, which stops the install if the copy fails | none |
| a user's own file with agentic's name is copied (S3) | install script: `install-lock.py keep`, as above | none |
| nothing is lost when main comes in (S4) | git stops on a conflict; tests for the settings file | the lists in 1.1 and Record: text only, because no script knows which lines belong together |

## Stack & MAJOR versions

No manifest or lockfile in this repo. As recorded in the archived plan: Python 3.11.7, standard library only; GNU bash 5.1.16; git 2.34.1. Check again when building.

## Conventions to enforce

- Tests first: each new case fails on today's code before the change. Fixtures use throwaway repos and a throwaway home, never the real `~/.claude`.
- As few comments as possible. Delete replaced code; do not switch it off.
- Code over context: code holds a promise, written text only backs it up.
- Reuse `slot`, `note` and `keep`. No second way to keep copies.
- Edit this repo only, never `~/.claude/`. Change files with the Edit and Write tools.
- Nothing of the user's own `CLAUDE.md` or commands enters this repo.
- Affected tests only (`test-scope`): `python3 scripts/pick-tests.py --since <ref>`, run from the worktree. Run the files it prints and copy its `skipped:` lines into the test record.
- If the lane guard refuses a test file, run it as `bash <worktree>/tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae <worktree>/tests/<file>.test.sh`.
- No attribution trailers in commits or PR text.

## Phase 1: Take in PR 39

### 1.1: Merge main into this branch
- **Specs:** S4
- **File scope:** `docs/changelog`, the only file edited by hand. The other files of `git diff --name-only 524f5a8 94774e0` arrive through the merge commit, `agent-specific/claude/settings.json` among them.
- **Exit report:** lists every file the lane adds to the parent, incoming ones included, and says that `docs/changelog` was a conflict resolution (`build-dispatch.md`, "Base-sync lane").
- **Pattern to follow:** "Base-sync lane" in `agent-agnostic/skills/dae/build-dispatch.md`.
- **Before the lane starts:** the changed planning files are committed: this plan with its spec, `closed-shell-12-30-26.md` and `unfinished-items.md`. Main changes `unfinished-items.md` too, and git refuses to merge over an uncommitted copy.
- **What comes in:** `origin/main` at `94774e0`, one commit past our base `524f5a8` (PR 39). Eight files changed on both sides. A trial merge (`git merge-tree`) gave one conflict.
- **What to settle:**
  - `docs/changelog`, the conflict: keep both plans' entries under one `## 01-01-27` heading, ours and then theirs, with no word lost.
  - `agent-specific/claude/settings.json` merges by itself. Check the result: the allow line `Bash(~/.claude/skills/dae/scripts/save-setting.sh:*)` comes right after the `remove-lane.py` line. All 18 deny entries of the lock stand: 11 `Edit(...)` and 7 `mcp__...`. `install-lock.py check` is there at `SessionStart` and at `Stop`. `claude-install-drift.sh` and the `--check` at session start are gone.
  - `docs/README.md`, `docs/known-issues.md`, `docs/pipeline.md`, `docs/architecture.md` and `agent-agnostic/AGENTS.md` merge by themselves. Check that both sides' added text is there.
  - `project-plans/proposals/unfinished-items.md`: our line about the status page's tiny PR was already removed when this plan was written, because PR 39 brings a fuller one for the same ask. So our side equals the old base, and main's version should come in whole. Check that the file equals main's: `git diff origin/main -- project-plans/proposals/unfinished-items.md` prints nothing.
- **A wrong number that no conflict shows:** both sides changed the test file count from 111 to 113, each for its own two new files. Git keeps 113, and the real count is 115. It stands in `docs/README.md` once and in `docs/architecture.md` twice. A builder may not write those files, so the lane names the three places in its exit report. Right after the lane is merged back, and before lane 10 starts, the documenter corrects them in the parent worktree, and that is committed as a record commit. Count with `ls tests/*.test.sh | wc -l`.
- **If something is wrong in a file the lane may not write** (docs without a conflict, or the plans folder), the lane reports it and does not work around the guard.
- **Acceptance:**
  - `94774e0` is an ancestor of the lane's branch, joined by a normal merge commit.
  - Every check in the list above holds, with its command and output in the exit report.
  - The tests reached by the incoming files and by `docs/changelog` pass. Two of them cover the settings file: `tests/settings-permissions.test.sh` and `tests/hook-registrations.test.sh`.
- **Test oracle:** existing suite
- **Test approach:** run `pick-tests.py` with the incoming files (`git diff --name-only 524f5a8 94774e0`) as arguments.

## Phase 2: Close the gaps

### 2.1: Put a linked source file back like any other
- **Specs:** S1
- **File scope:** `agent-specific/claude/hooks/install-lock.py`, `tests/install-lock.test.sh`, `tests/sync-install-main-only.test.sh`
- **Pattern to follow:** `verify` (`install-lock.py:412-447`) and `put_back` (`:462-484`).
- **Why it happens today:** `verify` reads the recorded commit's file list, where a link has mode `120000`. `put_back` returns at once for any mode but `100644` and `100755` (`:463-464`). The only link today is `agent-agnostic/hooks/README.md`, to `../../docs/agent-agnostic/hooks/README.md`.
- **What changes:**
  - A small helper returns the mode and checksum of a source at the recorded commit. For a link it reads the link text from git, joins it with the link's folder, and looks the result up in the same file list. 2.2 uses the same helper, and the same reading of the commit's file list.
  - The helper is called inside the `try` that `verify` has for each file (`:438-442`) and raises `Refused` when git can't read the link. One unreadable link is then told for that file, and the check goes on with the others.
  - A target outside the repo is never in that list, so it is never read. One step only: a link to another link is skipped, as today. The install already refuses every link not named `README.md` (`sync-install.sh:127-128`) and stops on a target outside the repo.
  - Nothing is read from the working folder of the repo. An edit in `docs/` that is not installed changes nothing.
- **Acceptance:**
  - A changed installed README is back at the next turn end or session start, with the installed commit's text. The changed copy is in `install-lock/changed/`, and the message names it. The same happens when the next install finds it.
  - A deleted one comes back and is told. A lost or added can-run flag is corrected, as for any file.
  - The installed file stays a real file, never a link.
  - The link's target changed on main but not installed yet: the check keeps the installed version.
  - Nothing changed: the check says nothing.
  - Git can't read the link's text: the message names the README, and another changed file is still put back in the same check.
  - A record that lists a link pointing outside the repo: no file outside is read, and nothing is written for it.
- **Test oracle:** new contract tests
- **Test approach:** extend "a linked source file" in `tests/sync-install-main-only.test.sh`, and the end-to-end case in `tests/install-lock.test.sh`, which installs this repo's own files with its real link.

### 2.2: Copy a changed or unknown file before an install replaces it
- **Specs:** S2, S3
- **File scope:** `agent-specific/claude/hooks/install-lock.py`, `agent-agnostic/hooks/sync-install.sh`, `tests/install-lock.test.sh`, `tests/sync-install-main-only.test.sh`, `tests/sync-install-handover.test.sh`
- **Pattern to follow:** `keep` (`install-lock.py:333-354`) and `keep_user_files` (`sync-install.sh:192-195`), with its two calls (`:207`, `:237`).
- **Why it happens today:**
  - Gap 2: `begin` puts nothing back while the `unfinished` note is there (`install-lock.py:617`). That is right, because half of the files may already be the new ones. But `keep` then skips every file in the record without looking at its content (`:344`).
  - Gap 2, `settings.json`: only `check_settings` copies it (`:486-516`), and it runs inside `verify`, which `begin` skips then, and also when there is no record (`:617-618`). The merge then replaces the deny and ask lists and agentic's hooks (`:186-197`).
  - Gap 3: the branch for single files (`sync-install.sh:241-243`) never calls `keep`. `keep_user_files` also returns early when a plain file or a link stands where a folder goes (`:193`).
- **What changes in `keep`:**
  - It takes a single file or a link as well as a folder. A link to a folder counts as a single link and is not walked.
  - **A single file or link is only ever copied to `install-lock/changed/`, never carried over.** Carrying is for files inside a real folder. So a single file that agentic drops and that is not in the record leaves a copy and a message, and no `*.sync-tmp.*`. The real example is the next install on this machine: no record, and this PR deletes `hooks/claude-install-drift.sh`.
  - It reads the content of regular files only. A link always counts as changed, also when its target has the same text. A named pipe is never opened for reading; the copy fails, and with it the install.
  - A file in the record is skipped only if its content is the recorded version. The helper from 2.1 gives that checksum.
  - Otherwise, if the new version has the same content, nothing happens. If not, a copy goes to `install-lock/changed/` and is named in "kept a copy of".
  - A changed file that is in the record is never carried into the new folder, also when agentic dropped it. It is only copied aside.
  - The user's own files inside a folder are carried over as today.
  - If git can't show the recorded version, the file counts as changed.
- **`settings.json`, in `begin` only:**
  - `check_settings` notes on the `Install` object when it went through to its end, that is, when the file is known to be good (`:515-516`).
  - After its `verify` step and before it writes `unfinished` (`:617-619`), `begin` looks at that note. If it is not set and `settings.json` is there, the whole file is copied to `install-lock/changed/` with mode 0600 and named in "kept a copy of".
  - No safety parts are compared. The copy is made whenever `check_settings` did not get to its end. **The cases, listed only here:**
    - an earlier install broke off;
    - there is no record;
    - the recorded commit can't be read, or is not on main;
    - agentic's `settings.json` at that commit is missing or can't be read;
    - the file changed while it was being checked.
  - If the copy fails, `begin` fails and the install stops before it installs anything (`sync-install.sh:293`). In the cases where `verify` ran partway, it may already have put other files back, each with its copy.
  - `keep`, `merge` and `sync-install.sh` do nothing new for this file. `--check` never calls `begin`.
- **What changes in `sync-install.sh`:**
  - `keep_user_files` runs for every unit of the Claude target that is already there, `settings.json` aside. The test for "already there" also sees a dangling link.
  - It is called for a single file too, after the new copy is staged and before it is moved into place. A deleted single file goes through the existing call.
  - For the Claude target, the `mv` that puts a single file into place gets `-T`. Without it, a link to a folder at that name is followed, and a stray file lands in the user's folder. The Antigravity target keeps the plain `mv`, because nothing is copied there first. `-T` needs GNU `mv`.
  - A range install compares the installed copy of a linked source with `diff` (`:317`). It tests first that the installed one is a regular file; otherwise the unit is installed like a changed one. Without that, `diff` waits forever on a named pipe at `hooks/README.md`.
  - If the copy fails, the unit is not replaced and the install fails, as for folders today.
  - The header lines about the user's own files say what now happens.
- **Acceptance:**
  - **Gap 2.** An install breaks off, and an installed agentic file is edited by hand: a single hook, a rule, a file in a skill folder, and a file in an agent folder. The next install, with and without a range, installs the new version, keeps the edited copy, and names it.
  - The same, with a record, for a file agentic drops in that next install: it is gone from its folder, and the edited copy is kept. Without a record, a dropped file inside a skill or agent folder is carried over as the user's, as today.
  - **Gap 2, `settings.json`.** After a break-off, with a record and without one, any hand edit is in the kept copy, which is named and readable only by the user. Cases: a hand-added deny line, and a changed hook of an event that only the broken-off version sets and the recorded one does not. Agentic's safety parts are right after the install, and the user's "always allow" lines survive.
  - The same copy is made when there is no break-off, but the recorded commit can't be read.
  - A normal install with a record copies no `settings.json`, also when the user added an "always allow" line of their own, or changed the model or a display setting.
  - After a break-off, or with no record, a copy of `settings.json` that can't be made: the install stops, and no installed file has changed.
  - `--check` writes nothing. A missing or damaged `settings.json` is handled as today. After a repair, one more copy, of the repaired file, is fine.
  - After a break-off, files nobody edited are replaced with no copy and no message, if they are at the recorded or the new version. `settings.json` is the exception: it is always copied then.
  - **Gap 3.** With a record (the user's file was there at the first install; a later one is moved aside by `begin`, as today) and without one, a user's own file in `rules/`, `hooks/` and `agents/`, and a plain file, a link and a dangling link at `skills/<name>` and `agents/<name>`: agentic ships that name, agentic's version is installed, and the user's one is kept and named. A link is kept as a link, and its target is not touched. That includes a link to a folder at `hooks/<name>`: nothing new appears in that folder.
  - **A dropped single file.** A range install with no record drops `hooks/claude-install-drift.sh`: the file is gone from `hooks/`, its copy is kept and named, no `*.sync-tmp.*` is left anywhere in the home, and the new record does not list the file as the user's own. The same for a user's own file at a name agentic drops, and for a file only the broken-off install added, if the range holds its removal.
  - A user's file with the same content as the new one is not copied. A link to a file with the same content is copied.
  - With a record, an install that changes files nobody edited says nothing and copies nothing.
  - With no record, after a break-off, or at a name that is new to the record, a named pipe at an agentic name: the install ends with an error, does not hang, and leaves the pipe. This includes a range install with a pipe at `hooks/README.md`, with no record or after a break-off.
  - A copy that can't be made leaves the user's file as it was, and the install fails.
  - The Antigravity target behaves as before.
  - All existing cases for the user's files in skill and agent folders still pass.
- **Test oracle:** new contract tests for the new cases; existing suite for the rest
- **Test approach:** extend the "a sync that fails halfway" and "folder units" parts of `tests/sync-install-main-only.test.sh`. An existing assertion may change only if it checks that a first install without a record keeps no copy; list each one with its reason in the exit report.
- **Size:** about 40 net code lines for 2.1 and 2.2 together, tests not counted. A throwaway prototype came to 37: 36 in `install-lock.py`, of which 7 are for `settings.json`, and 1 in `sync-install.sh`. It passed the four existing install test files unchanged. If the builder needs clearly more than 40, the exit report names the case that costs the lines.

## Base sync

Main comes in through 1.1. Only the next sync is left, if main moves again before the PR gate or the merge:
- The other session now builds dae's first-time setup. As it reported, it leaves hooks, guards, the install scripts, `settings.json` and `push-pr` alone. It may change the changelog, `known-issues.md`, `pipeline.md`, `architecture.md`, `agent-agnostic/AGENTS.md` and `unfinished-items.md`.
- `unfinished-items.md` merges with `merge=union`, so a removed line can come back without a conflict. None of these may be there: "12-28-26, session status page", "12-31-26, a tiny PR for the status page's", and the lines listed under "Base sync" in the archived plan. No ask may stand there twice under two titles.
- Count the test files again.

## Record

For the documenter, all under `docs/`. Find each place by its text.
- **`known-issues.md`, the section on the `~/.claude` lock:**
  - "Linked sources": remove the line that says a changed copy of a linked `README.md` is not put back. Add: a link to another link is not put back.
  - "Install and notes": correct the line about the first install. It has no record, so a single file that differs from agentic's new one is copied too, not only files in skill and agent folders. A single file agentic drops is removed and copied.
  - Add: if an install breaks off and the next one installs a newer commit, files from the broken-off one can be copied and named although nobody edited them.
  - Add: `settings.json` can be copied and named although nobody edited it, in the cases 2.2 lists.
  - Add: a hook event, or an ask or deny list, that only the new version sets replaces the user's own without telling. The older file is in `install-lock/own/settings-old/` until five newer ones replace it.
  - Add: an edit of the safety parts of `settings.json` while an install is running gets no copy.
  - Add findings 3, 4 and 5 of PR gate round 2, one line each: what a failed swap leaves behind, a named pipe in a skill or agent folder, and a folder agentic removed when there is no record. Their text: `git show 2043435:project-plans/rule-file-lock-12-30-26/pr-review.md`.
- **`pipeline.md`, "The lock on `~/.claude`":** the linked README is checked like the others, and the part about `keep_user_files` covers single files and a broken-off install. Also when `settings.json` is copied before an install: the cases 2.2 lists.
- **Test file count:** already corrected after lane 9 (see 1.1). Check that it still says 115; lane 10 adds no test file.
- **`changelog`:** an entry for this plan under its date.
- Check that the text of both sides of the merge is still there in the pages 1.1 names.

For the planner, in `proposals/`: nothing is owed from this plan unless a step is dropped.

## Risks, open questions, decision points

**Open questions:** none.

**Approved by the user on 01-01-27,** with the plan. These were our choices, not the user's words. They match what the main session told the user in chat before this plan: you get a copy and a message before agentic's version replaces it.
- When agentic ships a name the user already uses for a single file, agentic's file takes the name. The user's is kept as a copy and named. That is what folders do today. The other way, leaving the user's file there and not installing agentic's, would leave agentic incomplete.
- The same holds for a plain file or link of the user's where a skill or agent folder goes.

**Choices made here, from the code:**
- "Neither the recorded version nor the new one" decides what is copied. A file at some other old agentic version is copied too. That is a copy too many, never one too few.
- The first install on a machine has no record, so it can't tell an older agentic file from the user's own. It copies each file that differs. See the post-landing checks for what to expect here.
- Python starts once for each installed unit, also when nothing changed. That makes a full install a few seconds longer and the code simpler.

**Risks:**
- With no record, after a break-off, or at a name that is new to the record, a folder of the user's where agentic ships a single file is not copied. The install fails and leaves it there. It fails today too.
- `tests/install-lock.test.sh` and `tests/sync-install-main-only.test.sh` are changed by both steps of lane 10, so the steps run one after the other.

## Skill mapping

- `builder`, lane 9: 1.1, as a base-sync lane. Lane 10: 2.1, then 2.2, each with a `coder` and a `contract-tester`. Lanes 1 to 8 were used by the archived plan.
- `documenter` with `document-local`: the Record list.
- `review-plan`, `review-code`, `review-pr`: the gates.

## Post-landing checks

The list in `project-plans/completed/rule-file-lock-12-30-26.md` still applies in full. These points change or come on top:
- **The first install.** PR 39 was already installed here, as its session reported. So the range starts at `94774e0`, not at `524f5a8`; confirm that first. This machine has no record yet, so expect "kept a copy of" for the files this PR changes or deletes: `hooks/README.md`, `hooks/branch-squash-guard.sh`, `hooks/sync-install.sh`, `hooks/claude-install-drift.sh`, `skills/push-pr/SKILL.md` and `settings.json`. `hooks/` holds no `*.sync-tmp.*` afterwards, and `claude-install-drift.sh` is gone. Any other name is worth a look. `settings.json` is on the list because there is no record, not because something is wrong with it. The same install run again names nothing.
- With the user's yes, change one letter in `~/.claude/hooks/README.md` by a copy command. At the end of the turn it is back, and the user is told.
- A failure becomes an entry in `docs/known-issues.md` or a new ask.
