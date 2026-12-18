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

## Round 2 — 12-18-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

### Findings

- [non-blocking] `agent-agnostic/hooks/look-only-shell-guard.sh` main (`ctx.navigates = re.search(r"\b(cd|pushd|popd)\b", cmd)`): the check reads the raw command text, so a quote-split name slips past it while the parser still treats the word as `cd`. Reproduced under the published look-only record: `c""d src && echo x > .artifacts/f` exits 0 (writes under `<wt>/src/.artifacts/f`). Plain, backslash, `builtin`, variable and `eval` forms are denied. This is deliberate evasion, not an accident, so non-blocking. Simple fix: also set `ctx.navigates` where the parsed command name is in `NAV` (line ~576), or test the parsed words.
- [non-blocking] Round 1's `.artifacts/` breadth note stands unchanged; `.artifacts/` is still writable wholesale in published runs.

### Verified
- Round 1 blocking finding closed: `write_target_ok` now denies any relative target when the command contains `cd`/`pushd`/`popd`. Seven new denial cases (`cd src && echo x > .artifacts/f`, `mkdir`, heredoc `cat >>`, `tee`, `pushd`, `popd`, `mkdir -p`) and five allowed controls (relative target with no cd; absolute target after cd) are in `tests/look-only-shell-guard.test.sh`, run with cwd = worktree root.
- No regression: re-ran `tests/look-only-shell-guard.test.sh` 425/0 and `tests/dae-run-matrix.test.sh` 103/0 at head 4d362c0 (matches the cited green record; hook-registrations 148/0 cited, not re-run). The rework commit changes only 4 lines in the hook; chat gating is untouched (`navigates` only tightens `write_target_ok`).
- No full suite run; nothing committed.

### Open questions
- None blocking.

## Round 3 — 12-18-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 1
```

### Findings

- [non-blocking] Round 1's `.artifacts/` breadth note stands; `.artifacts/` is still writable wholesale in published runs. No new findings.

### Verified
- Round 2's quote-split note closed: `judge()` now splits segments first, sets `ctx.navigates` from a segment's command word (after `VAR=`, `then`, `do`, `else`, `{`, `!`) and from `judge_segment` when the parsed name is in `NAV`, then checks collected redirect targets, then judges segments. `c""d`, `'c'd` and `p""ushd` followed by a relative redirect target are in `PUBWT_NAV_DENIED`; `echo c""d > .artifacts/f` (no real cd) stays allowed.
- Refactor sound: `segments()` only collects write-redirect targets (malformed-target Deny kept); `redirect_ok` runs after navigation is known; sub-bodies are judged first with the shared ctx. The old raw-text regex remains at main (line 684) as a conservative backstop (`if cd src; then ...` shapes stay denied). Chat gating untouched.
- Re-ran at head 5df7930: `look-only-shell-guard.test.sh` 429/0, `dae-run-matrix.test.sh` 103/0 (matches the cited record). hook-registrations 148/0 cited, not re-run. No full suite run; nothing committed.

### Open questions
- None blocking.
