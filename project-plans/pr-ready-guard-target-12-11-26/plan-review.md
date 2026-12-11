# pr-ready-guard-target-12-11-26.plan-review

## Round 1 — 12-11-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 4
```

### Findings

- [blocking] Guard case 2 cannot be red on the unfixed guard under the plan's own harness. Phase 1.1 runs the guard with `HOME=<empty tmp>` and acceptance lists case 2 as observed red, calling it the daedalus-games#46 reproduction. Evidence: `agent-agnostic/hooks/pr-ready-hygiene-guard.sh:32-33` sets `SCAN="$HOME/.claude/hooks/check-diff-hygiene.sh"` and does `[ -x "$SCAN" ] || exit 0`. With an empty HOME the old guard exits 0, and case 2 expects exit 0, so it passes on old code. The plan applies this reasoning to case 3 ("never finds its scanner") but not to case 2. The red-first acceptance for 1.1 is unsatisfiable as written. Fix: give the old-code run a scanner (for example a HOME whose `.claude/hooks/` symlinks the repo's `check-diff-hygiene.sh` and `resolve-config.sh`, or a `--home` seam), or drop case 2 from the red list and add a case that is red because of wrong targeting.
- [non-blocking] Local scan runs the scanner with `--repo-dir <worktree>`, and the scanner refuses (rc 2) when that worktree has uncommitted paths and an empty committed diff (`check-diff-hygiene.sh:41-48`). The new guard would then block with "could not scan". This is fail-closed and defensible, but the plan should state it, or say the local path falls back to remote when the worktree is dirty.
- [non-blocking] Remote mode relies on `gh pr diff`. gh may refuse very large diffs, but I did not verify this. It would exit non-zero and block via rc 2, which is safe. The risk and the escape route are not mentioned.
- [non-blocking] Guard case 1 `echo "gh pr ready"` is hedged as "unverified-by-parse". The old pre-filter regex requires the command at line start or after an operator, so the case should already pass on old code. That is consistent with the plan's own note.
- [non-blocking] Case 10 (`$(gh pr list -q x)`) must also survive the guard's pre-filter. The old regex matches `gh pr ready $(...)` at line start, so it does. The plan's design of blocking on `$` is fine.

### Verified

- Plan structure: `validate-plan.sh` returned OK (4 subphases). `plan-lifecycle.sh check project-plans` returned OK. Called with the proposal file path it prints a usage error, because `check` takes the plans directory.
- Guard defect 1: base resolution at guard lines 26-30 (the plan says 27-31, off by one, harmless). The guard never reads the selector or `-R`, and it scans only the cwd.
- Scanner defect 2: `check-diff-hygiene.sh:58` has no `-R` and ends in `|| : > "$D/pr"`, which swallows gh failure.
- Defect 3: `rc = 1` is the only blocking code, so rc 2 falls through to `exit 0`. A missing scanner also exits 0 (line 33).
- Citations: `verify-run-scope.sh:104` is exactly the `hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)` pattern. `branch-squash-guard.sh:244-248` is the chain-operator sed split (`&&|\|\||;|\|`). `builder.md:42` is the teardown invocation. `push-pr/SKILL.md:79-81` is the belt-and-braces call. `docs/pipeline.md:228` is the timeout line.
- `tests/hook-registrations.test.sh` pins the registration (line 28, timeout 120, and line 138 unscoped PreToolUse Bash). It pins no behaviour, so the plan's statement holds.
- gh is 2.106.0, matching the plan. The `gh pr ready` flags and the `pr view --json` fields were not re-run by me, and the plan cites its own observation.
- The `gh pr view --json commits` cap is labeled "Assumption, unverified" in Risks, with a follow-up of `gh api --paginate`. This is correct labeling.
- `docs/known-issues.md` and `agent-agnostic/hooks/sync-install.sh` exist. The plan has no lanes, and the serial claim is consistent because all subphases share two hooks and their tests.
- Ask-of-record diff: the plan delivers "the guard checks the PR's own branch, not the session folder". The extras (fail-closed, `--pr` body scan, remote mode) are tied to defects the plan states, and there is no inversion. The ask is short, and the plan restates it verbatim in its Ask of record section.

### Open questions

- D1 (missing scanner blocks), D2 (remote mode attribution-only) and D3 (no local-base fallback) are explicit decision points for the user at the gate.

## Round 2 — 12-11-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] Scanner case 22 is green on old code by construction (old scanner rejects `--remote` as an unknown arg, exit 2), so it pins nothing. Make it red by also asserting the stderr names the new usage reason (not `unknown arg`), or accept that it is a green-on-old pin, as the plan already says.
- [non-blocking] Guard harness must explicitly unset `CLAUDE_BASE_BRANCH` (`env -u`), not assume it is unset: the plan relies on the old guard resolving base `dev` from the local branch (guard lines 26-30), and an exported value in the caller's environment would change the red reasoning.
- [non-blocking] Guard case 6 and the clean variants of case 5 are red only through the stub-log assertion, not the exit code (old guard exits 0 either way). The plan states this; the builder should make the log assertion a hard fail, not a skip.

### Verified

- Round 1 blocking finding resolved: old guard lines 32-33 need `$HOME/.claude/hooks/check-diff-hygiene.sh` executable; the plan's HOME symlink to the repo scanner supplies it, with no `resolve-config.sh` and `CLAUDE_BASE_BRANCH` unset, so base falls to `dev` when a local `dev` exists (lines 26-30). Case 2 now has a real red path.
- Traced each listed red case against the current hooks (guard cd'd into payload cwd; old guard scans the process cwd with `--base dev`, never passes `--pr`, treats only rc 1 as blocking, exits 0 on rc 2):
  - Guard 1: pre-filter regex (guard line 24) matches `--help` and `--undo` at line start, so old guard scans the trailer-bearing cwd and blocks (red). `ls`, `gh pr view 5` and `echo "gh pr ready"` do not match (command not at line start or after an operator), so green on old, as stated.
  - Guard 2: `dev..main` contains main's trailer commit, diff non-empty, rc 1, exit 2 vs expected 0 (red).
  - Guard 3: clean cwd `dev..main`, exit 0 vs expected 2 (red). Guard 4: no `--pr` passed, exit 0 vs 2 (red). Guard 7: stale worktree's `dev..HEAD` trailer blocks, expected 0 (red).
  - Guard 8, 9, 10: prefilter matches (`&&`-chained and `$(...)` forms start the segment/line), clean cwd scan exits 0 vs expected 2 (red). Guard 5 blocking variants and 6: exit 0 and no gh call (red via exit code and log respectively).
  - Scanner 17, 19, 20: `--gh-repo` / `--remote` hit the `*) unknown arg` branch, exit 2 vs expected 1 (red). Scanner 21 exit 2 vs expected 0 (red). Scanner 18: `|| : > "$D/pr"` (line 58) swallows gh failure, exit 0 vs 2 (red, given a non-empty committed diff or a clean tree). Scanner 22 green on old, as the plan says.
- The fixture requirement "at least one non-attributed commit in the cwd's `dev..HEAD`" is what keeps exits from being the "nothing to scan" path; consistent with scanner lines 42-51.
- Message strings the cases assert exist: `ATTRIBUTION in commit message`, `ATTRIBUTION in PR title/body` (scanner lines 136-140).
- Structure: `validate-plan.sh` OK (4 subphases); `plan-lifecycle.sh check project-plans` OK.

### Open questions

- D1, D2, D3 remain user decisions at the gate (unchanged from round 1).

## Round 3 — 12-11-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

- [non-blocking] 4.1 claims `timeout 5 gh pr ready 5` is red because "today they are resolved, so with clean fixtures they exit 0". Probed against the current guard (1114b76; guard file unchanged through a2c0113): it already exits 2 with `unresolvable invocation`. It is red only because the new `write the flip plainly` marker is absent. Fix the wording; the "report a green-on-current case" rule is not triggered because the marker assertion keeps it red.
- [non-blocking] Rule (b) has a vacuous-truth gap. "Every token containing the phrase is a single argument token" is satisfied with zero such tokens when the phrase exists only across tokens: `echo gh pr ready 6` and `echo "gh pr ready" gh pr ready 6`. Both are existing case 19 blocks, so the claim "existing cases 15-19 are all compatible" holds only if (b) also requires that the phrase in the joined segment is fully covered by single quoted tokens. State that clause in 4.2; the current guard handles it through its `rest` computation, which the plan deletes.
- [non-blocking] The "later segment begins with bash|sh|zsh|eval|source|.|xargs" check in (b) is a denylist inside an otherwise default-deny rule. `/bin/bash`, `dash`, `ksh`, `fish`, `busybox sh`, `awk '{system($0)}'`, `python3` and `tee x | ...` after an allowlisted mention are not named. Minimum: compare by basename and add `dash|ksh|fish`; record the remaining executors as an accepted limit next to the cross-call file limit.
- [non-blocking] Faithfulness to the chosen option. The option text names `echo, printf, grep or git commit` and a plain flip. D4 states the coordinator's amendment also admits `rg`, `git log`, `gh pr create|edit`, scanned `bash|sh|zsh -c`/`eval` recursion and the simple prefixes. The user did not see those additions. They keep scanning, not skipping, for the shell forms (existing case 16 needs them), so they are not an inversion, but D4's "Decided by the user" should say the allowlist extension is the coordinator's, and the caller should show it at the gate.
- [non-blocking] D1, D2 and D3 are still written as open ("A is assumed", "Option A (planned)", "Keep the fallback if the human prefers"). The user decided them at the first gate (block / attribution-only / no local-base fallback). Reword them as decided.

### Verified

- Structure: `validate-plan.sh` OK (7 subphases); `plan-lifecycle.sh check project-plans` OK.
- Phase 4 vs the chosen option: default-deny (phrase present is denied unless a direct flip, which is scanned, or a quoted mention to an allowlisted non-executing command). Not inverted; stricter than today for wrappers with options and shells with extra options.
- Must-block cases on the CURRENT guard (probe script with stub gh and clean fixtures, run from a scratch dir): exit 0 and no `pr view` call for `sudo -u root bash -c`, `timeout 5 bash -c`, `nice -n 5 sh -c`, `env -i bash -c`, `bash -o pipefail -c`, `xargs ... sh -c`, `find -exec sh -c`, `echo "<flip>" | bash`, `source <(...)`, `. <(...)`, `bash <(...)`, `echo ... > x.sh; bash x.sh`, `printf ... | sh`, `git log --grep ... | xargs echo`. `bash -lc`, `bash --login -c` and `bash -x -c` exit 0 with a `pr view` call (resolved, so exit 0 with clean fixtures, as the plan says). `timeout 5 gh pr ready 5` is the one exception (finding 1). Backslash-newline, both split positions, clean and dirty bodies: exit 0, no `pr view`, no attribution error (red as stated).
- Must-pass cases on the current guard: all 13 listed exit 0 with an empty log, so they are green now and have no baseline conflict.
- Existing tests vs D4, read against `tests/pr-ready-hygiene-guard.test.sh`: cases 14-18 are compatible. Case 17 keeps its substitution marker because the `subst` record is emitted before segment classification. Case 19 is compatible only with the clause in finding 2. Case 19 `sudo -u root gh pr ready` still blocks under the sudo-option disqualifier.
- File scope: phase 4 touches only `agent-agnostic/hooks/pr-ready-hygiene-guard.sh` and `tests/pr-ready-hygiene-guard.test.sh`. The docs rewrites go to `docs/pipeline.md` and `docs/known-issues.md` at Record. The stale overclaims exist as described (`docs/pipeline.md:272`, `docs/known-issues.md:128`), so the scopes are disjoint.
- The ask's second entry is verbatim from the user's selected option. Single-lane serial scheduling is consistent with the shared files.

### Open questions

- Does the user accept the coordinator's allowlist extension (finding 4), or want exactly the four named commands?
