# dae-run-gaps — fix four dae workflow gaps, record all six
> Archived incomplete: user decision 12-13-26: 3.4 live probe and S1/S11 run after install, which only works post-landing

## Phase syllabus

- [ ] Phase 1: Failing regression tests
  - [x] 1.1: archive refuses a spec with no Specs rows, with or without --force-incomplete   (lane 2)
  - [x] 1.2: attribution guard allows marker searches, still blocks marker writes   (lane 3)
  - [x] 1.3: builder launch guard and in-run lane-bind-on-launch cases   (lane 4)
  - [x] 1.4: workflow-setup cuts branches with no upstream   (lane 5)
  - [x] 1.5: confirmation record, check and forge-denial contract tests   (lane 1)
  - [x] 1.6: push-pr refspec, confirmation-gate and open-draft-only PR creation doc contract test   (lane 1)
- [ ] Phase 2: Fixes
  - [x] 2.1: confirm-record.sh and confirm-check.sh   (lane 1, after: 1.5)
  - [x] 2.2: forge denials in scope-writes and lane-artifact-shell-guard   (lane 1, after: 2.1)
  - [x] 2.3: push-pr gates its outward actions on confirm-check, creates PRs only in open-draft, and pushes with explicit refspecs   (lane 1, after: 1.6, 2.1)
  - [x] 2.4: dae router, build-dispatch, AGENTS index and run-artifacts rule name the confirmation record   (lane 1, after: 2.3)
  - [x] 2.5: plan-lifecycle archive spec guard counts Specs rows   (lane 2, after: 1.1)
  - [x] 2.6: no-attribution-guard subcommand boundary and search exemption   (lane 3, after: 1.2)
  - [x] 2.7: builder-launch-guard.sh and the in-run path of lane-bind-on-launch   (lane 4, after: 1.3)
  - [x] 2.8: workflow-setup --no-track   (lane 5, after: 1.4)
- [ ] Phase 3: Integrate, record, verify
  - [x] 3.1: settings wiring and hook-registration test for the two new hooks   (lane 6, after: 2.2, 2.4, 2.7)
  - [x] 3.2: known-issues entries, pipeline doc, changelog   (after: 2.5, 2.6, 2.8, 3.1)
  - [x] 3.3: Full suite and hygiene   (after: 3.2)
  - [ ] 3.4: Post-install live probe of the confirmation record   (after: 3.3)

## Goal & scope

Fix four defects found in the daedalus-games `deepdive-shadows` run (PR 52) and the agentic `dae-spec-md` run (`5a0b157`), and record all six open items in `docs/known-issues.md`. The ask, including the plan-gate decisions D1-B, D2-B, D3-B and "include D4", is in the sibling `dae-run-gaps-12-12-26.spec.md`. Item detail comes from the "Item details (orchestrator)" section of the run's progress log (`/home/icarus64/repos/agentic/.workflows/dae-run-gaps-12-12/.artifacts/progress-log.md`). The items, numbered as there:

1. **push-pr confirmation (FIX, D1-B and D4).** `push-pr` is `context: fork` (`agent-agnostic/skills/push-pr/SKILL.md:5`). Its `open-draft` step 2 and `finalize` step 5 each "hold a conversational confirmation" (`:38`, `:106`). A fork only hears the orchestrator, and an agent message is not the user's consent, so those stages never finished inside a dae run.
   - **Fix:** the orchestrator asks the user with a tagged `AskUserQuestion`. A new `PostToolUse` hook, `confirm-record.sh`, writes the user's real answer into `<run-dir>/confirmations/<action>.json`, a path every agent is denied by the Write/Edit guard and, in its hardened form, by the shell guard (Q1). The `push-pr` fork stays a fork and runs `confirm-check.sh` before each outward action. It refuses unless the check finds a fresh, matching, approved, unconsumed record that is backed by the real session transcript, which the checker locates itself by `session_id`.
   - **Honest limit:** this raises the bar. It is not proof against an agent with a shell (see R1 and S12).
   - **Q2:** only `open-draft` creates a PR. `update` and `finalize` lose their unconfirmed "retry a missing PR" steps.
   - **Push target:** every push uses the explicit refspec `<branch>:<branch>`. The parent branch had upstream `origin/dev` (orchestrator report; the gate confirmed that `git worktree add -b <b> <path> origin/<base>` sets that upstream). D4 removes the cause with `--no-track` in `workflow-setup.sh:242`.
2. **Planner routed around two hooks (RECORD ONLY).** Blocked by `pr-ready-hygiene-guard.sh` on a heredoc, a planner wrote the command to a scratch file and ran it. It then renamed the file off `.py` so `smart-test.sh` would not demand a test.
3. **Archive accepts an empty spec (FIX, D3-B).** `spec_unfinished_rows` (`agent-agnostic/hooks/plan-lifecycle.sh:78-93`) prints only non-final `S<n>` rows. A `spec.md` with no `## Specs` table, or a table with no rows, prints nothing, so the archive guard (`:342-349`) archives it. This is code-review finding 3 of `dae-spec-md-12-12-26`. Per D3-B, `--force-incomplete` will not bypass the new refusal.
4. **Attribution guard blocks marker searches (FIX).**
   - The planner reproduced this against the repo copy, which is identical to the install (`diff` rc 0, and the gate confirmed with `cmp`). The observed command, from session transcript `6058c756…`, is `git log -1 --format=%B | grep -ciE '<markers>'; git fetch -q origin dev; git merge-base --is-ancestor origin/dev HEAD && echo BASE-OK`. It exits **2**. Without the `merge-base` segment it exits **0**.
   - Cause: in the publisher regex (`no-attribution-guard.sh:31-36`), `\b` lets `merge` match `merge-base`. After any real publisher, a marker anywhere in the command blocks. So `git commit -m 'x' && git log -1 --format=%B | grep -ciE '<marker>'` also exits **2** (reproduced).
5. **Silent missing lane binding (FIX, D2-B).** `lane-bind-on-launch.sh:26-28` and `:41-42` exit 0 silently when the own-line `lane-id:` or `run-dir:` is missing, or when the run dir has no `progress-log.md`. Its tests assert that silence (cases 05a-05e, 08a). The builder only fails later, when `scope-writes.sh` denies its contract write. All five lanes of `dae-spec-md` stalled this way.
   - **Fix:** a new `PreToolUse` `Agent` hook, `builder-launch-guard.sh`, denies such a `builder` launch inside a dae build run. Per Q3, a build run is a linked parent worktree holding `.artifacts/progress-log.md`. The main-checkout chat-run marker that `resolve-scratch.sh:124-145` seeds does not count.
   - `lane-bind-on-launch.sh` stops being silent on the in-run case. That is a backstop for a guard that timed out, since a timed-out `PreToolUse` guard fails open (`docs/known-issues.md:139-141`).
6. **Pre-spec.md plans fail the new validator (RECORD ONLY).** `agent-identity-write-scope-09-26-26`, `deep-analysis-skill-08-18-26`, `none-mode-parent-08-28-26` and the parked `pixel-art-review` run (worktree `.workflows/pixel-art-review`) have no `spec.md`. Each will fail `validate-plan.sh` at its next gate. Today this is noted only as R1 in `project-plans/completed/dae-spec-md-12-12-26.md:555`.

**In scope:**
- New hooks `confirm-record.sh`, `confirm-check.sh` and `builder-launch-guard.sh`, with their tests.
- Changes to `scope-writes.sh`, `lane-artifact-shell-guard.sh`, `plan-lifecycle.sh`, `no-attribution-guard.sh`, `lane-bind-on-launch.sh` and `workflow-setup.sh`, with their tests.
- `push-pr/SKILL.md`, the dae router `SKILL.md`, `dae/build-dispatch.md` (`:18` update retry, `:45` manual-bind fallback), `agent-agnostic/AGENTS.md` and the `run-artifacts` rule.
- `agent-specific/claude/settings.json` with `tests/hook-registrations.test.sh`.
- At Record: `docs/known-issues.md`, `docs/pipeline.md`, `docs/architecture.md` and `docs/changelog`.

**Out of scope:**
- **Any change for items 2 and 6 (S10).** Amending the three proposals or the parked run is new work.
- **`comment-pr` adopting the confirmation record.** The scripts are built to be reusable: the action is a parameter (S15). Adoption is not part of this run, because standalone `comment-pr` has no run dir to hold the record, and a home for records outside a run is a location decision (open question O1). The known-issues entry for item 1 names `comment-pr` as the next adopter.
- **Lines checked and still accurate, so not edited:**
  - Gate round 1, finding 1: `push-pr/SKILL.md:73` and `docs/pipeline.md:369`. `push-pr` stays a fork.
  - Gate round 2, finding 6: `dae/document.md:11` and `:13` ("holding the D1 conversational confirmation"), `docs/pipeline.md:33` ("1 confirmation"), `agent-agnostic/AGENTS.md:217` and `rules/push-policy.md:16`. Each still says only that a conversational confirmation precedes `open-draft`/`finalize` and that `update` asks none. That stays true: the confirmation is still asked conversationally, now through `AskUserQuestion`, and the hook records it. None of these lines describes the fork accepting a relayed answer or `update` creating a PR.

This plan supersedes no plan.

## Stack & MAJOR versions

There is no package manifest or lockfile. The repo is shell and markdown (no `package.json`, `Makefile` or `go.mod` at the worktree root, checked by `ls`). The interpreters the touched files run on, as installed:

- GNU bash 5.1.16 (`bash --version`). Every hook and test is `#!/usr/bin/env bash` with `set -uo pipefail`.
- Python 3.11.7 (`python3 --version`). Hooks embed `python3 -c` blocks and use the stdlib only (`json`, `re`, `os`, `sys`, `shlex`, `time`). `shlex` with `punctuation_chars` has been in the stdlib since 3.6.
- git 2.34.1 (`git --version`).
- `awk` is mawk (`/usr/bin/mawk`), and `grep` may be ugrep (`shell-discipline`). Tests assert on output content, never on exit status alone.
- **Claude Code hook contract** (docs, fetched 12-13-26 by a docs agent):
  - `PostToolUse` payloads carry `session_id`, `transcript_path`, `cwd`, `hook_event_name`, `tool_name`, `tool_input`, `tool_response` and `tool_use_id`.
  - `agent_id` and `agent_type` are present only when the hook fires inside a subagent (https://code.claude.com/docs/en/hooks).
  - `AskUserQuestion` input is `questions[]` (`question`, `header` of at most 12 characters, 2-4 `options[]` of `label`/`description`, `multiSelect`). No pre-filled `answers` input is documented. The tool "is not currently available in subagents spawned via the Agent tool" (https://code.claude.com/docs/en/agent-sdk/user-input).
  - The `tool_response` shape for `AskUserQuestion` is **not documented**. Observed evidence: in transcript `6058c756…` the recorded `toolUseResult` holds `questions` and `answers: {<question text>: <chosen label>}`. The planner's extraction also showed an `annotations` key; gate round 3 saw only `questions` and `answers`. The recorder therefore requires only `questions` and `answers`, and ignores `annotations` whether or not it is present. For `Agent`, the same transcript's `toolUseResult` keys (`agentId`, `isAsync`, `status`, …) match the `tool_response` captured in `tests/lane-binding-e2e.test.sh:13-16`, so `tool_response` is taken to equal `toolUseResult`. That is an inference, marked A1, and 3.4 verifies it live.

## Conventions to enforce

- **Tests:** `tests/<subject>.test.sh` at the repo root, run directly with `bash`.
  - Use the house harness: `pass`/`fail` counters, `mktemp -d` scratch dirs in `SCRATCH_DIRS` cleaned by a trap, a `bash -n` case 00, a final `N passed, M failed` line, and exit 1 on any failure. Model: `tests/lane-bind-on-launch.test.sh`.
  - Drive hooks by piping a JSON payload built with `python3 -c 'json.dumps(...)'` (`build_payload` in that file).
- **No test compares against `main` or any branch.** Every negative assertion has a positive control (`verify-dont-assume`).
- **Fail open, except where a guard denies.** On bad input (garbage or empty stdin, non-object JSON), guards exit 0 silently. The confirmation pair is the one deliberate exception, and it fails CLOSED:
  - `confirm-record.sh` writes nothing on any doubt.
  - `confirm-check.sh` refuses on any doubt.
  A missing record stalls a publish; it never forges one.
- **Exit 2 plus stderr** is the house way for a hook to talk to the model (`lane-bind-on-launch.sh:48-51`). A `PreToolUse` deny uses exit 2 with the reason on stderr, like `scope-writes.sh`.
- **Guarded names (one consistent set).**
  - The guard protects two strings: `confirmations` (the record dir) and `confirm-record` (the recorder, `confirm-record.sh`).
  - Nothing in the run's workflow runs a command that contains either string, except the read-only allowlisted ones. Those are `cat`/`ls`/`grep` reads, `git add <path>`, and `git commit` with a plain `-m` string.
  - The recorder keeps its name because no step must run it by name. The harness runs it from `settings.json`, which is edited with the Edit tool. `sync-install.sh` copies it without naming it. Its test is `tests/confirm-check.test.sh`.
  - Every other name the plan asks anyone to run avoids both strings:
    - `confirm-check.sh`
    - `tests/confirm-check.test.sh`
    - `tests/push-pr-confirmation.test.sh` (singular `confirmation` does not match `\bconfirmations\b`)
    - `tests/scope-writes.test.sh`
    - `tests/lane-artifact-shell-guard.test.sh`
  - Nobody runs a hook directly or runs a by-hand `bash -n` on the recorder. Each suite's case 00 runs `bash -n` inside the test process, where the guard does not apply.
  - F17 and F18 prove the test commands are allowed and the protected name is still denied.
- **Commit messages that name a guarded string use a plain `-m '<text>'`,** never the `"$(cat <<'EOF' …)"` heredoc form. The read-only rule rejects `$(`, so a heredoc commit message that mentions `confirm-record` is denied (F18). The guard is not live until `sync-install.sh` runs after landing; until then this is a build habit, and afterwards it is enforced.
- **Run-dir convention:** a `run-dir:` value is the `.artifacts` directory that holds `progress-log.md` (`tests/lane-binding-e2e.test.sh:15`, `scope-writes.sh:284`).
- **`minimal-code-comments`.** No banner comments and no comments that narrate tests. One header line per file, as the neighbours have, is the ceiling.
- **Attribution in fixtures.** `check-diff-hygiene.sh:98-105` flags any added line that STARTS with a marker followed by `:`, or with a bare session URL. Guard-test fixtures keep markers inside a quoted command string, never at line start.
- **Builders cannot write the docs root or the plans dir** (`scope-writes.sh:311-319`). 3.2 is the documenter's work at Record.
- **Optional inputs are not dead code.** Remove no hook option or skill arg just because no caller passes it today.
- **No attribution trailers** in any commit made by this run. This repo lands through `push-main`, never by force-push.

## Phase 1: Failing regression tests

Each lane's first subphase is its failing regression test, written and observed red on the unfixed tree before its fix subphase starts. The test oracle for each fix is its Phase 1 test plus the `existing suite`.

**1.1: archive refuses a spec with no Specs rows, with or without --force-incomplete**

- **Specs:** S3, S9
- **File scope:** `tests/plan-lifecycle.test.sh` (append cases after the spec block, `:1054` onward).
- **Test oracle:** new contract tests.
- **Pattern to follow:** `spec_archive_case` and `new_spec_repo` (`tests/plan-lifecycle.test.sh:1068-1125`).
- **Reproduction:** a fully ticked `plan.md` beside a `spec.md` that holds only `# Spec: job\n`. Running `plan-lifecycle.sh archive <dir>` is observed to give rc 0 and archive. Expected: rc 1, with the dir left in place.
- **Cases:**
  - (a) No `## Specs` heading → refuse.
  - (b) A header and separator row with no data rows → refuse.
  - (c) Only non-`S<n>` IDs (e.g. `X1`) → refuse.
  - (d) The refusal's stderr names the missing Specs rows, so it is distinct from the open-row message.
  - (e) Case (a) with `--force-incomplete <reason>` → still refuses, and the dir is in place (D3-B).
  - (f) Positive control, reusing case 38: an all-`met` spec archives.
  - (g) Positive control for the flag: case 45 (`--force-incomplete` with an open row) still archives. That proves (e) refuses because of the empty table, not because the flag is broken.
  - Case 46 (no `spec.md` at all) stays green, unchanged.
- **Acceptance:** (a)-(e) are red today, and (f) and (g) are green. All green after 2.5.

**1.2: attribution guard allows marker searches, still blocks marker writes**

- **Specs:** S4, S5, S9
- **File scope:** `tests/no-attribution-guard.test.sh` (new; this hook has no test today, checked by `ls tests`).
- **Test oracle:** new contract tests.
- **Pattern to follow:** the `tests/lane-bind-on-launch.test.sh` harness. The payload is `{"tool_input":{"command":<cmd>}}`.
- **Allow cases** (expect rc 0 and empty stderr):
  - A1, the reproduction: the observed command verbatim. Red today.
  - A2: `git merge-base --is-ancestor origin/dev HEAD` followed by a marker `grep`.
  - A3: `git commit -m 'fix: x' && git log -1 --format=%B | grep -ciE '<marker>'`. Red today.
  - A4: `rg -i '<marker>' docs/`.
  - A5: `git commit-graph write; grep -c '<marker>' f`.
- **Block cases** (expect rc 2, with `BLOCKED` on stderr):
  - B1: `git commit -m '<marker>: x'`.
  - B2: `gh pr create --body '<session URL>'`.
  - B3: `gh pr edit 5 --body "...<marker>..."`.
  - B4: `MSG='<marker>: x'; git commit -m "$MSG"`.
  - B5: `git commit -m 'a; grep <marker> b'`.
  - B6: `printf '<marker>: x' | git commit -F -`.
  - B7: `grep -h '<marker>' notes.txt | git commit -F -`.
  - B8: `git merge feature -m '<marker>: x'`.
  - B9: unbalanced quotes with a publisher and a marker (fail closed).
  - B10: `sudo git tag -a v1 -m '<marker>'`.
  - B11 (gate finding 2): `git commit -m "$(grep -h '<marker>' f)"`.
  - B12: the same as B11 with the substitution unquoted.
  - B13 (gate round 2, finding 3): `grep -h '<marker>' notes > msg; git commit -F msg`. A search with an output redirect is not exempt.
  - B14: the same with `>>`, and with `| tee msg`.
- **Inert cases** (rc 0): empty stdin; garbage JSON; no `command`; and a heredoc body holding a marker, with a `git commit` outside the heredoc that has no marker (the existing heredoc strip at `:22-26`).
- **Acceptance:** A1, A2, A3 and A5 are red today. B1-B14 are green today and are the positive controls. All green after 2.6.

**1.3: builder launch guard and in-run lane-bind-on-launch cases**

- **Specs:** S6, S9
- **File scope:** `tests/builder-launch-guard.test.sh` (new) and `tests/lane-bind-on-launch.test.sh` (edit cases 05a-05e and 08a; add cases).
- **Test oracle:** new contract tests.
- **Pattern to follow:** `tests/lane-bind-on-launch.test.sh` (`build_payload`, `new_run_dir`, `assert_inert`, case 10's stderr assertions).
- **Fixture:** a scratch git repo with a LINKED worktree `<wt>` (`git worktree add`), holding `<wt>/.artifacts/progress-log.md` and `<wt>/project-plans/x/plan.md`. That is the only shape that counts as a build run (Q3). A prompt is "in a run" when it names `<wt>/project-plans/x/plan.md`, or when the payload `cwd` is under `<wt>`. "Outside a run" means any other location: a scratch dir with no marker anywhere up its path, or a main checkout carrying only a chat-run marker (G13, G14).
- **`builder-launch-guard.test.sh`** (payload `hook_event_name: PreToolUse`, `tool_name: Agent`, with no `tool_response`):
  - G1, the reproduction: a builder prompt in a run that names the plan path but has no `lane-id:`/`run-dir:` lines → rc 2. Stderr names the missing field(s) and the two required own-line forms.
  - G2: `lane-id` is missing → rc 2.
  - G3: `run-dir` is missing → rc 2.
  - G4: relative `run-dir` → rc 2.
  - G5: malformed `lane-id` (`lane1`, `L1`) → rc 2.
  - G6: the `run-dir` has no `progress-log.md` → rc 2.
  - G7: in a run only by `cwd` → rc 2.
  - G8: a complete prompt (`lane-id: l1`, `run-dir: <wt>/.artifacts`) → rc 0, silent. This is the positive control for "only blocks what it should".
  - G9: `subagent_type` `coder`, `Explore`, `general-purpose`, `planner` or `""`, with the G1 prompt → rc 0 for each.
  - G10: the G1 prompt outside a run → rc 0.
  - G11: a payload carrying `agent_id` (a launch from a subagent) → rc 0.
  - G12: garbage, empty or non-object input → rc 0.
  - G13 (Q3): the fixture repo's MAIN checkout carries the chat-run marker `<repo>/.artifacts/progress-log.md`, seeded by running the real `resolve-scratch.sh` in that repo. The G1 prompt names `<repo>/project-plans/x/plan.md` and `cwd` is `<repo>` → rc 0.
  - G14 (Q3, documents the decision): the main checkout also carries `.artifacts/dae-role` (the `-w none` layout, `dae/worktree-modes.md:15`) → rc 0. See R8.
  - Positive control for G13 and G14: the same prompt with `cwd` and plan path moved to the linked worktree `<wt>` → rc 2. That proves G13 and G14 pass because of where the marker sits, not because the guard is inert.
- **`lane-bind-on-launch.test.sh`:**
  - 05a-05e and 08a split in two. Their current payloads, whose `run-dir` or `cwd` is outside any run, stay inert (rename to "outside a run"). Add an in-run twin of each that expects rc 2 with stderr naming `builder-launch-guard` and `lane-bind.sh`, and nothing written.
  - 04, 06b/06c, 07a-07d and 09 stay inert.
- **Acceptance:** G1-G7 and the in-run twins are red today (the guard does not exist; lane-bind-on-launch is silent). G8-G12 and the outside-run cases pass after 2.7.

**1.4: workflow-setup cuts branches with no upstream**

- **Specs:** S14, S9
- **File scope:** `tests/workflow-setup-reuse.test.sh` (append a case).
- **Test oracle:** new contract tests.
- **Pattern to follow:** that file's `init_repo`, `step`, `run_setup` and `get_field` helpers. Model the new case on its existing cases.
- **Reproduction:** clone a fixture repo from a bare `origin`, then run `workflow-setup.sh` with `--base origin/main` and a new `--name`. Observed: `git -C <wt> rev-parse --abbrev-ref @{upstream}` prints `origin/main` (the gate verified this behaviour by hand). Expected: no upstream, so the command fails, with "no upstream" in stderr.
- **Positive control:** in the same fixture, `git branch --track probe origin/main` followed by `rev-parse --abbrev-ref probe@{upstream}` prints `origin/main`. That proves the assertion can see an upstream.
- **Acceptance:** red today, green after 2.8. The existing reuse cases stay green.

**1.5: confirmation record, check and forge-denial contract tests**

- **Specs:** S1, S11, S12, S13, S15, S9
- **File scope:** `tests/confirm-check.test.sh` (new; it covers both the recorder and the checker, and its name contains neither guarded string), plus appended cases in `tests/scope-writes.test.sh` and `tests/lane-artifact-shell-guard.test.sh`.
- **Test oracle:** new contract tests. The interface is fixed here, so tester and coder share it:
  - **Tag:** the `AskUserQuestion` `question` text contains `[confirm action=<action> repo=<owner/name> branch=<branch> pr=<n|none> run-dir=<abs>]`, with `<action>` matching `^[a-z][a-z0-9-]*$`.
  - **Approve label:** `Approve`, optionally followed by ` (Recommended)`.
  - **Record:** written at `<run-dir>/confirmations/<action>.json` as `{action, repo, branch, pr, answer, tool_use_id, session_id, answered_at}`, where `answered_at` is epoch seconds and `session_id` is the payload's own field. The record carries no transcript path.
  - **Check:** `confirm-check.sh --run-dir <abs> --action <a> --repo <owner/name> --branch <b> --pr <n|none> [--max-age <sec>, default 900] [--consume]`. Exit 0 passes; exit 1 refuses with the reason on stderr.
  - **Transcript lookup (Q1):** the checker globs `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/*/<session_id>.jsonl` and requires exactly one match. A `session_id` that is not `^[A-Za-z0-9-]+$` is refused before the glob. Tests pin `HOME` to a scratch dir.
- **Recorder cases.** Pipe a `PostToolUse` payload whose `tool_response` is `{questions, answers}`. R11 adds `annotations`; the recorder requires only `questions` and `answers`.
  - R1: a tagged question answered `Approve` → the record exists with every field and the answer verbatim.
  - R2: answered with another label → the record exists with that answer. The check refuses it (see K4).
  - R3: an untagged question → nothing written.
  - R4: a payload carrying `agent_id` → nothing written.
  - R5: `tool_input.answers` present → nothing written.
  - R6: a `run-dir` with no `progress-log.md`, or a relative one → nothing written.
  - R7: a malformed tag, or an action outside the pattern → nothing written.
  - R8: `tool_name` is not `AskUserQuestion` → nothing written.
  - R9: no `answers` in `tool_response` → nothing written.
  - R10: two tagged questions in one call → each action gets its own record.
  - R11: the R1 payload with an extra `annotations: {}` key → the same record as R1. R1 itself has no `annotations` key, so a recorder that requires `annotations` fails R1.
- **Checker cases** (the record is built by R1, so the recorder is the fixture source):
  - K1, positive: a matching record, and a transcript at `$HOME/.claude/projects/p/<session_id>.jsonl` (HOME pinned to scratch) that holds the `tool_use_id`'s `AskUserQuestion` result with the same answer → exit 0.
  - K2: `--consume` passes once, then exits 1 ("consumed").
  - K3: `answered_at` older than `--max-age` → exit 1 ("expired").
  - K4: the answer is not the approve label → exit 1.
  - K5-K8: action, repo, branch or PR mismatch → exit 1 each, with stderr naming the field.
  - K9: the transcript lacks the `tool_use_id`, or holds a different answer for it → exit 1 ("not in transcript").
  - K10: no record → exit 1.
  - K11: the record is not valid JSON → exit 1.
  - K12 (S15): the same pass and refuse behaviour with `--action comment-pr`.
  - K13 (Q1, a planted transcript): the record also carries an extra `transcript_path` field pointing at a scratch file that holds a matching answer, while the real `<session_id>.jsonl` lacks it → exit 1. The checker ignores the stored path.
  - K14: two `<session_id>.jsonl` files under different `projects/*` dirs → exit 1 ("ambiguous transcript").
  - K15: a `session_id` of `../x` or `*` → exit 1 before any glob.
  - K16: no transcript for the `session_id` → exit 1.
  - CLAUDE_CONFIG_DIR control: with `CLAUDE_CONFIG_DIR` set to a second scratch dir that holds the transcript, K1 passes. That proves the override is honoured.
- **Forge cases:**
  - `scope-writes.test.sh` F1-F3: Write and Edit to `<wt>/.artifacts/confirmations/push-pr-finalize.json` are denied (exit 2) with `agent_type` unset (main session), with `builder`, and with `documenter`. F4 is the positive control: the same session's Write to `<wt>/.artifacts/explore-map-x-12-13-26.md` under the planner role stays allowed, as today.
  - `lane-artifact-shell-guard.test.sh`, with each case run both from the main session and from a subagent:
    - F5: `echo x > <wt>/.artifacts/confirmations/a.json` → denied.
    - F6: `tee`, `cp` and `sed -i` onto that path → denied.
    - F7: `printf '{}' | ~/.claude/hooks/confirm-record.sh` → denied.
    - F8: `bash agent-agnostic/hooks/confirm-record.sh < f` → denied.
    - F9 (positive control, read-only allowlist): `cat agent-agnostic/hooks/confirm-record.sh`, `git add agent-agnostic/hooks/confirm-record.sh`, `git commit -m 'feat: confirm-record' -- agent-agnostic/hooks/confirm-record.sh`, `ls <wt>/.artifacts/confirmations/` and `grep -r x <wt>/.artifacts/confirmations/` → allowed.
    - Gate round 2 probes, one case each, all → denied:
      - F10: `bash -c 'echo x > <wt>/.artifacts/confirmations/a.json'`.
      - F11: `python3 -c "open('<wt>/.artifacts/confirmations/a.json','w').write('{}')"`.
      - F12: `awk 'BEGIN{print 1 > "<wt>/.artifacts/confirmations/a.json"}'`.
      - F13: `p=<wt>/.artifacts/confirmations/a.json; echo x > $p`.
      - F14: `cd <wt>/.artifacts/confirmations && echo x > a.json`.
      - F15: `sh -c "$(printf 'confirm-record.sh')"`. The name is in the text.
    - F17 (gate round 3, the plan's own commands are allowed). Each → allowed:
      - `bash tests/confirm-check.test.sh`
      - `bash tests/push-pr-confirmation.test.sh`
      - `bash -n agent-agnostic/hooks/confirm-check.sh`
      - `bash tests/scope-writes.test.sh`
      - `bash tests/lane-artifact-shell-guard.test.sh`
      - `git commit -m 'feat(hooks): confirm-record and confirm-check' -- agent-agnostic/hooks/confirm-record.sh`
    - F18 (positive control for F17: the protected name is still denied). Each → denied:
      - `bash -n agent-agnostic/hooks/confirm-record.sh`
      - `bash tests/confirm-record.test.sh` (a name the plan deliberately does not use)
      - the heredoc commit form `git commit -m "$(cat <<'EOF'` … `confirm-record` … `EOF` `)"`
    - F16 (positive control for F10-F13): the same four commands aimed at `<wt>/.artifacts/scratch.txt` → allowed. That proves the deny is keyed on the protected text, and a fixture that blocks everything would fail here.
    - Residual gap, documented and not tested as passing: an interpreter path built by concatenation (`'confirm'+'ations'`) or a glob. It is named in S12, R1 and the known-issues entry.
- **Acceptance:** every R, K and F case except F4, F9, F16 and F17 is red today (no scripts, no deny rules). All green after 2.2.

**1.6: push-pr refspec, confirmation-gate and open-draft-only PR creation doc contract test**

- **Specs:** S1, S2, S16, S9
- **File scope:** `tests/push-pr-confirmation.test.sh` (new).
- **Test oracle:** new contract tests.
- **Pattern to follow:** `tests/push-pr-gate-refusal.test.sh`, which reads `SKILL.md` as its subject and extracts the `<!-- marker -->` fenced blocks.
- **Cases:**
  1. The frontmatter still has `context: fork`. This is a guard against the rejected inline option.
  2. Every `git push` line in `push-pr/SKILL.md`, other than lines that only forbid `--force`, contains the literal refspec `<branch>:<branch>` (gate finding 3: one form, `<branch>:<branch>`, used by both the text and the matcher). Count at least 3 such lines.
  3. A `<!-- confirm-check-open-draft -->` fenced `sh` block and a `<!-- confirm-check-finalize -->` block exist. Each runs `confirm-check.sh` with `--action push-pr-open-draft` or `--action push-pr-finalize`, and with `--consume`.
  4. Executing each extracted block against a 1.5-style fixture record works both ways: rc 0 when the record matches, and non-0 when the record is missing.
  5. The open-draft step text places the check before the push, and the finalize step text places it before `gh pr ready` (checked by line order within each section).
  6. Positive control for case 2's matcher: the string `git push origin feature/x` fails it, and `git push origin <branch>:<branch>` passes it.
  7. (Q2) Within `SKILL.md`, the `### \`--stage update\`` section and the `### \`--stage finalize\`` section contain no `gh pr create`, no `create_pull_request`, and no "Retry a missing PR" step. The finalize section says a missing PR is a refusal that names `open-draft`. The `open-draft` section still contains `gh pr create --draft` (positive control).
  8. (Q2) `dae/SKILL.md`'s "Open the draft PR" bullet and `dae/build-dispatch.md` step 4 contain no "retry" of the open at an `update` event. Each says a declined or failed open is retried only by re-running `open-draft` with a new confirmation.
- **Acceptance:** cases 2-5, 7 and 8 are red today, and cases 1 and 6 are green. All green after 2.4.

## Phase 2: Fixes

**2.1: confirm-record.sh and confirm-check.sh**

- **Specs:** S11, S13, S15
- **File scope:** `agent-agnostic/hooks/confirm-record.sh` (new) and `agent-agnostic/hooks/confirm-check.sh` (new).
- **Test oracle:** 1.5, with the R and K cases.
- **Pattern to follow:** the `lane-bind-on-launch.sh` structure (bash wrapper around an embedded `python3 -c` block that validates the payload, with a single write at the end). Atomic write: temp file in the same dir, then `mv`.
- **Behaviour:** exactly the interface fixed in 1.5. In addition:
  - **Recorder:** requires `tool_response.questions` and `tool_response.answers` only, and ignores `annotations` (R1, R11). It never prints to stdout and always exits 0 (`PostToolUse` cannot undo a tool call). It never overwrites a record with a non-tagged payload. The question text is matched to its answer by the `answers` key, which is the full question text.
  - **Checker transcript cross-check (Q1):** the checker finds the transcript itself, as fixed in 1.5 (`${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/*/<session_id>.jsonl`, exactly one match, `session_id` validated first). Any path field in the record is ignored. In that JSONL, a line must exist whose message content holds a `tool_result` with the record's `tool_use_id`, and whose `toolUseResult.answers` maps the tagged question to the same answer.
  - **Consuming:** `--consume` deletes the record only after every check passes.
- **Acceptance:** the 1.5 R and K cases are green.

**2.2: forge denials in scope-writes and lane-artifact-shell-guard**

- **Specs:** S12
- **File scope:** `agent-agnostic/hooks/scope-writes.sh` and `agent-agnostic/hooks/lane-artifact-shell-guard.sh`.
- **Test oracle:** the 1.5 F cases, plus the existing suites (`scope-writes.test.sh`, `lane-artifact-shell-guard.test.sh`, `lane-binding-e2e.test.sh`, `l6-role-escalation-e2e.test.sh`).
- **Pattern to follow:**
  - `scope-writes.sh`: add an unconditional deny before the lane-file block (`:272`) and before the `marked` early exit (`:296-302`), for any path matching `/\.artifacts/(.*/)?confirmations/`. Every role is denied, because the builder role's deny-list would otherwise allow it.
  - `lane-artifact-shell-guard.sh`:
    - Extend `TARGET`/`VAR_TARGET` (`:40-46`) with the confirmations path.
    - Add a `confirm-record.sh` invocation deny next to the `lane-bind.sh` one (`:193-196`), for every caller, not only subagents.
    - **Q1 text deny**, run before the per-segment parse so that it also covers `bash -c`, interpreters and variables. If the raw command text matches `\bconfirmations\b` or `confirm-record`, the command is denied for every caller unless it is read-only. Read-only means all three of these hold:
      - Every command word in every list element and pipeline stage is on the allowlist: `cat head tail less wc ls stat file grep egrep fgrep rg ugrep diff cmp sha256sum`, plus `git` with `add`, `commit`, `diff`, `log`, `show`, `status`, `blame`, `grep`, `ls-files` or `rev-parse`.
      - No output redirect is present (`>`, `>>`, `>|`, `&>`).
      - No `$(`, backtick, `eval` or `-c` argument is present.
    - The deny message names the confirmation record, `AskUserQuestion` as the only way to create one, and the read-only allowlist.
- **Acceptance:** the F cases are green, F16 included, and the existing guard suites stay green.

**2.3: push-pr gates its outward actions on confirm-check, creates PRs only in open-draft, and pushes with explicit refspecs**

- **Specs:** S1, S2, S16
- **File scope:** `agent-agnostic/skills/push-pr/SKILL.md`.
- **Test oracle:** 1.6, plus the existing `push-pr-gate-refusal`, `push-pr-coverage-check` and `push-pr-plan-archive` tests. Their marked blocks stay byte-identical.
- **Pattern to follow:** the existing marked-block style (`<!-- pr-gate-check -->`, `:56-61`).
- **Change:**
  - Keep `context: fork`.
  - In `open-draft` step 2 and `finalize` step 5, replace "hold a conversational confirmation" with the marked `confirm-check.sh … --consume` blocks.
    - The caller passes the run dir, and the fork derives the repo (`gh repo view --json nameWithOwner -q .nameWithOwner`), the branch and the PR.
    - A refusal is the "failed-or-declined" outcome. Nothing is pushed or flipped, and the report names the missing or failed condition and the tagged question the orchestrator must ask.
  - Add a short "How the user confirms" note:
    - The orchestrator asks the tagged `AskUserQuestion`, and the hook records the answer.
    - No agent message, argument or file written by an agent counts.
  - Make every push explicit: `git push -u origin <branch>:<branch>` (`:38`) and `git push origin <branch>:<branch>` (`:48`, `:104`). Add one sentence: never a bare `git push`.
  - **Q2:**
    - Delete `update` step 3 ("Retry a missing PR", `:49`) and `finalize` step 4 (`:105`).
    - `update` now only commits listed stragglers and pushes.
    - `finalize` with no open PR refuses before any commit or push, and names `open-draft` (with a new confirmation) as the way to open one.
    - Update the stage returns (`:151-153`) and the "When to use" list (`:17-20`) so no text says a later stage opens a PR. Also update the `open-draft` "retried at the next `update` event" sentence (`:38`).
  - Leave "A denial is not unavailability" unchanged.
- **Acceptance:** 1.6 is green, and the three existing push-pr tests stay green.

**2.4: dae router, build-dispatch, AGENTS index and run-artifacts rule name the confirmation record**

- **Specs:** S1, S15, S16, S6
- **File scope:** `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/skills/dae/build-dispatch.md`, `agent-agnostic/AGENTS.md` and `agent-agnostic/rules/run-artifacts.md`.
- **Test oracle:** existing suite (`dae-spec-wiring.test.sh`, `report-middle-contract.test.sh`), plus a sweep grep listed in the acceptance criteria.
- **Pattern to follow:** the D1 bullet (`dae/SKILL.md:152`) and the "Open the draft PR" bullet (`:146`). The run-dir contents list is in `run-artifacts.md` (the `lanes/<lane-id>.agent` entry).
- **Change:**
  - The D1 bullet states the mechanism. Before `open-draft` and `finalize`, the orchestrator asks the user with `AskUserQuestion`, with the `[confirm …]` tag in the question and an `Approve` option. It then invokes the fork. It never tells the fork the user agreed.
  - `AGENTS.md:94` (the push-pr row) names the confirmation record.
  - `run-artifacts.md` adds `confirmations/<action>.json`: written only by `confirm-record.sh`, denied to every agent, single-use, and expiring.
  - **Q2:**
    - `dae/SKILL.md:146` ("retry the open exactly once, at the next `update` event") becomes: a declined or failed open is recorded and retried only by re-running `open-draft` after a new confirmation.
    - `build-dispatch.md:18` ("THIS event is the single D5 retry point") is rewritten the same way.
  - **Gate round 2, finding 7:** `build-dispatch.md:45` keeps the manual `lane-bind.sh` fallback only for a bind failure (exit 2 from `lane-bind-on-launch.sh`). It says that a launch missing `lane-id:`/`run-dir:` is denied by `builder-launch-guard.sh`, and the fix there is to relaunch with the two lines. This file is lane 1's, so lane 4 does not touch it.
- **Acceptance:**
  - 1.6 cases 7 and 8 are green.
  - The sweep is narrowed to this lane's own files: `grep -n "retry\|conversational confirmation" agent-agnostic/skills/dae/SKILL.md agent-agnostic/skills/dae/build-dispatch.md agent-agnostic/skills/push-pr/SKILL.md agent-agnostic/AGENTS.md`. It finds no line where the fork accepts a relayed confirmation, or where `update`/`finalize` opens a PR.
  - The lines outside scope are listed as still accurate in Goal & scope.

**2.5: plan-lifecycle archive spec guard counts Specs rows**

- **Specs:** S3
- **File scope:** `agent-agnostic/hooks/plan-lifecycle.sh`.
- **Test oracle:** 1.1, plus the existing `plan-lifecycle`, `push-pr-plan-archive` and `push-main-plan-lifecycle` tests. The last two use all-`met` two-row specs (`:113`, `:264-266`).
- **Pattern to follow:** `spec_unfinished_rows` (`:78-93`). Add a sibling `spec_row_count`, using the same section walk and `S<n>` test.
- **Change:** in archive, when `spec.md` exists and the count is 0, refuse with `err "spec has no Specs rows (S<n>) under '## Specs'; add them to spec.md"`. The refusal sits OUTSIDE the `force_incomplete_set` condition (D3-B), so it comes before the open-rows check. `check`, `promote` and `adopt` are untouched.
- **Acceptance:** 1.1 is green, and case 46 is unchanged.

**2.6: no-attribution-guard subcommand boundary and search exemption**

- **Specs:** S4, S5
- **File scope:** `agent-agnostic/hooks/no-attribution-guard.sh`.
- **Test oracle:** 1.2.
- **Pattern to follow:** the existing embedded Python. The heredoc strip (`:22-26`) and the error text (`:43-52`) stay unchanged.
- **Change:**
  1. **Boundary.** Replace `\b` after the subcommand with `(?=\s|$|[;&|)])`.
  2. **Search exemption.** Tokenize with `shlex.shlex(cmd, posix=True, punctuation_chars=True)` and `whitespace_split=True`. A marker appearing only in the arguments of a search command (`grep`, `egrep`, `fgrep`, `rg`, `ugrep`, `git grep`, `git log --grep=`) is not counted, provided that command's list element (the tokens between `;`, `&&`, `||`, `&` and newline) contains no publisher, and the search has no output redirect (`>`, `>>`, `>|`, `&>`) and does not pipe into `tee`. That closes B13 and B14. Every other marker occurrence counts, as today.
     - `shlex` with `punctuation_chars` splits `$(…)` unevenly: quoted it is one token, unquoted it is broken into `$`, `(`, words and `)`. B11 (quoted) and B12 (unquoted) are the oracle for the command-substitution case, and the coder must make both pass, however the tokens fall. B11 and B12 stay blocked because the search sits inside a publisher's own list element: a quoted `$(…)` is one token of the `git commit` element, and an unquoted one splits into tokens of that same element.
  3. **Fail closed.** If `shlex` raises, fall back to today's whole-command scan.
- **Acceptance:** 1.2 is fully green.

**2.7: builder-launch-guard.sh and the in-run path of lane-bind-on-launch**

- **Specs:** S6
- **File scope:** `agent-agnostic/hooks/builder-launch-guard.sh` (new) and `agent-agnostic/hooks/lane-bind-on-launch.sh`.
- **Test oracle:** 1.3, plus `lane-binding-e2e.test.sh`.
- **Pattern to follow:** the `lane-bind-on-launch.sh` payload parsing (`:12-28`). For the in-run ascent, follow `lane-artifact-shell-guard.sh:106-114`: walk up from a path to a dir holding `.artifacts/progress-log.md`.
- **Change:**
  - **`builder-launch-guard.sh` (`PreToolUse`):**
    - Acts only when `tool_input.subagent_type == "builder"` and the payload has no `agent_id`.
    - "In a dae build run" (Q3) means the payload `cwd`, or any absolute path token in the prompt, ascends to a dir that holds `.artifacts/progress-log.md` AND is a linked git worktree. `git -C <dir> rev-parse --git-dir` must differ from `--git-common-dir`, the same test as `lane-artifact-shell-guard.sh:114-115`. A main-checkout marker (the chat-run marker, or the `-w none` layout) does not count (G13, G14).
    - In a run, it denies (exit 2) when the own-line `lane-id: l<n>` is missing or malformed, or the own-line `run-dir: <abs>` is missing, relative, or lacks `progress-log.md`. Stderr names each missing field, the exact required lines, and `build-dispatch.md` as the template.
    - In every other case it exits 0 silently.
  - **`lane-bind-on-launch.sh`:** the in-run cases that today hit the silent exits at `:26-28` and `:41-42` now exit 2. The message says the launch slipped past `builder-launch-guard` and names the manual `lane-bind.sh` fix with the agentId. Outside a run, the behaviour is unchanged.
  - The in-run ascent is a small function in each script. Two short copies are preferred over a new sourced file, matching `scope-writes.sh`'s own duplication note at `:77`.
- **Acceptance:** 1.3 is green, and the e2e test is green.

**2.8: workflow-setup --no-track**

- **Specs:** S14
- **File scope:** `agent-agnostic/hooks/workflow-setup.sh`.
- **Test oracle:** 1.4, plus the existing `workflow-setup-reuse.test.sh`.
- **Change:** `git worktree add --no-track "$path" -b "$branch" "$base"` at `:242`. The reuse paths (`:226-239`) are untouched.
- **Acceptance:** 1.4 is green, and the existing cases are green.

## Phase 3: Integrate, record, verify

**3.1: settings wiring and hook-registration test for the two new hooks**

- **Specs:** S6, S11
- **File scope:** `agent-specific/claude/settings.json` and `tests/hook-registrations.test.sh`. This is the serialized integration subphase: lanes 1 and 4 each add a hook, and only this subphase touches the shared registry.
- **Test oracle:** existing suite (`hook-registrations.test.sh`, extended first: add the rows, observe red, then wire).
- **Pattern to follow:** the `PostToolUse` `Agent` group (`settings.json:228-236`), and the `TABLE`/`COUNTS` rows (`hook-registrations.test.sh:21-50`).
- **Change:**
  - Add `PreToolUse` matcher `Agent` → `~/.claude/hooks/builder-launch-guard.sh` (timeout 30).
  - Add `PostToolUse` matcher `AskUserQuestion` → `~/.claude/hooks/confirm-record.sh` (timeout 30).
  - Add a `PRE_AGENT` row with count 1, and a `POST_ASK` row with count 1. No `if:` narrowing (`docs/known-issues.md:148`).
- **Acceptance:** `hook-registrations.test.sh` is green, and its built-in syntax check passes for both new hooks. That check runs `bash -n` inside the test process; nobody runs `bash -n` on the recorder by hand (Conventions).

**3.2: known-issues entries, pipeline doc, changelog**

- **Specs:** S7, S8, S10
- **File scope:** `docs/known-issues.md`, `docs/pipeline.md`, `docs/architecture.md` and `docs/changelog`. Written by the `documenter` at Record.
- **Test oracle:** existing implementation. The shipped hooks and skill after 3.1 are the truth that each doc claim is checked against at the PR gate.
- **Pattern to follow:** the page's **Limitation.** / **Source.** / **Status.** shape (`docs/known-issues.md:9-10`, e.g. `:242-256`), and the dated `## 12-12-26` changelog section (`docs/changelog:3`). Use a `## 12-13-26` section.
- **Content:**
  - Six `## ` entries, one per item.
  - Items 2 and 6 are recorded with Status "No plan" and name what would close each.
  - Items 1, 3, 4 and 5 are recorded with Status "Fixed by `dae-run-gaps-12-12-26`, awaiting removal".
    - The item 1 entry describes the tagged question, the hook-written record, `confirm-check.sh`, the forge denials, the explicit refspec and `--no-track`. It names `comment-pr` as the next adopter and the open home for records outside a run (O1).
    - The item 5 entry describes `builder-launch-guard.sh` and the `lane-bind-on-launch` backstop.
  - Also record the residual gap from R1 under item 1, in these terms. The record is hard to forge but not fake-proof against an agent with a shell. An interpreter can write the record through a path built by concatenation or a glob, and append a matching line to the real session transcript. Do not use "two coordinated writes" or any wording that implies one interpreter call cannot do it.
  - Record the S1 enforcement limit under item 1: the gate is `push-pr`'s own marked blocks, and no harness hook stops an unconfirmed push, PR creation or ready-flip.
  - Record under item 5 that `-w none` runs get no launch guard (R8).
  - `docs/pipeline.md`:
    - The hook list (`:320-360`) gains `confirm-record.sh`, `confirm-check.sh` and `builder-launch-guard.sh`, and records that `update` no longer opens a PR (`:139` context).
  - `docs/architecture.md:51-55` (hooks tree comment, gate round 2 finding 7): add `confirm-record.sh`, `confirm-check.sh` and `builder-launch-guard.sh`.
    - The `lane-bind-on-launch.sh` description (`:330-333`) gains the in-run exit 2.
    - Add a note on `workflow-setup.sh` `--no-track` where the pipeline doc describes worktree setup.
  - Changelog: one bullet per fix.
- **Acceptance:**
  - Each of the six items has exactly one heading (`grep -c` = 1 each).
  - S10: `git diff --name-only main...HEAD` lists no file under `project-plans/proposals/` other than this plan's files, and does not list `pr-ready-hygiene-guard.sh` or `smart-test.sh`.

**3.3: Full suite and hygiene**

- **Specs:** S9, S10
- **File scope:** none written.
- **Test oracle:** existing suite.
- **Acceptance:**
  - A pre-run baseline of every `tests/*.test.sh` at `a959137` is recorded in the progress log.
  - After the run, every test passes, or matches its baseline for a test this plan does not touch.
  - `agent-agnostic/hooks/check-diff-hygiene.sh --base main --repo-dir <parent worktree>` exits 0.
  - These `main` references are run checks only; no test compares against a branch.

**3.4: Post-install live probe of the confirmation record**

- **Specs:** S11, S1
- **File scope:** none written in the repo. Run by the orchestrator with the user, after `push-main` and `sync-install.sh` have installed the hooks.
- **Test oracle:** equivalence check. The live hook payload is checked against the A1 shape that the 1.5 fixtures assume.
- **Steps:**
  1. Ask one tagged question, `[confirm action=probe repo=<this repo> branch=<branch> pr=none run-dir=<run dir>]`, and have the user answer `Approve`.
  2. Confirm with `cat <run-dir>/confirmations/probe.json`, a read-only command the guard allows, that the record exists and carries the answer and a `tool_use_id`.
  3. `confirm-check.sh --action probe … --consume` exits 0, and a second run exits 1.
- **Acceptance:** all three hold. If the record is absent, A1 was wrong and publishing fails closed (the forks refuse). That becomes a follow-up fix, recorded in known-issues, never a bypass.

## Risks, open questions, decision points

### Decisions settled at plan gate round 1 (12-13-26, recorded in spec.md)

- **D1 = B:** a hook records the answer, and `push-pr` stays a fork.
- **D2 = B:** block the launch with a `PreToolUse` guard.
- **D3 = B:** `--force-incomplete` never bypasses the empty-spec refusal.
- **D4 = include:** `--no-track`.

### Decisions settled at plan gate round 2 (12-13-26, recorded in spec.md)

- **Q1 = harden:**
  - The checker finds the transcript itself by `session_id`.
  - The shell guard denies non-read-only commands that name `confirmations` or `confirm-record`.
  - Each gate probe has a test (F10-F15), with positive control F16.
  - S12 and R1 are restated honestly.
- **Q2 = remove:** only `open-draft` creates a PR (S16).
- **Q3 = no:** only a linked parent worktree counts as a build run (G13, G14).

### Gate findings folded in

- **Round 1, finding 1:** moot under D1-B. See Goal & scope.
- **Round 1, finding 2:** B11 and B12.
- **Round 1, finding 3:** the single form `<branch>:<branch>`.
- **Round 2, finding 2:** S1 states its enforcement limit (R7).
- **Round 2, finding 3:** search exemption denied when the search writes output, plus B13 and B14.
- **Round 2, finding 5:** Q3, G13 and G14.
- **Round 2, finding 6:** lines listed as still accurate in Goal & scope, and the sweep narrowed to lane 1's own files.
- **Round 2, finding 7:** `build-dispatch.md:45` is assigned to lane 1 (2.4). `docs/architecture.md:51-55` is assigned to 3.2.
- **Round 2, finding 8:** the settings cite is now `:228-236`.

### Open questions

- **O1:** where a confirmation record lives for a skill run outside a dae run (standalone `comment-pr`). The recorder requires a run dir holding `progress-log.md`. Candidates are the report scratch dir (`artifact-locations`), or a new harness-owned location, which needs a rule change. This is not needed for this run.

### Risks

- **R1 (residual forge path, stated honestly):** the design raises the bar. It is not fake-proof against an agent with a shell.
  - What it closes:
    - Write/Edit to the record dir.
    - Literal-path shell writes, including `bash -c`, `python3 -c`, `awk`, `cd` and a variable-held path.
    - Running the recorder by hand.
    - A record that points the checker at a planted transcript.
  - What remains: an interpreter whose path is built by string concatenation or a glob (`'confirm'+'ations'`) can write the record. The same interpreter call can append a matching `tool_result` line to the real session transcript under `~/.claude/projects/`. One interpreter one-liner can do both.
  - Denying every non-read-only command that mentions `.claude/projects` was considered and rejected: it would block routine transcript reads by planners and debuggers.
  - Recorded in the item 1 known-issues entry.
- **R2:** the `shlex` exemption in 2.6 widens what the attribution guard allows. B4-B14 pin the boundary, and every new allow case needs a block twin.
- **R7 (S1 enforcement limit):** the confirmation gate lives in `push-pr`'s marked blocks, executed by the fork and pinned by the 1.6 doc contract.
  - No harness hook stops a `git push`, `gh pr create` or `gh pr ready` that lacks a record.
  - `pr-ready-hygiene-guard.sh` already intercepts `gh pr ready`, but only for hygiene.
  - Making that guard also require a record is a follow-up candidate, not in this run. Recorded under item 1.
- **R8 (Q3 consequence):** `-w none` runs keep their run dir in the main checkout (`dae/worktree-modes.md:15`), so the launch guard and the `lane-bind-on-launch` backstop do not cover their single builder lane. A missing field there still fails late, as today. Recorded under item 5.
- **R9 (Q1 collateral):** the text deny also stops harmless non-allowlisted commands that merely mention `confirmations` (e.g. `echo confirmations`). The deny message names the read-only allowlist, so such a command is rephrased, never routed around.
- **R3 (A1 unverified until 3.4):** the hook's `tool_response` shape for `AskUserQuestion` is inferred from the transcript `toolUseResult`, because the docs do not describe it.
  - If the shape differs, the recorder writes nothing and publishing stalls. It fails closed, so nothing is forged.
  - Community reports say a `PreToolUse` hook on `AskUserQuestion` breaks answer capture (claudeissues 13439), so this plan adds only `PostToolUse` there.
- **R4:** the `builder-launch-guard` in-run detection scans prompt path tokens. If a builder prompt names no path inside the run and the session `cwd` is outside the repo (as in this run: session cwd daedalus-games, run in agentic), the guard stays silent. The `lane-bind-on-launch` backstop uses the same detection and is silent too. `build-dispatch.md` dispatch prompts always carry the plan path (inside the worktree), so this needs a hand-written prompt. Recorded, not fixed.
- **R5:** the TTL default of 900 s may be too short if the user approves and the fork runs much later. The orchestrator asks immediately before it invokes the stage. `--max-age` is the knob.
- **R6:** the new guard test necessarily contains marker text. Fixture lines must never start with a marker (see Conventions), or 3.3's hygiene scan fails.

### Assumptions to challenge at the gate

- **A1:** `tool_response` equals the transcript `toolUseResult` for `AskUserQuestion` (see Stack, R3).
- **A2:** `AskUserQuestion` is unavailable to subagents (SDK docs). The recorder rejects any payload carrying `agent_id` in any case.
- **A3:** the `origin/dev` upstream on the PR 52 parent comes from the orchestrator report. The `--no-track` cause was confirmed by the gate on a fixture, not on PR 52 itself.

## Skill mapping

- **builder** lanes 1-5. Each lane is serial inside itself, and the lanes have disjoint file scopes:
  - lane 1: `confirm-record.sh`, `confirm-check.sh`, `scope-writes.sh`, `lane-artifact-shell-guard.sh`, `push-pr/SKILL.md`, `dae/SKILL.md`, `dae/build-dispatch.md`, `agent-agnostic/AGENTS.md` and `rules/run-artifacts.md`, plus `tests/confirm-check.test.sh`, `tests/push-pr-confirmation.test.sh`, `tests/scope-writes.test.sh` and `tests/lane-artifact-shell-guard.test.sh`.
  - lane 2: `plan-lifecycle.sh` and its test.
  - lane 3: `no-attribution-guard.sh` and its new test.
  - lane 4: `builder-launch-guard.sh`, `lane-bind-on-launch.sh` and their tests.
  - lane 5: `workflow-setup.sh` and `tests/workflow-setup-reuse.test.sh`.
- Each builder dispatches a `contract-tester` for its Phase 1 subphase(s) and a `coder` for its Phase 2 subphase(s).
- **builder** lane 6 runs 3.1 alone after lanes 1 and 4 merge back. It is the only lane that touches `settings.json` and `hook-registrations.test.sh`.
- **review-code** runs after the build.
- The **documenter** runs `document-local` for 3.2 at Record.
- The orchestrator runs 3.3.
- **review-pr** runs before landing.
- Landing is `push-main` (`.claude/rules/source-push-sync.md`), then `sync-install.sh` over the pushed range, then the orchestrator runs 3.4 with the user.
