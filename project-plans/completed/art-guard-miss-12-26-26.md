# Diagnosis: art guard did not block the Starter Village image commit

> [!WARNING]
> Subphases that edit hook scripts:
> - 1.1 — `agent-specific/claude/hooks/art-approval-guard.sh`
> - 1.2 — `agent-specific/claude/hooks/art-approval-guard.sh`

## Phase syllabus
- [ ] Phase 1: Fix the guard
  - [x] 1.1: Stop reading a redirect's fd number as a path (C1)
  - [x] 1.2: Check the whole staged set when a commit's paths match nothing (C2)  (after: 1.1)
- [ ] Phase 2: Prove it
  - [x] 2.1: Contract tests for redirect forms and the exact miss command  (after: 1.1)

## Goal & scope

Find why the art approval guard let commit 16e7d36e7 (1,336 unapproved PNGs, daedalus-games lane worktree) through, prove it with a real reproduction, and plan the fix. The spec is `art-guard-miss-12-26-26.spec.md`.

In scope: the guard's command reader for `git commit` (and the same reader for `gh pr ready`), and its test file.
Out of scope: the recorder, the preview script, the approvals store, the list-file format (PR #31), the daedalus-games repo (read only), and any change to how the harness sends hook payloads.

Plain answer: **the cause is found and proven.** The guard reads the `2` in `2>&1` as a file name. So it thinks the commit is `git commit -m "..." 2`, a commit of a file named "2" only. No staged image is called "2", so it checks nothing and lets the commit through. This gap is old: the guard before PR #31 (134ff89) misses it the same way. PR #31 did not add it.

## Scope & Sources

- Issue: the spec's Ask of record (verbatim).
- Base: `main` at f42eff0. Suspect lead given: PR #31, `134ff89..f42eff0`. The evidence clears it (the old guard misses too).
- Guard: `agent-specific/claude/hooks/art-approval-guard.sh`. Wiring: `agent-specific/claude/settings.json:150-154` (PreToolUse Bash, via `guard-run.sh`, timeout 120). Runner: `agent-agnostic/hooks/guard-run.sh`.
- The fault, in `Shell.feed` (`art-approval-guard.sh:418-436`): when a token is a redirect (`>&`, `>`, `<`), the guard skips the redirect and the word after it, but the fd number before it (`2`) stays in the command's word list. `shlex` splits `2>&1` into `2`, `>&`, `1`, so `2` looks like any other word.
- Where it turns into a miss, in `git_commit` (`:608-612`): a bare word becomes a path, so `opts["paths"] = ["2"]`. Then `check_commit` (`:255-263`) keeps only staged files that match path `2`. That leaves none, and it returns without a check.

## Reproduction

**What the harness really sent.** The guard audit log `/run/user/1000/claude-guard-audit/6d2a7113-2cab-4e0d-97cf-b7be99db5c65/toolu_01EyS7cmy2GVdVdN3k8wLxE1` (written 2026-12-26 15:11:39, the commit's own second) shows every guard ran on the commit command, and `end art-approval-guard.sh 0`. The guard ran, finished, and said yes. The command it got was:

```
git commit -m "feat(assets): import Starter Village 16 and 32 px packs" 2>&1; echo "exit $?"; git diff --cached --name-only | wc -l
```

The builder's transcript (`~/.claude/projects/-home-icarus64-repos-money-makers-daedalus-games/6d2a7113-2cab-4e0d-97cf-b7be99db5c65/subagents/agent-ab234a058f5b6923b.jsonl`) shows that the model wrote `cd <lane worktree> && git commit ...`. The harness removed the leading `cd`, because the shell was already in that folder. The recorded cwd is the lane worktree `/home/icarus64/repos/money-makers/daedalus-games/.workflows/bfmh-fog-looks-l2`. The message is one line (`git show 16e7d36e7`).

**Scratch reproduction.** A throwaway script, `/tmp/claude-1000/s/198178558578/scratchpad/probe/art-guard-probe.sh` (deleted after the run), does this:

- It builds a scratch HOME, a bare origin, a clone and a linked worktree.
- It stages two tiny `.png` files and one `.import` file in an earlier command.
- It feeds the real guard the harness payload shape (`tool_name: Bash`, `cwd`, `tool_input.command`, `agent_type: builder`).
- It runs both the current guard (f42eff0) and the guard at 134ff89.

The script was run plainly, not through `tests/run-isolated.sh`: the planner's write scope refuses files under `tests/`, and the script does not name the store. Results (exit 2 = blocked, 0 = let through):

| Command (images staged earlier) | cwd | 134ff89 | f42eff0 |
|---|---|---|---|
| the exact command above | linked worktree | 0 (miss) | 0 (miss) |
| `git commit -m "<msg>"` | linked worktree | 2 | 2 |
| `cd <wt> && git commit -m "<msg>"` | elsewhere | 2 | 2 |
| `cd <wt> && git commit -m "<msg>" 2>&1; echo ...` | elsewhere | 0 (miss) | 0 (miss) |
| `git commit -m "<msg>" 2>/dev/null` | linked worktree | 0 (miss) | 0 (miss) |
| `git commit -m "<msg>" >/dev/null 2>&1` | linked worktree | 0 (miss) | 0 (miss) |
| `git commit -qm x 2>&1 \| tail -3` | linked worktree | 0 (miss) | 0 (miss) |
| `git commit -m x 2> <file>` | linked worktree | 0 (miss) | 0 (miss) |
| `git commit -m x 1>&2` | linked worktree | 0 (miss) | 0 (miss) |
| `git -C <wt> commit -m x 2>&1` | elsewhere | 0 (miss) | 0 (miss) |
| `git add pack 2>&1 && git commit -m x 2>&1` (add in the same command, files already staged) | linked worktree | 0 (miss) | 0 (miss) |
| `git commit -m x -- 2` (control: a real path "2") | linked worktree | 0 | 0 |
| `git commit -m x > <file>` (no number) | linked worktree | 2 | 2 |
| `git commit -m x &>/dev/null` | linked worktree | 2 | 2 |
| two-line message with `(`, `)` and `:` | linked worktree | 2 | 2 |
| the exact command above | main checkout | 0 (miss) | 0 (miss) |
| `git commit -m "<msg>"` | main checkout | 2 | 2 |
| `git push origin feature/l2 2>&1` (after the images were committed) | linked worktree | 2 | 2 |
| `git push origin feature/l2` | linked worktree | 2 | 2 |

The pattern is exact: every miss has a number in front of a redirect, and nothing else in the table makes a difference. The control `-- 2` behaves exactly like `2>&1`, which shows the guard sees the two the same way.

Baseline suite: `bash tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae /home/icarus64/repos/agentic/.workflows/art-guard-miss/tests/art-approval-guard.test.sh` gave `172 passed, 0 failed` at f42eff0. No case in it puts a numbered redirect on a guarded command, and none uses a linked worktree (`grep -c "worktree add"` = 0).

## Ranked Candidates

- [ ] C1: **Proven cause.** A redirect's fd number (`2>&1`, `2>/dev/null`, `1>&2`, `2> file`) is read as a commit path.
  - Likelihood: High (proven: reproduced on both versions, matches the audit log's real command and exit 0).
  - Ease: High (a few lines in one function; a test file already exists).
  - Evidence: Reproduction table above; `art-approval-guard.sh:418-436` and `:608-612`, `:255-263`.
  - Proposed fix: subphase 1.1.
  - Files: `agent-specific/claude/hooks/art-approval-guard.sh`, `tests/art-approval-guard.test.sh`.
- [ ] C2: **Weak spot that turned the parse error into a silent pass.** When a commit names paths and none of them match a staged file, the guard checks nothing. Real git would refuse that commit anyway ("pathspec did not match"), so blocking costs nothing. It would have caught this miss, and it would catch any other future misread of a path.
  - Likelihood: not a separate cause. It is the fail-open half of C1.
  - Ease: High.
  - Evidence: `check_commit` `:255-263`; the `-- 2` control row passes with images staged.
  - Proposed fix: subphase 1.2 (spec S5).
  - Files: `agent-specific/claude/hooks/art-approval-guard.sh`, `tests/art-approval-guard.test.sh`.
- [ ] C3: The same misread in `gh pr ready 2>&1`. With no PR named, `ready()` (`:684-688`) would take `2` as the PR selector and check PR #2 instead of the branch's PR.
  - Likelihood: Medium. This rests on code reading only. My probe was refused before it ran (see Open Questions).
  - Ease: High (fixed by the same change as C1).
  - Files: same as C1.
- [ ] C4: Linked worktree (`Repo`, `:44-57`). **Ruled out.** Plain commits in a linked worktree block, and the same miss happens in a main checkout.
- [ ] C5: The `cd <dir> && git commit` form. **Ruled out.** The `cd` form blocks without a numbered redirect, and the harness had removed the `cd` anyway (transcript).
- [ ] C6: Hook not run, or its answer ignored, for a builder subagent. **Ruled out.** The audit log shows the art guard began and ended with code 0 on that exact tool call. The probes send `agent_type: builder` and block. The guard has no agent-type early exit.
- [ ] C7: An exemption: blobs already on the base branch, LFS, or vendored paths. **Ruled out.** 0 of the 1,330 new PNG blobs are reachable from `origin/dev` (the resolved base, from `daedalus-games/.claude/settings.json`) or from the commit's parent `36442ed07`. A positive control (a PNG blob from the parent tree) was found by the same check. The blobs are 180-650 bytes of real PNG, not LFS pointers.
- [ ] C8: A guard error or timeout that fails open. **Ruled out.** The audit shows `end art-approval-guard.sh 0`, a normal exit. Every error path in `main` exits 2, and the bash wrapper turns any other python exit into 2 (`:842-847`).
- [ ] C9: A multi-line message, or parentheses and colons in it. **Ruled out.** That table row blocks. The real message was one line.

## Phase 1: Fix the guard

**1.1: Stop reading a redirect's fd number as a path (C1)**
- File scope: `agent-specific/claude/hooks/art-approval-guard.sh` (`Shell.feed` only).
- Specs: S1, S2, S3
- Pattern to follow: the existing redirect branch in `Shell.feed` (`:424-427`) already drops the word after a redirect. Extend it so that when the redirect token starts with `<` or `>` and the last word in `seg` is all digits, that word is dropped too.
- Side effect: a real path that is a bare number and is followed by a spaced redirect (`git commit -m x 2 >&1`) would no longer narrow the check. The guard then checks the whole staged set, so it can only block more, never less.
- Must not change: the redirect-target handling that sets `self.writes` (`:420-423`), the `&>` form, heredoc handling, the store gate (`read_only`), and the list-file output from PR #31.
- Acceptance: every miss row in the Reproduction table blocks with exit 2 and writes a list file. Every row that blocks today still blocks. S4 holds.
- Test oracle: new contract tests (2.1), plus the existing suite.

**1.2: Check the whole staged set when a commit's paths match nothing (C2)**
- File scope: `agent-specific/claude/hooks/art-approval-guard.sh` (`check_commit`, `:255-260`).
- Specs: S5
- Pattern to follow: the existing `ls-files --error-unmatch` probe in `check_commit` (`:244-246`). Before narrowing, ask git whether any named path matches a file it knows. If none does, real git would refuse the commit ("pathspec did not match"), so keep the full staged list and do not narrow. If any path is real, narrow as today.
- Must not change: correct narrowing. Existing case `01l another file only, by pathspec` (`git commit -m x -- note.txt` with an image staged, `tests/art-approval-guard.test.sh:135`) must still pass, and `06c commit pathspec` (`:165`) must still block.
- Acceptance: `git commit -m x -- 2` with unapproved images staged blocks. The existing suite is green.
- Test oracle: new contract tests.

## Phase 2: Prove it

**2.1: Contract tests for redirect forms and the exact miss command**
- File scope: `tests/art-approval-guard.test.sh`.
- Specs: S1, S2, S3, S4, S5
- Pattern to follow: the existing `blocks`/`passes` helpers and `new_repo` (`tests/art-approval-guard.test.sh:30-80`). Add a `git worktree add` repo for the linked-worktree cases. Add a fake `gh` on PATH for S3, the same way cases 12-12e fake it (`$ROOT/bin/gh`, `:354-364`). It should log its arguments, so the test can assert that no `2` selector was passed.
- Acceptance:
  - Each miss row of the Reproduction table becomes a `blocks` case, including the exact command from the audit log with cwd in a linked worktree.
  - The new cases fail on f42eff0 (verified by running them before 1.1) and pass after.
  - A `gh pr ready 2>&1` case proves the PR viewed is the branch's own, not `2`.
  - A `-- 2` case blocks (1.2).
- Run: `bash tests/run-isolated.sh --sha256 <hash of tests/run-isolated.sh> <absolute path of tests/art-approval-guard.test.sh>` (docs/conventions.md:256).
- Test oracle: new contract tests.

## Diff Summary

`git diff 134ff89 f42eff0 -- agent-specific/claude/hooks/art-approval-guard.sh` (PR #31) changed blob reading (batched `cat-file`), the list file and the notes file. It did not touch `Shell.feed`, `git_commit`, or the narrowing in `check_commit`. Those lines are where the fault lives, and the 134ff89 run reproduces the miss, so the gap is older than PR #31.

## What this means for trust in the guard today

- **Confirmed blocked:** a plain `git commit` (with any message, including several lines and `(`, `)`, `:`), the `cd <dir> && git commit` form, linked worktrees and main checkouts, images staged by an earlier command, redirects with no number (`> file`, `&>/dev/null`), and `git push` with or without `2>&1`.
- **Confirmed missed:** any `git commit` that has a numbered redirect anywhere in it: `2>&1`, `2>/dev/null`, `>/dev/null 2>&1`, `2> file`, `1>&2`, also behind `git -C` or `cd &&`, and even when `git add` is in the same command. Agents add `2>&1` often, so this is a common shape, not a rare one.
- **Second net:** in the scratch repo, the push check blocked the committed images, with or without `2>&1`. So an unapproved image can get into a local commit through this gap, but in the push shapes tested it was stopped before leaving the machine. This was not checked against the daedalus-games branch itself, because the user has since approved those images. A lane merge into the parent (`git merge`) is not checked by design. The parent's push is.
- **Likely missed (not run):** `gh pr ready 2>&1` with no PR named (C3).

## Risks, open questions, decision points

- **Settled 12-26-26 (S5): fix both C1 and C2.** At the pick-the-causes gate the user answered "Fix both (Recommended)", so 1.2 is planned work.
- Unverified, C3: my probe for `gh pr ready 2>&1` was refused by `pr-ready-hygiene-guard` before it ran. The refusal said "unresolvable invocation", because the probe's text contained a `gh pr ready` string. I did not reword it. C3 rests on reading `ready()`, and the 2.1 test settles it.
- Not checked: other number-prefixed forms such as `{fd}>file`, and here-strings `<<<`. The 1.1 rule (drop a digits-only word before `<` or `>`) covers digits only. `{fd}>` stays a word and becomes a path. The 1.2 fallback would turn that into a block.
- Assumption: the harness strips a leading `cd <cwd> &&` before it sends the command to hooks. This is seen in one transcript only (tool_use input vs api-request-blob). It does not affect the cause, because both forms miss with `2>&1`.

## Skill mapping

- 1.1, 1.2: `builder` lane, `coder` for the guard edit.
- 2.1: `contract-tester` from the spec rows and this report's table (it never reads the guard).
- Record: `documenter` (`document-local`) adds a changelog entry and a `docs/known-issues.md` note if C3 stays unproven.

## Post-landing checks

- After merge and `sync-install.sh`, in a scratch repo, run `git commit -m x 2>&1` with an unapproved tiny image staged. A real session's guard must block it and print a list path. A pass becomes a new ask.
