# Plan: parent-tree-guard ignores files that were dirty before a scratch marker

> [!WARNING]
> Subphases that edit hook scripts:
> - **2.1** — `agent-agnostic/hooks/dae-run-detect.sh` (sourced by `parent-tree-guard.sh`, `scope-writes.sh`, `workflow-diff-check.sh`) and `agent-agnostic/hooks/resolve-scratch.sh`
> - **2.2** — `agent-agnostic/hooks/parent-tree-guard.sh` (wired PostToolUse on Bash and as a Stop hook in `agent-specific/claude/settings.json:257,272,324` and `agent-specific/antigravity/hooks.json:144,163,198`)

## Phase syllabus
- [ ] Phase 1: Reproduce
  - [x] 1.1: Failing regression cases for the pre-existing-file false alarm
- [ ] Phase 2: Fix
  - [x] 2.1: Shared hash/path helpers and the baseline written at marker seed (after: 1.1)
  - [x] 2.2: Guard skips baseline entries in the scratch role (after: 2.1)
- [ ] Phase 3: Verify
  - [x] 3.1: Affected suites green (after: 2.2)

## Goal & scope

Spec: `parent-tree-guard-baseline-12-17-26.spec.md` (S1-S5).

The defect, observed 12-17-26: a `ship: chat` report run called `resolve-scratch.sh` from the agentic main checkout. That seeded `<main>/.artifacts/progress-log.md` (`resolve-scratch.sh:170-183`). `dae_main_marker` (`dae-run-detect.sh`, last function) then makes `find_parent_worktree` treat the main checkout as a marked root (`parent-tree-guard.sh:74`), and `resolve_role` gives it role `scratch` (`parent-tree-guard.sh:112-115`). `scan_root` reads `git status --porcelain -uall` (`:282`) and flags every dirty path outside `.artifacts/` (`role_allows`, `:171-175`). The guard has no idea which paths were already dirty when the marker appeared. So ten untracked `pixel-art/hero/*.png|*.gif` files from 12-16-26 blocked every Bash call and every Stop in every session whose cwd was the main checkout.

How those files got there (12-17-26 incident, as established by the coordinator session): they were most likely test output. They show a stripe test pattern and match the "hero" test project name. They were rendered while a shell sat in the main checkout. They were never committed on any branch. The guard saw them because the scratch marker made it judge the main checkout's own working tree, not a worktree.

In scope:
- At marker creation, `resolve-scratch.sh` records a baseline of every dirty path (path plus content hash).
- In the `scratch` role, the guard skips a path whose current hash equals its baseline entry. Anything new or changed since the seed is still denied.
- `--release` removes the baseline together with the marker.

Out of scope:
- The pixel-art workbench (the second ask entry). The user asked for it as a separate PR, after this one.
- Owner scoping: whether a session that is not the scratch run should be judged by its marker at all. Deferred at the gate (D1).
- `scope-writes.sh`. Its scratch rule judges the target of a Write/Edit, not pre-existing files, so it never had this defect. It does still deny other sessions' writes outside `.artifacts/` while a run is live. That is D1 too.
- The Antigravity port needs no separate change. It runs the same `agent-agnostic` guard through `agy-hook-adapter.sh` (`agent-specific/antigravity/hooks.json:144,163,198`). `agent-specific/antigravity/hooks/` holds no copy of either script (listed 12-17-26).

## Stack & MAJOR versions

- Bash 5.1.16 (`bash --version`), git 2.34.1 (`git --version`), observed on this machine. The repo has no manifest for its shell hooks. `--path-format=absolute`, which the scripts already use, needs git 2.31 or later.
- `sha256sum` (GNU coreutils), already used by `parent-tree-guard.sh:205-207`.

## Conventions to enforce

- Shared run-detection helpers live in `agent-agnostic/hooks/dae-run-detect.sh`, which the hooks source (`parent-tree-guard.sh:66`, `scope-writes.sh:30`). Never write a second copy of hash or path-parse logic.
- Hooks fail open on their own errors (`parent-tree-guard.sh:27-30`). A missing, unreadable, symlinked, or post-seed-modified baseline falls back to the old full judgment, so the hook can only fail closed.
- `resolve-scratch.sh` marker work is never fatal (`:170-183`, `|| true`).
- Tests are blind contract tests in `tests/<name>.test.sh`: `mktemp -d` fixtures, pinned `HOME`, cleaned in a trap, run with `bash tests/<name>.test.sh` (see the headers of `tests/parent-tree-guard.test.sh` and `tests/resolve-scratch-marker.test.sh`).
- Minimal code comments (`minimal-code-comments`). Keep header comments factual and short.
- Never touch `/home/icarus64/repos/agentic/pixel-art/` or anything under `~/.claude` (`source-push-sync`). Reproduce only in temp fixtures.

## Phase 1: Reproduce

### 1.1: Failing regression cases for the pre-existing-file false alarm

- **File scope:** `tests/parent-tree-guard.test.sh` (new cases appended after the last case, `case81`), `tests/resolve-scratch-marker.test.sh` (new cases appended after case 12).
- **Baseline contract:** `resolve-scratch.sh` writes the baseline at exactly `<repo>/.artifacts/scratch-baseline`. `<repo>` is the main checkout root. The file has one line `<sha256> <absolute path>` per dirty path. The tests may use this path directly.
- **Specs:** S1, S2, S3, S4, S5
- **Test oracle:** new contract tests
- **Pattern:** case 25 in `tests/parent-tree-guard.test.sh` (`run_guard`, `git_init_repo`, `commit_all`). Cases 06-07 in `tests/resolve-scratch-marker.test.sh` (`run_release`).
- **Reproduction:** in a fresh `git init` fixture with a commit, a committed `.gitignore` holding `.artifacts/`, and a tracked file:
  1. Create an untracked `art/hero.png` and modify the tracked file. Do this BEFORE the marker exists.
  2. Run the real `agent-agnostic/hooks/resolve-scratch.sh --slug t --root <empty-settings-fixture>` from the fixture. Pin `HOME` and unset `CLAUDE_SCRATCH_DIR` and `XDG_CACHE_HOME`, as the marker suite does.
  3. Run the guard from the fixture with `{"cwd":..., "tool_name":"Bash"}`, then with a Stop payload (`{"cwd":..., "hook_event_name":"Stop"}`).
  - Observed now: exit 2, `DENIED — product file changed ... art/hero.png`.
  - Expected: exit 0.
  The marker must come from the real script, not a hand-written file ("test the key, not the lock").
- **Cases:**
  - (a) S1: both payloads exit 0 with only pre-seed dirt present.
  - (b) S2: after the seed, add a new untracked file. Exit 2, and stderr names only the new file.
  - (c) S2: after the seed, edit `art/hero.png` again. Exit 2, and stderr names it.
  - (d) S2: after the seed, modify a tracked file that was clean. Exit 2.
  - (e) S3: first assert exit 0 right after the seed. That part is red against the current tree. Then append a line to `<repo>/.artifacts/scratch-baseline`, which makes its mtime newer than the marker's. Assert the guard flags `art/hero.png` again (exit 2).
  - (f) S4: a second `resolve-scratch.sh` call while the marker exists does not change the baseline (bytes identical).
  - (g) S4: in the marker suite, one run then `--release` removes both the marker and the baseline. Two runs: the first release keeps both, the second removes both.
  - (h) S1 positive control: a fixture whose marker is hand-written, with no baseline, still gets exit 2 for pre-existing dirt. This proves cases (a)-(e) depend on the baseline and not on some other path.
  Black-box only: the tests never read the implementation source (suite convention).
- **Acceptance:** these fail against the current tree (record the red run): case (a); cases (b), (c) and (d) where they assert stderr names only the new path; the exit-0 step of (e); case (f); case (g). Case (h) passes now and stays green.
- **Test approach:** `bash tests/parent-tree-guard.test.sh` and `bash tests/resolve-scratch-marker.test.sh`. Record the red output in the exit report.

## Phase 2: Fix

### 2.1: Shared hash/path helpers and the baseline written at marker seed

- **File scope:** `agent-agnostic/hooks/dae-run-detect.sh`, `agent-agnostic/hooks/resolve-scratch.sh`, `agent-agnostic/hooks/parent-tree-guard.sh` (only to delete its local `content_hash` and the inline porcelain-path parse in favour of the shared helpers. No behaviour change in this subphase).
- **Specs:** S1, S4
- **Pattern:** `content_hash` (`parent-tree-guard.sh:203-211`) and the porcelain-line path parse in `scan_root` (`:286-297`: drop `XY `, take the rename target after ` -> `, strip surrounding quotes, `realpath -m` against the root). Move both into `dae-run-detect.sh` as `dae_content_hash <path>` and `dae_porcelain_abs <root> <porcelain-line>`. The guard and `resolve-scratch.sh` then compute byte-identical `<hash> <abs>` pairs. The marker-seed block in `resolve-scratch.sh:170-183`.
- **Change:**
  - `resolve-scratch.sh` sources `dae-run-detect.sh`.
  - Only in the branch that CREATES the marker (`[ ! -e "$marker_log" ]`), write the baseline FIRST, then the marker. The baseline goes at `<repo_root>/.artifacts/scratch-baseline`. It has one line `<hash> <abs>` per entry of `git -C "$repo_root" -c core.quotePath=false status --porcelain -uall`. Writing it before the marker gives it an mtime at or before the marker's.
  - `release_scratch` removes `scratch-baseline` (regular file only, never a symlink) in the same place it removes the marker (`:87-91`), and only when it removes the marker.
  - Update the header comment in one or two lines.
  - `dae-run-detect.sh` gains the two functions and nothing else.
  - The guard replaces its local copies with calls to them.
  - Delete the stale comment at `parent-tree-guard.sh:64-65` ("copied verbatim between scope-writes.sh and parent-tree-guard.sh"). Both scripts source `dae-run-detect.sh`.
- **Acceptance:**
  - 1.1 cases (f) and (g) pass.
  - Every existing case in `tests/parent-tree-guard.test.sh` still passes (proves the helper move changed nothing).
  - `bash -n` is clean on all three files.
  - A seed outside a git repo (rung 3) writes no baseline.
- **Test approach:** existing suite plus 1.1 cases. Run `bash tests/resolve-scratch-marker.test.sh`, `bash tests/resolve-scratch.test.sh`, `bash tests/parent-tree-guard.test.sh`.

### 2.2: Guard skips baseline entries in the scratch role

- **File scope:** `agent-agnostic/hooks/parent-tree-guard.sh`
- **Specs:** S1, S2, S3
- **Pattern:** the ledger lookup `ledger_verdict` (`:221-233`), an exact-line `grep -qxF` against a file under `artifacts_root`. `set_roots` (`:145-150`) for where the path variable goes.
- **Change:**
  - `set_roots` also sets `baseline="$artifacts_root/scratch-baseline"`.
  - In `scan_root`'s full mode, before `role_allows`, skip the path (`continue`) when all of these hold:
    - `role` is `scratch`;
    - `baseline` is a regular non-symlink file;
    - `baseline` is not newer than `$artifacts_root/progress-log.md` (`! [ "$baseline" -nt "$marker_log" ]`);
    - `grep -qxF -- "$(dae_content_hash "$marked/$path") $abs" "$baseline"`.
  - No other role reads the baseline.
  - Do not write to the baseline from the guard.
- **Acceptance:**
  - 1.1 cases (a)-(e) and (h) pass.
  - The full existing `tests/parent-tree-guard.test.sh` passes, including case 25. Its marker is hand-written with no baseline, so its offender assertion must still hold.
- **Test approach:** existing suite plus 1.1 cases. Run `bash tests/parent-tree-guard.test.sh`.

## Phase 3: Verify

> Shipped differently (2.1/2.2, rework after review round 1): the baseline is bound to the marker by a `baseline-sha256:` line in the marker, not by file age (S3 wording "newer than the marker" became "hash does not match the marker"). Empty and absent hashes are skipped, and the seeder removes a stale baseline first.

### 3.1: Affected suites green

- **File scope:** none (runs tests only).
- **Specs:** S5
- **Pattern:** `test-scope`: affected-only. The changed files are `dae-run-detect.sh`, `parent-tree-guard.sh` and `resolve-scratch.sh`. The suites that reach them were found by grepping `tests/` for the three names on 12-17-26.
- **Acceptance:** each of these exits 0:
  - `tests/parent-tree-guard.test.sh`
  - `tests/resolve-scratch-marker.test.sh`
  - `tests/resolve-scratch.test.sh`
  - `tests/report-middle-contract.test.sh`
  - `tests/agy-port.test.sh` (runs the guard through the Antigravity adapter)
  - `tests/workflow-diff-check.test.sh`, `tests/scope-writes.test.sh` and `tests/base-sync-docs-conflict.test.sh` (they source `dae-run-detect.sh`)
  - `tests/l6-role-escalation-e2e.test.sh`, `tests/mark-syllabus-guard-e2e.test.sh`, `tests/verify-scope-clean.test.sh` and `tests/builder-launch-guard.test.sh` (they name the guard)
  - `tests/hook-registrations.test.sh`
  Record each as `ran: bash tests/<f> @ <sha> -> pass|fail`.
- **Test approach:** existing suite.

## Risks, open questions, decision points

- **Gate decisions (12-17-26).** D1 is decided as defer. It is not built in this PR. It is not saved to `unfinished-items.md` yet: the user skipped the save/drop follow-up. The user's view, quoted in the spec, is that work happens in feature worktrees, so a scratch run blocking the main folder is acceptable. D2 is decided as content hash, as planned.
- **D1 — owner scoping (decided: defer).** The baseline fixes the observed incident. It does not stop a live scratch run's marker from blocking an unrelated session that dirties the main checkout DURING the run, through this guard and through `scope-writes.sh`.
  - (a) Defer (chosen). Saving it as an unfinished item is left to the user. It needs a run-owner identity that works on both tools. Claude Code exposes `CLAUDE_CODE_SESSION_ID` to Bash (observed) and `session_id` in hook payloads (`guard-run.sh:46`). Whether the Antigravity adapter supplies an equivalent is unverified.
  - (b) Claude-only binding: write the session id into the marker and judge only matching payloads. Antigravity would then either never be guarded or always be guarded. That breaks `tech-agnostic` parity.
- **D2 — hash vs mtime baseline (decided: hash).** Plan picks a content hash. An mtime test ("untracked file older than marker") is cheaper, but misses tracked files modified before the seed, and `cp -p`/`tar`/checkout can backdate a new file. Hashing cost is one `sha256sum` per dirty path at seed time and per skipped check. That is fine for a main checkout whose large dirs are gitignored. A checkout with huge untracked trees would pay it on every Bash call (unverified on a large tree).
- **Risk — baseline forgery.** The scratch role may write anywhere under `.artifacts/` (`scope-writes.sh:227-236`), so a scratch agent could append its own changes to the baseline. The mtime check (S3) makes a plain append fall back to full judgment. A deliberate `touch -d` still defeats it. The plans-ledger has the same exposure. Denying Write/Edit to `scratch-baseline` in `scope-writes.sh` is a follow-up candidate, not in this plan.
- **Risk — concurrent runs.** A second run reuses the first run's marker and baseline (S4). Dirt created between the two seeds is judged as the second run's change. Acceptable: the same behaviour as today, and narrower.
- **Assumption (unverified):** the Stop payload carries `cwd` the same way the Bash payload does. The guard already relies on this (`:59-60`, falls back to `$PWD`), and case (a) exercises both shapes.

## Skill mapping

- Execution: one `builder` lane (serial, one lane: 2.1 moves helpers the guard uses in 2.2, and both edit `parent-tree-guard.sh`). `contract-tester` writes 1.1 from this plan alone. `coder` does 2.1 and 2.2.
- Gates: `review-plan` (this plan), `review-code`, `review-pr`.
- Record: `documenter` → `document-local`. Update `agent-agnostic/hooks/README.md` and `docs/` pages that describe the scratch marker, plus a changelog entry. Add a `docs/known-issues.md` entry for D1 if it is deferred.

## Post-landing checks

- After merge and `sync-install.sh`, in a temp git repo with one untracked file, run `~/.claude/hooks/resolve-scratch.sh --slug check`. Then pipe `{"cwd":"<repo>","tool_name":"Bash"}` into `~/.claude/hooks/parent-tree-guard.sh` and expect exit 0. Then add a new file and expect exit 2. Release with `--release`. A failure becomes a `docs/known-issues.md` entry and a new bugfix ask.
