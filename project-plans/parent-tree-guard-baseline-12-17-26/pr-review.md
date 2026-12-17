# pr-review

## Round 1 — 12-17-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 2
base: 5814fcb100ea687565b45bbcf2c2276a33b49424
head: 3cbf01752d533a3dc6b00a004b900e65ae1a28bc
```

Severity profile: none supplied.

### Findings
- [blocking] `agent-agnostic/hooks/dae-run-detect.sh` (adds `dae_content_hash`, `dae_porcelain_path`, `dae_porcelain_abs`, commit 1ea42c9) is claimed by no exit report. `verify-run-scope.sh` output verbatim: `UNCLAIMED: agent-agnostic/hooks/dae-run-detect.sh` / `FAIL: unclaimed product changes above — no exit report owns them (2 exit report(s) read)`. `.artifacts/reports/l1-exit.md` "Files touched" omits it (it lists parent-tree-guard.sh, resolve-scratch.sh, scope-writes.sh and two tests). The change itself matches plan 2.1 and is correct; the ledger is what is wrong. Fix: l1's exit report lists the file.
- [non-blocking] `docs/known-issues.md` records four known gaps (stale baseline after failed `git status`, scratch run can forge baseline and marker line, mode-only change stays covered, other sessions still blocked by D1). They are disclosed and the forgery gap is inside the guard's stated threat model only for a hostile scratch run; no change asked here.
- [non-blocking] `parent-tree-guard.sh` `baseline_covers` runs `grep`/`sha256sum` on the baseline for every dirty path in `scan_root`. Cost is fine for small trees; the baseline hash could be checked once per scan.

### Open questions
- None.

### Spec check
- S1-S5 are `met`; code evidence: seed in resolve-scratch.sh, `baseline_covers` skip in `scan_root`, sha256 binding to the marker, `--release` removal. The Rounds row names S1-S5. No row is `open`.

### Unfinished items
- none

### Tests
- Cited records: plan 3.1, 13 suites green at f553d96 and again at ff41f53 (parent-tree-guard 120, resolve-scratch-marker 20); pixel-art-skill and parent-tree-guard green at 3cbf017 (base-sync). Diff since ff41f53 touches only docs, the changelog and incoming pixel-art files, which the base-sync record covers.
- Ran at HEAD 3cbf017: `bash tests/parent-tree-guard.test.sh` -> 120 passed, 0 failed; `bash tests/resolve-scratch-marker.test.sh` -> 20 passed, 0 failed.
- `check-unfinished.sh`: `OK: 0 dropped, 0 saved, 0 declined`.

## Round 2 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
base: 5814fcb100ea687565b45bbcf2c2276a33b49424
head: 3cbf01752d533a3dc6b00a004b900e65ae1a28bc
```

Severity profile: none supplied.

### Findings
- [non-blocking] Round 1 blocking finding resolved: `.artifacts/reports/l1-exit.md` line 7 now lists `agent-agnostic/hooks/dae-run-detect.sh` and its body covers both l1 passes. `verify-run-scope.sh` -> `OK: all 14 changed files claimed by 2 exit report(s) or harness-owned`. HEAD is still 3cbf017, so no code changed.
- [non-blocking] Carried from round 1: `docs/known-issues.md` discloses four known gaps (stale baseline after failed `git status`, scratch run can forge baseline and marker line, mode-only change stays covered, other sessions still blocked by D1). No change asked.
- [non-blocking] Carried from round 1: `parent-tree-guard.sh` `baseline_covers` hashes the baseline per dirty path in `scan_root`; fine for small trees.

### Open questions
- None.

### Spec check
- S1-S5 remain `met` with the round 1 evidence; no row is `open`.

### Unfinished items
- none

### Tests
- Reuse: no commit since round 1, so round 1's reruns at 3cbf017 stand (parent-tree-guard 120 passed, resolve-scratch-marker 20 passed). Nothing re-run.
- `check-unfinished.sh`: `OK: 0 dropped, 0 saved, 0 declined`.
