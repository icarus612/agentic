# progress-log-shell-guard — deny shell writes to a dae run's progress log

### Ask of record

Copied verbatim on 12-12-26 from the caller's ask file.

**12-12-26** — Why are you using cat... why is dae not blocking?

**12-12-26** — I mean... who should be doing progress log updates?

**12-12-26** — Yes
(context: "Yes" answers the question: "Do you want me to add that check to parent-tree-guard.sh in the agentic repo?" — the check: block shell writes to a dae run's .artifacts/progress-log.md unless the command is a progress-log.sh call; the Write/Edit tools are denied on that file today.)

## Phase syllabus

- [ ] Phase 1: Reproduce
  - [x] 1.1: Failing regression tests for shell writes to the progress log
- [ ] Phase 2: Fix
  - [x] 2.1: Deny progress-log shell writes in `lane-artifact-shell-guard.sh`   (after: 1.1)
  - [x] 2.2: Name `progress-log.sh` as the only mutation path in the rule and the dae skill   (after: 2.1)
- [ ] Phase 3: Verify
  - [x] 3.1: Full hook suites, lint and diff hygiene green   (after: 2.1, 2.2)
- [ ] Phase 4: Record
  - [x] 4.1: Docs-root updates and changelog   (after: 3.1)

## Goal & scope

**Defect.** A dae run's progress log (`<parent-worktree>/.artifacts/progress-log.md`) is meant to be changed only through `agent-agnostic/hooks/progress-log.sh` (`--init`/`--set`/`--append`). `scope-writes.sh` already denies the Write/Edit tools on it; its deny message names `progress-log.sh` (`agent-agnostic/hooks/scope-writes.sh:404`). Shell writes are not blocked. In a real run the orchestrator edited the log with `cat >> … <<EOF` and `sed -i`, and no hook stopped it.

**Cause (verified).**
- `lane-artifact-shell-guard.sh` (PreToolUse on Bash; `agent-specific/claude/settings.json:160`) parses a command's write targets: redirects, `tee`, `cp/mv/install/ln/rsync` destinations, `sed -i`, `perl -i`, `truncate` and `dd of=`. But its target patterns cover only `contracts/l<n>.md`, `reports/l<n>-exit.md` and `lanes/*` (`lane-artifact-shell-guard.sh:40,46`). `progress-log.md` is not in them.
- `parent-tree-guard.sh` (PostToolUse on Bash, and on Stop) judges offenders from `git status --porcelain` (`parent-tree-guard.sh:393`). `.artifacts/` is gitignored, so a progress-log edit never shows up there. For a lane agent, `lane-artifact-shell-guard.sh:101` also lets any `.artifacts/` path through.
- **Contributing cause.** The orchestrator's own instructions never name `progress-log.sh`:
  - `agent-agnostic/skills/dae/SKILL.md:164` says "Rewrite `<run-dir>/progress-log.md` in place".
  - The rule `agent-agnostic/rules/run-artifacts.md:29` says the log is "owned and REWRITTEN IN PLACE by the orchestrator".
  - A grep of `agent-agnostic/skills`, `agent-agnostic/rules` and `agent-agnostic/agents` found `progress-log.sh` only in `worktree-modes.md:15`, for `--init`.
  - With Write/Edit denied and no named path, the shell is the obvious fallback.

**Reproduction (observed 12-12-26 against the current hook, main-session payload, cwd `/tmp`).**

| Command | Exit |
|---|---|
| `cat >> /w/run/.artifacts/progress-log.md <<'EOF'` … | `0` |
| `sed -i 's/a/b/' /w/run/.artifacts/progress-log.md` | `0` |
| `echo x \| tee -a "$RUNDIR/progress-log.md"` | `0` |
| `echo x > $RUNDIR/progress-log.md` | `0` |
| Positive control: `echo x > /w/run/.artifacts/contracts/l1.md` | `2` |

The control shows the hook is live and parsing. Expected: every write to the progress log exits `2`.

**In scope.**
- Deny shell writes to `**/.artifacts/progress-log.md` (literal, relative through the tracked cwd, or a `$VAR`/`~` path ending `/progress-log.md`). The denial applies to every caller, main session included, and uses a deny message that names `progress-log.sh`.
- No exemption logic is needed for `progress-log.sh` (see F3).
- Name `progress-log.sh` as the mutation path in the rule and the dae skill.
- Regression tests.
- Docs-root updates at Record.

**Out of scope.**
- Interpreter one-liners (`python -c`, `node -e`, `awk -i inplace`). This is the guard's existing accepted gap (`lane-artifact-shell-guard.sh:2`, `docs/pipeline.md:319-320`).
- Deleting or moving the log away. `rm` is not a write target, and `mv` checks only the destination. Teardown is `cleanup-merged`'s job.
- Changes to `parent-tree-guard.sh`. See decision point D1.
- The `2>&1` / `$VAR` false-positive known issue (`docs/known-issues.md:219`).
- Antigravity wiring. See F6.

## Verified facts

- **F1.** `lane-artifact-shell-guard.sh` checks write targets for every caller, not only subagents. `write_deny` is unconditional (`:105-107`), and the positive control above was a main-session payload. The dae orchestrator is therefore covered.
- **F2.** The guard ignores read positions. Only redirect targets, `tee` operands, the last operand of `COPIERS`, `sed -i`/`perl -i` operands, `truncate` operands and `dd of=` are checked (`:154-204`). `cat`, `grep`, `sed -n`, `head` and `cp <log> <elsewhere>` never reach `check()`.
- **F3.** The legitimate writers write the log *inside their own process*. A PreToolUse hook that parses the command string never sees those writes, so they keep working without any exemption code:
  - `progress-log.sh` writes with `> "$logfile"` and `mv "$tmp" "$logfile"` (`progress-log.sh:76,150`).
  - `workflow-setup.sh` seeds the log with its own `{ … } > "$rundir/progress-log.md"` (`workflow-setup.sh:256-267`). It does not call `progress-log.sh --init`, despite the caller's brief.
  - `plan-lifecycle.sh adopt` writes it (`plan-lifecycle.sh:672-676`).
  - `resolve-scratch.sh` seeds the chat-run marker (`resolve-scratch.sh:143-153`).

  `progress-log.sh` takes the *run dir*, not the log path, as its argument (`progress-log.sh:6-8`), so even a literal invocation names no write target. The only progress-log.sh-adjacent command that will be denied is one that redirects onto the log itself (`progress-log.sh … > …/progress-log.md`), which would clobber it.
- **F4.** Heredoc bodies are stripped before parsing, and the opener line keeps its redirect (`:27-28`). So `cat >> LOG <<'EOF'` exposes `LOG` as a redirect target, and a heredoc body that merely mentions the log is not a write.
- **F5.** PostToolUse payloads carry `tool_input`: `parent-tree-guard.sh:356` reads `file_path` from one. A PostToolUse hook runs after the tool, so it can report but not prevent. This matches the "inspects the ARTIFACT afterwards" design note at `parent-tree-guard.sh:15-18`. Hook exit-2 semantics are Claude Code's; this fact rests on the repo's own design notes and was not re-read from upstream docs (assumption A1).
- **F6.** No Antigravity port is needed. `agent-specific/antigravity/hooks.json` wires only `scope-writes` (`:82-93`). Neither shell guard is wired there; this is a known follow-up, `docs/known-issues.md` "F2 (Antigravity wiring)". The hook scripts themselves are agent-agnostic, so the fix carries over whenever that wiring lands.
- **F7.** Builders cannot edit the docs root. `parent-tree-guard.sh` treats a builder's change under `docs_root` as an offender (`:257-262`), and the docs root resolves to `<repo>/docs` (`resolve-config.sh CLAUDE_DOCS_DIR`, default `/docs`, verified 12-12-26). `docs/` edits therefore belong to the `documenter` at Record, as in the precedent `project-plans/completed/pixel-art-spec-12-12-26.md` 5.2. `agent-agnostic/rules/*` and `agent-agnostic/skills/*` are product files a builder may edit.
- **F8.** Baselines on this branch, observed 12-12-26:

  | Suite | Pass | Fail |
  |---|---|---|
  | `tests/lane-artifact-shell-guard.test.sh` | 120 | 0 |
  | `tests/parent-tree-guard.test.sh` | 78 | 0 |
  | `tests/progress-log.test.sh` | 17 | 0 |

- **F9.** This repo lands through `.claude/skills/push-main/SKILL.md`: a local squash-merge into `main`, the diff-hygiene gate, `git push origin main`, then `sync-install.sh <old>..HEAD`. There is no PR, `push-pr` is not used, and `update` is a no-op. `sync-install.sh` propagates the edited rule to `~/.claude/rules/run-artifacts.md`, which every session loads.

## Stack & MAJOR versions

- **Bash 5** (`GNU bash, version 5.1.16`, observed with `bash --version`). The hooks use `#!/usr/bin/env bash` and `set -uo pipefail`.
- **Python 3** (`Python 3.11.7`, observed with `python3 --version`). The guard's parser is an embedded `python3 -c` program that uses only the stdlib (`json`, `os`, `posixpath`, `re`, `shlex`, `subprocess`).
- There is no package manifest: the repo is shell and markdown only.

## Conventions to enforce

- Follow the guard's existing shape: compiled module-level regexes beside `TARGET`/`VAR_TARGET`, a dedicated `*_deny` function that writes to stderr and calls `sys.exit(2)`, and a call from `check()`. Add no new parser, and change no write-target recognition.
- Minimal code comments (`minimal-code-comments` rule). Update the header line at `lane-artifact-shell-guard.sh:2` in place; add no banner.
- Tests use the existing harness in `tests/lane-artifact-shell-guard.test.sh`: `run_hook`/`payload`, numbered labels, and `pass`/`fail` counters. Add a new deny helper, because `deny()` asserts the text "Write tool" (`:72`), and the progress-log message must name `progress-log.sh` instead. No comment narration above tests.
- Docs: one page per topic, edited in place, no duplication (`doc-format`). The rule and the skill each get one sentence, not a restatement of the hook.
- No attribution trailers of any kind (no `Co-Authored-By`, no `Claude-Session`, no session URL) in any commit.
- Name paths in `git add`; never use `-A` (`shell-discipline`).

## Phase 1: Reproduce

**1.1: Failing regression tests for shell writes to the progress log**

- **File scope:** `tests/lane-artifact-shell-guard.test.sh` (append a new numbered block before the summary lines).
- **Pattern to follow:**
  - The `deny`/`allow` helpers at `:60-90`.
  - The heredoc cases `01*` (`:107-111`) and the `$VAR` cases `10*` (`:256-267`).
  - The cwd-tracking cases `11*` (`:271-279`).
  - The builder payload, via `payload <cmd> builder`.
- **New helper `plog_deny <label> <cmd> <target> [cwd] [agent]`:** expects exit `2`, stderr containing `<target>`, and stderr containing `progress-log.sh`.
- **Deny cases** (red today, all exit `0`):
  - heredoc append, absolute: `cat >> /w/run/.artifacts/progress-log.md <<'EOF'`…
  - heredoc overwrite through a quoted var: `cat > "$RUNDIR/progress-log.md" <<EOF`…
  - `sed -i 's/a/b/'` absolute; `sed -i.bak -e 's/a/b/' "${RUNDIR}/progress-log.md"`
  - `echo x | tee -a "$RUNDIR/progress-log.md"`
  - `printf x >> progress-log.md` with payload cwd `/w/run/.artifacts`
  - `cd /w/run/.artifacts && echo x > progress-log.md`
  - `mv /tmp/new.md /w/run/.artifacts/progress-log.md`; `cp /tmp/new.md $RUNDIR/progress-log.md`
  - `truncate -s 0 /w/run/.artifacts/progress-log.md`; `dd if=/tmp/a of=$RUNDIR/progress-log.md`
  - `progress-log.sh --set "$RUNDIR" State x > "$RUNDIR/progress-log.md"` (a redirect onto the log is still a shell write)
  - the same heredoc append from a `builder` payload, the lane-agent path
  - the chat-run marker path `/repo/.artifacts/progress-log.md` (per D2's recommendation; drop it if D2 goes the other way)
- **Allow cases** (green today and must stay green):
  - `progress-log.sh --set "$RUNDIR" State "Build started"`
  - `~/.claude/hooks/progress-log.sh --append /w/run/.artifacts Gates "plan r1 ready"`
  - `bash agent-agnostic/hooks/progress-log.sh --init /w/run/.artifacts n bug/n main`
  - `workflow-setup.sh --name n --base main`
  - `cat /w/run/.artifacts/progress-log.md`; `grep -n State "$RUNDIR/progress-log.md"`; `sed -n 1,20p "$RUNDIR/progress-log.md"`; `tail -5 /w/run/.artifacts/progress-log.md`
  - `cp /w/run/.artifacts/progress-log.md /tmp/plog-backup.md` (the log is the source)
  - `echo x > /tmp/progress-log.md` (no `.artifacts/`); `echo x > "$RUNDIR/progress-log.md.bak"`; `echo x > /w/run/.artifacts/progress-log.md.tmp`
  - `git commit -m "mention $RUNDIR/progress-log.md"`
  - a heredoc to `/tmp/notes.txt` whose body contains `>> /w/run/.artifacts/progress-log.md`
- **Acceptance criteria:**
  - Running `bash tests/lane-artifact-shell-guard.test.sh` before 2.1 shows every new deny case as `FAIL` (exit `0` observed), every new allow case as `PASS`, and the 120 existing cases still `PASS`.
  - The builder records the red run's output in its exit report.
- **Test oracle:** `new contract tests` (this subphase is the regression oracle).

## Phase 2: Fix

**2.1: Deny progress-log shell writes in `lane-artifact-shell-guard.sh`**

- **File scope:** `agent-agnostic/hooks/lane-artifact-shell-guard.sh` only.
- **Pattern to follow:** `TARGET`/`VAR_TARGET`/`is_target`/`write_deny` (`:40-60`), and their call sites in `check()` (`:105-113`).
- **Change:**
  1. Add a progress-log pattern pair: a literal one, `(^|/)\.artifacts/progress-log\.md$`, and a var form, `/progress-log\.md$`, used only when the token contains `$` or `~`, mirroring `is_target`.
  2. Add a `plog_deny(path, resolved=None)` that names the target and says the log is changed only through `progress-log.sh --set|--append <run-dir> <section> <text>`. It must not mention the Write tool, which `scope-writes.sh` denies on this file too.
  3. In `check()`, test the raw token and the vcwd-joined token against the progress-log pattern before the lane-artifact test, for every caller.
  4. Update the header line `:2` to say the guard also denies shell writes to a run's `.artifacts/progress-log.md`.
- **Leave unchanged:** the segment walker, the write-position recognition, `check_parent_scope` and the lane-agent gating.
- **Acceptance criteria:**
  - Every 1.1 deny case exits `2` with stderr naming the target and `progress-log.sh`.
  - Every 1.1 allow case and all 120 pre-existing cases pass.
  - `bash tests/lane-artifact-shell-guard.test.sh` ends with `0 failed`.
- **Test oracle:** the 1.1 regression tests plus the `existing suite`.

**2.2: Name `progress-log.sh` as the only mutation path in the rule and the dae skill**

- **File scope:**
  - `agent-agnostic/rules/run-artifacts.md`: the `progress-log.md` bullet, line 29.
  - `agent-agnostic/skills/dae/SKILL.md`: the "Maintain the progress log" bullet, line 164.
  - `agent-agnostic/skills/dae/build-dispatch.md`: merge-back step 3, "**Update the progress log** — rewrite `<run-dir>/progress-log.md` …", line 17. *(Added 12-12-26 from code-review.md Round 1, non-blocking finding 1.)*
  - `agent-agnostic/skills/dae/live.md`: the "progress-log update" clause in "**4. Per-lane merge.**", line 56. *(Added 12-12-26 from the same finding.)*
- **Pattern to follow:** the sibling `lanes/<lane-id>.agent` bullet at `run-artifacts.md:32`, which names its writer script and the shell guard in one clause.
- **Change:**
  - `run-artifacts.md`: replace "REWRITTEN IN PLACE" with wording saying the log is mutated only through `progress-log.sh` (`--set`/`--append`), with `scope-writes.sh` denying Write/Edit and `lane-artifact-shell-guard.sh` denying shell writes.
  - `SKILL.md`: replace "Rewrite … in place" with "Update … through `progress-log.sh --set`/`--append`", plus one clause saying Write/Edit and shell redirects or `sed -i` on it are denied.
  - `build-dispatch.md:17`: replace "rewrite `<run-dir>/progress-log.md`" with "update `<run-dir>/progress-log.md` through `progress-log.sh --set`/`--append`".
  - `live.md:56`: make the "progress-log update" clause say it goes through `progress-log.sh`.
  - Restate nothing else.
- **Acceptance criteria:**
  - `grep -n "progress-log.sh" agent-agnostic/rules/run-artifacts.md agent-agnostic/skills/dae/SKILL.md` hits both bullets.
  - `grep -n "progress-log.sh" agent-agnostic/skills/dae/build-dispatch.md agent-agnostic/skills/dae/live.md` hits build-dispatch.md merge-back step 3 and live.md's per-lane merge clause.
  - `grep -n "rewrite \`<run-dir>/progress-log.md\`" agent-agnostic/skills/dae/build-dispatch.md` returns nothing (exit `1`, not `2`).
  - Positive control: the same grep pattern already hits `agent-agnostic/skills/dae/worktree-modes.md:15`.
  - `grep -n "REWRITTEN IN PLACE\|in place at every state change"` over both files returns nothing (exit `1`, not `2`).
  - No other lines change.
- **Test oracle:** `existing suite`. Its relevant part is `tests/report-middle-contract.test.sh`, which greps skill text; it must stay green.

## Phase 3: Verify

**3.1: Full hook suites, lint and diff hygiene green**

- **File scope:** none (read-only verification).
- **Run, from the parent worktree root:**
  - Guard and log suites: `tests/lane-artifact-shell-guard.test.sh`, `tests/parent-tree-guard.test.sh`, `tests/progress-log.test.sh`, `tests/scope-writes.test.sh`
  - Setup suites: `tests/workflow-setup-reuse.test.sh` (proves `workflow-setup.sh` still seeds the log), `tests/none-mode-marker.test.sh`
  - Wiring and contract suites: `tests/hook-registrations.test.sh`, `tests/report-middle-contract.test.sh`
  - End-to-end suites: `tests/lane-binding-e2e.test.sh`, `tests/l6-role-escalation-e2e.test.sh`, `tests/mark-syllabus-guard-e2e.test.sh`
  - Then `agent-agnostic/hooks/smart-lint.sh`'s shellcheck pass over the touched hook, and `agent-agnostic/hooks/check-diff-hygiene.sh --base main` over the branch diff.
- **Acceptance criteria:**
  - Every suite ends `0 failed`, and the builder asserts on that output line, not on exit status alone.
  - Lint is clean, and the diff-hygiene check exits `0`.
  - `parent-tree-guard.test.sh` is still 78/0 and `progress-log.test.sh` is still 17/0 (F8).
- **Test oracle:** `existing suite`.

## Phase 4: Record

**4.1: Docs-root updates and changelog**

- **Executor:** the `documenter` (`document-local`) at Record, which owns the docs root (F7). This is not a builder subphase.
- **File scope:** `docs/pipeline.md`, `docs/changelog`.
- **Changes:**
  - `docs/pipeline.md`: in the `lane-artifact-shell-guard.sh` description (`:311-321`), add the run's `.artifacts/progress-log.md` to what it denies, pointing at `progress-log.sh`. Edit in place.
  - `docs/changelog`: add an entry under `## 12-12-26`.
- **Acceptance criteria:**
  - `grep -n "progress-log" docs/pipeline.md` hits the guard's description.
  - The changelog entry exists.
  - Nothing is duplicated from the rule text.
  - The documenter ticks 1.1–4.1 from the exit reports.
- **Test oracle:** `existing suite` (3.1's suites re-run after Record).

## Lanes

Serial, one lane. Every subphase depends on the previous one: the fix depends on the red test, the wording names the hook behavior the fix creates, and verification needs both. The total file scope is small: one hook, one test file and two instruction files, plus the docs at Record.

| Lane | Subphases | File scope |
|---|---|---|
| 1 | 1.1, 2.1, 2.2, 3.1 | `tests/lane-artifact-shell-guard.test.sh`, `agent-agnostic/hooks/lane-artifact-shell-guard.sh`, `agent-agnostic/rules/run-artifacts.md`, `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/skills/dae/build-dispatch.md`, `agent-agnostic/skills/dae/live.md` |
| (Record) | 4.1 | `docs/pipeline.md`, `docs/changelog` (documenter only) |

## Risks, open questions, decision points

**D1 — Where the check lives.** The user was told `parent-tree-guard.sh` and answered "Yes". That approved the check; its placement was the assistant's guess, so the human should confirm the move.

- **A. `lane-artifact-shell-guard.sh` only (recommended).**
  - It is PreToolUse, so the write never happens.
  - It already parses every Bash write position (F2), handles heredocs (F4), tracks the in-command cwd, and resolves `$VAR` tails.
  - It already applies to the main session (F1).
  - The change is about 15 lines in one function, and it needs no exemption code (F3).
- **B. `parent-tree-guard.sh` only.** This does not work as a check.
  - Its signal is `git status`, which cannot see the gitignored `.artifacts/`.
  - It runs after the tool, so the log is already rewritten.
  - After the fact, a file's content cannot show whether `progress-log.sh` or a heredoc wrote it. To attribute the write, it would have to re-parse `tool_input.command` from the PostToolUse payload (F5). That duplicates A's parser in bash and only reports a write it cannot prevent.
- **C. Both: A plus a PostToolUse detector.**
  - Every legitimate writer (`progress-log.sh`, `workflow-setup.sh`, `plan-lifecycle.sh adopt`, `resolve-scratch.sh`; F3) records a content hash in a sidecar. `parent-tree-guard.sh` flags a log whose hash does not match.
  - This is the only option that catches what A cannot: interpreter one-liners.
  - Cost: four writers change, there is a new state file, and the sidecar is itself shell-writable, so it would need A's protection too.
  - Recommend this as a follow-up only if an interpreter-path bypass is ever observed.

**Does the PostToolUse blind spot matter?** Not once A is in place. A is the preventive control for every parsed write form. The residual gap is interpreter one-liners, the same gap the guard already accepts for lane artifacts. The contributing cause, instructions that never named the script, is closed by 2.2.

**D2 — Also guard the chat-run scratch marker?** `resolve-scratch.sh` seeds `<repo-root>/.artifacts/progress-log.md` as a marker (`resolve-scratch.sh:124-153`). A path-pattern check cannot tell it apart from a run's log.
- (a) Guard it too (recommended). Nothing legitimately shell-writes it, and its only writer writes internally (F3).
- (b) Exempt it. This needs a marker-content or git-topology check in the guard, which is more code for no known caller.

**Risks.**
- **R1. `$VAR` false positives.** Any `$X/progress-log.md` write target is denied, even if `$X` is not a run dir; an example is a test fixture seeded inline by an agent. This matches the existing `VAR_TARGET` policy and its known issue (`docs/known-issues.md:219`). Fixtures belong in test scripts, which run as one `bash tests/…` command and are not parsed.
- **R2. Interpreter one-liners bypass the guard.** This is accepted, as above (D1-C is the follow-up).
- **R3. A main-session deny pauses the orchestrator.** An orchestrator mid-run that has learned the shell habit will now be denied. The deny message must name the exact `progress-log.sh` invocation so recovery takes one step; 2.1's acceptance criteria check for this.

**Assumptions.**
- **A1.** PostToolUse cannot block the tool call it follows (it can only report). This rests on the repo's own design notes (`parent-tree-guard.sh:10-18`); the Claude Code hooks reference was not re-read for this plan. The recommendation for D1 does not depend on it, because B is also ruled out by `.artifacts/` being gitignored.

## Skill mapping

| Stage | Executor |
|---|---|
| Plan gate | `review-plan` |
| Build (1.1–3.1, lane 1) | `builder` (it dispatches `contract-tester` for 1.1 and `coder` for 2.1/2.2) |
| Code gate | `review-code` |
| Record (4.1) | `documenter` (`document-local`); it also ticks the syllabus via `mark-syllabus.sh` |
| PR gate | `review-pr` against the branch diff vs `main` |
| Landing | `.claude/skills/push-main` (promote block after approval; archive, squash-merge, diff-hygiene gate, `git push origin main`, `sync-install.sh`). No `push-pr` stages run in this repo. |
