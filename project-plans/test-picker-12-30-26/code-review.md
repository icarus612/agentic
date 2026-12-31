# code-review

## Round 1 — 12-30-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

Verified at `5094836` (HEAD equals the recorded commit; the only uncommitted change is `project-plans/proposals/unfinished-items.md`, which picks no test).

- Tests: nothing run. Cited the progress log `Tests` records at `5094836` (`pick-tests`, `agy-port`, `look-only-shell-guard`, `sync-install-handover`, three `smart-test-*`); `git diff 5094836..HEAD` is empty.
- `python3 -I scripts/pick-tests.py --since main` prints exactly those seven files and the one docs line.
- Subphases 1.1 and 1.2 shipped as planned. S1 to S5 have code and tests. S6 is Record work and not due. S7's line is in the working copy of `unfinished-items.md`, not yet committed. S8 holds: the diff has nothing of the status page, no hook and no skill.
- No existing Python or repo-level test selector found to reuse (`smart-test.sh` only calls JavaScript runners' related mode).

### Findings

- [non-blocking] `scripts/pick-tests.py:108-112`: rule C drops any line that holds the word `mkdir`. A line such as `mkdir -p x && cp -r "$REPO_ROOT/agent-agnostic/hooks/." x` would hide a real folder use (S2). No test in `tests/` mixes the two today. Put it in the known-issues limits at 2.1.
- [non-blocking] `scripts/pick-tests.py:100-113`: a `mkdir` command continued with `\` is dropped on its first line only. `tests/sync-install-handover.test.sh:31` still counts `agent-specific/antigravity/rules` as a folder use, so that test is picked too often. It costs extra runs, not missed ones.
- [non-blocking] `AGENTS.md:35`: the `scripts/` tree line lost "(CI templates for consumers)", which said what `publish-docs.yml` there is for. The plan only asked to add `pick-tests.py`.

### Open questions

None.
