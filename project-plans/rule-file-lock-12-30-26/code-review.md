# code-review

## Round 1 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 10
base: 524f5a8a97a22e4a52d827b57c3dc9613e2f10a6
head: b5e141a9a50bdb091693149bbe00b243d444602b
```

Reviewed by three separate reviewers. Points they disagreed on, or that only one raised, were checked again in the code or in a throwaway repo and home.

Tests: cited the progress log record at b5e141a (43 of 43 files pass). Head has not moved, so no test file was run again. Test coverage was judged from the exit reports and the named cases, not by reading every test line.

### Findings

Fix now, a few lines in all:

- [non-blocking] `agent-agnostic/hooks/branch-squash-guard.sh:983`: `cd -- <other repo> && gh pr merge 7 --squash` (also `cd -P`) is checked against the wrong repo. Tried: PR 7 of the other repo goes into `main`, PR 7 of the first repo goes into a feature branch, and the merge was allowed. The same command with a plain `cd` was refused. Skipping such a `cd` is old, but it now decides which PR is looked up. Fix: step over `--`, `-P` and `-L` and take the next word. Leave `cd -` as it is: treating it as an unknown folder would switch off the commit check after it.
- [non-blocking] `agent-specific/claude/hooks/install-lock.py:705-706`: a trouble that lasts is told at every turn end and stored again each time. Tried: with `rules` as a link, three turn ends stored the same line three times, and the next session start hands all of them to Claude. Fix: do not store a line that is already there.
- [non-blocking] `agent-agnostic/hooks/branch-squash-guard.sh:879-880`: `gh pr merge "$PR" --squash` is rightly refused, but the message says GitHub could not be read and the user must merge. Writing the number out is enough. Fix: when the PR or the repo holds a `$`, say "write it out in full".

Write down at Record:

- [non-blocking] `agent-agnostic/hooks/branch-squash-guard.sh:652`: a `#` right after a bar inside `[[ ... =~ ... ]]` is taken for a comment, so the rest of the line is not checked. `[[ $x =~ (^|#)a ]] && git push origin main` was refused before and now passes. Very rare; a right fix needs more parsing.
- [non-blocking] `agent-agnostic/hooks/sync-install.sh:233`: do not turn `agent-agnostic/hooks/README.md` into a link at Record. The file list takes only real files, so the installed README would no longer be checked or updated, and a later install that has it in its old record would move it aside. Edit it in place. The run's log suggests the move.
- [non-blocking] `agent-specific/claude/hooks/install-lock.py:726-733`: if agentic's old settings can't be read (the first install, or a moved repo folder), ordinary values that differ count as the user's own from then on, so a later change by agentic does not arrive. Nothing of the user's is lost.
- [non-blocking] `project-plans/rule-file-lock-12-30-26/plan.md:132`: "a push from the wrong folder is refused" holds only when the branch is named. A bare `git push` in another run's worktree pushes that worktree's branch. The plan's acceptance allows that form and `push-pr` always names the branch, so only the sentence needs a correction in the docs.
- [non-blocking] `agent-specific/claude/hooks/install-lock.py:623-626`: the first install must use a range, as the post-landing check says. Without one, the old `claude-install-drift.sh` stays as a file without a source. Nothing starts it.
- [non-blocking] `.artifacts/reports/l1-exit.md:100` and `.artifacts/reports/l2-exit.md:86`: the builders' other open gaps are for the docs, not for code now: a lost `record.json`, a `__pycache__` in a locked folder, `--home` with both targets, a read-only `settings.json`, `cd -`, `env -C`, `push.default` or `remote.origin.push` given with `git -c`, and `GH_REPO=x bash -c`.

Size:

- [non-blocking] `agent-specific/claude/hooks/install-lock.py`: 784 lines is far more than "one small script", but nearly all of it is behaviour the plan lists. About 25 lines can go without losing anything the user asked for: the second lock proof in `finish` (`:601-607`, 7 lines; cost: a hand-run `finish` without the lock is no longer refused, which the plan's acceptance asks for), grouping of messages (`:291-306`, about 12; cost: one line per file), and the own argument parser class (about 5; cost: plainer usage errors). About 15 to 20 more (`notices`, `:698-708` and part of `tell`) can go only if the post-landing check shows the app displays the message at the end of a turn. Later and separately: `sync-install.sh --check` (`:239-268`, 30 lines) overlaps the lock for `~/.claude`; cutting it loses the only such check for Antigravity and for an edited source. None of this is worth a rework round now.

### The guard's new refusals

| Command | Right or needless |
|---|---|
| `gh pr merge` with a variable as the PR or repo | right; the message is wrong (see above) |
| `gh pr merge --help` | not new: already refused without `--squash`. `--squash --help` is new and needless, but nobody types it |
| `--disable-auto`, `-s`, `-sd` | refused before too, without `--squash`. With it: needless for `--disable-auto`, but rare. Leave |
| `-tfoo`, `-R=x` | right: the guard can't tell which word is the PR |
| helper push options: `--tags`, `--follow-tags`, `--delete`, `--repo` and the like | right: they reach past the one branch |
| helper push options: bare `--signed`, `--` | needless in principle; nothing in agentic uses them. Leave |
| on main in a repo with dev: `git checkout -b x 2>/dev/null`, `git worktree add p -b x 2>&1` | right: the same command without the redirect was already refused, and the redirect only hid it. With `dev` named as the start it passes |

One needless stop is gone: `git branch 2>/dev/null` on main in such a repo passes now.

### Verified

- No path was found that loses a user's setting, overwrites a changed file without keeping a copy, writes outside the home, or prints a private value. The two-writer gap the plan names stays.
- No path was found that blocks a session start or a turn end: `check` always exits 0, does not wait for the lock, and has a 30 second limit.
- Crash, second session, moved repo, other branch, worktrees: the check reads the recorded commit, stays quiet when another holds the lock, and changes nothing after a broken install, apart from repairing a damaged settings file.
- This machine, by listing only: nothing in the main checkout's source folders would make the first install refuse, the locked folders are real folders, and `~/.agent-specific` is a plain folder today, not a link.
- "What holds each promise": each hook, block and script named there exists and does what the row says, except for the gaps above and the ones the plan lists. Not checked: that Claude Code enforces the blocks as its docs say, and GitHub's protection of main.
- Specs: S1, S3, S4, S6 to S12, S14 and S15 have code and passing tests. S2's docs part is due at Record. S5 and S13 are marked "Not planned" with their reason.

### Open questions

- Does the `push-pr` helper report itself to the hooks as `general-purpose`? If not, its push is refused after the install and the main session has to push. The code can't settle this; it is already a post-landing check, so it does not hold up the verdict.

## Round 2 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
base: b5e141a9a50bdb091693149bbe00b243d444602b
head: 21646b118018b510bc8a3a5456ed46869e3b73f4
```

Scope: only the rework diff from b5e141a to 21646b1. Three new reviewers, same way of working as round 1.

Tests: cited the progress log record at 21646b1 (the 20 affected files pass). Nothing was run again.

Round 1 findings 1, 2 and 3 are fixed. Finding 5 is replaced: round 1 said to edit the hooks README in place, but the docs guard refuses that, so the README may now become a link and the sync handles it.

### Findings

- [non-blocking] `agent-agnostic/hooks/branch-squash-guard.sh:984`: the new option skip also runs for `pushd`, and it takes `@`. Bash refuses `pushd -P`, `-L`, `-e` and `cd -@` and stays in the folder, but the guard moves on. So `pushd -P <feature worktree>; git commit -m x` on main is allowed; it was refused at b5e141a. All three reviewers tried it. Rare: it needs a command that already fails, joined with `;`. Fix, one line and one test case: skip options only for `cd`, and take `@` out. Keep the `--` step for both.
- [non-blocking] `agent-specific/claude/hooks/install-lock.py:440-441`: when a source is a link, a changed or deleted installed copy is not put back and the user is not told, and the next sync replaces an edit without keeping a copy. That is an exception to S6. For one README it does no harm. A linked hook, rule or skill would lose its protection without a message. Write it down at Record, with the sentence "only docs may be links". No code now; no source is a link today.

### Checked

- `cd` forms: `cd`, `cd -`, `cd --`, `pushd -n dir` and `pushd +1` act as before. `cd -- dir`, `cd -P dir`, `cd -L dir`, `cd -P -- dir` and `pushd -- dir` are now followed. No normal command is newly refused. `cd -- "$X"` and `cd -- <missing folder>` now count as an unknown folder, like the plain forms: a commit after them is not judged, and a merge is refused.
- The message for a PR or repo given as a variable says to write it out, before GitHub is asked. A `$` in `--body` or `--subject` is still fine.
- Stored notices: each line once, in order; new lines are still added.
- File list: on this branch the old and the new `find` give the same list, each file once, `settings.json` in it, `AGENTS.md` and `.gitkeep` left out.
- With no links, the uncommitted-change check looks at the same two folders as before, and a range treats ordinary files as before. `cp -RL` changes nothing without links. The Antigravity target uses the same list and gets real files.
- First install with the README as a link: a real file is installed, it is in the record, and `finish`, `check` and a second sync stay quiet and move nothing. A later change to the text in `docs/` alone is installed by a sync with or without a range. The docs guard accepts the link (`check-diff-hygiene.sh:312`).

### The builder's limits

- A linked source is not put back: fine to write down, with the wording in the second finding. A full sync restores it too, not only one with a range.
- No "not installed yet" line when only the link's target changed: fine, because the sync is run after every merge anyway.
- A link that points outside the repo stops the sync with "git status failed": fine. It stops before anything is written.
- The `cd` skip also takes `-e` and `-@`: `-e` is fine for `cd`; the rest is the first finding.

### Open questions

None new. The round 1 question on `push-pr` stays a post-landing check.
