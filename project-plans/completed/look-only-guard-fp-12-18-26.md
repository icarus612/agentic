# Fix the look-only shell guard's false blocks in published runs

**Type:** `bugfix` · **Planner module:** `plan-bugfix` · **Spec:** `look-only-guard-fp-12-18-26.spec.md` (sibling; holds the ask of record and S1-S10).

**Supersedes:** nothing.

> [!WARNING]
> **Guard-hook edits.** One subphase edits a hook script and needs the user's authorization at the plan gate:
>
> - **2.1** edits `agent-agnostic/hooks/look-only-shell-guard.sh` (a `PreToolUse` guard on `Bash`, wired in `agent-specific/claude/settings.json`, `onFailure: block`).
>
> No subphase edits a `settings.json` `hooks` or `permissions` block. A mistake in 2.1 can refuse shell commands in any session that has a look-only run record; sessions with no record exit at the guard's first check and are unaffected.

**In plain words**

- A published look-only run (analyze, map or prove that opens a PR) can today not finish: the shell guard refuses the folder creation, loops and helper tools its own steps use, and the PR review cannot save its verdict file.
- After this fix, in published look-only runs only, the guard also allows: making folders and writing files inside the run's own working folder, making the review's record folder and writing its review file, `for` loops, `xargs` and `find -exec` when the command they run is itself allowed, and `awk` and `python3`.
- It still refuses writes to product files from the shell, deleting, moving or copying files, `bash`/`sh`, and installers. Chat look-only runs do not change at all.

## Phase syllabus

- [ ] Phase 1: Failing regression tests
  - [x] 1.1: Published look-only false blocks, plus controls that must stay denied
- [ ] Phase 2: Fix
  - [x] 2.1: Published allowances in the look-only shell guard        (after: 1.1)
- [ ] Phase 3: Verify
  - [x] 3.1: Affected-only test run                                   (after: 2.1)
- [ ] Phase 4: Record
  - [x] 4.1: Pipeline page, known issues and changelog                (after: 3.1)

## Goal & scope

**Goal.** A published look-only run can run its own pipeline end to end (explore or committee, record, draft PR, PR review with its verdict file, finalize) with no step refused by `look-only-shell-guard.sh`, while a look-only run still cannot change product files.

**In scope.**
- `look-only-shell-guard.sh`, published look-only mode only: write targets (`mkdir`, redirects, `tee`) in the run dir and the gate's plans-dir record folder; `for ... in` loops; `xargs` and `find -exec`/`-execdir` with the inner command judged; `awk` and `python3` (D1).
- Regression tests in `tests/look-only-shell-guard.test.sh` and `tests/dae-run-matrix.test.sh`.
- Docs at Record: `docs/pipeline.md`, `docs/known-issues.md`, `docs/changelog`.

**Out of scope.**
- `pr-ready-hygiene-guard.sh` and its false blocks on the word "ready": a separate later run (spec ask of record, second entry).
- Any trimming or redesign of dae or the type-binding layer; the complexity audit is separate.
- Look-only chat runs: no change (D2).
- `while`, `until`, `if`, `bash`, `sh`, `node` and other interpreters: not named in the ask.
- `report-verdict.sh` creating its own folder: not needed once `mkdir` of the record folder is allowed (see Risks, follow-up candidate).
- `scope-writes.sh`: Write and Edit already work in a published run's worktree under the role rules (`scope-writes.sh` lines 177-180 find the parent worktree before the record branch at 181-212).

**Not planned:** none. The live end-to-end proof of the ask's "every step ... without a refused step" needs the installed change, so it is a Post-landing check; S9 is its pre-merge proxy.

## Stack & MAJOR versions

- Bash hook script with an inline `python3` program (standard library only: `shlex`, `posixpath`, `re`, `json`), as `look-only-shell-guard.sh` is today. No package manifest covers `agent-agnostic/hooks/`.
- Tests are plain `tests/*.test.sh` Bash files (`docs/architecture.md`, "tests/ holds 88 contract-test files (plain Bash) — no test framework").
- No new tool or dependency.

## Conventions to enforce

- Edit only this repo, never `~/.claude/` (`.claude/rules/source-push-sync.md`).
- No rule keys off a type name; the guard judges by `MODE` and `SHIP` from the run record (`docs/pipeline.md` line 155).
- A guard denies with exit 2 and a stderr line that names itself and says what to do instead (existing messages in `look-only-shell-guard.sh` `main()`).
- Shared files under `agent-agnostic/` use neutral tool words; no new `CLAUDE_*` name under `agent-agnostic/` except through `resolve-config.sh`, which already takes the var as an argument (`tests/neutral-wording.test.sh`).
- Few code comments (`minimal-code-comments`).
- Builders run no tests; they list test files as `skipped:` and the orchestrator runs them (`test-scope`). `tests/look-only-shell-guard.test.sh` runs plainly, not in the sealed runner.
- If a guard or permission denies a builder's command, stop and report it; never reword around it.
- No attribution trailers of any kind in commits or PR text.
- This repo is public: no private project or session names, other repos' PR numbers, local home or temp paths, or user ids in code, tests, fixtures, docs or commits.

## What the code does today

All from `agent-agnostic/hooks/look-only-shell-guard.sh` at `43a8210`:

- The bash part reads the session's record and exports `LO_MODE`, `LO_TYPE`, `LO_SHIP`, `LO_SCRATCH` (from `SCRATCHDIR`) and `LO_RIGOR_UP`. It does not read `WORKTREE`, which `dae-run-record.sh` writes from `workflow-setup.sh`'s `RUNDIR:` line (`agent-specific/claude/hooks/dae-run-record.sh`, the `setup` action). A published run calls `workflow-setup.sh`, not `resolve-scratch.sh` (`agent-agnostic/skills/dae/report.md` line 17), so in a real published run `LO_SCRATCH` is empty.
- `redirect_ok()` allows only `/dev/null`, `/dev/stdout`, `/dev/stderr`, fd numbers, and an absolute literal path inside `ctx.scratch`. With no scratch, a published run can redirect nowhere; `tee` uses the same check.
- `INTERP` holds `python python3 perl node ruby bash sh zsh env xargs eval exec source .`; every one is denied in both modes.
- `mkdir` and `awk` are on no list, so they fall to "'X' is not on the read-only list".
- `for` is the first word of its segment after `;` splitting, so it is denied the same way; `do` and `done` would be too.
- `find` denies any of `FIND_BAD`, which includes `-exec` and `-execdir`.
- `Ctx.published` already widens `git`, `gh` and installed dae scripts (`is_install_script`), so `~/.claude/hooks/report-verdict.sh` is already allowed; it failed in the audit run only because its folder did not exist (`report-verdict.sh` writes `"$file"` without creating its parent).
- The product-file guard for a published look-only run is the PR gate's "nothing outside `<docs-root>/reports/` may have changed" boundary (`agent-agnostic/skills/dae/report.md` line 43), plus `parent-tree-guard.sh`'s `scan_run_repo`, which flags main-checkout changes for any recorded run, look-only included (`parent-tree-guard.sh` lines 453-489). The shell list in published mode is already not a product-file barrier, since any `git` command is allowed there (`docs/known-issues.md`, "Published look-only runs are wide").

## Phase 1: Failing regression tests

### 1.1: Published look-only false blocks, plus controls that must stay denied

- **File scope:** `tests/look-only-shell-guard.test.sh`, `tests/dae-run-matrix.test.sh`.
- **Specs:** S1, S2, S3, S4, S5, S6, S7, S8, S9.
- **Pattern to follow:** the existing `ok`/`no` case tables and `mk_record` in `tests/look-only-shell-guard.test.sh`; `check_row`, `record` and `expect` in `tests/dae-run-matrix.test.sh`.
- **Reproduction (observed red before 2.1):** pipe a Bash payload with a published look-only record into the guard. `mkdir -p <wt>/.artifacts/committees/explore` today exits 2 with "'mkdir' is not on the read-only list"; expected exit 0. The same holds for every allowed case below.
- **Acceptance criteria:**
  - `tests/look-only-shell-guard.test.sh`: add a record `pubwt` (`TYPE=analyze`, `MODE=look-only`, `SHIP=publish`, `WORKTREE=<test worktree dir>`, no `SCRATCHDIR`), matching what a real published run records. All paths are made up under the test's own temp root.
  - Allowed under `pubwt` (S1-S6, S9):
    - `mkdir -p <wt>/.artifacts/committees/explore`, `mkdir <wt>/.artifacts/x`;
    - `mkdir -p <wt>/project-plans/audit-12-18-26`;
    - `echo x > <wt>/.artifacts/notes.md`, `tee -a <wt>/.artifacts/notes.md`;
    - `cat >> <wt>/project-plans/audit-12-18-26/pr-review.md <<'E'` with a body line and `E`;
    - `for f in a b; do wc -l "$f"; done`, and a loop whose body is a pipeline of allowed commands;
    - `ls | xargs wc -l`, `ls | xargs -n 1 grep -l x`, `ls | xargs`;
    - `find . -name '*.sh' -exec grep -l x {} \;`, `find . -type f -exec wc -l {} +`, `find . -execdir cat {} \;`;
    - `awk '{print $1}' f`, `python3 -c 'print(1)'`, `python3 - <<'E'` with a body and `E`;
    - `$HOME/.claude/hooks/report-verdict.sh <wt>/project-plans/audit-12-18-26/pr-review.md ready proceed 0 2`.
  - Denied under `pubwt` (S1, S2, S3, S4, S5, S7):
    - `mkdir <wt>/src`, `mkdir <pad>/x`, `mkdir -p <wt>/project-plans/a/b`, `mkdir <wt>/project-plans`;
    - `echo x > <wt>/f`, `echo x > <wt>/project-plans/audit-12-18-26/plan.md`, `tee <wt>/f`;
    - `for f in a; do rm "$f"; done`, `while true; do ls; done`, `if true; then ls; fi`;
    - `ls | xargs rm`, `ls | xargs sh -c x`;
    - `find . -exec rm {} \;`, `find . -delete`, `find . -ok cat {} \;`, `find . -fprint out`;
    - `find . -exec cat {} \; -delete`, `find . -exec cat {} + -delete` (the `FIND_BAD` scan still covers every argument after a `+`-ended `-exec`);
    - known limit, documented by a test: `find . -exec cat {} \; -print` is denied, because `\;` ends the segment and `-print` is then judged as a command word.
    - `bash -c ls`, `cat f | sh`, `env git log`, `rm -rf x`, `cp f g`, `mv f g`, `touch x`, `sed -i 's/a/b/' f`, `pnpm install`.
  - Change existing published cases to match the new contract, and nothing else: "published deny names its type" uses `bash -c ls` instead of `python3 -c 1`; `python3 -c 1` leaves `PUB_DENIED`. Every chat-record case keeps its result (S8).
  - Chat controls (S8): under the existing `chat` record, `mkdir -p <scratch>/x`, `for f in a; do ls; done`, `ls | xargs wc -l`, `find . -exec cat {} \;`, `awk '{print}' f` and `python3 -c 1` are all denied.
  - `tests/dae-run-matrix.test.sh`: for look-only rows with ship `publish`, record a `workflow-setup.sh` call through the real recorder whose output carries `RUNDIR: <row worktree>/.artifacts`, then expect `mkdir -p <row worktree>/.artifacts/committees/explore` and `python3 -c 'print(1)'` exit 0 and `echo hi > <row worktree>/f` exit 2. Look-only `chat` rows keep "denies python3" and gain "denies mkdir in SCRATCHDIR" (S8, D2).
  - Positive control: the matrix's existing `positive control` line still passes, and at least one published look-only row exists (assert the count of published look-only rows is at least 1).
- **Test approach:** run both files once against the unchanged guard and confirm the new allowed cases FAIL and every control already passes; record the red run.
- **Test oracle:** `new contract tests` (written by `contract-tester` from this block alone).

## Phase 2: Fix

### 2.1: Published allowances in the look-only shell guard

- **File scope:** `agent-agnostic/hooks/look-only-shell-guard.sh`.
- **Specs:** S1, S2, S3, S4, S5, S6, S7, S8, S9.
- **Pattern to follow:** the existing `Ctx.published` branches (`check_git` early return, the `gh` and `is_install_script` checks); `redirect_ok` for path checks; `resolve_root_dir` in `agent-agnostic/hooks/scope-writes.sh` (lines 98-106) for resolving the plans dir against a root.
- **Acceptance criteria:**
  - Bash part: read `WORKTREE` from the record into `LO_WORKTREE`. Only when `SHIP=publish` and `WORKTREE` is set, resolve `LO_PLANS` with `resolve-config.sh CLAUDE_PROJECT_PLANS_DIR --default /project-plans/ --root "$WORKTREE"`, normalized as `resolve_root_dir` does. A failed resolve falls back to the default. Chat runs make no new call.
  - Write targets, published only. One helper judges every `mkdir` target, redirect target and `tee` target. A target is a literal path (no `$`, glob, brace, `~` or substitution). A relative target resolves against the payload `cwd`. After `realpath`, it must be one of:
    - inside the scratch folder (unchanged rule);
    - inside `<LO_WORKTREE>/.artifacts/`;
    - for `mkdir` only, a record folder directly under `<LO_PLANS>` (never `<LO_PLANS>` itself, matching S1);
    - for a redirect or `tee` only, a file named `*-review.md` whose parent is a direct child folder of `<LO_PLANS>`.
  - `mkdir` accepts only `-p`, `-v`, `--parents`, `--verbose`; any other option (`-m`, `--mode`, `-Z`, `--context`) is denied. Chat runs keep `mkdir` denied and keep the redirect rule exactly as today (absolute paths into scratch only).
  - `for` loops, published only: a segment `for NAME in WORDS` passes when NAME is a plain name and no word holds an unjudged substitution (substitutions are already judged by `scan`). A segment that starts with `do` is judged as the rest of its words. `done` alone passes; redirects after `done` go through the write-target check. `for ((` stays denied. `while`, `until`, `if`, `then`, `else`, `elif`, `fi` stay denied as today.
  - `xargs`, published only: skip its options. These take a value: `-a`, `-d`, `-E`, `-I`, `-L`, `-n`, `-P`, `-s`, `--arg-file`, `--delimiter`, `--eof`, `--replace`, `--max-lines`, `--max-args`, `--max-procs`, `--max-chars`, `--process-slot-var`; both `-n1` and `-n 1` forms count. Then judge the remaining words as a segment. With none left it passes, since `xargs` runs `echo`. `-p`/`--interactive` and `-o`/`--open-tty` are denied.
  - `find`, published only: `-exec` and `-execdir` pass when the words after them, up to `;` or `+`, pass as a segment, with `{}` treated as a plain word. The shell's `\;` already ends the segment in `tokens_of`, so a `-exec ... \;` inner command ends there; a `-exec` with no command is denied. After a `+`-ended `-exec`, the `FIND_BAD` scan still runs over every remaining argument. Every other `FIND_BAD` entry stays denied. Known limit, kept: any `find` primary after `\;` (for example `-print`) is judged as a new command and denied; write it before `-exec` or use the `+` form. 1.1 has a test that documents this. Chat runs keep `-exec` denied.
  - `awk` and `python3`, published only: allowed as first words, including through `/usr/bin/`, `/bin/` and `/usr/local/bin/` (D1). `python`, `perl`, `node`, `ruby`, `bash`, `sh`, `zsh`, `env`, `eval`, `exec`, `source` and `.` stay denied in both modes.
  - The store-naming check (`names_store`, `Ctx(False, ...)`) does not change.
  - The deny message is unchanged in shape. For a published run it says writes go to the run's own folder, instead of naming `resolve-scratch.sh`, which a published run does not use.
- **Test approach:** the 1.1 tables go green, and every pre-existing case in both files keeps its result.
- **Test oracle:** the 1.1 regression tests plus `existing suite`.

## Phase 3: Verify

### 3.1: Affected-only test run

- **File scope:** none (the orchestrator runs tests; no file changes).
- **Specs:** S1-S9.
- **Pattern to follow:** `test-scope`, affected-only; the record lines `ran: <command> @ <sha> -> pass|fail`.
- **Acceptance criteria:**
  - `bash tests/look-only-shell-guard.test.sh` passes, run plainly.
  - `bash tests/dae-run-matrix.test.sh` passes, run plainly; it is not on the sealed runner's approved list (settled at plan-gate round 1).
  - `tests/hook-registrations.test.sh` and `tests/neutral-wording.test.sh` pass, since they read hook files.
  - Each run is recorded in the progress log `Tests` section.
- **Test approach:** as above.
- **Test oracle:** `existing suite`.

## Phase 4: Record

### 4.1: Pipeline page, known issues and changelog

- **File scope:** `docs/pipeline.md`, `docs/known-issues.md`, `docs/changelog`. Written by the `documenter` at Record, not by a builder lane.
- **Specs:** S10.
- **Pattern to follow:** the "Look-only, published" bullet and table rows in `docs/pipeline.md` "What each type can change" (lines 153-177); the "Run record: what the type-binding hooks do not cover" section in `docs/known-issues.md` (line 492); the `12-17-26` entries in `docs/changelog`.
- **Acceptance criteria:**
  - The `docs/pipeline.md` "Look-only, published" bullet states the new shell allowances: run-dir and record-folder writes, `for` loops, `xargs` and `find -exec` with the inner command judged, `awk` and `python3`. It also states that product files are guarded by the PR gate's `reports/`-only boundary and the main-checkout scan.
  - `docs/known-issues.md`: the "look-only shell list is strict" entry is narrowed to chat runs, plus `while`/`if` and other interpreters in published runs. The "Published look-only runs are wide" entry adds `python3` and `awk`.
  - `docs/changelog`: one `12-18-26` entry naming the plan, the specs met, the changed hook, the tests and the docs touched.
  - No private names, other repos' PR numbers, or local paths.
- **Test approach:** `tests/neutral-wording.test.sh` and any test that greps `docs/`, affected-only.
- **Test oracle:** `existing suite`.

## Lanes

Serial, one lane, no lane annotations. The plan has one hook file and two test files. 1.1 must be red before 2.1 starts, and splitting the two test files into separate lanes would add a merge-back for no gain.

## Risks, open questions, decision points

### Decision points for the user

**D1 — `awk` and `python3` in published runs.** The guard cannot read what an `awk` or `python3` program does.

- **A (recommended): allow both outright in published runs only.** This is the same trust published runs already give any `git` and `gh` command, which can also rewrite files. A product-file change in the run worktree is still caught by the PR gate's "only `reports/` changed" boundary. A change to the main checkout is still flagged by `parent-tree-guard.sh`. Chat runs keep both denied.
- **B: allow `python3` outright, and allow `awk` only when its program has no `system(`, `|`, `getline`, output redirect or `-f`/`-i` option.** This catches an accidental awk write. Comparisons such as `$1 > x` would be refused as false blocks.
- **C: keep both denied.** The committee falls back to the now-allowed loops and `xargs`. This does not meet the ask, which names `awk` and `python3` as needed.

**D2 — chat look-only runs.** The ask is about published runs.

- **A (recommended): no change to chat runs.** Every new allowance is gated on `SHIP=publish`.
- **B: also give chat runs the allowances that let nothing new write.** These are `for` loops, `xargs` and `find -exec` with judged inner commands, and `mkdir` inside the scratch folder. This is wider than the ask.

### Risks

- **The record must carry `WORKTREE`.** It is written only when the main session runs `workflow-setup.sh`. A resumed published run that never re-runs it (for example after a reboot cleared `XDG_RUNTIME_DIR`) gets no run-dir allowance. Mitigation: the resume in Post-landing re-runs `workflow-setup.sh --reuse`, which prints `RUNDIR:` (`workflow-setup.sh` line 262; `tests/workflow-setup-reuse.test.sh`).
- **Shell writes to `*-review.md` are wider than `scope-writes.sh`.** `scope-writes.sh` allows `*-review.md` under the plans dir only for the orchestrator and committee roles. The shell guard cannot see the role, so any agent in a published look-only run could redirect into a review file. Only gates and the orchestrator run in such a run (no builders, no planner), so nothing new is reachable in practice.
- **Follow-up candidate, not planned:** `report-verdict.sh` could create its report's parent folder itself, which would make a gate independent of a preceding `mkdir`. This is left out to keep the fix to one hook.

### Assumptions not yet verified

- **A1.** A subagent's hook payload carries its parent session's id, so the committee and `review-pr` are judged under the run's record. This is already an open known issue; the audit run's refusals are evidence that it holds.
- **A3.** The exact commands the audit run's committee was refused are not on record, only their first words (`progress-log.md` of that run). 1.1 uses representative shapes; the Post-landing check is the real proof.

## Skill mapping

| Work | Who |
|---|---|
| 1.1 | `builder` (one lane), with `contract-tester` |
| 2.1 | the same `builder` lane, with `coder` |
| 3.1 | the orchestrator, affected-only |
| 4.1 | `documenter`, at Record |
| Gates | `review-plan`, `review-code`, `review-pr` |

## Post-landing checks

- After merge and `sync-install.sh`, resume the parked complexity-audit published `analyze` run in a new session. Re-resolve its type with `resolve-type.sh` and re-run `workflow-setup.sh --reuse` for its worktree. Then run `review-pr` round 1 and `push-pr --stage finalize`. Confirm no step is refused by `look-only-shell-guard.sh` and that `pr-review.md` lands in its record folder. A refusal is a new ask.
- In the same session, confirm `python3 -c 'print(1)'` passes and `echo x > <worktree>/f` is refused, both under the published record.
