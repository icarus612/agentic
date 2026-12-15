# Lane notes folder and the parent-tree-guard planner false positive

**Type:** `feature` · **Planner module:** `plan-feature` · **Spec:** `lane-notes-and-guard-fp-12-14-26.spec.md` (sibling; holds the ask of record and S1–S15).

**Supersedes:** nothing.

> [!WARNING]
> **Guard-hook edit.** These subphases edit hook scripts wired in `agent-specific/claude/settings.json` (and, for `scope-writes.sh`, in `agent-specific/antigravity/hooks.json`). No `settings.json` `hooks` or `permissions` block changes.
>
> - **1.1** edits `agent-agnostic/hooks/scope-writes.sh` (`PreToolUse` on Write/Edit).
> - **1.2** edits `agent-agnostic/hooks/lane-artifact-shell-guard.sh` (`PreToolUse` on Bash).
> - **2.1** edits `agent-agnostic/hooks/parent-tree-guard.sh` (`PostToolUse` on Bash and Write/Edit/MultiEdit, and `Stop`).
>
> The installed copies change only at the post-landing `sync-install.sh` run.

## Phase syllabus

- [ ] Phase 1: Lane notes folder
  - [ ] 1.1: `scope-writes.sh` lets the bound builder write `notes/<lane-id>/`        (lane 1)
  - [ ] 1.2: `lane-artifact-shell-guard.sh` denies shell writes to `notes/`            (lane 2)
  - [ ] 1.3: `run-artifacts`, `builder.md` and `build-dispatch.md` name the folder     (lane 1, after: 1.1)
- [ ] Phase 2: Planner false positive in `parent-tree-guard.sh`
  - [ ] 2.1: Scan run parents named in the Bash command, credit-only for planner and documenter (lane 3)
- [ ] Phase 3: Integration
  - [ ] 3.1: Affected-only verification of this run                                    (after: 1.2, 1.3, 2.1)
- [ ] Phase 4: Record
  - [ ] 4.1: Docs-root pages and changelog                                             (after: 3.1)

## Goal & scope

**Goal.** This plan has two independent deliverables, both from the spec's ask of record.

1. **Lane notes folder.** A builder lane gets a hand-off folder in the run dir that only it can write and that later lanes can read. It is never committed and is removed with the worktree. Today a builder may write only `contracts/l<n>.md` and `reports/l<n>-exit.md` (`agent-agnostic/hooks/scope-writes.sh:141-164`), so a lane's review output has nowhere legal to go (ask item 1).
2. **Planner false positive.** A planner's legitimate Bash write to `proposals/*.spec.md` is no longer denied on the orchestrator's next Bash call, and the fix opens no route for an orchestrator write to escape the guard (ask item 2).

**Path choice (decision D1).** The plan puts the folder at `<run-dir>/notes/<lane-id>/`, not at `<run-dir>/lanes/<lane-id>/`, the path in the user's chosen option text. Neither path collides with `lanes/<lane-id>.agent` on disk. The reason for a separate tree: `lanes/` is the harness-owned binding dir. `lane-bind.sh` writes temp files `lanes/.<lane>.XXXXXX` there (`agent-agnostic/hooks/lane-bind.sh:17-20`), and `lane-artifact-shell-guard.sh` treats all of `lanes/.+` as protected (`agent-agnostic/hooks/lane-artifact-shell-guard.sh:99,106-107,123`). With the folder in its own tree, nothing in `lanes/` is ever agent-writable, and no future rule on `lanes/` needs a carve-out. D1 lets the user keep the literal `lanes/<lane-id>/` path instead.

**In scope.**

- `scope-writes.sh`: allow the bound builder below `notes/l<n>/`.
- `lane-artifact-shell-guard.sh`: deny shell writes there.
- `parent-tree-guard.sh`: scan run parents named in the command.
- The rule, agent and dispatch text that describe these.
- New regression cases in the three guards' test files.
- The docs-root pages.

**Out of scope.**

- `verify-scope.sh`: it drops every `.artifacts/` path from the diff it checks (`agent-agnostic/hooks/verify-scope.sh:134-136`).
- `verify-run-scope.sh`: it reads only `reports/` under the run dir (`agent-agnostic/hooks/verify-run-scope.sh:105`).
- `parent-tree-guard.sh` with respect to notes: the run dir is gitignored, so a notes file never appears in `git status`.

None of the three needs a change for the notes folder.

- A notes write from the shell, even by the bound builder. Writes are Write-tool only, as for contracts.
- Cross-repo worktrees and paths built at run time in the guard fix. They are recorded as remaining gaps (S15).

### Verified facts (diagnosis of the false positive)

- **The Bash path judges only the worktree that holds the payload's `cwd`.** `parent-tree-guard.sh:270-281` resolves `marked` from `cwd` alone and runs `git status` there. A Bash write by absolute path into a different run parent is never judged under the writer's role.
- **Subagent cwd is not the worktree the subagent writes.** In the daedalus-games session `1b307000…` on 12-14-26, the bop-icon planner (`agent-ad813724…`) had its cwd in the layout-capture parent worktree. It wrote the bop-icon spec with `python3 -I -` on an absolute `S=` path (22:44:28) and on an `S=${P%.md}.spec.md` path (22:47:03). The layout-capture planner (`agent-a32a93dc…`) had its cwd in the test-selection worktree and created its spec with `{ printf …; } > $P` (22:01:21). Source: the session's `subagents/*.jsonl` `cwd` and `tool_use` fields.
- **The ledgers show the result.** The bop-icon ledger has `ok`/`src` for the first spec hash, then `deny a1f6680f…` for the edited spec. The layout-capture ledger has no `ok` for its spec at all, then `deny 91a39c57…`. In each case the `deny` came after the orchestrator's `*.plan-review.md` was credited. Source: `<run>/.artifacts/plans-ledger` in both daedalus-games worktrees.
- **The deny message carried the orchestrator role.** The main transcript has three `PostToolUse` blocking errors, for the test-selection, layout-capture and bop-icon specs. Each one ends "the orchestrator writes only this run's own gate reports". Source: `1b307000….jsonl`.
- **The Write tool path is already fine.** It credits by `file_path`, not by `cwd` (`parent-tree-guard.sh:252-268`), so the planner's Write/Edit spec edits in the same session were credited.

Root cause: a subagent's Bash write by absolute path into a run parent that is not its cwd root is never judged under its own role. The orchestrator's next Bash call with its cwd inside that parent then judges the file under the orchestrator role, and the verdict sticks to the content hash.

## Stack & MAJOR versions

- **Bash 5.1** (`bash --version`: 5.1.16), for every hook and test. The repo has no package manifest. The hooks are plain shell, and the version is read from the machine that runs them.
- **Python 3.11** (`python3 --version`: 3.11.7). It is already a hard dependency of `lane-artifact-shell-guard.sh` (`json.load` on the payload, line 10 onward).
- **git 2.34** (`git --version`). `git worktree list --porcelain` and `rev-parse --path-format=absolute` are both available, and the second is already used by `dae-run-detect.sh`.

## Conventions to enforce

- `scope-writes.sh` and `parent-tree-guard.sh` keep their shared helpers `find_parent_worktree`, `find_lane_root`, `resolve_role` and `resolve_root_dir` byte-identical (`tests/parent-tree-guard.test.sh` case 19). New logic goes outside those four functions.
- The role comes only from the payload's `agent_type` plus root topology (`resolve_role`), never from a file an agent can write (`docs/pipeline.md` "Agent identity"; changelog 12-14-26).
- Guards fail OPEN when they cannot read their input (no python3, bad JSON, no git), exactly as `parent-tree-guard.sh` does today (header lines 22-26).
- `minimal-code-comments`: no banners, no comment paragraphs in tests. The test names carry the intent.
- `shell-discipline`: no `git add -A`; name paths. Builders write their lane files with the Write tool.
- Tests are affected-only per `test-scope`, run as `for f in <path>…; do bash "$f"; done`, never the whole `tests/` dir.
- Lint: `smart-lint.sh` runs `shellcheck` at `error` severity on `*.sh` (`agent-agnostic/hooks/smart-lint.sh:569-575`). It must be clean.
- No attribution trailers in any commit.

## Phase 1: Lane notes folder

### 1.1: `scope-writes.sh` lets the bound builder write `notes/<lane-id>/`

- **File scope:** `agent-agnostic/hooks/scope-writes.sh`, `tests/scope-writes.test.sh`.
- **Specs:** S1, S2, S3, S14.
- **Test oracle:** `new contract tests`.
- **Pattern to follow:** the lane-file block at `scope-writes.sh:139-164`. It matches `contracts/l<n>.md` or `reports/l<n>-exit.md`, confirms the parent dir is `.artifacts` of a `dae_worktree_kind … = parent` root, requires `agent_type = builder`, and compares `agent_id` with `lanes/l<n>.agent`. On a match it exits 0; on a mismatch it sets `lane_note` and falls through to the role rules, which deny.
- **Change:** extend that block with a third shape. The path has already gone through `realpath -m` at line 123. If it matches `^(.*)/\.artifacts/notes/l([0-9]+)/.+$`, set `lane_n` from the capture and take the run dir as `<capture>/.artifacts`. The parent-root, `agent_type` and binding checks stay the same. Any other path under `.artifacts/notes/` (the bare `notes/l<n>`, or `notes/<anything not l<n>>/…`) must reach the deny path. Today that already happens through the orchestrator, planner, documenter and builder-at-parent rules; the tests pin it. The `lane_note` text names the notes refusal the same way it names a contract refusal. Update the header comment's one-line description of the builder exception to cover notes.
- **Acceptance criteria:**
  1. A bound builder (`agent_type` `builder`, `agent_id` = the binding file contents) gets exit 0 for a Write to `<parent>/.artifacts/notes/l1/review.md`, and for an Edit to `<parent>/.artifacts/notes/l1/sub/dir/coverage.md`.
  2. Exit 2 in each of these cases: `agent_type` `coder`, `contract-tester`, `planner`, `documenter`, `committee` or absent; no `lanes/l1.agent`; a binding to another id; a builder bound to `l1` writing `notes/l2/x.md`; a target of `notes/l1` itself; a target of `notes/shared/x.md`.
  3. A bound builder writing `lanes/l1.agent` is still denied (existing case 55i stays green). So is a bound builder writing `notes/l1/../../lanes/l1.agent`, which realpaths outside notes.
  4. A symlink `notes/l1/link` that the fixture creates, pointing at `../../lanes/l1.agent`, is judged by its resolved path and denied.
  5. Every existing case in `tests/scope-writes.test.sh` passes.
- **Test approach:** add cases to `tests/scope-writes.test.sh` using its existing binding fixture (the `lanes/$2.agent` writer at line 220 and the `expect_deny` helper). Run `bash tests/scope-writes.test.sh`.

### 1.2: `lane-artifact-shell-guard.sh` denies shell writes to `notes/`

- **File scope:** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`, `tests/lane-artifact-shell-guard.test.sh`.
- **Specs:** S4, S14.
- **Test oracle:** `new contract tests`.
- **Pattern to follow:** the `lanes/.+` alternative already present in `TARGET` (line 99), `VAR_BROAD` and `VAR_BROAD_ARTIFACTS` (lines 106-107) and `TEXT_TARGET` (line 123). Add `notes/l\d+/.+` beside it in the first three and `notes/` beside `lanes/` in `TEXT_TARGET`. Extend the `write_deny` message so it lists hand-off notes with contracts, exit reports and bindings, and points at the Write tool.
- **Acceptance criteria:**
  1. Each of these exits 2: `echo x > <parent>/.artifacts/notes/l1/a.md`; `tee`; `cp f <…>/notes/l1/a.md`; `sed -i … <…>/notes/l1/a.md`; `printf x > "$R/.artifacts/notes/l1/a.md"`; `python3 -c "open('.artifacts/notes/l1/a','w')"`; a heredoc to `python3` that names `.artifacts/notes/`. Each is tested for a builder caller and for a main-session caller.
  2. These exit 0: `cat <…>/notes/l1/a.md`, `ls <…>/.artifacts/notes/`, `grep -r x <…>/.artifacts/notes/l1`.
  3. A `$TMP/notes/x` target that does not name `.artifacts/` exits 0, matching the existing `$TMP/lanes/x` allowance.
  4. Every existing case passes.
- **Test approach:** new cases in `tests/lane-artifact-shell-guard.test.sh`, mirroring its existing `lanes/` cases. Run `bash tests/lane-artifact-shell-guard.test.sh`.

### 1.3: `run-artifacts`, `builder.md` and `build-dispatch.md` name the folder

- **File scope:** `agent-agnostic/rules/run-artifacts.md`, `agent-agnostic/agents/builder.md`, `agent-agnostic/skills/dae/build-dispatch.md`.
- **Specs:** S5, S6.
- **Test oracle:** `new contract tests`. The checks are text assertions run as greps in the exit report's evidence. No new test file is added, because the existing rule and agent text tests (`tests/test-scope-rule.test.sh`, `tests/agent-shell-rules.test.sh`) cover other content and must stay green.
- **Pattern to follow:** the `contracts/<lane-id>.md` and `lanes/<lane-id>.agent` bullets in `run-artifacts.md:30-33`; the lane-file sentences in `builder.md:25` and `:63`; and `build-dispatch.md:51`.
- **Acceptance criteria:**
  1. `run-artifacts.md` has a `notes/<lane-id>/` bullet in the run dir's contents. It states all of the following:
     - Writer: only the agent bound in `lanes/<lane-id>.agent`, with the Write tool; `scope-writes.sh` checks the binding, and `lane-artifact-shell-guard.sh` denies shell writes.
     - Readers: later lanes, the orchestrator and gates.
     - Lifetime: never committed, removed with the parent worktree.
     - Limits: never listed under `## Files touched`, never a substitute for exit-report evidence.
  2. `builder.md` says the builder may write hand-off notes at `<run-dir>/notes/<lane-id>/` (Write tool only). It says to read the notes of any lane that its subphases depend on through `after:`, as found in the plan's syllabus. It keeps the rule that sibling lanes are otherwise not the builder's business.
  3. `build-dispatch.md`'s "Lane binding" paragraph names the notes folder next to the two lane files.
  4. `bash tests/test-scope-rule.test.sh`, `bash tests/agent-shell-rules.test.sh` and `bash tests/build-dispatch-verify-scope.test.sh` pass.
- **Test approach:** grep each sentence in the exit report's evidence, then run the three test files above.

## Phase 2: Planner false positive in `parent-tree-guard.sh`

### 2.1: Scan run parents named in the Bash command, credit-only for planner and documenter

- **File scope:** `agent-agnostic/hooks/parent-tree-guard.sh`, `tests/parent-tree-guard.test.sh`.
- **Specs:** S7, S8, S9, S10, S11, S12, S13, S14.
- **Test oracle:** `new contract tests`.
- **Pattern to follow:**
  - The existing Bash-path loop at `parent-tree-guard.sh:270-336`: ledger lookup, `inherits_source`, `role_allows`, `record_ok`, `deny` lines.
  - The Write-family credit-only branch at `:252-268`, which credits and never denies.
  - The payload decode with `json.load` on `tool_input.command` in `lane-artifact-shell-guard.sh:10-21`, including its fail-open behavior.
- **Change:**
  1. After the cwd-root scan (unchanged), and only for `tool_name` `Bash`, read `tool_input.command` with a `python3` JSON decode. If the decode fails or python3 is absent, skip the new step, which is today's behavior.
  2. List the worktrees of the repo holding `cwd` (`git -C "$cwd" worktree list --porcelain`). Keep each one that `dae_worktree_kind` reports as `parent`, that is not the cwd root already scanned, and that the command names. "Named" means the absolute path, the `~/…` form or the `$HOME/…` form appears in the command, followed by `/`, the end of the string, or a character that cannot be part of a path segment (whitespace, a quote, `;`, `|`, `&`, `)`, `<`, `>`).
  3. For each named parent W, set the role with the unchanged `resolve_role W 0 "$agent_type"`, set the roots for W, then:
     - **Role `planner` or `documenter`: credit-only.** For each `git status` path in W's ledger scope that has no verdict yet (`ledger_verdict` empty) and that `role_allows` permits, call `record_ok`. Never append a `deny` line, never add to the offender list, never override an existing `deny`.
     - **Role `orchestrator` (absent `agent_type`): full judgment.** Run exactly the same classification as the cwd-root loop, with offenders and `deny` lines.
     - **Any other `agent_type`** (`builder`, `coder`, `contract-tester`, `committee`, unknown): skip W.
  4. Refactor the status loop into one function, for example `scan_root <marked> <is_lane> <mode>`, that both the cwd root and named parents call. Keep it outside the four shared helpers. Offenders from every scanned root go into one stderr report, and the role message names the role used for each root.
  5. Update the header DESCRIPTION in no more than two lines. Rationale belongs in docs, not comments.
- **Acceptance criteria** (each one a new numbered case after case 68, built on `new_container` / `new_parent_worktree_linked_with_role`; a new `bash_cmd_payload <cwd> <agent_type> <command>` helper builds the payload with `python3 json.dumps`):
  1. **S7, the incident.** Container C, parent W at `C/.workflows/run`. A planner payload has cwd C and a command naming `W/<plans>/proposals/x-01-02-26.spec.md`. The fixture writes that file first. The call exits 0, and W's ledger has `ok <hash> <abs>` and `src <hash> <abs>`. An orchestrator payload with cwd W then exits 0.
     **Negative control:** the same steps without the planner call make the orchestrator call exit 2. This proves the case can fail.
  2. **S7, another run's parent.** The planner's cwd is a second parent W2 in the same container, and the command names W. Same result for W. W2's ledger gains no line for W's path.
  3. **S8.** A documenter payload from C names W after a change under W's docs root and to `W/<plans>/x-01-02-26/spec.md`. Both are credited, and the next orchestrator call in W exits 0.
  4. **S9.** A planner payload from C names W while W also has a modified tracked product file (`agent-agnostic/hooks/some-file.sh`). The planner call exits 0, and W's ledger has no `deny` line. The next orchestrator call in W exits 2 and names the product file.
  5. **S10.** An orchestrator call in W leaves a `deny` for a spec change. A planner call from C naming W follows. The next orchestrator call in W still exits 2.
  6. **S11.** An orchestrator payload from C (no `agent_type`) names W after the fixture writes `W/<plans>/proposals/y.spec.md`. That call exits 2 and writes `deny <hash> <abs>`. A following planner call from C naming W leaves the next orchestrator call in W at exit 2.
  7. **S12.** A `builder`, `coder`, `contract-tester` or `committee` payload from C names W while W has a pending spec change and a pending product change. Each call exits 0, and W's ledger file is unchanged byte for byte.
  8. **S13.**
     - A planner payload from C that names `C/.workflows/run2` (another parent) does not credit W.
     - A command naming W through `$HOME/…`, and one naming it through `~/…`, are both credited. The fixture sets `HOME` to a dir above C.
     - A command holding escaped double quotes around W's path is credited.
     - A payload with no `tool_input` gives today's exit code and ledger.
  9. **S14.** All existing cases 1–68 pass, case 19 included.
- **Test approach:** add cases to `tests/parent-tree-guard.test.sh`, then run `bash tests/parent-tree-guard.test.sh`. Write each case as a contract from the criteria above. The tester never reads `parent-tree-guard.sh`, as the file's header requires (lines 21-25).

## Phase 3: Integration

### 3.1: Affected-only verification of this run

- **File scope:** none written. Read-only verification on the merged parent branch.
- **Specs:** S14.
- **Test oracle:** `existing suite`.
- **Pattern to follow:** `test-policy-affected-only-12-14-26` subphase 4.2 (in `project-plans/completed/`), which ran only the test files the run's changes reach.
- **Acceptance criteria:**
  1. Every test file that references a changed file passes when run as `for f in <list>; do bash "$f"; done`. The list was found with `git grep -l -E 'scope-writes\.sh|lane-artifact-shell-guard\.sh|parent-tree-guard\.sh|run-artifacts\.md|builder\.md|build-dispatch\.md' -- tests`: `tests/agent-shell-rules.test.sh`, `tests/build-dispatch-verify-scope.test.sh`, `tests/builder-launch-guard.test.sh`, `tests/hook-registrations.test.sh`, `tests/l6-role-escalation-e2e.test.sh`, `tests/lane-artifact-shell-guard.test.sh`, `tests/lane-binding-e2e.test.sh`, `tests/mark-syllabus-guard-e2e.test.sh`, `tests/parent-tree-guard.test.sh`, `tests/push-pr-confirmation.test.sh`, `tests/resolve-scratch-marker.test.sh`, `tests/scope-writes.test.sh`, `tests/spec-format.test.sh`, `tests/test-scope-rule.test.sh`, `tests/test-scope-wiring.test.sh`, `tests/verify-scope-clean.test.sh`, `tests/workflow-setup-reuse.test.sh`. Re-run the same `git grep` on the merged branch so that any newly referencing file is added.
  2. `bash -n` and `shellcheck -S error` are clean on the three changed hooks.
  3. One line per run is recorded in the progress log in the `test-scope` shape: `ran: <command> @ <sha> -> pass|fail`.
- **Test approach:** the orchestrator's integration pass, affected-only.

## Phase 4: Record

### 4.1: Docs-root pages and changelog

- **Executor:** the Record-stage `documenter`, through `document-local`. This subphase is not a builder lane, because builders are denied the docs root (`scope-writes.sh`, builder role, plans/docs exclusion).
- **File scope:** `docs/pipeline.md`, `docs/conventions.md`, `docs/known-issues.md`, `docs/changelog`.
- **Specs:** S15.
- **Test oracle:** `new contract tests` (grep assertions in the documenter's report).
- **Pattern to follow:**
  - `docs/pipeline.md:421-500`, the wired-hooks paragraph for `scope-writes.sh`, `lane-artifact-shell-guard.sh` and `parent-tree-guard.sh`.
  - `docs/conventions.md:140-155`, the run dir's contents list.
  - `docs/known-issues.md:44-75`, the parent-tree-guard entries with Limitation, Source and Status.
  - The 12-14-26 bullets at the top of `docs/changelog`.
- **Acceptance criteria:**
  1. `pipeline.md` says the following:
     - `scope-writes.sh` allows the bound builder below `notes/<lane-id>/`.
     - `lane-artifact-shell-guard.sh` denies shell writes there.
     - `parent-tree-guard.sh` scans run parents named in a Bash command: credit-only for planner and documenter, full judgment for the orchestrator, skipped for builder-family and committee agents.
  2. `conventions.md` lists `notes/<lane-id>/` among the run dir's contents.
  3. `known-issues.md` has one new entry naming the remaining gaps:
     - a path built at run time (for example `$(git rev-parse …)`) is not seen as naming a worktree;
     - a worktree in a repo other than the cwd's is not listed;
     - a planner whose cwd sits in an unrelated run's parent still has that run judged under the planner role (behavior that predates this change).
  4. `changelog` has a 12-14-26 bullet for each deliverable, naming the new test cases.
- **Test approach:** grep each statement in the documenter's report.

## Lanes

- **Lane 1:** 1.1, then 1.3. Files: `scope-writes.sh`, `tests/scope-writes.test.sh`, `run-artifacts.md`, `builder.md`, `build-dispatch.md`.
- **Lane 2:** 1.2. Files: `lane-artifact-shell-guard.sh`, `tests/lane-artifact-shell-guard.test.sh`.
- **Lane 3:** 2.1. Files: `parent-tree-guard.sh`, `tests/parent-tree-guard.test.sh`.

The three lanes' file scopes are disjoint. Lane 3's case 19 reads `scope-writes.sh` to compare the shared helpers. Lane 1 must not touch those four functions (Conventions), so the comparison holds whichever lane merges first. 3.1 and 4.1 run serialized after all lanes. No shared manifest or registry is touched, and `settings.json` is unchanged.

## Risks, open questions, decision points

### Decision points

- **D1: Notes folder path.**
  - **(A, recommended)** `<run-dir>/notes/<lane-id>/`. The binding dir `lanes/` stays wholly harness-owned, and the shell guard's blanket `lanes/.+` rule keeps its meaning.
  - **(B)** `<run-dir>/lanes/<lane-id>/`, the literal path in the user's chosen option. It also does not collide with `lanes/<lane-id>.agent`. Subphase 1.2 would then need no regex change, since `lanes/.+` is already protected. 1.1 would match `lanes/l<n>/.+`, and every later rule on `lanes/` would need a carve-out.
  - Picking B means editing S1–S6 with a Rounds row.
- **D2: Orchestrator side of the fix (S11).**
  - **(A, recommended)** The orchestrator also fully judges run parents named in its command. Without this, the planner credit opens a small hole: an orchestrator writes a plans file by absolute path from outside W, so its own call never judges it, and a planner call naming W then credits it before the orchestrator's next call inside W.
  - **(B)** Credit-only for planner and documenter, with no orchestrator change. This is a smaller change, but that hole is left open and recorded as a known issue.
  - **Cost of A:** an orchestrator command naming W (very common, for example `progress-log.sh --set W/.artifacts …`) judges W at once. This is the same exposure the orchestrator already has whenever its cwd is inside W.
- **D3: Shell writes to notes.** The plan denies them (Write tool only), as for contracts. The alternative is to let the shell guard check the binding itself, which costs a binding lookup in python and a second enforcement point. The plan does not do this.

### Risks

- **Race between concurrent agents.** While a background planner's Bash command is still running after it has written a file, a concurrent orchestrator call naming or inside W can judge that file first and leave a sticky `deny`. This window already exists today for orchestrator calls inside W; D2-A widens it to calls that only name W.
- **Non-literal paths are still missed.** For example, `S=${P%.md}.spec.md` still names W through `P`, so it is covered, but `D=$(git rev-parse --show-toplevel)` is not. Recorded in 4.1.
- **Performance.** `git worktree list` runs only when the command contains `/`. `dae_worktree_kind` (several git calls) runs only for worktrees whose path the command names. Both stay inside the existing 60 s timeout.
- **Assumption (unverified).** The Claude Code `PostToolUse` Bash payload carries `tool_input.command` for subagents as well as for the main session. `lane-artifact-shell-guard.sh` relies on the same field on `PreToolUse`. Post-landing check 2 confirms it live.

### Open questions

- None block planning. D1–D3 are for the plan gate.

## Skill mapping

| Subphase | Executor |
|---|---|
| 1.1, 1.3 | `builder` lane 1 (coder and contract-tester packets) |
| 1.2 | `builder` lane 2 |
| 2.1 | `builder` lane 3 |
| 3.1 | orchestrator integration pass (affected-only per `test-scope`) |
| 4.1 | `documenter` → `document-local` |
| gates | `review-plan`, `review-code`, `review-pr`; publishing through `push-pr` |

## Post-landing checks

- From the main checkout, after the merge and `git pull`, run `agent-agnostic/hooks/sync-install.sh <old>..<new>`. Then `diff` `~/.claude/hooks/scope-writes.sh`, `~/.claude/hooks/lane-artifact-shell-guard.sh`, `~/.claude/hooks/parent-tree-guard.sh`, `~/.claude/rules/run-artifacts.md`, `~/.claude/agents/builder.md` and `~/.claude/skills/dae/build-dispatch.md` against the repo copies. A mismatch is a sync bug for `docs/known-issues.md`.
- In the next dae run in any project, have the planner amend `proposals/*.spec.md` through Bash from outside the worktree, for example with `mark-spec.sh round <abs path> …`. Confirm that the orchestrator's next Bash call with its cwd inside the worktree is not denied, and that the run's `.artifacts/plans-ledger` has the matching `ok`/`src` lines. A deny is a new ask against S7. If no `ok` line appears at all, the subagent payload lacks `tool_input.command` (the assumption in Risks), and that is also a new ask.
- In the next multi-lane build, confirm that a builder's Write to `<run-dir>/notes/l<n>/…` succeeds, and that a shell redirect to the same path is denied. A failure is a new ask against S1/S4.
