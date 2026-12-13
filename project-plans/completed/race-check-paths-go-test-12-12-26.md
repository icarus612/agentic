# race-check-paths-go-test

### Ask of record

**12-12-26** — Yes to both (to: 'Should I remove the empty deepdive-cleanup worktree and its branch, and do you want those 3 follow-up runs started?'; this run is follow-up 2 as described to the user: 'agentic, race-check edge cases plus the broken Go test: handle newline and glob-character file names in base-race-check.sh, and fix smart-test-go-nested-module, which already fails on main. The two are unrelated, but both are small fixes in the same repo, so one run is cheaper than two.')

Context (orchestrator, not the user's words): base-race-check.sh landed on main in e006bfa. Code gate round 2 (non-blocking): paths() splits a filename containing a newline into two bogus paths that read as equal on both sides (fail-open for that name); lines near 216 and 372 pass each path as a git pathspec, so glob characters match as a pattern (the literal pathspec magic would be stricter). tests/smart-test-go-nested-module.test.sh fails 4 of 6 (passed=2 failed=4) identically on main; root cause not yet investigated.

## Phase syllabus
- [ ] Phase 1: Failing regression tests
  - [x] 1.1: base-race-check newline and glob-name fixtures          (lane 1)
  - [x] 1.2: smart-test file-stdout-broken go wrapper fixture         (lane 2)
- [ ] Phase 2: Fixes
  - [x] 2.1: base-race-check fails closed on newline path names       (lane 1, after: 1.1)
  - [x] 2.2: base-race-check passes paths as literal pathspecs        (lane 1, after: 2.1)
  - [x] 2.3: smart-test go probe matches how go is actually invoked    (lane 2, after: 1.2)
- [ ] Phase 3: Verify
  - [x] 3.1: Full affected suites green                               (after: 2.2, 2.3)

## Goal & scope

Two unrelated defects in the agentic repo, fixed in one run. The run lands through `.claude/skills/push-main`, a squash plus a direct push to `main`. There is no PR.

**Defect A: `agent-agnostic/hooks/base-race-check.sh`** (landed in e006bfa).
1. `paths()` (line 71) reads `git diff --no-renames --name-only -z A B | tr '\0' '\n'`. A path containing a newline therefore becomes two bogus paths. Both resolve to `absent` in `blob()`, so they compare equal and the check fails open. Reproduced in a scratch repo by the planner, using the fixture helpers of `tests/base-race-check-paths.test.sh`:
   - `scan`: the branch edits `lib/weird<NL>name.ts` after the reviewed head. Result is rc=0 `CLEAN`. The ASCII control in the same fixture gives rc=3 `INELIGIBLE: branch changed since reviewed head`.
   - `covers`: a race merge that also edits `lib/a<NL>b.txt` gives rc=0 `COVERED: race`. It should be `NOT-COVERED`.
   - `lane-merge`: a tampered branch-side `src/a<NL>b.txt` gives rc=0 `OK: race merge verified`. So does a reverted incoming `src/a<NL>b.txt`. Both should `FAIL`.
2. Lines 216 (`scan`, SYMBOL-CANDIDATE) and 372 (`lane-merge`, changelog-entry check) pass each path as a plain pathspec, so glob characters match as patterns. Reproduced:
   - `scan`: incoming edits to `lib/x*.ts` and `lib/xa.ts` produce two `SYMBOL-CANDIDATE: lib/x*.ts` lines. One of them is `lib/xa.ts`'s hunk.
   - `lane-merge`: the changelog `pkg*/changelog.md` beside `pkgA/changelog.md` gives rc=1 `FAIL: branch changelog entry dropped pkg*/changelog.md: - branch A only`. That line belongs to `pkgA`'s changelog, so this is a false FAIL.
   - Those two lines are the only pathspec call sites in the file. `grep -n -e '-- "'` hits only 216 and 372; the other `-- "` hits are `basename`/`dirname`/`realpath` option terminators. `blob()` and `g show "$M:$p"` use `rev:path`, which is literal already.

**Defect B: `tests/smart-test-go-nested-module.test.sh` fails 4 of 6.** The cause was diagnosed during planning and is established:
- `go` on PATH is `/snap/bin/go`, a symlink to `/usr/bin/snap`: the go snap 1.27.4, classic. When its stdout or stderr is an inherited **regular file**, the AppArmor profile `/usr/lib/snapd/snap-confine` denies `file_inherit`. The kernel audit log shows `apparmor="DENIED" operation="file_inherit" profile="/usr/lib/snapd/snap-confine" name="/tmp/.../f3.txt"`. The wrapper then exits silently, with no output: rc=0 for `go version` and rc=1 for `go test`. Into a pipe (`$(...)`, `| cat`) it works normally.
- `smart-test.sh`'s `ensure_working_go_on_path` (lines 39-68) exists precisely to detect "a `go` on PATH that silently no-ops … (e.g. a broken snap wrapper)" (its own comment, lines 34-38). It probes with `out=$(go version 2>/dev/null)`, which is a pipe, so it judges the wrapper healthy and never reaches its working fallback `/snap/go/current/bin/go`. (`/snap/go/current/bin/go version` → `go1.27.4` writes normally to a file.)
- `run_contained` (lines 340-377) then runs `go test` with stdout and stderr redirected to an `mktemp` regular file. The wrapper exits 1 with nothing captured: the observed `❌ Tests failed … (no output captured)`. Cases 01, 02, 04 and 05 expect success, so they fail. Case 03 expects failure and passes by accident. Case 06 uses its own fake `go`.
- Confirmed: `PATH="/snap/go/current/bin:$PATH" bash tests/smart-test-go-nested-module.test.sh` gives `passed=6 failed=0`.
- **Verdict:** the hook is broken against an environmental condition it explicitly claims to handle. The test is not stale. The AppArmor policy is outside the repo and is not changed. The fix makes the probe exercise the same output condition the hook later uses. The test is not weakened.

**In scope:** the four files named in the file scopes below, plus the documenter's changelog entry at Record.

**Out of scope:**
- NUL-safe rewrite of base-race-check's set handling (see D1).
- Any change to `run_contained`, other languages' runners, or `smart-lint.sh`.
- Installing the fixed hooks into `~/.claude/hooks/` (sync-install). Those are separate copies, not symlinks: `ls -la ~/.claude/hooks/smart-test.sh` shows a regular file.
- AppArmor or snap configuration.

## Stack & MAJOR versions

The repo has no package manifest or lockfile. Its root holds only `agent-agnostic/`, `agent-specific/`, `tool-based/`, `tests/`, `docs/`, `scripts/` and `project-plans/`. So the stack is observed from the tools themselves:
- **Bash 5.1.16** (`bash --version`). All hooks and tests are `#!/usr/bin/env bash` with `set -uo pipefail` (`base-race-check.sh:3`, `base-race-check-paths.test.sh:4`).
- **git 2.34.1** (`git --version`). It supports `:(literal)` pathspec magic: verified, `git diff --name-only -- ':(literal)x*.ts'` returns only `x*.ts`, while the bare pathspec also returns `xa.ts`.
- **Go:** not a project dependency. It is only a fixture tool for the smart-test suites. The local toolchain is the go snap 1.27.4 (classic), and `/usr/local/go`, `/usr/lib/go` are 1.22.0.

## Conventions to enforce

- Test suites are standalone bash scripts in `tests/`. They use `pass`/`fail` counters, `mktemp -d` scratch dirs cleaned by an EXIT trap, an isolated `HOME`, `GIT_CONFIG_NOSYSTEM=1` and fixed author/committer env vars. They end with a totals line and a nonzero exit on failure. Pattern sources: `tests/base-race-check-paths.test.sh:9-35`, `tests/smart-test-go-nested-module.test.sh:9-23`.
- Extend the existing suites. Do not add new test files, which keeps the file scope tight.
- Keep comments minimal (`minimal-code-comments`): no banners, and no per-test rationale beyond a one-line `# ---` case header like the neighbours.
- Use separate output tokens and no new output protocol. Keep the existing line formats `INELIGIBLE: <reason>`, `NOT-COVERED: <reason>` and `FAIL: <reason>`: `do_record` parses `INELIGIBLE:` reasons (`base-race-check.sh:263`) and the review-race skill consumes scan output.
- Fail closed means the subcommand's existing "not safe" outcome: `scan` → exit 3 `INELIGIBLE`, `covers` → exit 1 `NOT-COVERED`, `lane-merge` → exit 1 `FAIL`. It never means a new exit code.
- Fix the defect, not the neighbourhood (plan-bugfix). Delete replaced code. Add no compatibility shims.
- Shell discipline: assert on output content, not exit status alone. Name every path in `git add`.
- No attribution trailers of any kind: no `Co-Authored-By`, no `Claude-Session`, no session URL in any commit.

## Phase 1: Failing regression tests

### 1.1: base-race-check newline and glob-name fixtures
- **File scope:** `tests/base-race-check-paths.test.sh` only.
- **Pattern to follow:** the file's own helpers `init_fx`, `edit`, `cl_append`, `cl_prepend`, `on_main`, `review_now`, `run_scan`, `expect_scan`, `tree_fx`, `covers_fx`, `lm_fx`, `lm_run`. They already handle odd names. `printf > "$R/$1"` and `git add -- "$1"` work with a newline in the name, as verified in the planner's probe. Define `NL=$'…\n…'` names next to `CAFE`/`QUOTED`/`SPACED`. Add a `pkg*` / `pkgA` changelog fixture modelled on `lm_fx`. `lm_fx` hard-codes `docs/changelog.md`, so add a small sibling builder rather than editing `lm_fx`.
- **Cases.** Each must be observed RED against the unfixed script before any 2.x subphase. "Pre-fix" is what the planner observed, except where marked reasoned.
  1. `scan`, tree check: `tree_fx "lib/weird<NL>name.ts"`. Expect rc=3 and the status line `INELIGIBLE: path name contains a newline`. Pre-fix: rc=0 `CLEAN`.
  2. `scan`, incoming newline name: the branch edits `src/a.ts` + `cl_append`, review, then `on_main` adds `lib/n<NL>l.ts` + `cl_prepend`. Expect rc=3 and `INELIGIBLE: path name contains a newline`. Pre-fix (reasoned, not run): rc=2 `HIT: R2 l.ts`, a bogus path.
  3. `covers`: `covers_fx "lib/a<NL>b.txt"`. Expect rc=1 and a first line starting `NOT-COVERED:`. Pre-fix: rc=0 `COVERED: race`.
  4. `lane-merge`, tampered branch-side `src/a<NL>b.txt` (the existing loop's first shape). Expect rc=1 and an output line `FAIL: path name contains a newline`. Pre-fix: rc=0 `OK: …`.
  5. `lane-merge`, reverted incoming `src/a<NL>b.txt` (the loop's second shape). Same expectation as case 4. Pre-fix: rc=0 `OK: …`.
  6. `scan`, glob name: the branch edits `src/a.ts` + `cl_append`, review, then `on_main` edits `lib/x*.ts` and `lib/xa.ts` + `cl_prepend`. Expect rc=0 `CLEAN`, exactly one `SYMBOL-CANDIDATE: lib/x*.ts ` line, and exactly one `SYMBOL-CANDIDATE: lib/xa.ts ` line. Pre-fix: two `lib/x*.ts` lines.
  7. `lane-merge`, glob changelog: the base moves `pkg*/changelog.md`; the parent adds an entry to both `pkg*/changelog.md` and `pkgA/changelog.md`; the child merges and resolves only `pkg*/changelog.md`; the exit report claims `` `pkg*/changelog.md` ``. Expect rc=0 and `OK: race merge verified (1 changelog resolutions)`. Pre-fix: rc=1 `FAIL: branch changelog entry dropped pkg*/changelog.md: - branch A only`.
- **Acceptance:**
  - All seven cases are present, and cases 1-7 FAIL against the current script. The builder records the red run's output in the contract/exit report.
  - The 18 existing cases still pass.
- **Test oracle:** `new contract tests`.

### 1.2: smart-test file-stdout-broken go wrapper fixture
- **File scope:** `tests/smart-test-go-nested-module.test.sh` only. Add case `07`.
- **Pattern to follow:** case 06 (lines 123-139): a fake `go` in a `fakebin` on `PATH`, recording `$PWD|$*` to a `calls.log`.
- **Fixture:**
  - **Broken fake `go` on PATH.** It emulates the snap wrapper. It appends its args to a calls log. Then, if its stdout is a regular file (`[ -f /dev/stdout ]`), it exits silently: 0 for `version`, 1 otherwise. Otherwise it prints `go version fake-wrapper` for `version`, and for anything else exits 1 with a message.
  - **Isolated `HOME`** holding a **working fake** at `$HOME/go/bin/go`. That is one of the hook's hard-coded fallback candidates (`smart-test.sh:53`), so a working fallback always exists even on machines without `/snap/go` or `/usr/local/go`. It prints `go version fake-good` for `version` and exits 0 printing `ok` for `test`, writing to whatever fd it is given.
  - Earlier candidates (`/snap/go/current/bin/go`, `/usr/local/go/bin/go`) may win on a given machine. That is acceptable: the assertions do not depend on which working fallback is chosen.
  - Run the hook on a `solo_test.go` in a git-initialised dir with no `go.mod`, the same shape as case 05.
- **Acceptance:**
  - The hook exits 0 and stderr contains `Tests passed in`.
  - The broken fake's calls log contains no invocation whose args start with `test`. It may contain `version` probes.
  - Pre-fix this is RED. The pipe probe accepts the broken fake, `run_contained` runs `go test` into a file, and it exits 1 silently. That is the identical mechanism to the real failure.
  - Case 07 must not be inside the suite's `go`-missing SKIP path in a way that hides it. It runs whenever the suite runs. The existing guard at lines 25-28 stays as is.
- **Test oracle:** `new contract tests`.

## Phase 2: Fixes

### 2.1: base-race-check fails closed on newline path names
- **File scope:** `agent-agnostic/hooks/base-race-check.sh` only.
- **Change:**
  - `paths()` detects a newline inside any NUL-terminated record of the `-z` output and returns nonzero with no output. In `--name-only -z` output the only newlines are inside names. Verified: `git diff --name-only -z | tr -cd '\n' | wc -c` gives 1 for a diff containing `src/a<NL>b`, and 0 otherwise.
  - Every caller then fails closed with the reason text `path name contains a newline`:
    - `scan_run`: the `Bc`/`In` computation (line 125) and the `paths "$H" HEAD` here-string (line 146). The four header lines are still printed first, since `do_record` parses them. Then `INELIGIBLE: path name contains a newline`, return 3.
    - `tree_ok`: line 93's `mb` gets the same `|| return 1` lines 91-92 already have.
    - `do_lane_merge`: lines 341 and 343, and the process substitution at line 383, whose status is currently lost and must be captured before the loop. Each emits `FAIL: path name contains a newline` and exits 1.
    - `covers` reaches `paths()` only via `tree_ok`, so it inherits `NOT-COVERED` with its existing message.
  - The `git status --porcelain` loop at line 331 already fails closed: porcelain quotes a newline name, and it reports `UNCOMMITTED`. It is left unchanged.
- **Why fail closed rather than NUL-safe end to end** (decided from the code, see D1): every set in the script is a newline-joined string, compared via `grep -Fx`, `comm` and `while read` over here-strings. The script's own outputs (`HIT: R1 <path>`, `SYMBOL-CANDIDATE: <path> …`, race-review bullets) are line protocols, so a newline name could not be reported faithfully even if the internals carried it. Failing closed only costs the quick path, and the full review path then runs.
- **Acceptance:** 1.1 cases 1-5 go green. All existing base-race-check suites stay green.
- **Test oracle:** `existing suite` (plus 1.1).

### 2.2: base-race-check passes paths as literal pathspecs
- **File scope:** `agent-agnostic/hooks/base-race-check.sh` only. It is serial after 2.1 because the file is the same.
- **Change:** line 216 `-- "$p"` becomes `-- ":(literal)$p"`, and line 372 likewise. Per-call magic is preferred over a global `--literal-pathspecs` so that no other git call changes meaning. This also stops a name starting with `:` from being parsed as pathspec magic.
- **Acceptance:** 1.1 cases 6-7 go green, and all base-race-check suites stay green.
- **Test oracle:** `existing suite` (plus 1.1).

### 2.3: smart-test go probe matches how go is actually invoked
- **File scope:** `agent-agnostic/hooks/smart-test.sh` only, function `ensure_working_go_on_path` (lines 39-68).
- **Change:**
  - Probe the PATH `go` and each fallback candidate by running `version` with stdout and stderr redirected to an `mktemp` regular file, then reading that file back. That is the same output condition `run_contained` uses (`smart-test.sh:350-354`).
  - Accept a candidate only if the file content starts with `go version`. Remove the temp file.
  - Keep the candidate list, the PATH-prepend and the warning unchanged. Replace the pipe probe; do not keep both.
- **Rejected alternatives** (listed in D2 for the gate):
  - (b) Special-case `/snap/bin/go` → `/snap/go/current/bin/go`. That is snap-specific, and it misses any other wrapper with the same fd behaviour.
  - (c) Make `run_contained` capture through a pipe. That changes the timeout and containment path for every language, which is the neighbourhood, not the defect.
- **Acceptance:**
  - 1.2 case 07 goes green.
  - `tests/smart-test-go-nested-module.test.sh` reports `passed=7 failed=0` on this machine with the unmodified PATH (`/snap/bin/go` first).
  - The other smart-test suites stay green.
- **Test oracle:** `existing suite` (plus 1.2).

## Phase 3: Verify

### 3.1: Full affected suites green
- **File scope:** none. Read-only.
- **Run:** every `tests/base-race-check-*.test.sh` and `tests/smart-test-*.test.sh`, plus `tests/validate-report-race.test.sh` and `tests/hook-registrations.test.sh`.
- **Baseline before this run** (observed by the planner on the worktree at e006bfa):
  - covers 15/0, lane-merge 13/0, paths 18/0, record 98/0, roundtrip 38/0, scan 115/0.
  - smart-test process-cleanup 6/0, related 5/0, role-scope 7/0, timeout 6/0.
  - go-nested-module 2/4.
- **Acceptance:** every suite has zero failures. paths reports 25 passed, go-nested-module reports 7 passed, and the rest match the baseline counts. Assert on the totals line content, not the exit status alone.
- **Test oracle:** `existing suite`.

## Risks, open questions, decision points

- **D1 (decided from the code, the gate may challenge it): fail closed versus NUL-safe end to end for newline names.**
  - Chosen: fail closed (2.1).
  - NUL-safe would mean rewriting every set representation and comparison in the script. It still could not emit a faithful line-protocol output for such a name.
  - Cost of the choice: a change that touches a newline-named file never gets the quick race path and always takes the full PR gate. That is the safe direction, and such names are rare.
- **D2 (decided, listed for visibility): the probe fix shape for smart-test.** Chosen: (a) a regular-file probe. (b) and (c) are rejected in 2.3. Choosing (c) would be a scope expansion and would need its own run.
- **Risk: the user's live hooks keep both bugs until installed.** `~/.claude/hooks/smart-test.sh` and `~/.claude/hooks/base-race-check.sh` are separate copies, not symlinks. Syncing them is out of this plan's scope. The user should run the repo's sync-install after landing.
- **Risk: concurrent run `dae-spec-md` (Record stage) may land first.**
  - Its branch diff touches no file in this plan's code scope. Its changed files include `docs/changelog`, `docs/architecture.md`, `docs/conventions.md`, several hooks (`mark-spec.sh`, `parent-tree-guard.sh`, `plan-lifecycle.sh`, `scope-writes.sh`) and tests, but neither `base-race-check.sh`, `smart-test.sh`, nor the two test files here.
  - The only shared touchpoint is `docs/changelog` at Record. It is a changelog-only conflict, which the race-check flow is built to resolve.
- **Risk: environment-specific reproduction.**
  - The real failure needs the go snap plus this AppArmor profile, so on other machines go-nested-module 01-05 already pass before the fix.
  - Case 07 is the hermetic regression: it reproduces the mechanism with a fake, independent of the machine.
  - The fake uses `[ -f /dev/stdout ]`, which assumes Linux `/dev/stdout`. The repo's hooks and tests already assume GNU/Linux tooling (for example `sed -i` in `base-race-check-paths.test.sh:88`).
- **Assumption (unverified): no other hook probes `go` through a pipe and then runs it into a file.** A grep for `ensure_working_go_on_path` and `go version` across `*.sh` hits only `smart-test.sh` and its test. `smart-lint.sh`'s own go invocations were not audited. They are a follow-up candidate if the gate wants it, not in scope.
- **Follow-up candidate (not in scope):** the "Killed … sleep "$timeout"" job-control notice that `run_contained` prints on stderr when it reaps its watchdog (`smart-test.sh:370`/`342` in the observed output) is noise unrelated to this defect.

## Skill mapping

- **planner** (this plan) → **review-plan** gate.
- **builder**, lane 1 (1.1 → 2.1 → 2.2): a contract-tester writes 1.1 and the coder implements 2.1 and 2.2.
- **builder**, lane 2 (1.2 → 2.3): a contract-tester writes 1.2 and the coder implements 2.3.
- Lanes 1 and 2 have disjoint file scopes and no `after:` edge between them, so they may run concurrently.
- **3.1:** run by the orchestrator or review-code after both lanes merge back.
- **review-code**: the code gate.
- **documenter** → `document-local`: the changelog entry, and docs pages if the documenter finds the newline/ineligible behaviour or the go-probe behaviour documented (candidates: `docs/known-issues.md`, `docs/conventions.md` near line 165).
- **push-main** (`.claude/skills/push-main`): squash plus a direct push to `main`. There is no PR.
