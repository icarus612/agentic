# code-review

## Round 1 — 12-18-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 2
```

### Findings

- [blocking] `agent-agnostic/hooks/look-only-shell-guard.sh` `write_target_ok` (about line 200-203): a relative write target is resolved against the payload `cwd`, but `cd`/`pushd` earlier in the same command is allowed (`NAV`) and never tracked. Reproduced against the real guard under a published look-only record (cwd = worktree root): `cd src && echo x > .artifacts/f` exits 0, `cd src && mkdir .artifacts/x` exits 0, and a `cd src && cat >> .artifacts/x` heredoc exits 0. Each writes under `<worktree>/src/`, a product file, which the focus says must stay denied. Fix: in published mode, deny relative write targets once the command contains `cd`/`pushd`/`popd`, or require absolute literal targets for `mkdir`, redirects and `tee`. Add 1.1 cases for these shapes.
- [non-blocking] `.artifacts/` is writable wholesale, including the run's progress log and contracts, and the recorded-confirmation folder. The plan accepts the run dir; confirm the lane/confirmation shell guards still cover those paths for published look-only runs, or narrow the allowance to the subfolders the pipeline uses.
- [non-blocking] `find . -exec python3 -c x {} \;` and an `awk` program calling `system(...)` pass. This is consistent with the approved D1 (awk and python3 allowed in published runs); noted so the PR text is honest that the shell list is not a product-file barrier in published runs.

### Verified
- Denied as required (run against the guard): `echo x > .artifacts/../src/f`, `find . -exec rm {} +`, `find . -exec cat {} + -delete`, `xargs rm` variants (`-0`, `--`, `-s 100`), `for` with `rm` or `$(rm x)` in the body, redirect and `tee` to `<wt>/src/f`.
- Chat path: new context fields are empty unless published; `redirect_ok` and every new branch gate on `ctx.published`, so `mkdir`, `for`, `xargs`, `find -exec`, `awk`, `python3` fall to deny for chat. Not re-run; cited green record: 413/0, 103/0, 148/0, 69/0 at the l1 merge.
- No full suite run; nothing committed.

### Open questions
- Should `.artifacts/` writes be limited to the subfolders the pipeline uses (committees, notes, reports)?
