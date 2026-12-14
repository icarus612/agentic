# Affected-only test policy for every dae stage

**Type:** `feature` · **Planner module:** `plan-feature` · **Spec:** `test-policy-affected-only-12-14-26.spec.md` (sibling; holds the ask of record and S1–S10).

**Supersedes:** nothing.

> [!WARNING]
> **Guard-hook edit.** Subphase 1.2 edits `agent-agnostic/hooks/validate-report.sh`, a file under a `hooks/` dir. It is a helper the orchestrator and builders invoke by hand, not a harness-wired hook, and it touches no `settings.json`. It needs the user's authorization at the plan gate all the same.
>
> **Authorized 12-14-26.** The user answered "authorize" for subphase 1.2 at the plan gate.

## Phase syllabus

- [ ] Phase 1: Policy contract
  - [x] 1.1: Universal rule `test-scope`                                       (lane 1)
  - [x] 1.2: `validate-report.sh --kind exit` requires a `## Tests` section    (lane 1)
  - [x] 1.3: `run-artifacts` names the `## Tests` section and the progress-log `Tests` record (lane 1)
- [ ] Phase 2: Pipeline wiring
  - [x] 2.1: Builder: affected-only gates and the exit-report `## Tests` section (lane 2)
  - [x] 2.2: Dispatcher: resolve the test command once, hand it to every lane, base-sync test scope (lane 2, after: 2.1)
  - [x] 2.3: Middles: integration pass, base sync and race path go affected-only; gates get the run dir (lane 2, after: 2.2)
  - [x] 2.4: Gates: `review-code` and `review-pr` reuse a green result for the same commit (lane 2, after: 2.3)
- [ ] Phase 3: Stack rules
  - [x] 3.1: New Godot rule `godot-affected-tests`                              (lane 3)
  - [x] 3.2: Vitest and Svelte rules drop the "full suite at integration" line  (lane 3)
- [ ] Phase 4: Integration
  - [x] 4.1: Indexes: `agent-agnostic/AGENTS.md` and `tool-based/AGENTS.md`      (after: 1.1, 3.1)
  - [x] 4.2: Affected-only verification of this run                           (after: 1.3, 2.4, 3.2, 4.1)
- [ ] Phase 5: Record
  - [x] 5.1: Docs-root pages and changelog                                     (after: 4.2)

## Goal & scope

Change the dae pipeline so that no dae stage ever runs a project's full test suite. The full suite belongs to CI when the user merges into `main` (the dev → main merge in the user's words). Every dae stage tests only what it touched, and records what it ran and skipped so a later gate can reuse a green result instead of re-running it.

The requested scope is the relaying session's six changes, quoted in `spec.md`'s ask of record. Each was checked against the real files before planning (see "Verified facts").

**This run's own verification is affected-only too** (S10, subphase 4.2). It runs only the `tests/*.test.sh` files that reference a file this run changed, plus the run's new test files. It never runs the whole `tests/` dir. The orchestrator's integration pass for this run follows the same rule.

**In scope:**

- A new universal rule, `test-scope`, that states the policy once (D1).
- Builder, dispatcher, middle and gate prose that points at that rule and drops every full-suite instruction.
- A mechanical `## Tests` check in `validate-report.sh --kind exit` (D2).
- One new Godot stack rule. The Vitest and Svelte rules are corrected.

**Out of scope:**

- The daedalus-games selector itself. The ask of record excludes it.
- `smart-test.sh`. Its default mode is already `focused` (`agent-agnostic/hooks/smart-test.sh:123`). Its `package` and `all` modes are opt-in user config for a per-edit hook, not a dae stage (D5).
- New stack rules for Go, Python, Django or other stacks. Those projects fall to the selector or ask-once path in `test-scope` until someone writes their rule.
- `push-pr/SKILL.md:87` and `review-race/SKILL.md:52`. Both say "integration gates" only as a reference. The term is redefined as affected-only where it is owned (`dae/SKILL.md`), so these lines stay true unchanged.
- A machine check on the progress-log `Tests` record. The progress log is free-form sections written through `progress-log.sh` (`agent-agnostic/hooks/progress-log.sh:16-30`). The record is prose-enforced only.

### Verified facts

Every claim from the relaying session was checked against the worktree at `3be7876`:

- `builder.md:29` (phase 3) already says affected-only "via the stack's own rule", and `:33` makes the affected-only run the exit gate. `:29` also says "the full suite runs exactly once, at the orchestrator's integration pass". **Confirmed.**
- `dae/build.md:15` (stage 4): the integration pass runs "the full test suite (the ONLY full-suite run of the build)". **Confirmed.**
- `dae/diagnose.md:13` and `dae/live.md:63-64` also run the "full suite" at their integration pass. The relay did not mention these; they are in scope under S1.
- `dae/SKILL.md:131` (base sync): "merge it back, re-run the integration gates". **Confirmed.** `:134` (race window): "run the full test suite in the parent (the build's integration-pass command)". **Confirmed.**
- `dae/build-dispatch.md:36` (dispatch prompt) hands builders "the stack's affected-only test command scoped to the parent branch, never the bare full-suite script (the full suite runs once, at `build.md`'s integration pass)". It does not say who resolves that command or what happens when no stack rule names one. **Confirmed as the gap.** `:30-32` is the race-variant lane and has no test instruction.
- `review-code/SKILL.md:28` ("If a check matters, run it: build, tests…") and `:58` ("Run the project's own checks (format, test, lint, build)"). Nothing tells the gate to reuse a recorded result. **Confirmed.** Its Inputs (`:23`) are the plan path and a summary, with no run dir. `build.md:17`, `diagnose.md:15` and `live.md:66` invoke it without one.
- `review-pr/SKILL.md:37`: "Run the project's checks when CI hasn't". It already receives the run dir (`dae/SKILL.md:132`).
- Exit-report format: `builder.md:63` requires a fenced header, `## Files touched` and `## Evidence`. `validate-report.sh:27-30,134-150` checks exactly those three. **Confirmed: nothing records which tests ran or were skipped.**
- Exit-report parsers bound `## Files touched` at the next `## ` heading (`verify-scope.sh:49`, `verify-run-scope.sh:53`, `base-race-check.sh:404`). A new `## Tests` section cannot leak into the claimed-file list.
- `smart-test.sh:123` defaults `CLAUDE_HOOKS_TEST_MODES` to `focused`. In `package` mode with no related runner it falls back to the whole package suite (`:857-866`). That mode is opt-in.
- `tool-based/vitest/rules/vitest-changed-tests.md:3,16` says "the full suite runs once, at integration". `tool-based/svelte/rules/component-testing.md:19` says a component is not complete until "the full suite passes". No `tool-based/godot/` rule mentions tests (`ls tool-based/godot/rules` lists only `gdscript-standards.md`).
- gdUnit4's CLI runs a directory or a suite path with `-a <directory|path of testsuite>` and has no changed-files or related-files mode (context7 `/godot-gdunit-labs/gdunit4`, `documentation/doc/_advanced_testing/cmd.md`). **Assumption A1:** that doc lists the whole option set. Only `--help-advanced` was not shown.
- No existing test asserts the phrases this run removes. A grep of `tests/` for `full.suite|integration pass|affected` returns exactly one hit: `tests/l6-role-escalation-e2e.test.sh:179`. That hit is the substring "unaffected" in an unrelated test-case name. No test pins a phrase this run changes.
- Claude Code loads every `~/.claude/rules/*.md` at session start, so a new universal rule needs no `CLAUDE.md` import. Evidence: `ask-via-wizard` and `spec-format` are loaded in this session with no import line in `~/.claude/CLAUDE.md`. `sync-install.sh` installs `rules/<name>.md` (`.claude/rules/source-push-sync.md`, step 3).

## Stack & MAJOR versions

| Component | Version | Verified from |
|---|---|---|
| Bash scripts and contract tests | bash, `set -uo pipefail` style | `agent-agnostic/hooks/validate-report.sh:35`; `tests/validate-report-exit.test.sh:4` |
| Claude Code | 2.1.347 | `claude --version` |
| gdUnit4 CLI (referenced in a rule only) | `runtest.sh -a <path>` | context7 `/godot-gdunit-labs/gdunit4` |
| Vitest (referenced in a rule only) | `--changed`, `related --run` | the existing rule `tool-based/vitest/rules/vitest-changed-tests.md:13-15`, not re-verified |

This repo has no package manifest. Its tests are standalone `tests/*.test.sh` scripts with no runner.

## Conventions to enforce

- **Tech-agnostic universal layer.** Nothing under `agent-agnostic/` names a stack, runner or test command, except as a marked example. Stack commands go in `tool-based/<tech>/rules/` (`tech-agnostic` rule; `AGENTS.md`, "`domain:` — the only classifier").
- **No repo layout inside installed content.** A rule or skill refers to others by name, never by `agent-agnostic/...` path (`AGENTS.md`, "Nothing inside a skill or rule may reference this repo's layout").
- **Rule format.** Frontmatter with `name`, `description` and `domain`, then `# Title`, then a short body. Pattern: `agent-agnostic/rules/optional-inputs-are-not-dead-code.md`.
- **Minimal comments** in scripts and tests (`minimal-code-comments`). `check-diff-hygiene.sh` runs at builder teardown.
- **Edit in place, keep each file's voice.** These are dense prose files. Change the sentences that carry the old policy, add the new ones, and leave unrelated text alone (memory: "Editing skills minimally").
- **Shell discipline in tests.** Assert on output content, not exit status alone. Every negative grep carries a positive control (`verify-dont-assume`, `shell-discipline`).
- **One vocabulary everywhere.** Every file uses the same terms, defined in 1.1:
  - "affected-only"
  - "changed-file set"
  - "selector"
  - the `ran:` / `skipped:` line shape
- **Test files are disjoint per lane.** Each lane owns its own new test file. No lane edits another lane's file.

## Phase 1: Policy contract

**1.1: Universal rule `test-scope`**

- **File scope:** `agent-agnostic/rules/test-scope.md` (new); `tests/test-scope-rule.test.sh` (new).
- **Specs:** S1, S5, S6.
- **Pattern to follow:** `agent-agnostic/rules/optional-inputs-are-not-dead-code.md` for shape and length. Frontmatter as in `verify-dont-assume.md:1-5`.
- **Content contract.**
  - Frontmatter: `name: test-scope`, a one-line `description`, `domain: universal`.
  - **Full suite.** It belongs to CI at the user's merge into `main`. No dae stage runs it.
  - **Stages it binds.** Builder packets and rework, the builder exit gate, the integration pass, `review-code`, `review-pr`, the base-sync lane and the run after it, and the race path.
  - **"Affected-only".** Run the tests a changed-file set reaches. Pick the command in this order:
    1. the stack rule's native affected-only command;
    2. else a project-provided selector, named in the project's own instruction file (`AGENTS.md` / `CLAUDE.md`), that maps changed files to test files or dirs (D3);
    3. else ask the user once per run through the wizard.
    Never fall back silently to the full suite. The full suite runs only if the user picks it as their answer.
  - **The changed-file set per stage:**
    - builder: the lane diff against the parent branch;
    - integration pass: `merge-base(base, parent)..parent`;
    - base sync and race path: the files the incoming base changed, plus the files the lane's conflict resolutions touched;
    - gates: the files changed since the commit a recorded green result names.
  - **Reuse.** A gate picks the newest green record whose commit `C` is an ancestor of HEAD. That is normally the integration-pass record at the parent head. It then reads `git diff --name-only C..HEAD`:
    - empty: cite the record and run nothing;
    - not empty: run affected-only over exactly that diff.
  - **Record shape.** One line per run or skip:
    - `ran: <command> @ <commit sha> -> pass|fail`
    - `skipped: <suite or path> -> <reason>`
    Builders put these lines in the exit report's `## Tests` section. The orchestrator writes them to the progress log's `Tests` section with `progress-log.sh --append`.
  - **Lint, format and type checks** are outside this rule.
  - Names no stack, runner or repo path. It may name `progress-log.sh` and `validate-report.sh` by script name only.
- **Acceptance criteria:**
  1. The frontmatter has the three keys, with `domain: universal`.
  2. The body names: CI at the merge into `main`; the three-step resolution order; the ask-once fallback; the reuse condition; and both line shapes verbatim.
  3. No `agent-agnostic/` or `tool-based/` path appears.
  4. None of `vitest`, `jest`, `pytest`, `gdunit`, `go test`, `cargo` appears, case-insensitive.
- **Test approach:** a grep-based contract suite. Every negative grep has a positive control against a file known to contain the term (e.g. `vitest` in `tool-based/vitest/rules/vitest-changed-tests.md`).
- **Test oracle:** `new contract tests`.

**1.2: `validate-report.sh --kind exit` requires a `## Tests` section**

- **File scope:** `agent-agnostic/hooks/validate-report.sh`; `tests/validate-report-exit.test.sh`.
- **Specs:** S8.
- **Pattern to follow:** the existing `exit)` branch at `validate-report.sh:134-150`. It uses the same `awk '/^## X/{f=1;next} /^## /{f=0} f'` section slice and `say_fail` lines. Update the header comment at `:27-30`.
- **Change.** For `--kind exit`, add a fourth check, `## Tests`:
  - The section is present, and it has at least one bullet.
  - Each non-blank line in it matches one of these ERE patterns:
    - `^- ran: .+ @ [0-9a-f]{7,40} -> (pass|fail)$`
    - `^- skipped: .+ -> .+$`
  - Each failure prints one `FAIL:` line that names the bad line.
  - The OK line also gives the count of `ran` and `skipped` lines.
  - Every status (`success|blocked|needs-input|failed`) needs the section. A lane that ran nothing writes a `skipped:` line.
- **Test update.**
  - Add a `## Tests` body parameter to `mk` (`tests/validate-report-exit.test.sh:27-43`). Existing cases e01–e10 pass a valid default body, so they keep their meaning.
  - Add these cases:
    - a valid `ran` line passes;
    - a valid `skipped` line passes;
    - mixed lines pass;
    - a missing section fails;
    - an empty section fails;
    - a `ran:` line with no sha fails;
    - an uppercase or 6-char sha fails;
    - a result other than `pass|fail` fails;
    - a prose line inside the section fails;
    - `## Files touched` claims are unaffected by a following `## Tests` section (run `verify-scope.sh`'s parser slice on a fixture with both sections).
- **Acceptance criteria:** every case above behaves as stated, and the existing e01–e10 still pass.
- **Test approach:** extend the existing contract suite.
- **Test oracle:** `new contract tests`.

**1.3: `run-artifacts` names the `## Tests` section and the progress-log `Tests` record**

- **File scope:** `agent-agnostic/rules/run-artifacts.md`.
- **Specs:** S8, S9.
- **Pattern to follow:** the existing bullets at `run-artifacts.md:29` (`progress-log.md`) and `:31` (`reports/<lane-id>-exit.md`).
- **Change:**
  - The exit-report bullet's parenthetical becomes "envelope header + files touched + per-criterion evidence + tests ran/skipped".
  - The progress-log bullet's list of contents gains "test runs and the resolved test command (per `test-scope`)".
  - Two clauses only, no new paragraph.
- **Acceptance criteria:**
  1. Both bullets name the new content.
  2. `tests/spec-format.test.sh` still passes. It reads this file.
- **Test approach:** run `tests/spec-format.test.sh`, plus a grep check inside 1.1's suite for `test-scope` in `run-artifacts.md`.
- **Test oracle:** `existing suite`.

## Phase 2: Pipeline wiring

All four subphases are one lane. The files share one vocabulary and cross-reference each other, so one builder keeps them consistent. All edits are prose.

**2.1: Builder: affected-only gates and the exit-report `## Tests` section**

- **File scope:** `agent-agnostic/agents/builder.md`; `tests/test-scope-wiring.test.sh` (new; this lane's single test file, extended by 2.2–2.4).
- **Specs:** S1, S5, S8.
- **Pattern to follow:** the existing sentences at `builder.md:29`, `:33` and `:63`.
- **Change:**
  - **Phase 3 (`:29`):** run the test command handed in the dispatch prompt over the lane's changed-file set, per `test-scope`. Delete "the full suite runs exactly once, at the orchestrator's integration pass on the merged parent".
  - **Phase 5 (`:33`):** keep "affected-only run against the parent branch". Drop "never the full suite (see phase 3)" in favour of a `test-scope` reference.
  - **If the dispatch prompt carries no test command,** the builder returns `needs-input` naming the missing command. It never picks the full suite itself.
  - **Exit report (`:63`):** add the `## Tests` section, with every test run as a `ran:` line and every suite the lane deliberately did not run as a `skipped:` line, per `test-scope`. Name the `validate-report.sh` check.
- **Acceptance criteria:**
  1. `builder.md` names `test-scope`.
  2. It contains no instruction to run the full suite. `full suite` appears only in a "never" sentence, or not at all.
  3. It names `## Tests` with both line shapes.
  4. It names the `needs-input` path for a missing command.
- **Test approach:** a grep contract suite with positive controls.
- **Test oracle:** `new contract tests`.

**2.2: Dispatcher: resolve the test command once, hand it to every lane, base-sync test scope**

- **File scope:** `agent-agnostic/skills/dae/build-dispatch.md`; `tests/test-scope-wiring.test.sh`.
- **Specs:** S3, S5, S9.
- **Pattern to follow:** the dispatch-prompt paragraph at `build-dispatch.md:36` and the race-variant section at `:30-32`.
- **Change:**
  - **Before the first dispatch,** resolve the affected-only test command once per run, in `test-scope`'s order: stack rule, then project selector, then one wizard question. The question offers:
    - name a selector command now;
    - run only the test files the changed-file set itself contains;
    - run the full suite for this run only.
    Record the result with `progress-log.sh --set <run-dir> "Test command" "<command or answer>"`. On resume, read it back. Never re-ask.
  - **Dispatch prompt (`:36`):** hand that recorded command to every builder. Replace "(the full suite runs once, at `build.md`'s integration pass)" with a `test-scope` reference.
  - **New sentence for the base-sync lane** (normal and race variant): its changed-file set is the incoming base's changed files plus its conflict-resolution files, and the dispatch prompt lists them.
- **Acceptance criteria:**
  1. The resolution order and the ask-once question with its three options are present.
  2. The `progress-log.sh --set … "Test command"` line is present.
  3. No full-suite instruction remains.
  4. The base-sync changed-file set is stated.
- **Test approach:** extend `tests/test-scope-wiring.test.sh`.
- **Test oracle:** `new contract tests`.

**2.3: Middles: integration pass, base sync and race path go affected-only; gates get the run dir**

- **File scope:** `agent-agnostic/skills/dae/build.md`; `agent-agnostic/skills/dae/SKILL.md`; `agent-agnostic/skills/dae/diagnose.md`; `agent-agnostic/skills/dae/live.md`; `tests/test-scope-wiring.test.sh`.
- **Specs:** S1, S2, S3, S4, S9.
- **Pattern to follow:** `build.md:15,17`; `SKILL.md:131,134`; `diagnose.md:13,15`; `live.md:63-67`.
- **Change:**
  - **`build.md:15`:** the integration pass runs the resolved command over `merge-base(base, parent)..parent`, plus the cross-lane acceptance criteria, plus `verify-run-scope.sh` (unchanged). The orchestrator appends each `ran:`/`skipped:` line to the progress log's `Tests` section, citing the head sha. Delete "the full test suite (the ONLY full-suite run of the build …)".
  - **`build.md:17`:** invoke `review-code` with the plan path, the build summary **and the run dir**.
  - **`diagnose.md:13`:** "full suite" becomes the same affected-only integration pass, with "as `build.md` stage 4". `diagnose.md:15` passes the run dir to `review-code`.
  - **`live.md:63-64`:** same replacement. `live.md:66` passes the run dir to `review-code`.
  - **`SKILL.md:131`:** "re-run the integration gates" becomes affected-only over the incoming base's changed files plus the lane's conflict-resolution files, recorded in the progress log, per `test-scope`.
  - **`SKILL.md:134`:** "run the full test suite in the parent (the build's integration-pass command)" becomes the same affected-only run over the race window's incoming files plus the lane's changelog resolutions.
  - **This run's own case:** the integration pass of this very run is affected-only too. That is 4.2's procedure, and the orchestrator follows it.
- **Acceptance criteria:**
  1. None of the four files contains an instruction to run the full suite.
  2. Each integration-pass sentence names the run-diff changed-file set, or references `build.md` stage 4.
  3. All three `review-code` invocations name the run dir.
  4. `SKILL.md:131` and `:134` name the base-sync changed-file set.
  5. `tests/dae-spec-wiring.test.sh`, `tests/review-gates-spec.test.sh`, `tests/push-pr-confirmation.test.sh` and `tests/push-pr-gate-refusal.test.sh` still pass.
- **Test approach:** extend `tests/test-scope-wiring.test.sh` and run the four existing suites named in criterion 5.
- **Test oracle:** `new contract tests`, plus the `existing suite` for criterion 5.

**2.4: Gates: `review-code` and `review-pr` reuse a green result for the same commit**

- **File scope:** `agent-agnostic/skills/review-code/SKILL.md`; `agent-agnostic/skills/review-pr/SKILL.md`; `tests/test-scope-wiring.test.sh`.
- **Specs:** S1, S4.
- **Pattern to follow:** `review-code/SKILL.md:23` (Inputs), `:28` (step 2) and `:58` (Notes); `review-pr/SKILL.md:37` (step 5).
- **Change:**
  - **`review-code` Inputs:** add the run dir, passed when the gate is orchestrated.
  - **`review-code` step 2 and Notes:** tests follow `test-scope`. Read the recorded runs:
    - the progress log's `Tests` section;
    - each `reports/*-exit.md` `## Tests` section.
    Pick the newest green record whose sha `C` is an ancestor of HEAD (`git merge-base --is-ancestor C HEAD`). That is normally the integration-pass record at the parent head. A per-lane exit-report sha is a lane-child commit: after merge-back, its diff to HEAD also holds the other lanes' files, so it is the fallback, never the first choice. Then:
    - if `git diff --name-only C..HEAD` is empty, cite the record and run nothing;
    - otherwise run the resolved command over only the files in that diff.
    With no run dir (standalone), run affected-only over the branch diff against the base. Never the full suite. Build, lint and type checks are unchanged.
  - **`review-pr` step 5:** "Run the project's checks when CI hasn't" gains the same reuse rule, applied to the run dir it already receives.
  - Each gate states in its round which records it cited and what it ran.
- **Acceptance criteria:**
  1. Both files name `test-scope` and the reuse condition: the newest green record whose sha is an ancestor of HEAD (normally the integration-pass record), then the `git diff --name-only <sha>..HEAD` check.
  2. Neither instructs a full-suite run.
  3. `review-code` Inputs name the run dir.
  4. `tests/review-gates-spec.test.sh`, `tests/scope-writes.test.sh` and `tests/pr-ready-hygiene-guard.test.sh` still pass.
- **Test approach:** extend `tests/test-scope-wiring.test.sh` and run the three existing suites.
- **Test oracle:** `new contract tests`, plus the `existing suite` for criterion 4.

## Phase 3: Stack rules

**3.1: New Godot rule `godot-affected-tests`**

- **File scope:** `tool-based/godot/rules/godot-affected-tests.md` (new); `tool-based/godot/AGENTS.md`; `tests/test-scope-stack-rules.test.sh` (new).
- **Specs:** S5, S7.
- **Pattern to follow:** `tool-based/vitest/rules/vitest-changed-tests.md`, the only existing affected-only stack rule. Frontmatter as in `tool-based/godot/rules/gdscript-standards.md:1-5`.
- **Content contract:**
  - Frontmatter `domain: godot`. It applies only when the project uses gdUnit4; check the project, don't assume.
  - gdUnit4 has no import-graph or changed-files mode (A1). So the affected-only command is the project's own selector, which maps changed files to test dirs. The project names it in its instruction file.
  - Run the selected dirs with gdUnit4's path-targeted run, `addons/gdUnit4/runtest.sh -a <dir>` (one `-a` per dir), as context7 shows.
  - A project with no selector: the dae run asks once, per `test-scope`. Never run the whole test tree unasked.
  - Add a bullet to `tool-based/godot/AGENTS.md`'s Rules list.
- **Acceptance criteria:**
  1. The frontmatter is valid.
  2. The rule names `-a` and the selector fallback.
  3. The rule contains no sentence telling a dae stage to run the full suite.
  4. The `AGENTS.md` bullet exists.
- **Test approach:** a grep contract suite with positive controls.
- **Test oracle:** `new contract tests`.

**3.2: Vitest and Svelte rules drop the "full suite at integration" line**

- **File scope:** `tool-based/vitest/rules/vitest-changed-tests.md`; `tool-based/vitest/AGENTS.md`; `tool-based/svelte/rules/component-testing.md`; `tests/test-scope-stack-rules.test.sh`.
- **Specs:** S1, S7.
- **Pattern to follow:** the existing lines `vitest-changed-tests.md:3,16`, `tool-based/vitest/AGENTS.md:6-8` and `component-testing.md:19`.
- **Change:**
  - **Vitest:** the description and the "full suite runs once" bullet now say that every dae stage, including integration, runs `--changed <ref>` or `related`, and that the full suite is CI's at the merge into `main`.
  - **Svelte:** "A component is not complete until its test exists and the full suite passes" becomes "…and its affected tests pass".
- **Acceptance criteria:**
  1. None of the three files says the full suite runs at integration or that it must pass before a component is complete.
  2. Each one still names its affected command.
- **Test approach:** extend `tests/test-scope-stack-rules.test.sh`.
- **Test oracle:** `new contract tests`.

## Phase 4: Integration

**4.1: Indexes: `agent-agnostic/AGENTS.md` and `tool-based/AGENTS.md`**

- **File scope:** `agent-agnostic/AGENTS.md`; `tool-based/AGENTS.md`. These are the shared indexes.
- **Specs:** S1, S7.
- **Pattern to follow:** the rules-table rows at `agent-agnostic/AGENTS.md:58-71` and the Godot row at `tool-based/AGENTS.md:32`.
- **Change:**
  - Add a `test-scope` row to the rules table.
  - The `validate-report.sh` mention at `agent-agnostic/AGENTS.md:201` notes that `--kind exit` checks `## Tests`.
  - The Godot row gains `godot-affected-tests`.
- **Acceptance criteria:**
  1. The rows exist and match the shipped names.
  2. `tests/spec-format.test.sh` still passes. It reads `AGENTS.md`.
- **Test oracle:** `existing implementation`. Contract-tester only, no coder.

**4.2: Affected-only verification of this run**

- **File scope:** none written. The results go to the progress log's `Tests` section.
- **Specs:** S10, S6.
- **Procedure (the selector for this repo):**
  1. Take the changed-file set `git diff --name-only $(git merge-base main HEAD)..HEAD`.
  2. Select every `tests/*.test.sh` whose text contains the basename of a changed file, plus every new test file of this run.
     - Expected to include: `validate-report-exit`, `test-scope-rule`, `test-scope-wiring`, `test-scope-stack-rules`, `spec-format`, `dae-spec-wiring`, `review-gates-spec`, `push-pr-confirmation`, `push-pr-gate-refusal`, `build-dispatch-verify-scope`, `builder-launch-guard`, `workflow-setup-reuse`, `agent-shell-rules`, `scope-writes`, `pr-ready-hygiene-guard`, plus the `validate-report.sh` referrers `base-race-check-roundtrip`, `hook-registrations`, `lane-artifact-shell-guard`, `report-verdict-anchors`, `validate-report-race`.
     - The list was computed from a grep at `3be7876`. The real run recomputes it.
  3. Run each selected file. Record one `ran:` line per file with the head sha. Record one `skipped:` line saying that the rest of `tests/` is unaffected and that the full suite is CI's.
  4. Run `bash -n` on every changed `.sh`.
  5. Run `check-diff-hygiene.sh` over the run diff.
  6. Tech-agnostic sweep (S6): grep the changed `agent-agnostic/` files for `vitest|jest|pytest|gdunit|go test|cargo`, case-insensitive. Positive control: the same grep on `tool-based/vitest/rules/vitest-changed-tests.md` must hit.
- **Acceptance criteria:**
  1. Every selected suite exits 0. Any suite that already fails on `3be7876` is listed with its base result.
  2. The progress log carries the `ran:`/`skipped:` lines.
  3. Step 6 hits nothing, and its control hits.
  4. No step runs all of `tests/`.
- **Test oracle:** `existing suite`.

## Phase 5: Record

**5.1: Docs-root pages and changelog**

- **Executor:** the Record-stage `documenter`, via `document-local`. Not dispatched to a builder lane: builders are denied the docs root (see the precedent in `project-plans/completed/wizard-questions-caveman-12-12-26.md`, subphase 5.1).
- **File scope:** `docs/pipeline.md`; `docs/conventions.md`; `docs/architecture.md`; `docs/tool-based.md`; `docs/changelog`.
- **Specs:** S1, S9.
- **Change:**
  - **`docs/pipeline.md:65`:** "the full suite runs in the parent" becomes affected-only. Describe the test-command resolution and the `Tests` records wherever the pipeline page describes the build and gates.
  - **`docs/conventions.md:102-105`:** the universal rule count goes from 16 to 17, and the list gains `test-scope`. The exit-report adopter text near `:127` names `## Tests`.
  - **`docs/architecture.md:47`:** "(16)" becomes "(17)".
  - **`docs/tool-based.md:33`:** the Godot row gains `godot-affected-tests`.
  - **`docs/changelog`:** one entry.
- **Acceptance criteria:**
  1. The counts match `ls agent-agnostic/rules | wc -l`.
  2. No docs page still says a dae stage runs the full suite.
- **Test oracle:** `existing implementation`.

## Lanes

Three lanes, with disjoint file scopes:

- **Lane 1, contract:**
  - `agent-agnostic/rules/test-scope.md`
  - `agent-agnostic/rules/run-artifacts.md`
  - `agent-agnostic/hooks/validate-report.sh`
  - `tests/test-scope-rule.test.sh`
  - `tests/validate-report-exit.test.sh`
- **Lane 2, pipeline:**
  - `agent-agnostic/agents/builder.md`
  - `agent-agnostic/skills/dae/{build-dispatch,build,SKILL,diagnose,live}.md`
  - `agent-agnostic/skills/review-code/SKILL.md`
  - `agent-agnostic/skills/review-pr/SKILL.md`
  - `tests/test-scope-wiring.test.sh`

  This lane is serial inside itself: 2.1 → 2.4 share one vocabulary and one test file.
- **Lane 3, stack rules:**
  - `tool-based/godot/rules/godot-affected-tests.md`
  - `tool-based/godot/AGENTS.md`
  - `tool-based/vitest/rules/vitest-changed-tests.md`
  - `tool-based/vitest/AGENTS.md`
  - `tool-based/svelte/rules/component-testing.md`
  - `tests/test-scope-stack-rules.test.sh`

**Shared touchpoints hoisted:**

- `agent-agnostic/AGENTS.md` and `tool-based/AGENTS.md` go to 4.1.
- The docs root goes to 5.1.

**No cross-lane edges.** Lanes 2 and 3 cite the rule `test-scope` and the `ran:`/`skipped:` line shape by name only. Both are fixed verbatim in 1.1's content contract, so neither lane needs lane 1's file to exist first. 4.2 is where the three meet.

## Risks, open questions, decision points

### Decision points

**DECIDED 12-14-26.** The user answered "Accept all (Recommended)". D1–D5 each take option (a), the recommended one. The options stay below for the record.

- **D1: Where the policy text lives.**
  - **(a), recommended:** a new universal rule `test-scope`, with the skills and agents pointing at it by name. It is always on, it is stated once, and it matches the litmus "must always hold" → rule.
  - (b) Inline the policy in each of the ~9 files. No new rule, but the same text is repeated nine times and will drift.
- **D2: Enforce the `## Tests` section mechanically.**
  - **(a), recommended:** `validate-report.sh --kind exit` fails a report with no `## Tests` section or a malformed one (1.2). This is the hook edit the WARNING names. It makes "a gate can trust it" true.
  - (b) Prose only, in `builder.md`. No hook edit, but nothing checks the record.
- **D3: Where a project names its selector.**
  - **(a), recommended:** in the project's own instruction file (`AGENTS.md` / `CLAUDE.md`), read by the orchestrator at test-command resolution. No new mechanism.
  - (b) A new config var resolved by `resolve-config.sh`, such as `CLAUDE_AFFECTED_TEST_CMD`. Mechanical and unambiguous, but it adds a var outside `artifact-locations`' scheme and needs its own subphase.
- **D4: What "flag it to the user once" means.**
  - **(a), recommended:** once per run. The answer is stored in the progress log's `Test command` section and reused on resume.
  - (b) Once per project, persisted somewhere outside the run. dae has no project-scoped state store today, so this would need new storage.
- **D5: `smart-test.sh`.**
  - **(a), recommended:** no change. It defaults to `focused` (`:123`); `package` and `all` are opt-in, and it is a per-edit hook, not a dae stage.
  - (b) Also stop its `package`-mode fallback to the whole package suite (`:864-866`). That is a hook edit with its own WARNING entry and test.

### Risks

- **R1: In-flight runs.** A builder report written to the old format fails the new validator after sync. Mitigation: sync only after this PR merges, with no other dae run mid-build. Repo convention needs no backwards compatibility.
- **R2: The ask-once question is the orchestrator's.** Builders cannot ask the user, which is why resolution sits in the dispatcher (2.2) and builders return `needs-input` without a command (2.1).
- **R3: Selector grep in 4.2 over-selects.** A basename such as `SKILL.md` matches many tests. Over-selection costs time but is safe, and it is still far short of all 74 test files. The run records the real list.
- **A1 (unverified):** gdUnit4 has no hidden affected mode under `--help-advanced`. If one exists, 3.1 names it instead of the selector.

### Open questions

- None. D1–D5 are decided (above).

## Skill mapping

- **Lanes 1–3:** `builder` agents (contract-testers write the `tests/*.test.sh` suites blind from these detail blocks; coders edit the prose and the script).
- **4.1:** a builder lane, contract-tester only (oracle `existing implementation`).
- **4.2:** the orchestrator's integration pass, run exactly as the procedure above.
- **5.1:** `documenter` → `document-local`.
- **Gates:** `review-plan`, `review-code`, `review-pr`. Each gate follows the new reuse rule against this run's own records.

## Post-landing checks

- After merge, run `agent-agnostic/hooks/sync-install.sh <old>..<new>` from the main checkout. Then `diff` `~/.claude/rules/test-scope.md`, `~/.claude/hooks/validate-report.sh` and `~/.claude/agents/builder.md` against the repo copies. A mismatch is a sync bug for `docs/known-issues.md`.
- In the next dae build run in any project, confirm that the progress log gains a `Test command` section before the first dispatch and that each exit report passes the new `## Tests` check. A builder that cannot satisfy the check is a new ask.
- In the next Godot (gdUnit4) project run, confirm that the run asks once when the project names no selector, and never runs the whole test tree. A silent full run is a new ask against `test-scope`.
