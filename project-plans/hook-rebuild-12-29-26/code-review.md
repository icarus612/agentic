# code-review

## Round 1 — 12-30-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

Reviewed: branch feature/hook-rebuild at 6f4a286 against main 1f52837, subphases 1.1, 1.2, 1.3 and 5.1.

### Findings

- [non-blocking] `agent-agnostic/skills/dae/build-dispatch.md:21`, `agent-agnostic/hooks/remove-lane.py:135-143` (1.3, lane 1): the text does not cover the case where the worktree is removed but the branch delete fails. The script then exits 1 and names the branch. "Keep the lane" and the raw `git worktree remove` no longer apply, and a retry of the script answers "not a registered worktree". No work is lost, because the branch is already merged, but it stays with no stated next step. Fix: one sentence that says to delete the named branch with `git branch -d`.
- [non-blocking] `agent-agnostic/hooks/remove-lane.py:101-103,130` (1.1, lane 1): content that `git status` does not show goes with the lane, with no message. The plan accepts this for ignored files (1.1 acceptance). Fixtures show three rarer cases the plan does not name: another worktree with unsaved files nested in an ignored folder of the lane, an edit hidden with `skip-worktree` or `assume-unchanged`, and a started merge whose status is empty. Each needs an unusual step inside a lane. For the `skip-worktree` case, plain `git worktree remove` without force was checked and does the same. Fix, if wanted: a known-issues line at Record.
- [non-blocking] `agent-agnostic/hooks/smart-test.sh:269-274` (5.1, lane 3): the folder is built from `TMPDIR` only. Claude Code's docs say `CLAUDE_CODE_TMPDIR` also moves the session folder. With that set, throwaway scripts are asked for a test again. It errs on the strict side, follows the plan's named pattern (`scope-writes.sh`), and the variable is not set on this machine.
- [non-blocking] `tests/remove-lane.test.sh:58,189,222,424`, `tests/smart-test-session-tmp.test.sh:24,53` (1.1 and 5.1): three situations work but have no test: the script called from inside the lane, a detached lane (refused), and `TMPDIR` unset, which is the real setup here. Reviewers ran all three on fixtures with the right result.
- [non-blocking] `.artifacts/progress-log.md:40-41` (integration pass): the recorded tests miss four files that read a changed file: `tests/statusline.test.sh`, `tests/workflow-diff-check.test.sh`, `tests/resolve-config-precedence.test.sh` (settings.json) and `tests/agy-hook-adapter.test.sh` (hooks.json). They were run in this round and pass.

### Verified

1. **remove-lane.py removes only a finished lane.** Refused with nothing changed: unmerged, changed, untracked, reused or relaunched, blocked, the parent worktree, a run named `job-l2`, outside the workflows folder, a link that leads out, unregistered, detached, locked. No `--force`, no `-D`. It works from the main checkout, the parent worktree and the lane itself. A failed branch delete is reported and exits 1.
2. **The two hook entries leave the installed settings.** `merge()` in `sync-install.sh` takes the source value for a list, so `hooks.PreToolUse` is replaced whole. The merge code, run on the real installed file with output kept elsewhere, went from 2 mentions of the deleted hook to 0, and `ask` and `deny` stayed equal. The merge test does not cover list replacement; this run does. The hook file itself is deleted by the ranged sync the sync rule prescribes. No project settings file under `/home/icarus64/repos` outside this repo wires the hook.
3. **smart-test.sh.** `/tmp/claude-1000/s/<id>/scratchpad` is covered, with `TMPDIR` unset or set. File links, folder links and `claude-1000x` do not slip through. Existing tests still run.
4. **Texts match the code**, apart from the first finding. `docs/` mentions are left for Record.
5. **Conventions.** `check-diff-hygiene.sh` is clean, no attribution in any commit, and changed files match the plan's file scopes. The three command-reading guards and the approval check are not touched.

Specs S1, S2, S3, S4 and S10 have shipped code and tests that prove them. For S1, "no prompt" in a live session can only be seen after the install.

**Tests.** Cited: progress-log.md `## Tests`, both `ran:` lines @ 6f4a286 -> pass (22 files); HEAD is the same commit.

ran: bash tests/{agent-headers,check-unfinished,workflow-diff-check,statusline,resolve-config-precedence,ask-via-wizard-rule,agy-hook-adapter,dae-run-matrix,dae-spec-wiring,base-sync-docs-conflict,dae-asking,dae-plan-check,changelog-in-docs,docs-outside-root-handoff}.test.sh @ 6f4a286 -> pass

### Open questions

- None needs the user now. Not checkable before the install: whether the live guards and permission rules let `~/.claude/hooks/remove-lane.py <path>` run with no prompt. The plan's post-landing checks cover it.
