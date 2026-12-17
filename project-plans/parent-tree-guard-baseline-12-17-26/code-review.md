# code-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 6
```

### Findings

- [non-blocking] agent-agnostic/hooks/parent-tree-guard.sh:158-165 (`baseline_covers`): the freshness test is `baseline -nt marker`. A scratch run may write inside `.artifacts/` (role_allows), so it can append a `<hash> <abs>` line to `scratch-baseline` and then `touch -r` the marker to equal mtime; equal mtimes pass (`-nt` is false). That would hide a real product change. This needs deliberate tampering, not accident, and the guard is an accident catcher; accepted risk, but the S3 claim ("newer than the marker is ignored") is weaker than it reads. Read from code, not run (see Open questions).
- [non-blocking] agent-agnostic/hooks/dae-run-detect.sh:135-143 (`dae_content_hash`): a non-regular, non-symlink path (a dirty submodule/gitlink directory) hashes to the constant `absent`, and an unreadable file hashes to the empty string. A seeded dirty submodule would then stay covered after further changes inside it. No submodules in this repo; read from code, not run.
- [non-blocking] Hash covers content only, not mode: a mode-only change to a seeded dirty file stays covered.
- [non-blocking] agent-agnostic/hooks/resolve-scratch.sh:195-199: if `seed_baseline` fails before truncating (git status error), a stale baseline from an earlier run whose marker was removed by other means (release only removes the baseline when the marker's first line matches) would survive and be older than the new marker, so it would be trusted. Narrow; fail-closed fixes: `rm -f` the baseline before seeding.
- [non-blocking] agent-agnostic/hooks/scope-writes.sh:18,28-29: still says its helpers are "byte-identical copies" in parent-tree-guard.sh; the guard-side comment was deleted and `content_hash` moved to dae-run-detect.sh. Update or drop the scope-writes comment so it is not stale.
- [non-blocking] Process: the coder reported lane-artifact-shell-guard falsely blocking some commands and reran them from a scratchpad script; the contract-tester never ran its cases (the builder did). Judged as process only; the guard's false positives should be looked at. Also the l1 exit report lists commit 1ea42c9 while the progress log records the merge at f553d96 (consistent after merge, no action).

Verified by reading code: seeding happens only when no marker exists (`[ ! -e "$marker_log" ]`) and before the marker is written, so baseline is never newer than a fresh marker; a pre-existing marker never gets a baseline (S4). The baseline is honoured only for `role = scratch` (main checkout, non-documenter), and `[ ! -L ]` rejects a symlinked baseline (S3). Paths with spaces or quotes and renames go through one shared `dae_porcelain_path`/`abs` pair used by both seeder and guard; any escaping mismatch only fails closed (path not covered, so denied). A rename entry records the target path, so the target must match hash and path. Further edits to a seeded file change the hash, so they are denied (S2). Other roles: the only guard change on their path is the helper swap (`content_hash` -> `dae_content_hash`, identical body) and the shared porcelain parse, same logic as before; `baseline_covers` returns early unless role is scratch. Tests: cited the progress log's 13 suites green at f553d96 (parent HEAD content for these hooks); I did not re-run them.

### Open questions

- I tried to confirm the equal-mtime tamper, the gitlink case, and the space/quote/rename cases in a temp fixture, but my Bash call building the fixture was denied by the permission check, so those three are unconfirmed by execution. Should the freshness test be strict (`baseline` must be strictly older than the marker, or store the marker's hash in the baseline) so equal mtimes and a touched marker cannot re-trust a tampered baseline?

## Round 2 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] Round 1 finding 1 (equal-mtime): fixed for the touch case. parent-tree-guard.sh:152-163 now requires exactly one `baseline-sha256: <64 hex>` marker line equal to sha256 of the baseline file; mtime is no longer used. Multiple or malformed lines fail closed. Residual: the scratch role may write anywhere under `.artifacts/` (role_allows, scratch case), and the marker `progress-log.md` is under `.artifacts/`, so a run that rewrites both the baseline and the marker line can still re-trust a forged baseline. This needs deliberate two-file tampering; the guard is an accident catcher. Accepted, same class as round 1.
- [fixed] Finding 2 (empty/absent hash): `baseline_covers` returns 1 on `""`/`absent` (guard:155), and `seed_baseline` skips such hashes (resolve-scratch.sh:116-117). Consequence: a path that was already deleted when the marker was seeded is not baselined and will be denied. Fail-closed; non-blocking.
- [non-blocking] Finding 4 (stale baseline): mostly fixed. `rm -f "$out"` runs in `seed_baseline`, but AFTER the `git status` call that can `return 1` (resolve-scratch.sh:106-109). If that status fails, a stale `scratch-baseline` survives, and the marker code (lines 202-205) sees an existing regular file and writes ITS sha256 into the new marker, so the stale file becomes trusted. Needs a git status failure plus a leftover baseline; the guard's own `git status` would likely fail too. Fix: `rm -f` the baseline before the status call.
- [fixed] Finding 5: scope-writes.sh comments now say "counterparts ... keep them in step"; no stale "byte-identical" claim (only comment lines changed there).
- [non-blocking] Round 1 mode-only and submodule notes left as is, as instructed. `absent` for a gitlink dir now simply means not covered, so the submodule case fails closed rather than covered. Not regressed.

Verified by reading the diff 1ea42c9..ff41f53 of resolve-scratch.sh, parent-tree-guard.sh and scope-writes.sh. Marker first line is unchanged, so the release path (first-line match, then remove baseline) still works; the sha line sits after it. Other roles are unaffected: `baseline_covers` returns early unless role is scratch. Tests: reused the progress log's 13 plan 3.1 suites green at HEAD; I ran nothing and created no marker or `.artifacts`.

### Open questions

- None blocking. Does the user want the status-failure path closed (move `rm -f` ahead of the status call)? One-line fix, optional.
