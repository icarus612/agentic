# pr-review

## Round 1 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 7
base: 524f5a8a97a22e4a52d827b57c3dc9613e2f10a6
head: 3cbf5d65627dd6c8d9f79b2af738dfa754ea8570
```

Reviewed by three separate reviewers over the whole diff. Points that only one raised were checked again in the code or in a throwaway home. No severity profile was applied.

Tests: cited the progress log record at b28a3cd (the 18 picked files pass) and the earlier ones behind it. `b28a3cd..HEAD` is docs, plans and the moved hooks README. Affected files only, as `pick-tests.py --since b28a3cd` prints them:

- ran: the 15 printed files, one by one @ 3cbf5d65627dd6c8d9f79b2af738dfa754ea8570 -> pass (0 failures)
- skipped: docs/ and project-plans/ (14 files) -> docs and plans pick no tests

Scripts: `verify-run-scope.sh` OK, all 45 changed files claimed. `check-diff-hygiene.sh` (scope all and docs) OK. `check-unfinished.sh`: "OK: 2 dropped, 2 saved, 0 declined".

### Findings

- [non-blocking] `agent-agnostic/hooks/sync-install.sh:222`: an install deletes a file the user put inside one of agentic's own skill or agent folders, with no copy and no message. Tried: a note in `skills/push-pr/` was gone after the first range install; one in `skills/explore/` was recorded as the user's own and gone after the next full sync. Spec S10 says "Files there at the install stay". The line is older than this PR, a user's own skill folder is safe, a file added after the first install is moved aside with a copy, and this machine has no such file today. Write it down in `docs/known-issues.md` now; moving such files aside first is a small later fix.
- [non-blocking] `project-plans/rule-file-lock-12-30-26/spec.md:52,85`: S6 is `met` with no word on its exception: a changed installed copy of a linked `README.md` is not put back and the user is not told (`install-lock.py:440-441`). `docs/known-issues.md:752` records it plainly, the spec does not. The same Rounds row still says "root README.md still owed", which lane l7 did. Fix now: one Rounds row that names the S6 exception, the S10 one above, and the README as done.
- [non-blocking] `docs/antigravity-port.md:15`: the line break before the `antigravity-runtime.md` entry was lost, so two list entries run together. Also `:5` says "moved five hooks" while `:20` now lists four. Fix now.
- [non-blocking] `README.md:152-153`: the paragraph is about both Claude and Antigravity, so "`install-lock.py` puts changed installed files back" reads as if it covers both. It works only for `~/.claude`. Fix now: add "in `~/.claude`".
- [non-blocking] `docs/changelog:7`: "five of their findings were fixed" should be six: round 1 findings 1, 2, 3 and 5, and both of round 2. Fix now, or drop the number.
- [non-blocking] `AGENTS.md:21-23,103-105` and `README.md:42-43`: the lists of Claude-only hooks are short. The folder has eight; `AGENTS.md` lacks the two art-approval hooks, `README.md` lacks those and `dae-run-record.sh`. Older than this PR, but it edited these lines. Fix with the others, or write down.
- [non-blocking] `docs/pipeline.md:506` and `docs/known-issues.md:223`: an "and" is missing in the hook list after the old drift hook was taken out. Fix with the others.

### Verified

- First install by range with the README as a link: rehearsed by all three reviewers. It ends clean, the README arrives as a real file, the old drift hook is deleted, and model, `tui`, `env`, "always allow" lines, own hook events, `CLAUDE.md`, commands and own skills stay. A check at turn end and at session start right after prints nothing. A hand-edited rule is put back with the copy kept.
- No way found to block a session start or a turn end: the check always exits 0, does not wait for the lock, and has a 30 second limit. A broken-off install was read, not rehearsed here.
- Main checkout today: nothing uncommitted, untracked or ignored in the two source folders, so the first install will not refuse for that.
- Settings: the deny list is the 23 old entries plus the 18 of plan 3.1. Allow and ask are unchanged. The lock runs at session start and turn end, and the drift hook and the `--check` entry are gone. No normal work is blocked that the plan does not name.
- Lanes l6 and l7: both round 2 findings are fixed, with tests. The l7 edits are text only.
- Docs against code: the lock sections, the promise table, `source-push-sync.md`, both `AGENTS.md` files, `push-pr` and the moved README match the source, apart from the findings above. Each promise names its code or says "text only".
- Private values: no email other than test fixtures at `example.com`, and no text from the user's own `CLAUDE.md`. For the employer name, no new mention was found against the three older files.
- GitHub's protection of `main` is there: no deletion, no force-push, a PR with squash only.

### Spec rows

- S1 to S4, S7 to S9, S11, S12, S14, S15: `met` holds, with code and passing tests, or for S2 the corrected sentences. S6 and S10: `met` holds with the exceptions in the first two findings.
- S5 and S13: `dropped` is the right status. The Rounds rows name them and the reason ("Yes, two PRs", "Own small PR, right after"), and both are saved with the user's words.
- Ask of record: every entry is done, saved or answered. None is lost.

### Doc files outside the docs root

- tool-based/confluence/ci/README.md (a real doc file, not changed by this PR)

### Unfinished items

- S5, the outline and one question before ready: `project-plans/proposals/rule-change-question-12-31-26.md`
- S13, the builder lane lock: `project-plans/proposals/lane-lock-12-31-26.md`
- A script that refuses plans without named enforcement: `project-plans/proposals/enforcement-table-01-01-27.md`
- The status page's "yes, for this repo": `project-plans/proposals/unfinished-items.md`

### Open questions

None that hold up the verdict. Still for the post-landing checks: whether Claude Code refuses the edits as its docs say, whether the app shows the message, and which agent type `push-pr` reports to hooks.
