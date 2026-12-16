# code-review

## Round 1 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 4
base: 5b783ea8c39810511c214a24b2d961f39134781f
head: 298aae6903a42b17a6d9f822359604ad15a7b877
```

### Findings

- [non-blocking] agent-agnostic/hooks/statusline.py (commit 78313fa): the footer now renders on two rows for Claude Code as well as Antigravity (tests/statusline.test.sh Claude expectations changed). The fixes plan and spec do not mention it. It is an earlier commit by the user, so likely intended, but it changes Claude's visible status line. Confirm.
- [non-blocking] agent-agnostic/hooks/sync-install.sh: a ranged sync now also re-installs ("RESTORED") any source file missing from the install, even outside the range. Useful after the hook move, but it would silently bring back a file the user removed by hand from ~/.claude. Say so in the 8.1 docs.
- [non-blocking] Known gaps already logged, not blocking: `xargs git push -f`, variable-built commands, aliases, scripts (for the 8.1 known-limits list); stale doc lines listed in the progress log for 8.1.
- [non-blocking] Claude-side shared wording now depends on agent-specific/claude/rules/claude-runtime.md (neutral terms mapped to AskUserQuestion, Agent, SendMessage, TaskStop, Skill). It is `trigger: always_on` and installs to ~/.claude/rules like the other rules. Confirm in a real Claude session after the sync that it is loaded.

### Verified

- Claude regression check by reading the diff and driving branch-squash-guard.sh directly with 24 payloads (no test files run). On a feature branch these are allowed: commit, push of the branch, `push -u origin HEAD`, `merge --squash`, `gh pr merge --squash`, `cd /tmp && git status`, heredoc commit message, `checkout -b`, `add`. Denied as intended: `--force-with-lease`, `+refspec`, `push origin main`, `HEAD:main`, `gh pr merge --merge`. On main: `commit` denied; `status`, `add`, `checkout -b`, `push origin feature/x`, `merge --squash`, `pull` allowed.
- The Claude-only hooks moved to agent-specific/claude/hooks keep flat install paths under ~/.claude/hooks. sync-install maps agent-specific/claude/{hooks,rules} to the claude target only and resolves a deleted old path to the new source. agent-specific/claude/settings.json is untouched.
- Edits to scope-writes, parent-tree-guard and workflow-diff-check (stop climbing past a linked worktree to a marker) are small and match the plan. lane-artifact-shell-guard keeps only one exact absolute `git mv`.
- check-diff-hygiene.sh --base 5b783ea: OK, no attribution, comment budget clean.
- Tests cited, none run by me: progress-log Tests section (47 of 47 affected files @ 16f8ec3; agy-port, agy-hook-adapter, agent-headers, neutral-wording @ 7b1b010). HEAD is 298aae6; commits after 16f8ec3 are covered only by those four files. If a fresh run is wanted: affected-only over `git diff --name-only 16f8ec3..HEAD`, run by the orchestrator.

### Not verified

- A repo-wide search for stale references to the old agent-agnostic/hooks paths of the moved Claude hooks was blocked by lane-artifact-shell-guard, because the command named the recorder. I did not rephrase it. tests/hook-registrations.test.sh passed @ 1573734 and covers registrations, but a stale text reference elsewhere would be missed by me.
- Subphases 7.3 (live Antigravity build) and 8.1 (docs) are open and were not judged.

### Open questions

- Is the two-row Claude status line intended (finding 1)?
