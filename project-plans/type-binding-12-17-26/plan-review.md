# type-binding-12-17-26.plan-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

Structural: `validate-plan.sh` OK (10 subphases); `plan-lifecycle.sh check project-plans` OK (it rejects a file path and takes the plans dir). Lane scopes are disjoint (lanes 2 and 3 both source `dae-run-detect.sh`; only 3.1 edits it).

Verified against code and docs: `resolve-type.sh` purity header and output block (:20-25, :574-603); has-phase table (:429-433); `guard-run.sh` per-session dir under `claude-guard-audit` (:46-50); `dae_main_marker`, `dae_worktree_kind`, `dae_linked_worktree` exist; `release_scratch` refuses while any `.live` remains; `workflow-diff-check.sh:56-66` hard-codes `origin/main` / `main`; the existing recorder hooks ignore payloads with `agent_id`; `report.md` stage 4 and `prove.md` stage 7 use `--release`; `onFailure: "block"` on a command hook, Claude Code 2.1.295+, confirmed in the hooks reference; `UserPromptSubmit` carries `prompt` as typed, confirmed; installed Claude Code is 2.1.352; `workflows.yaml` has 12 rows. Spec-vs-ask diff: S1-S15 cover all three ASK bullets; no inversion found. S15 and 2.3 can fail (positive control present).

- [non-blocking] The recorder's one load-bearing input, `tool_response.stdout` of a Bash PostToolUse, is not in the assumptions list (A1-A4). The docs type `tool_response` as `unknown`; no existing hook here reads a Bash response (`lane-bind-on-launch.sh` reads an Agent response). If the field is named differently, nothing ever binds and the feature is silently inert. 1.3's tests feed hand-made payloads, so they pass either way.
- [non-blocking] 2.2's read-only list omits `cd` (and `pushd`, `[`/`[[`, `export`). The reported failure began with `cd <dir> && python3 ...`; `cd <repo> && git log` would be denied in every chat run and before every middle read.
- [non-blocking] Listed tools still have write or exec flags the list does not name: `git diff --output=<file>`, `git log --output`, `rg --pre <cmd>`, GNU `sed` `e` command and `s///e`. The plan already records the lexical list as a known issue; these are cheap to close in 2.2.
- [non-blocking] Public-repo hygiene: `spec.md` keeps a personal-name token verbatim ("A Jannik"; the relaying session's guess is "Agentic") and describes another project's art workflow (211 sprites, palette, gold rule). The plan body is clean (no project name, PR number or transcript id); A3 carries a local uid path `/tmp/claude-1000/`. Ask of record is append-only and verbatim, so redaction needs the user's call.
- [non-blocking] If the router reads the middle file with `cat` through Bash (allowed) instead of the Read tool, `MIDDLE_READ` never flips and the session stays locked. `SKILL.md` does not name the tool; 4.2 should say "Read tool", and the denial message should name it.

### Open questions

- Q1: What does a Bash `PostToolUse` payload's `tool_response` contain on 2.1.352 (the field holding stdout)? Suggest 1.3 captures one real payload with a throwaway debug hook, builds its fixture from it, and the plan lists it as A5.
- Q2: Redact "A Jannik" and the other-project workflow details from the public `spec.md`, or keep them verbatim per `spec-format`? User decision.
- Q3: Does a `ship: publish` run always read the middle file before Setup (`workflow-setup.sh`), so `MIDDLE_READ=0` never blocks it? `SKILL.md` Seam loading implies yes but states no ordering rule.

## Round 2 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

Structural: `validate-plan.sh` OK (10 subphases); `plan-lifecycle.sh check` OK. Round 1 findings 1, 2, 3, 5 and Q3 checked against the amended plan and the middle files; all closed. Finding 4 (spec privacy) is the user's pending decision, not a plan defect.

- Finding 1 closed: A5 added with evidence; 1.3 reads `tool_response.stdout` (object or string), fails closed on other shapes, and exits 1 with a visible stderr line when a real `resolve-type.sh` call has no stdout; the post-landing check proves a live bind. Consistent with "never exits 2".
- Finding 2 closed: `cd pushd popd`, `test`, `[`, `[[` are listed and the allowed/denied compound cases are in the test list.
- Finding 3 closed: sed `e`/`w`/`s///e`/`s///w`, `git --output`, `rg --pre`, ugrep `--filter`, `find -fprint*`, `sort -o` and `less -o` are all named, with test cases.
- Finding 5 closed: 4.2 says Read tool, explains why `cat` does not count, and has the denial name the Read tool and path.
- Q3 closed: `build.md:7`, `diagnose.md:7`, `sync.md:7`, `document.md:7`, `live.md:10` and `report.md`/`prove.md` stage 1 all define Setup inside the middle file, so reading the middle first is the natural order and `workflow-setup.sh` is never needed before it.
- [non-blocking] 2.2's git list is ambiguous: "`branch --show-current`" can be read as `git branch` in general, which creates a branch (`git branch <name>`). Write it as `branch` only with `--show-current`/`--list`/`-l` and no positional name.
- [non-blocking] `git symbolic-ref` with two arguments rewrites a ref (for example HEAD in the main checkout). Restrict it to one argument (read form), or drop it from the list.
- [non-blocking] A5's payload shape is still inferred from the docs and a transcript, not a captured hook payload. The plan says so and the post-landing check covers it; no action needed beyond keeping that check.

### Open questions

None blocking. Q2 (redact the personal-name token and other-project workflow details in `spec.md`) stays with the user.

## Round 3 — 12-17-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 6
```

### Findings

Structural: run `validate-plan.sh` and `plan-lifecycle.sh check` was not re-run by this round beyond the earlier OK; the plan format (syllabus first, 10 subphases, lanes disjoint, Specs cited, Not planned S2/S8/S10/S11) was re-read and is consistent with the rewritten spec. Verified against code: `scope-writes.sh` falls to `exit 0` when no parent or lane root is found (:170-176); `builder-launch-guard.sh` checks only lane-id, run-dir and progress-log (:50-65); `resolve-type.sh` is pure and prints the KEY=value block (:570-604); `resolve-scratch.sh` prints `SCRATCHDIR: <path>` and `workflow-setup.sh` prints `RUNDIR: <path>`; `plan-lifecycle.sh promote` and `adopt` both create `<plans-dir>/<plan-id>/plan.md`, so the 3.2 check sees both paths; `sync.md` and `document.md` have no builders; `guard-run.sh` keeps per-session state under `XDG_RUNTIME_DIR` as cited; settings.json wires `scope-writes`, `builder-launch-guard` and `parent-tree-guard` today and no entry uses `onFailure` yet. Spec-vs-ask: the rewritten S1, S3-S7, S9, S12-S16 match the user's last two quoted asks (no building outside the build workflow, look-only cannot build, switch allowed, switch forces the full flow, all types checked); no inversion found.

- [blocking] 3.1 will fire on `workflow-setup.sh` itself in any repo whose `.gitignore` lacks the `.workflows/` or `.artifacts/` lines. `workflow-setup.sh:144-145` and `:160-161` append to the MAIN checkout's `.gitignore`, after the baseline was taken at type resolution. 3.1 then reports a changed main-checkout file and exits 2, telling the session to "revert it", which undoes a change setup needs. This happens on the first build run in each such repo (not this repo, whose entries exist). Fix in the plan: re-seed the baseline after `workflow-setup.sh` completes (the recorder already sees that call for `WORKTREE`), or exempt `.gitignore` entries `workflow-setup.sh` adds; add a 3.1 test case starting from a repo with no entries.
- [non-blocking] Over-complication check (the user's standing complaint). Needed by the ask: the run record plus recorder (1.1, 1.3), the write limit (2.1), a look-only shell limit (2.2), the approved-plan check (3.2), settings wiring (4.1), a test over every type (4.2). Not needed by the ask: (a) 3.1 and the baseline machinery with its hash file (S12, S16); the ask is "no building outside the build workflow" and S6 plus the existing role rules and 3.2 already stop file-tool writes and unapproved builders, while shell writes to the main checkout are the same class the plan already leaves as a known issue outside the repo; (b) `--end` (1.2) and `END=1`, which exists only to unlock a finished building run early (12-hour expiry covers it); (c) the long per-tool flag tables in 2.2 (git, sed, rg, ugrep, less, sort), which the plan itself says stay lexical and leaky; an interpreter, package-manager, redirect and `env/xargs/eval` deny list would meet "map cannot build" with far less to maintain; (d) `onFailure: "block"`, new to this settings file, for decision 2; (e) 4.3's `SKILL.md` Ship step. Recommend the user decide on (a) and (b) at the gate; (a) and (b) can be struck without touching the other subphases except 1.2/1.3 `--end` wording and 4.2/4.3 references.
- [non-blocking] A building record can only be ended by `--end` when it has a `WORKTREE`. A run abandoned at the plan gate (no worktree) leaves writes to the main checkout denied for up to 12 hours with no way for the user to lift it. Say so as a known issue or let `--end` clear it too.
- [non-blocking] The look-only deny message says "start a build type", but the first legitimate write in a chat run is blocked when `SCRATCHDIR` is not yet recorded (a run that has not called `resolve-scratch.sh`). The message should also name `resolve-scratch.sh --slug` as the step before writing a report.
- [non-blocking] 3.2 refuses builder launches after `finalize` archives the plan dir. A kickback that redispatches a lane after finalize, or a base-sync lane dispatched late, would be refused. Confirm in `build-dispatch.md` that no lane launches after finalize; otherwise count an archived `completed/<slug>.md` as approved.
- [non-blocking] Citations drift: `resolve-config.sh:21` is the base-names list, not the no-`jq` note; `lane-artifact-shell-guard.sh:137-141` holds heredoc handling, not `INTERPRETERS`. The builder should re-locate by name.
- [non-blocking] A1 (subagent payload carries the parent `session_id`) and A5 (Bash `tool_response.stdout`) remain unproven until the post-landing checks; the plan says so and fails visible.

### Open questions

- Q1 (user): strike 3.1 and `--end` (and their specs S12, S16, part of S7) to cut machinery, or keep them?
- Q2 (user): decision 1 and 2 in the plan, and the pending spec privacy question (verbatim text from another project and a personal-name token), are unchanged and remain the user's call.

## Round 4 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

Structural: `validate-plan.sh` OK (10 subphases); `plan-lifecycle.sh check project-plans` OK. Scope per the caller: the full round-3 plan stays; this round judges correctness only.

Round-3 blocking finding, checked against code. `workflow-setup.sh:141-146` appends a blank line, `# dae-pipeline worktrees (workflow-setup.sh)` and `<rel>/`; `:160-162` appends a blank line, `# dae-pipeline run dirs, inside each worktree (workflow-setup.sh)` and `.artifacts/`. Both go to `$root/.gitignore`, after a baseline taken at type resolution, so the round-3 failure was real. The plan's fix (1.1 `dae_gitignore_stripped_hash`, 3.1 third exemption) removes exactly those lines (all blank lines, the two comment lines, `.artifacts/`, `<rel>/`) before hashing, so an append of exactly those lines leaves the hash unchanged and any other added line changes it. That matches the setup code line for line. `<rel>` is computed from the same `CLAUDE_WORKFLOWS_DIR` chain in both places (`workflow-setup.sh:102-106` and `dae_workflows_dir`), so the entry setup adds is the one the helper strips. A missing `.gitignore` hashes as empty, which covers a repo with no file at all. The race reasoning (recorder and guard fire on the same call in no fixed order, so a re-seed can lose) is sound, and the chosen comparison does not depend on order. 3.1's test starts from a `.gitignore` lacking both entries and runs real setup, so it can fail.

- [non-blocking] The stripped hash ignores every blank line and any user line equal to `.artifacts/` or `<rel>/`; a user edit made only of those is not flagged. Harmless, and acceptable for a flag-after-the-fact check.
- [non-blocking] 1.1 says the baseline's `gitignore-stripped` line is added to the run record's baseline only; confirm the builder keeps the scratch baseline format of `resolve-scratch.sh` untouched, as written (existing `resolve-scratch*.test.sh` cover it).
- [non-blocking] Restored content checked: `--end` (1.2), 3.1, the 2.2 flag tables, `onFailure` in decision 2 and 4.1, and 4.3's Ship step are all present and cross-consistent with the syllabus, lanes, Specs lines and Not planned list. The Risks line "A run dropped at the plan gate already has a worktree" is correct: `build.md` stage 1 Setup creates the worktree before planning, which also closes the round-3 `--end` note. Round-3 notes on the scratch message, finalize ordering and citations are addressed in 2.1 and "What the code does today". A1 and A5 remain unproven until the post-landing checks, as the plan states.

### Open questions

None blocking. Spec privacy (personal-name token and other-project workflow text in `spec.md`) and decisions 1 and 2 remain the user's call.
