# test-leak-shell-guard-12-17-26.plan-review

## Round 1 — 12-17-26

```
verdict: rejected
next: plan-wrong
blocking: 3
non-blocking: 2
```

### Findings

- [blocking] D1 option A trusts git state the lane agent controls. 2.2 step 2 skips the body scan when `git ls-files --error-unmatch` and `git diff --quiet HEAD` pass in the repo containing the script, run from the script's own directory. A lane agent (builder, coder, contract-tester) can run `git init` and `git commit`. (1) It can init a scratch repo, commit a script that writes the run's progress log, contracts, reports or lane files, and run it: the scratchpad bypass from the incident, with one extra step. (2) It can commit the script on its lane branch and run it; the write happens before review reads the diff. (3) `git update-index --assume-unchanged` or `--skip-worktree` makes `git diff --quiet HEAD` report clean over a modified body. (4) Repo-local gitattributes filters or diff drivers (the `git_out` hardening covers `-c` and hooksPath only), or a tracked symlink to a target outside the repo, can also look clean. The plan's controls (untracked script, tracked-but-modified script) exercise none of these. Required: script repo toplevel must equal the payload cwd's repo toplevel; compare bytes with `git hash-object --no-filters <path>` against `git rev-parse HEAD:<path>`; require a regular file, not a symlink, realpath inside the toplevel; add a control for each case. Also decide in D1 whether to trust only blobs present at the merge-base with the parent or base branch. That closes commit-then-run for new scripts and costs nothing versus today, since a new script mentioning the log is already denied. If plain HEAD is kept, record commit-then-run as an accepted residual; lane-diff review does not close it because the write has already happened.
- [blocking] 2.2 step 1 (reject `-c` only when the command word is an interpreter) removes the one protection the `-c` ban gives. `read_only()` already rejects every command word outside `RO_WORDS` and git, so `bash -c` and `python3 -c` fail anyway. The `-c` ban at line 43 matters for `git -c`. After the change `git -c core.fsmonitor=<cmd> status`, `git -c alias.x='!<cmd>' x` and `git -c core.pager=<cmd> log` pass `read_only()` and run arbitrary shell. Required: keep rejecting `-c`, `--config-env` and `--exec-path` when the command word is git; allow `-c` only for `RO_WORDS` tools (`grep -c`, `wc -c`). Add a deny control for `git -c core.fsmonitor=...`.
- [blocking] The redirect allowlist in step 1 is under-specified in a way that opens a write. shlex with punctuation_chars splits `2>/dev/null` into `2`, `>`, `/dev/null` and `2>&1` into `2`, `>&`, `1`. The plan says "fd duplications", but in bash `>&word` with a non-numeric word writes a file, as does `&>word`. Allow `>`, `&>`, `>>` only when the next token is exactly `/dev/null`; allow `>&` only when the next token matches a single digit or `-`. This must match the guard's own regex at line 343, not be looser. 1.2 controls cover `>` and `2>` to a file but not `>&<file>` or `&><file>`; add both.
- [non-blocking] Pre-existing holes the widening does not create but sits beside; record them in Risks so the new allows are not read as stronger than they are: `rg --pre`, `git diff --output=<file>` and `git log --output=<file>` pass `read_only()` today and are not covered by `check()`; `source x.sh`, `. x.sh` and `BASH_ENV=<file> bash tracked.sh` are never body-scanned; variable-built paths already evade the text scan. The scan is a best-effort net, not a boundary.
- [non-blocking] Pin the `bash -n` skip to the same segment, and not when `-c`, `-s`, `--rcfile` or `-O` precede it; cover the clustered form `bash -nx x.sh`. The `F18a` flip (allow `bash -n confirm-record.sh`) is safe since `-n` never executes, but touches S8's wording; keep D2 a user decision.

### Verified facts

- VERIFIED: `agy-hook-adapter.sh:38` (`find_run_dir`) and `:89` (`find_lane_sibling_run_dir`) call `os.path.abspath(p)` on relative start paths, resolving against the hook process cwd; `:258` is the `find_lane_sibling_run_dir([file_path, cwd]) or find_run_dir([file_path, cwd])` call; `:314` holds the `os.getcwd()` fallback. Bug 1 cause and the 2.1 fix are sound. The test was not re-run (read only).
- VERIFIED in the guard: confirmation gate at `:126`; `read_only()` at `:33-66` rejects any redirect token and `-c` (`:43`) and any command word outside `RO_WORDS` and `RO_GIT` (so `cd` fails); `check_interpreter` at `:228-241` skips `-n` as a flag, reads the script, and `check_text` denies on `.artifacts/progress-log.md` (`:180`). Bug 2 causes are as cited. The plan leaves inline `-c`/`-e` text, heredoc bodies, wrappers and every `check()` write target untouched; `bash -n x; bash bad` is still scanned per segment.
- VERIFIED: `validate-plan.sh` reports OK (6 subphases). `plan-lifecycle.sh check` rejects a proposals file path (it wants a plan dir); a usage issue, not a plan defect.
- VERIFIED: lanes 1 and 2 have disjoint file scopes and no missed dependency edge. S1 to S10 match the "Fix both" ask; no inversion found.
- UNVERIFIED: the exact commands behind the user's observed blocks, and live reproduction (the plan states both). Not blocking.

### Open questions

- Q1: Should D1 trust any tracked-and-clean script (HEAD), or only blobs identical at the merge-base with the parent or base branch? Lane-controlled git state makes HEAD-only a soft skip. Recommended: merge-base, plus same-repo and hash-compare.
- Q2: D2 (allow `bash -n` on the recorder script) and D3 (widen the read-only check versus drop the mention gate) remain user decisions. No objection to the recommended D2 A and D3 A once the two read_only() corrections above land.

## Round 2 — 12-17-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 4
```

### Findings

- [blocking] The positive-control contract in 1.2 is unsatisfiable as written, and one control exposes a hole 2.2 does not close. 1.2 says every positive control "must be green on `c78dc42`" and 2.2 says every control stays green. Reading `lane-artifact-shell-guard.sh` at `c78dc42`:
  - `bash -O extglob bad.sh` (listed as denied): `check_interpreter` takes the first operand not starting with `-` as the script (`:234`). That operand is `extglob`, not `bad.sh`. `read_script("extglob")` returns `None`, so nothing is scanned and the command is allowed today. Bash runs `bad.sh` all the same. The same holds for `bash -o pipefail bad.sh`, `bash +O x bad.sh` and `bash -n +n bad.sh`. I confirmed on this machine that `bash -n +n <script>` executes the script (the script wrote a marker file); `bash -ni <script>` and `bash -n -i <script>` did not execute it, so the `i` cluster is harmless on bash 5.1. 2.2's skip rule (flags before the operand, none of `-O`/`+O`/`-o`/`+o`...) tests the wrong operand, because under the existing extraction `+O` or `extglob` is the operand. The control would fail on `c78dc42` and still fail after 2.2.
  - `git --config-env=core.pager=P log -- <confirmation folder>` and `git --exec-path=/tmp status -- <confirmation folder>` (listed as denied): in `read_only()`, a single `--long=value` token is skipped as a flag (`:62-63`) and `log`/`status` is in `RO_GIT`, so both pass `read_only()` and are allowed today. They are red on `c78dc42`, not green. (`git -c …` forms are already denied today, because the `-c` value token fails the subcommand test as well as the `-c` ban; only the `=`-joined long options are open.)
  Required: (a) in 2.2, fix the script-operand extraction so an option's argument (`-O`, `+O`, `-o`, `+o`, `--rcfile`, `--init-file`) and any `+`-prefixed token is never taken as the script; when the operand cannot be determined, scan nothing is not acceptable, deny or scan all non-option tokens; (b) add controls `bash -n +n bad.sh` and `bash -o pipefail bad.sh`; (c) reword 1.2 and the 2.2 acceptance so the git `--config-env=`/`--exec-path=` and `-O`/`-o` controls are marked red-on-`c78dc42`, green-after, and the rest green-before. Without this a builder meets a failing "positive control" and has to guess whether to weaken it.
- [non-blocking] The trust anchor can be moved by a lane agent by more routes than the plan records (D1 Residual names only `update-ref` or `git fetch` into `refs/remotes/origin/<base>`). (1) `git replace <base-commit> <lane-commit>` writes `refs/replace/*`; git honors replace refs for `rev-parse <commit>:<path>` and `merge-base` unless `--no-replace-objects` is given, so the "blob at the merge-base" can become the lane's blob. The plan's hardening list (`GIT_*` stripped, `-c core.fsmonitor`, `-c core.hooksPath`) omits it; add `--no-replace-objects` (or `GIT_NO_REPLACE_OBJECTS=1`) to every new git call. This is documented git behavior, not run here (the replay was denied by the permission check and I did not retry it another way). (2) The base name comes from `resolve-config.sh`, which reads the project's `.claude/settings.local.json` and `.claude/settings.json`; both are inside the lane's tree. A lane can point `CLAUDE_BASE_BRANCH` at any existing remote-tracking ref, for example the pushed parent branch, whose history already holds earlier merged-back lane code. Prefer resolving the base from a source the lane cannot write, or require the resolved ref to be the repo's `origin/HEAD` target or `main`. (3) Name all of these in the D1 Residual and in the 4.1 known-limits text, so the user decides D1 knowing the anchor is lane-influenceable.
- [non-blocking] Fail-open budget. The guard runs under `guard-run.sh` with a 30 s hook timeout (`agent-specific/claude/settings.json:175-176`), and a hook killed by timeout fails open (`guard-audit.sh`). 2.2 adds about seven git calls per script operand, each allowed 3 s (`git_out`). A lane that makes git slow or blocked in its own repo, with a few `bash <script>` segments in one command, can run past 30 s and be allowed. "A timeout falls back to scanning" is per call, not per command. Add one command-wide git budget (for example, after the first git failure or timeout, skip all further git calls and scan every body), and say so in 2.2.
- [non-blocking] 3.1 proves less of S1 than its text implies. `tests/run-isolated.sh` covers the checkout's `.artifacts` and `.workflows` with `--tmpfs` (verified in the runner, the `covers` block). So for the two files run through the box, the host-side check "`<parent>/.artifacts/confirmations/.agy-session.json` does not exist" is vacuous: a leak lands in the box's tmpfs and dies with it. The 1.1 sentinel, which runs inside the box, will most likely see the tmpfs `.artifacts` and stay active (not idle), so it is the in-box S1 evidence; the plan's "probably hides ... idle" guess should be replaced with that, and the 3.1 acceptance reworded to say the S1 proof is 1.1's cases plus sentinel, with the literal S1 (shell cwd inside a real parent worktree) proven only by the post-landing check. Also, the installed guard blocks a verification command that names the confirmation folder with `2>/dev/null` or `test -f`; use a bare `ls` for the post-run check.
- [non-blocking] Missing controls for paths the plan reasons about. Add: HEAD on an orphan branch with unrelated history in a repo that does have `origin/main` (merge-base fails, so the body must be scanned); a `.claude/settings.local.json` that redirects `CLAUDE_BASE_BRANCH` (denied or scanned, per the fix to the anchor above); two script segments in one command (the budget case).

### Round 1 blockers, status

- CLOSED: D1 merge-base trust. 2.2 step 2 and D1 A now require a regular file, no symlink, realpath inside the toplevel, same toplevel and `--git-common-dir` as the payload cwd, `git hash-object --no-filters` against the merge-base blob, scan on any failure, and 1.2 lists a control for each of the round-1 cases (untracked, modified, commit-then-run, edit-then-commit, scratch repo, `assume-unchanged`, `skip-worktree`, filter, symlinks, realpath escape). Unrelated history: `git merge-base` fails, so the body is scanned. Env in the command text (`GIT_DIR=…`, `GIT_WORK_TREE=…` before `bash`) does not reach the guard's own git calls, because `git_out` builds its env from the hook process and drops every `GIT_*`; keep the new calls on `git_out` and not on `git_dir()` (`:243`), which does not strip.
- CLOSED: `git -c`, `--config-env` and `--exec-path` denial. 2.2 step 1 and the five 1.2 controls cover them; see the blocking finding for the red/green labels.
- CLOSED: redirect forms. `>`, `>>`, `&>` only to exactly `/dev/null`; `>&` only to `^[0-9]$` or `^-$`, which is tighter than the guard's own fd-dup test at `:354` (`^([0-9]+-?|-)$`). `>|` and `&>>` stay denied. 1.2 adds `>&file`, `&>file`, `>>`, `/dev/null.x`.

### Verified facts

- VERIFIED: `validate-plan.sh` reports OK (6 subphases). The two scripts' other checks are the same as round 1.
- VERIFIED: the approved runner hash `f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae` is recorded in the repo at `docs/antigravity-port.md:48`, `docs/changelog:70` and `docs/known-issues.md:379`, with the 12-16-26 approval; `docs/conventions.md:256` states the rule and points to those pages without the hash. `sha256sum tests/run-isolated.sh` in the worktree equals that hash. The plan's citation of `conventions.md:256` for the rule is right; the hash itself sits in the other three.
- VERIFIED: `bash -nx`/`-ni` clusters behave as the plan says on bash 5.1 (`-n` is honored; nothing ran).
- VERIFIED: production scripts containing the log or lane-folder text are only guards and their tests (`dae-run-detect.sh`, `builder-launch-guard.sh`, `scope-writes.sh`, `lane-bind-on-launch.sh`, `resolve-scratch.sh`); the trust skip does not unlock a writer such as `progress-log.sh`, whose body does not carry the literal path.
- NOT RUN: any live replay of guard payloads, `git replace`, or `git update-ref` (the permission check denied the attempt; I stopped and did not work around it).

### Open questions

- Q1: Should 2.2 also fix the script-operand extraction for `-O`/`-o`/`+O`/`+o` options (closing a hole that exists today), or only avoid widening it? Recommended: fix it, since the new `-n` skip depends on knowing the real operand.
- Q2: Is the user content to ship D1 A knowing a lane can move the trust anchor (`update-ref`, `fetch`, `replace`, a lane-writable base setting)? The `replace` and base-setting routes are cheap to close; `update-ref` and `fetch` are not.
- Q3: D2 and D3 remain user decisions; no objection to the recommended options.

## Round 3 — 12-17-26

```
verdict: rejected
next: plan-wrong
blocking: 2
non-blocking: 3
```

### Findings

- [blocking] The new trust anchor does not exist in this repo, so S6 is met only in the test fixture. 2.2 anchors on `refs/remotes/origin/HEAD` and says "no `origin/HEAD` ... means scan". Observed here: `git for-each-ref refs/remotes` in the main checkout lists only `origin/bug/base-sync-docs-conflicts`, `origin/feature/backlog-triage` and `origin/main`; `git rev-parse refs/remotes/origin/HEAD` fails ("unknown revision") and `git symbolic-ref refs/remotes/origin/HEAD` fails ("not a symbolic ref"). Worktrees share these refs, so every lane in this repo has no anchor. After landing, `bash tests/parent-tree-guard.test.sh` from a builder is still scanned and still denied, which is the exact complaint S6 and the ask ("blocks normal test commands") name. 1.2 hides this because its fixture clone sets `origin/HEAD` itself. The soundness idea is fine: a remote-tracking symbolic ref is not set by `CLAUDE_BASE_BRANCH`, so round 2's lane-writable-setting route is closed. But it does not hold here. The repo's own resolver (`resolve-config.sh:199`) already reads `origin/HEAD` and falls back to `main`; the plan needs the same fallback, or a decided way to get `origin/HEAD` set (a one-off `git remote set-head`, which I did not run and which is a user action and per-clone), plus a 1.2 case with no `origin/HEAD` and a local `main`/`origin/main`, plus a Post-landing check that the installed guard allows the test in this repo. Fallback to `refs/remotes/origin/main` has the same lane-influenceable residual as the rest of D1 (`update-ref`), so state it there. Also reword S6, whose text is silent on the anchor being absent.
- [blocking] The `-o`/`-O` operand rule is wrong for mid-cluster letters. 2.2 says: "If its last letter is `o` or `O`, the next token is that option's argument". Tested here with a harmless echo script `t.sh`: `bash -oe pipefail t.sh` and `bash -Oe extglob t.sh` both ran `t.sh`, so `o`/`O` consume the next token wherever they sit in the cluster. Under the plan's rule `-oe pipefail bad.sh` takes `pipefail` as the script, reads nothing, and `bad.sh` runs unscanned; that is the round-2 hole in a new spelling, and it is not in the red-first list (which has `-eo` only). Required: any `o` or `O` anywhere in a cluster consumes one next token (two or more such letters consume that many), and add red-first cases `bash -oe pipefail bad.sh` and `bash -Oe extglob bad.sh`. The same check on the `-n` skip: a cluster containing `o`/`O` must also block it.
- [non-blocking] Round 2's blocking finding is otherwise closed. 2.2 now walks `-o/-O/+o/+O`, `--rcfile`/`--init-file`, `--`, `+n` cancelling `-n` (last wins), `-c`, `-s`, python `-W/-X/-Q/-m`, and scans every existing-file operand when the walk cannot place a token. 1.2 labels the hole cases "allowed on `c78dc42`, so red now" and the controls "green before and after", with a red-check for controls that only exist because of a new rule; the git `=`-joined forms are in the red-first list. Python's joined form (`-Wignore`, `-Xdev`) takes no next token (checked: `python3 -Wignore f` ran `f`); say that the rule applies to the bare `-W`/`-X`/`-Q` token only.
- [non-blocking] Budget, replace objects and S1 wording are sound. One command-wide 10 s deadline, per-call timeout min(3 s, time left), and after the first failure every remaining body is scanned, never allowed; 1.2 asserts on shim call count, not wall time. `--no-replace-objects` plus `GIT_NO_REPLACE_OBJECTS=1` closes the `git replace` route, with a control. 3.1 now says honestly that the boxed run's tmpfs `.artifacts` is what the sentinel checks and that the literal S1 rests on the post-landing check. S1 and S11 match the "Fix both" ask; S6 does not add a requirement the ask lacks, but it is currently unmeetable here (first finding). No spec inverted.
- [non-blocking] Residuals recorded and accepted as non-blocking: `update-ref`/`fetch`/`symbolic-ref` on remote-tracking refs stay open and are documented in D1 and 4.1; the 1.2 `origin/HEAD`-moved case records the outcome rather than denying.

### Verified facts

- VERIFIED: `validate-plan.sh` reports OK (6 subphases); the two INFO lines are the known unchecked items. I did not run `plan-lifecycle.sh check` (it wants a plan dir, as in round 1).
- VERIFIED: lane scopes disjoint (lane 1 `tests/agy-port.test.sh` and the adapter; lane 2 the guard and its test file); no missed `after:` edge.
- VERIFIED: `guard-hook-edits` set is 2.1 and 2.2, matching the WARNING block; no settings `hooks`/`permissions` edit.
- VERIFIED: guard `read_only()` at `:33-66` and `check_interpreter` at `:228-241` read as the plan describes (first non-dash operand; `-c` token ban; redirect set).
- NOT RUN: the guard replay, `git replace`, `update-ref`. A `git remote -v` call I included in one read-only command was denied by the permission check; I did not retry it (the ref listing came from `for-each-ref` instead).

### Round 2 blocker, status

- CLOSED in substance, with the `-oe` correction above still owed.

### Open questions

- Q1: How should the anchor be found where `origin/HEAD` is unset: fall back to `refs/remotes/origin/main` (same residual as D1), or does the user want `origin/HEAD` set in each clone? Recommended: fall back to `origin/main` when `origin/HEAD` is absent, mirroring `resolve-config.sh`.
- Q2: D1 A, D2 A and D3 A remain user decisions at the gate; no objection to the recommended options once the two blockers are fixed.

## Round 4 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

### Findings

- [non-blocking] D1 option A text (plan line 268) and the 1.2 "base override" control still say the anchor is the target of `origin/HEAD` without naming the `origin/main` fallback that 2.2 step 2 and S6 now state. Wording drift only; the builder reads 2.2. Suggest one phrase added at D1 A.
- [non-blocking] The fallback's residual (moving `refs/remotes/origin/main` by `update-ref` or `fetch`) is covered by D1's third residual bullet, which names `refs/remotes/origin/<branch>`. It is not called out for `origin/main` specifically. Acceptable.

### Round 3 blockers, status

- CLOSED: anchor missing in this clone. Observed in the worktree: `git rev-parse --verify origin/main` returns `c78dc429…`; `git rev-parse --verify origin/HEAD` fails. So the fallback is needed and exists. 2.2 step 2 now reads `origin/HEAD`, then `refs/remotes/origin/main`, then scans. 1.2 adds a fixture case with `origin/HEAD` deleted and `origin/main` present (expected allow). Neither ref present means scan, and the scratch-repo and orphan controls exercise that. The Post-landing checks add a run in the real clone from a lane-like context. S6 is reworded with the fallback and "scanned when neither exists".
- CLOSED: `o`/`O` operand rule. 2.2 now says an `o` or `O` anywhere in a cluster (`-o`, `-eo`, `-oe`, `-Oe`, `+O`) consumes the next token, two letters consume two, and the `-n` skip is blocked when any `o`/`O`/`+o`/`+O` was seen. 1.2 red-first list has `bash -oe pipefail bad.sh` and `bash -Oe extglob bad.sh`, plus `-eo`. S11 lists `-eo x` and does not list `-oe`/`-Oe` by name; it states the class.
- CLOSED: python `-W`/`-X`/`-Q` consume the next token only as the bare flag; joined forms consume nothing (2.2 step 2, python bullet).

### Verified facts

- VERIFIED: `validate-plan.sh` reports OK (6 subphases); only the two known INFO lines.
- VERIFIED: lane scopes unchanged and disjoint; syllabus unchanged.
- VERIFIED: guard-hook-edits is 2.1 and 2.2, matching the WARNING block.
- NOT RUN: any live replay of the guard or of the `-oe` behaviour (round 3 already tested it); no commits made.

### Open questions

- Q1: D1 A (with the `origin/main` fallback and its lane-influenceable residual), D2 A and D3 A remain user decisions at the gate. No objection to the recommended options.
