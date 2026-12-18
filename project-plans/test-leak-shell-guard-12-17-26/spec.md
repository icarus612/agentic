# Spec: test-leak-shell-guard

### Ask of record

**12-17-26** — copied verbatim from the ask file `/tmp/claude-1000/s/750759943996/scratchpad/ask-guard-bugs.md`:

```text
### Ask of record

**12-17-26 — wizard answer, the test leak** — Q: "So the fake data is test data on purpose. The bug is that the Antigravity port test saves it into the real run folder instead of its own temporary folder. What should I do about it?" A: "Save it for later (Recommended)"

**12-17-26 — appended, wizard answer, fix instead of save** — Q: "Next is the small agentic PR about two bugs: (1) the Antigravity port test leaks a fake-data file into the real run folder, and (2) the over-eager guard that blocks normal test commands (it's what pushed a sub-agent to go around it). Should that PR fix them, or only save them for later?" A: "Fix both (Recommended)" (option text: "One bugfix PR that fixes the test leak and the false blocks. The guard bug keeps causing trouble in every build.")
```

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | Running `bash tests/agy-port.test.sh` with the shell's cwd inside a dae run's parent worktree leaves that worktree's `.artifacts/` unchanged: no `confirmations/.agy-session.json` is created or rewritten. | `met` |
| S2 | `agy-hook-adapter.sh` resolves a relative tool-input file path against the payload's cwd (not the hook process's own cwd) when it looks for a run dir, so a relative path never selects a run dir above the process cwd. | `met` |
| S3 | A regression check in the test suite fails when the adapter, given a relative file path and a process cwd inside a directory holding `.artifacts/`, writes `confirmations/.agy-session.json` there; it is observed red before the fix and green after. | `met` |
| S4 | `lane-artifact-shell-guard.sh` allows read-only commands that only mention the confirmation folder name: an `ls`/`cat`/`grep` behind a `cd <dir> &&` prefix, with a redirect to exactly `/dev/null` or an fd duplication to a single digit or `-` (e.g. `2>/dev/null`, `2>&1`), or with a `-c` flag on a command in its read-only word list (e.g. `grep -c`); `git` with `-c`, `--config-env` or `--exec-path`, and any other redirect target, are still not read-only. | `met` |
| S5 | The guard allows `bash -n <script>` / `sh -n <script>` (syntax check, never executes) for `resolve-scratch.sh`, `parent-tree-guard.sh` and `scope-writes.sh`, including the clustered form `bash -nx`, for a lane agent and for the main session; the skip holds only for flags before the script operand in the same segment and never when `-c`, `-s`, `-O`, `-o` or a long option such as `--rcfile` precedes it. | `met` |
| S6 | The guard allows `bash tests/parent-tree-guard.test.sh` from a lane agent with the payload cwd at the repo root, where the script file is actually read, because the script is a regular file (no symlink) inside the payload cwd's repo toplevel and its `git hash-object --no-filters` bytes equal its blob (read with replace objects disabled) at the merge-base of `HEAD` with the target of `refs/remotes/origin/HEAD`, or with `refs/remotes/origin/main` when `origin/HEAD` is unset (scanned when neither exists). | `met` |
| S7 | The guard still denies every real shell write to a run's progress log, lane contracts, exit reports, lanes, notes and confirmations by the wrong agent: redirects, `tee`, `sed -i`, `cp`/`mv`/`install`/`ln`/`rsync`, `truncate`, `dd of=`, interpreter `-c`/`-e` text, heredoc bodies, wrappers, `>&`/`&>`/`>>` redirects to a file, `git -c`/`--config-env`/`--exec-path` (e.g. `core.fsmonitor`, `alias.x='!…'`, `core.pager`), and script files whose body writes those paths unless they pass the S6 trust check: untracked, modified, committed only on the lane, in a scratch repo, hidden by `assume-unchanged`/`skip-worktree`, matched only through a gitattributes filter, a tracked symlink, or a realpath outside the toplevel; every existing deny case in both guard test files stays green. | `met` |
| S8 | The guard still denies executing `confirm-record.sh` from the shell (as a command word or as an interpreter's script operand), and still denies any `$(...)`, backtick, `eval` or interpreter `-c` text that names it. | `met` |
| S9 | Each new allow case for a script-running command is run with a payload cwd where the named script exists (positive control: the same command against an untracked copy of a body that writes the progress log is denied), so no allow passes only because the script was not found. | `met` |
| S10 | No file under `~/.claude` or `~/.gemini` is edited by the run, and the affected-only test set for the changed files passes. | `met` |
| S11 | Pre-existing holes are closed (each allowed on `c78dc42`, denied after): the guard scans the real script operand of `bash`/`sh`/`python3` when option arguments precede it (`-O x`, `-o x`, `+O x`, `-eo x`, `--rcfile x`, `-W x`, `-X x`); `+n` cancels `-n`, so `bash -n +n bad.sh` is scanned; a script whose operand cannot be placed has every existing-file operand scanned; `git --config-env=…` and `git --exec-path=…` naming the confirmation folder are not read-only; the new trust git calls share one command-wide budget, and running out means scan, never allow. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-17-26 | Plan review round 1 (`plan-wrong`): S4 tightened. Old value: "…with a `2>/dev/null` or `2>&1` redirect, or with a `-c` flag on a non-interpreter command (e.g. `grep -c`)." | S4 reworded, `open` |
| 12-17-26 | Plan review round 1: S5 pinned to same-segment flags and `-nx`. Old value: "…for `resolve-scratch.sh`, `parent-tree-guard.sh` and `scope-writes.sh`, for a lane agent and for the main session." | S5 reworded, `open` |
| 12-17-26 | Plan review round 1: S6 trust basis changed. Old value: "…because the script is git-tracked and unmodified." | S6 reworded, `open` |
| 12-17-26 | Plan review round 1: S7 gains the redirect, git-config and script-trust bypass denials. Old value: "…heredoc bodies, wrappers, and untracked or locally modified script files whose body writes those paths; every existing deny case in both guard test files stays green." | S7 reworded, `open` |
| 12-17-26 | Plan review round 2 (`plan-wrong`): S6 anchor moved off the lane-writable base setting. Old value: "…its `git hash-object --no-filters` bytes equal its blob at the merge-base with `origin/<base>`." | S6 reworded, `open` |
| 12-17-26 | Plan review round 2: S11 added for the pre-existing holes the fix must close (script-operand extraction, `+n`, `=`-joined git options, git budget). | S11 added, `open` |
| 12-17-26 | Plan review round 3 (`plan-wrong`): S6 gains the `origin/main` fallback, since the agentic clone has no `origin/HEAD`. Old value: "…at the merge-base of `HEAD` with the target of `refs/remotes/origin/HEAD`." | S6 reworded, `open` |
| 12-17-26 | Record pass: S1–S11 set to met from the lane exit reports and the orchestrator's sealed test results | met |
