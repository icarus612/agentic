# pr-review

## Round 1 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 8
base: 94774e0e4bc4f7f64b3572d79e82ee35a9cb13f7
head: 1d5b36935a69b3b6fc882e89a5f85eab0a28c337
```

Three separate reviewers over the whole diff, `origin/main...HEAD`, 46 files. Findings from a single reviewer were read again against the code. No severity profile was given.

Tests: cited, not run again. 45 files @ a21bbcc, 20 files @ fda0c80 and 19 files @ 06fa29d, all pass (progress log). 06fa29d is an ancestor of HEAD, and `git diff --name-only 06fa29d..HEAD` holds 4 docs and 3 plan files, which pick no tests.

Short names: `IL` = agent-specific/claude/hooks/install-lock.py, `SI` = agent-agnostic/hooks/sync-install.sh.

### Findings

- [non-blocking] Fix now, at finalize. The text of PR #38 is out of date, and a squash merge copies it to `main`. "Known limits" says five limits are "not in that file yet". Two of them are fixed (`IL:362-392`), and the other three are in `docs/known-issues.md:794-796`. The gaps plan is not named.
- [non-blocking] Fix now if the docs are touched again, else write down. `docs/pipeline.md:765-767`: "A locked file that changes anyway is put back and the user is told." Not true for `CLAUDE.md` and `commands/`, which are told but not put back (`IL:567-599`), nor for the places that are never checked. The table at `docs/pipeline.md:825-831` has it right.
- [non-blocking] The same. `docs/known-issues.md:791`: a folder of the user's at a single-file name: "The install fails and leaves it there." A range install that does not touch that name skips it (`SI:321`); then the folder is moved to `install-lock/changed/` and agentic's file is put back (`IL:513-516`). Reproduced: exit 0, nothing lost. It holds only for a name the install replaces.
- [non-blocking] The same. `docs/known-issues.md:793`: a named pipe "fails the install only if the install replaces that name". With a record and no break-off it does not fail then either: `begin` moves the pipe aside first (`IL:650-651`, `IL:513-514`). By reading only. The plan's 2.2 has the exact wording.
- [non-blocking] The same. `docs/known-issues.md:789`: a replaced hook event or list goes "without naming it", and the older file is in `install-lock/own/settings-old/`. On the first install that folder does not exist yet (`IL:551-565`). The older file is then in `install-lock/changed/` and is named (`IL:652-656`). Seen in a run.
- [non-blocking] Write down; older than this PR. `.claude/rules/source-push-sync.md:5,7` names only `agent-agnostic/` as what installs into `~/.claude`, and the tree in `AGENTS.md` says `agent-specific/` never installs there as rules. `SI:160-162` also installs the hooks, rules and settings of `agent-specific/claude/`, `install-lock.py` among them.
- [non-blocking] Write down. `project-plans/completed/rule-file-lock-12-30-26.md:497`: after the next merge a new session "says that an install is owed". It says so only if that merge changed a file in the source folders (`IL:601-609`). Do this check after such a merge. The archived plan itself stays as it is.
- [non-blocking] Write down; older text that this PR moved. `docs/agent-agnostic/hooks/README.md:203` says the hooks are "Automatically installed by Nix home-manager". `sync-install.sh` installs them.

### Verified

- **The first install.** Run by two reviewers, each with their own setup: a throwaway home installed from 94774e0, with files and settings of the user's added, then `sync-install.sh 94774e0..<head>`. Exit 0. "kept a copy of" for exactly the six names in the plan's post-landing check. `claude-install-drift.sh` is deleted, and no `*.sync-tmp.*` is left. No file of the user's changed. Model, environment, "always allow" lines and hooks of other events stay. A deny line or a hook the user added to an event agentic sets is replaced, with the whole old file kept. `install-lock.py check` prints nothing afterwards, and the same install again names nothing.
- **This machine, read only.** All 132 installed agentic files equal 94774e0. The deny, ask and hook parts of `settings.json` equal agentic's. The main checkout is clean and at 94774e0. So nothing beyond the six names is expected.
- `sync-install.sh --check` lists the user's own files as `ORPHAN`, also `hooks/no-pr-merge-guard.sh` here. That is older behaviour. The lock's own check is the quiet one.
- **Lock-out and loops.** No way found. The check ends with 0 on every error and never asks Claude Code to block. Tried: a damaged settings file, a moved repo folder, a damaged record, a broken or missing lock script, a read-only notes folder, a held lock, an install marked as broken off. A second check after a put-back says nothing.
- **PR 39.** `save-setting.sh` writes only the project's `.claude/settings.local.json`. The status page publishes an artifact. Neither writes to `~/.claude` nor pushes. The allow line is in place.
- **Specs.** Gaps S1 to S4 are met: S1 and S4 checked in runs and in git, S2 and S3 by runs in part and by the cited tests for the rest. In the lock's own spec, S5 and S13 are dropped, each with a reason and a saved plan; the others are met.
- **Post-landing checks.** All can be run as written, apart from the finding above. The first-install ones were run in the throwaway home.
- **Private content.** In 5889 added lines: no home paths, session links, trailers or keys; the only addresses are `@example.com`. No line of 25 or more characters from the user's `CLAUDE.md` or commands. A control hit each time.
- Scripts: `OK: all 46 changed files claimed by 11 exit report(s) or harness-owned`; `check-diff-hygiene: OK - no attribution, no comment-budget violations`; `OK: 0 dropped, 0 saved, 0 declined`.

Not checked: how Claude Code itself treats the deny entries, the Monitor tool and the messages (live checks after the install); the Caveman step; employer names, for which there is no list to search with; reworded private text.

### Doc files outside the docs root

- tool-based/confluence/ci/README.md (a warning; not changed by this PR)

### Unfinished items

- none from the gaps plan. Still saved from the lock's plan:
- the outline and one question before ready (S5): `project-plans/proposals/rule-change-question-12-31-26.md`
- the builder lane lock (S13): `project-plans/proposals/lane-lock-12-31-26.md`
- a script that refuses plans without named enforcement: `project-plans/proposals/enforcement-table-01-01-27.md`

### Open questions

None.
