# code-review

## Round 1 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 7
```

Three separate reviewers, at head fda0c80. Each finding came from one reviewer and was read again against the code. Scope: 92c8877..fda0c80 (lane 10, steps 2.1 and 2.2), and the merge a21bbcc where it touches the lock (lane 9, step 1.1).

Tests: cited, not run again: "the 20 files printed by pick-tests.py ... @ fda0c80 -> pass" (progress log). HEAD is that commit, so nothing is left to run.

Short names: `IL` = agent-specific/claude/hooks/install-lock.py, `SI` = agent-agnostic/hooks/sync-install.sh, `T` = tests/sync-install-main-only.test.sh.

### Findings

- [non-blocking] Fix now, 2.2, lane 10. One path of gap 3 does not do what its acceptance line says. Case: no record, a range install, `skills/<name>` or `agents/<name>` is the user's link to a folder that holds the same file names, and the range does not touch that unit. `SI:320` looks through the link, finds the file there and skips the unit, so `keep` never runs. `finish` then refuses the link (`IL:505`, `IL:116-117`): "could not put back ...: agents/planner is a link", "still differs after the install", exit 1. Agentic's version is not installed and there is no copy. Reproduced. Not blocking: the link and its target are untouched, the install says so, and a full install settles it with a copy. It can't show at the first install here, because `~/.claude` has no links in these places. Smallest fix: for the Claude target, also pick the unit when `$claude_home/<unit>` itself is a link, and one test. The line is older than this change.
- [non-blocking] Fix now, tests only, 2.1 and 2.2, lane 10. The code is right in all of these, but no test would notice if it broke. (a) A copy that fails for a file agentic drops: without the `return` at `SI:208` the edited file would be deleted with no copy. This one matters most. (b) A link or dangling link at a dropped name (`SI:205`). (c) An edited `hooks/README.md` after a break-off, and in a range install (`EDITED`, `T:834`). (d) With a recorded version git can't read, an ordinary file counts as changed (`IL:380-384`); only `settings.json` is checked. (e) The pipe tests accept any failure; they should look for the unit's name in the error (`pipe_run`, `T:1152`). (f) The Antigravity case checks neither the exit code nor the linked folder.
- [non-blocking] Write down. The named pipe line of 2.2 is wider than the code. A range install that does not touch the piped name ends well: the pipe is moved to `install-lock/changed/` and agentic's file is "put back" (`SI:320`, `IL:513-516`). Nothing is lost and nothing hangs. The lane's exit report says so too. Word it in the docs as "a name the install replaces".
- [non-blocking] Write down. After a break-off, a range that skips commits also copies and names files nobody edited, if a skipped commit changed them (`SI:306-325`, then `put_back` in `finish`). One copy too many, never one too few. Add it to the known-issues line about files from a broken-off install.
- [non-blocking] Write down. A message names at most 10 files and then says "and N more" (`IL:329-331`). All copies are made, and the folder is named. Older code. One known-issues line.
- [non-blocking] Write down. When agentic turns a file inside a skill folder into a folder of the same name, `finish` says "moved aside" about agentic's own new folder and then writes it again (`IL:690-697`). The end state is right and an edit of the old file is kept. Older code.
- [non-blocking] For the documenter. The lane 10 exit report says a user's folder at a single-file name "stays as it was". With a record and no break-off, its files are first moved aside and named, then the install fails (`IL:482-491`, `SI:246`). Use the plan's Risks wording, not the report's.

### Verified

- S1: every acceptance line of 2.1 has code and a passing test. `source_of` reads only the recorded commit, so a source deleted, renamed or linked elsewhere since then changes nothing. A link that leads outside is not read. A link to a link is skipped.
- S2 and S3: no way found to lose a user's file or edit without a copy and a message, apart from what the plan leaves open. Every line of 2.2 has code and a test, apart from the first two findings.
- The `except` in `keep` always ends in a copy, or in a skip when the file already equals the new one. An error while reading the user's file is not caught: the install fails and the file stays.
- Can-run flags: put back as recorded, also through the link. A flag changed by hand with the same content gets no copy; no content is lost.
- File and folder of the same name between two commits: edits are copied first. A folder directly under `hooks/` that became a file would make the install fail until the empty folder is removed. There is none today, and the older code failed too.
- No hang: `settings.json` as a pipe, a folder or a dangling link is refused before it is read; as a link to a file it is read through and copied. `mv -T` and the dangling-link branch remove only the link. For Antigravity the `mv` has no extra argument.
- Time limit: the check makes one more git call for each linked source, one today. The extra Python starts are in the install only.
- Lane 9: the `save-setting.sh` line follows `remove-lane.py`; 11 `Edit(...)` and 7 `mcp__...` deny entries; `install-lock.py check` at session start and turn end; `unfinished-items.md` equals main's.
- Tests check contents, links, modes and exit codes, not only messages. Installs run under a time limit, in throwaway homes. They need GNU tools, and the read-only cases are skipped as root.
- Size: 41 net lines against about 40. No cut found that loses no case.

Not checked: the tests were not run again, and `mv -T` was not tried outside GNU, which the plan accepts.

### Open questions

None.
