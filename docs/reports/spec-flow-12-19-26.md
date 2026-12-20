# How the spec travels between agents

## Question as asked

**12-19-26 — the ask** — give me a detailed low level rundown of the whole dae skill as its own /dae analysis. also i want to make sure that speeding up builds/builder lanes is on our list of things for the planner to plan. I also want an overview of our current "spec driven processes" to make sure we are properly using/passing specs between agents, and lastly i want to make it so that the way you respond to me is done in a spec sort of way. when the Type of run being run changes i want it to require an ask, and i want that ask to be displayed as a 2 screen wizard. first just asks is switching to run type [type] acceptable now? and the second showing the full run perameters you plan oun useing listed out as a table. i want this to be a REQUIREMENT there should be a type and settings vars in artifacts that only one type of agent can run that only the orchestrater can call and it will have a hook guard on it for the wizard comfemation prompt. these files will be readable but not rightable dae and any agent being run. these files, mixed with agent type will dictacte what hooks are run and where. would this simplify our current structure? i want SIMPLIFICATION plans like the one just mentioned (it can be different than this as long as it keeps core functionality/ideas while simplifying archatecture and speeding up run times) hook and builder startup time are our biggest killer i would assume (also do more analysis on where our run speed goes, ignore idle prompt screens in that, as thats just me stepping away and working afk, i want to know where feature run speed gets hit hardest bottle necked. i wan tto fix this without breaking our guards or async style). capture everthing being asked here break it into items to do, and make sure builders and analysis are run in parallel

## Method

- Run type: analyze. Explore depth: deep. Rigor: low, so one focused reader covered this part and there was no committee. No `accepted.md` exists for this report.
- Code and real artifacts were trusted over docs. Where text in a rule or skill says one thing and a script or a completed spec file shows another, the script or file wins.
- Source: the explore map `.artifacts/explore-map-spec-flow-12-19-26.md`. This report adds no claims of its own. The map was a read-only run and marks what it could not confirm as UNVERIFIED.
- Real artifacts checked by the source: 16 completed specs in `project-plans/completed/` (December), plus the live `dae-cleanup` spec and plan.
- Coverage limits stated by the source:
  - No builder contract file survives from any real run, because run dirs are deleted at cleanup and the `dae-cleanup` run never built. So whether a real contract cites spec IDs is not checked.
  - No exit-report example exists in the live runs (the contracts and reports dirs are empty).
  - The shell-redirect route for writing `asks/` files was not checked.
  - `validate-plan.sh` was not checked against a diagnose-report-shaped plan.
- Paths are relative to `agent-agnostic/` unless stated; the source map was written in the `dae-deep-analysis` worktree.

## Findings

The organization of this section is free; only the five titled sections are fixed. Evidence references point to section 4.

### 1. The intended model (what the text says)

A spec of record is one file, `spec.md`. It holds an Ask of record (verbatim, dated, append-only), a Specs table of `S<n>` rows with a status (`open`, `met`, `dropped`, `OPEN, user to pick`), and a Rounds table. Status changes are written only through `mark-spec.sh`. The plan never restates the ask; each subphase detail block carries a `Specs:` line naming the IDs it proves, and a spec no subphase delivers goes on a `Not planned: S<n>` line. Syllabus ticks and spec statuses are written once, at Record, by the documenter. (Evidence E1.)

The router passes the ask to the planner as a path, the plan gate diffs plan against spec, the orchestrator never writes plan or spec, and the PR gate takes `spec.md` plus the plan plus the run dir. (E2.)

### 2. Hop-by-hop chain

| # | Hop | Producer to consumer | Passed as | Consumer sees S<n>? | Mechanical check | Prose-only |
|---|---|---|---|---|---|---|
| 1 | user words to ask file | orchestrator to (planner) | PATH | n/a | NONE. No location, no writer, no script defined for non-live types (see the ask-file finding below) | all of it |
| 2 | ask file to `spec.md` Ask of record | planner copies verbatim | path read by planner | n/a | `validate-plan.sh` check 7 (non-empty block, heading level 3-6). Verbatim-ness NOT checked (script INFO line) | verbatim, dated, append-only; `review-plan` judges |
| 3 | Ask to Specs rows S1.. | planner | same file | defines them | `validate-plan.sh` check 8 (unique `S<n>`, valid status, dropped needs a Rounds row). Ask-to-spec faithfulness: INFO only | `review-plan` judgement (a) |
| 4 | Specs to plan `Specs:` lines | planner | same dir | yes | `validate-plan.sh` check 10 (every block cites existing IDs) and check 11 (every ID cited or on a `Not planned:` line) | "test approach can fail" (`review-plan` judgement b) |
| 5 | plan to builder dispatch | orchestrator to builder | plan PATH + lane subphase IDs + file scope | NO. The dispatch prompt lists subphase IDs, not spec IDs or the spec path | `builder-launch-guard.sh` only enforces `lane-id:` and `run-dir:` lines | all |
| 6 | plan detail blocks to contract `contracts/l<n>.md` | builder writes | file | The `Specs:` line is in the detail block the builder reads, but `builder.md` never says to carry or cite S<n> (0 matches for "spec" in `builder.md`) | NONE on contract content; `scope-writes.sh` only gates who may write the file | contract content is free-form |
| 7 | contract slice to coder / contract-tester | builder | pasted slice text | NO. Coder: "contract ... is your entire specification". Tester: "from the contract text alone" | none; blindness is structural (no tests path or impl path given) | all |
| 8 | tests run | builder | affected-only command from dispatch | no | `test-scope` `ran:`/`skipped:` lines validated for FORMAT only | |
| 9 | evidence to exit report | builder | `reports/l<n>-exit.md` | Evidence keyed on "each acceptance criterion", not on S<n> | `validate-report.sh --kind exit`: status enum, Files touched non-empty, `## Evidence` non-empty (at least one non-blank line only), Tests line grammar. `verify-scope.sh`: reported files vs lane diff | whether each criterion or spec has evidence |
| 10 | exit report to merge / progress log | orchestrator | path | no | `verify-scope.sh`, merge, `progress-log.sh` | |
| 11 | review-code | cold fork | plan path + summary + run dir; `spec.md` sibling read with the plan | YES. Step 3 walks the Specs table | `report-verdict.sh` / `validate-report.sh` check verdict grammar only | the per-spec check itself |
| 12 | documenter to statuses | documenter | plan path + run dir | YES (reads `spec.md`, runs `mark-spec.sh`) | `mark-spec.sh` checks the row exists and format; `scope-writes.sh` limits the documenter to the docs root plus `plan.md`/`spec.md` | `met` rule = all citing subphases ticked + code gate passed: derived from ticks, not from per-spec test evidence |
| 13 | `check-unfinished.sh` | documenter then review-pr | plan dir | YES | script: only `dropped` rows must be "Saved from:" or `declined: "<exact words in Ask>"`. It does NOT inspect `open` or `met` rows | the rest of "asked for but undone" is `review-pr` judgement |
| 14 | review-pr | cold fork | `spec.md` via plan path + run dir | YES, step 3 per row | `verify-run-scope.sh` (unclaimed product changes are blocking); verdict grammar; `push-pr finalize` requires the last round ready, or tentative with proceed | "met with no evidence = blocking" |
| 15 | archive | `push-pr finalize` to `plan-lifecycle.sh archive` | plan dir | yes | script: refuses `open`/pick rows, zero rows, an unticked or all-dropped syllabus; `--force-incomplete` is the escape | |

(Anchors for each hop: E3.)

### 3. Where the S<n> trail breaks

Checked against the 16 completed specs and the live `dae-cleanup` spec.

1. **Break at hops 5 to 7.** After the plan, S<n> disappears. `builder.md` and `build-dispatch.md` have 0 mentions of "spec"; `coder.md` and `contract-tester.md` mention only "specification" (meaning the contract). The builder's contract is not required to name which S<n> each packet satisfies. Whether a real contract cites S<n> is UNVERIFIED: no contract file survives. (E4.)
2. **Break at hop 9.** Exit-report Evidence is keyed on acceptance criteria, and `validate-report.sh` accepts any one non-blank line. Nothing links a criterion to a spec ID. (E5.)
3. **`met` is derived twice removed from tests.** The documenter sets `met` from "all citing subphases ticked + code gate passed", not from evidence per spec: subphase tick, from the exit-report header, from the builder's own claim. (E6.)
4. **Specs the plan will not deliver are handled.** December plans use `Not planned:` in 7 of 16 completed plans, each paired with `dropped` and a Rounds row. `check-unfinished.sh` then requires a saved or declined trace. (E7.)
5. **Statuses at archive.** Of the 16 completed `*.spec.md`, all rows are `met` or `dropped` except `dae-run-gaps-12-12-26.spec.md`, where S1 and S11 were archived `open` (Rounds row: "left open for the 3.4 live probe"). That means it was archived via `--force-incomplete`, or before the guard existed; which one is UNVERIFIED. No other `open` rows. (E8.)
6. **Rounds rows.** Present in every one of the 16 (1 to 24 rows). Three completed specs have exactly one Rounds row for many specs: `lane-notes-and-guard-fp` (15 specs, one row "S1-S15 checked against exit reports l1-l4, code-review round 1, docs pages | S1-S15 met"), `look-only-guard-fp` (10 specs, one row) and `parent-tree-guard-baseline` (5 specs); `hygiene-banner` has 2. A single bulk row records no per-spec evidence. (E9.)
7. **Live example, `dae-cleanup-12-19-26`.** S2 to S4 are `dropped` with Rounds rows; S1 is `open`; but the plan still cites S1, S2, S3 and S4 in subphase blocks (`Specs: S1, S2, S3, ...` at plan line 137, and S2/S3/S4 again at lines 226 and 256). `validate-plan.sh` check 10 only verifies that cited IDs exist in the spec table, not that they are non-dropped, so a dropped spec still cited by a live subphase passes. UNVERIFIED whether the plan was amended after the withdrawal: the progress log says the planner "stopped mid-amend; may be half-edited". (E10.)
8. **The ask is stored twice by hand.** The orchestrator keeps a full `## Ask of record` in the progress log, identical in content to the spec's `### Ask of record`. `progress-log.sh` writes arbitrary `## <section>`s. The same pattern appears in the progress log of this very run. (E11.)

### 4. The ask-file finding (plain, non-Confluence run)

- `build.md` and `SKILL.md` say the ask goes to the planner as "the path to the file holding that ask verbatim", but define NO path, filename, writer or timing. `run-artifacts.md` lists no ask file or `asks/` dir. A search for `asks/` across `agent-agnostic/`, `docs/` and `tests/` finds only `live.md` and `plan-live.md`. CONFIRMED: no location is defined for `feature`, `bugfix`, `rework`, `migration`, `hotfix`, `diagnose` or `sync`. (E12.)
- **Live type only:** `live.md` defines `<run-dir>/asks/<n>.md`, "written by the router". But the orchestrator allow-list in `scope-writes.sh` (role `orchestrator|*`) permits only: `explore-map-*.md` directly under `.artifacts/`, committee `claims-c<n>.md`, `accepted.md` and `reverify.md`, and `*-review.md` and `sync-report.md` under the plans dir. A Write to `<run-dir>/asks/<n>.md` falls to the DENIED branch. So the live type's own instruction conflicts with the write guard for the Write tool. Shell-redirect route: UNVERIFIED (no code read that blocks it for non-lane files; `lane-artifact-shell-guard.sh` is lane-file-specific). (E13.)
- **Confluence mode** (`CLAUDE_DOCS_PUBLISH` set): `confluence-mode.md` writes `proposals/<slug>-MM-DD-YY.story.md`, and `plan-feature.md` and `plan-format.md` say the story is copied into the spec. That is the only defined ask-capture file for non-live runs. (E14.)
- **Observed in practice:** both live runs store the ask in the progress log. A pre-existing out-of-repo convention exists: `~/.cache/dae/asks/` holds 9 plan-named ask files (verified by `ls`), mentioned in `docs/changelog:135`. No skill text defines this dir, so it is an undocumented convention of earlier runs; there are none for the December 15-19 runs. (E15.)
- **Result:** the ask file's writer and the spec's Ask of record are produced by the orchestrator and planner, never validated against what the user typed. Orchestrator memory is the only source.

### 5. Runs without a plan

| Type | What plays the spec | Who checks it |
|---|---|---|
| `map` / `analyze` (report) | Report section 1 "Question as asked", verbatim; no `spec.md`, no S<n>, no ask file | `analyze` at publish: `review-pr` against "the question as asked plus the report itself", scope `reports/` only. `map` at chat: nothing |
| `document` | the explore map (coverage) plus the code (accuracy oracle) | `review-pr` |
| `prove` | the claim, "verbatim" fixed at stage 3, copied into proof doc section 1 | falsification pass (mandatory); at publish `review-pr` with claim + proof doc, scope `proofs/` only |
| `diagnose` | the diagnosis report IS `plan.md`; "its report entry is the spec"; the planner still returns a spec path | `review-code` gets report path + `spec.md`; `validate-plan.sh` applicability to a report-shaped plan: UNVERIFIED |
| `sync` | `spec.md` + plan + confirmed `sync-report.md` | `review-pr` |

- `check-unfinished.sh` prints `INFO: no spec.md, check by hand` and exits 0 when there is no spec: a plan-less run skips the check by design.
- Verbatim fidelity of "Question as asked" and "Claim under test" is prose-only; no script compares to the user's words. (E16.)

### 6. Gaps and duplicates (one line each)

1. No defined location or writer for the ask file on non-live types. (E12)
2. The live `asks/<n>.md` instruction conflicts with the orchestrator write guard (Write denied; shell route unverified). (E13)
3. Ask text stored twice by hand (progress log `## Ask of record` and `spec.md`) with no link or check. (E11)
4. Verbatim-ness of the Ask of record is never mechanically checked; only non-empty. (E3)
5. Spec-to-ask and plan-to-spec faithfulness are judgement only. (E3)
6. S<n> is dropped at the builder dispatch: the prompt carries subphase IDs, plan path and file scope, not the spec path or IDs. (E3, E4)
7. The builder contract has no rule to cite S<n> or the `Specs:` line. (E4)
8. The same requirement exists in three unlinked forms: spec row (`S<n>`), plan detail-block acceptance criteria, and builder contract acceptance criteria (and the builder verifies e2e against the PLAN's criteria). The only link plan-to-spec is the `Specs:` line. (E4)
9. Exit-report Evidence is keyed on acceptance criteria, with a non-empty check only. (E5)
10. `met` is set from subphase ticks plus code gate pass, not from per-spec evidence. (E6)
11. Status verification is prose-only at two gates ("confirm ... their tests prove it" in review-code step 3; "met with no evidence is blocking" in review-pr); no script maps spec to test. (E3)
12. `check-unfinished.sh` ignores `open` and `met` rows; only `dropped` is traced. (E3)
13. `validate-plan.sh` lets a subphase cite a `dropped` spec (checks existence only); live case in `dae-cleanup-12-19-26.md`, which may be mid-amend. (E10)
14. The archive guard has an escape, `--force-incomplete`; `dae-run-gaps-12-12-26.spec.md` was archived with S1 and S11 `open`. (E8)
15. Rounds rows can be one bulk line for 10-15 specs; nothing requires a row per spec. (E9)
16. Plan-less types have no S<n>; `check-unfinished.sh` skips with INFO; question and claim fidelity are prose-only. (E16)
17. `diagnose` "report entry is the spec" duplicates the planner-returned spec path; the relation is undefined. (E3)
18. The progress log is the only mid-run completion signal and the only home for the orchestrator's copy of the ask; syllabus and spec statuses stay `open` or unticked until Record, by design, so a resumed run sees `open` for every spec until Record. (E17)
19. `spec.md` Specs and Rounds writes are meant to go only through `mark-spec.sh`, but nothing found blocks the documenter or planner from a direct Edit of the file (the documenter is allowed Edit on `spec.md` and `plan.md`). UNVERIFIED whether any hook forbids hand edits of status cells. (E3)
20. Missing: no script ties an exit report's `subphases:` header to the plan's IDs or to spec IDs; `verify-scope.sh` compares files only. (E3)

## Evidence

All paths are relative to `agent-agnostic/` unless stated. Anchors are carried from the source map.

- **E1** (intended model, rules): `rules/spec-format.md` L12-16 (location), L18-30 (Ask of record, verbatim at L22), L33-44 (Specs table, statuses, `mark-spec.sh` at L44), L47 (Rounds). `rules/plan-format.md` L21 (plan never restates ask), L28 (`Not planned:`), L31 (`Specs:` line), L66. `rules/run-artifacts.md` L12 (ask lives in `spec.md`), L12-16 (ticks and statuses at Record), L25-35 (run-dir contents, no ask file), L31 (`contracts/`), L32 (`reports/`).
- **E2** (intended model, router and workers): `skills/dae/SKILL.md` L128 (ask as a PATH), L133-138 (save-unfinished and `check-unfinished.sh`), L140 (PR gate takes spec + plan + run dir), L148 (plan gate diff), L155 (orchestrator never writes plan or spec; documenter ticks), L156 (amend re-runs `validate-plan.sh`). `skills/dae/build.md` L9, L13, L19, L26. `agents/planner.md` L13. `agents/builder.md` L25, L33, L64. `agents/coder.md` L7. `agents/contract-tester.md` L7. `agents/documenter.md` L10. `skills/document-local/SKILL.md` L38. `skills/review-plan/SKILL.md` L28, L33. `skills/review-code/SKILL.md` L23, L29. `skills/review-pr/SKILL.md` L27, L34-40. `hooks/plan-lifecycle.sh` L385-398, L400, L404-412.
- **E3** (hop table anchors): `skills/dae/build.md:9`; `skills/dae/SKILL.md:128`; `hooks/validate-plan.sh:13`, `:143-156` (check 7), `:282` (INFO); `skills/review-plan/scripts/validate-plan.sh:20-21`, `:225-250` (checks 10, 11), `:281-282`; `skills/dae/build-dispatch.md:56`, `:67`; `agents/builder.md:25`, `:27`, `:33`, `:64`; `agents/coder.md:7`; `agents/contract-tester.md:7`; `hooks/validate-report.sh:27-31`, `:136-166`, `:149-150`; `hooks/mark-spec.sh:55-90`; `hooks/scope-writes.sh:275-288`; `skills/review-pr/scripts/check-unfinished.sh:11-14`, `:93-108`; `skills/review-code/SKILL.md:29`; `skills/review-pr/SKILL.md:34`; `skills/document-local/SKILL.md:38`; `skills/dae/diagnose.md:13`; `agents/planner/plan-diagnosis.md:21`; `hooks/plan-lifecycle.sh:385-412`.
- **E4** (trail break at hops 5-7): `agents/builder.md:25`, `skills/dae/build-dispatch.md:56`, `agents/coder.md:7`, `agents/contract-tester.md:7`; empty `dae-cleanup/.artifacts/contracts/`.
- **E5** (trail break at hop 9): `agents/builder.md:64`; `hooks/validate-report.sh:149-150`.
- **E6** (`met` derivation): `skills/document-local/SKILL.md:38`.
- **E7** (`Not planned:` in 7 of 16): `type-binding-12-17-26.md:71`, `wizard-questions-caveman-12-12-26.md:52`, and the other completed plans in `project-plans/completed/`.
- **E8** (open rows at archive): `project-plans/completed/dae-run-gaps-12-12-26.spec.md` (S1, S11 `open`); `hooks/plan-lifecycle.sh:404-412`.
- **E9** (bulk Rounds rows): `lane-notes-and-guard-fp-12-14-26.spec.md`, `look-only-guard-fp-12-18-26.spec.md`, `parent-tree-guard-baseline` spec, `hygiene-banner` spec, all in `project-plans/completed/`.
- **E10** (live example): `dae-cleanup-12-19-26.spec.md`; `dae-cleanup-12-19-26.md:137`, `:226`, `:256`; `review-plan/scripts/validate-plan.sh:225-250`; `dae-cleanup/.artifacts/progress-log.md` State line.
- **E11** (ask stored twice): `dae-cleanup/.artifacts/progress-log.md:11-40`; `dae-deep-analysis/.artifacts/progress-log.md:11`; `hooks/progress-log.sh:27`.
- **E12** (no ask-file location): `skills/dae/build.md:9`; `skills/dae/SKILL.md:128`; `rules/run-artifacts.md:25-35`; only `asks/` hits at `skills/dae/live.md:21`, `:39` and `agents/planner/plan-live.md:6`.
- **E13** (live asks vs guard): `skills/dae/live.md:20-26`; `hooks/scope-writes.sh:292-312`.
- **E14** (Confluence mode story file): `skills/dae/confluence-mode.md:18`; `agents/planner/plan-feature.md:5`; `rules/plan-format.md:21`.
- **E15** (`~/.cache/dae/asks`): `docs/changelog:135`; `ls ~/.cache/dae/asks` listed 9 plan-named files.
- **E16** (plan-less runs): `skills/dae/report-skeleton.md:8`, `:21-23`; `skills/dae/document.md:11-13`; `skills/dae/prove.md:13`, `:17`, `:23`; `skills/dae/proof-skeleton.md:23-25`; `skills/dae/diagnose.md:13`, `:15`; `agents/planner/plan-diagnosis.md:21`; `skills/dae/sync.md:15`; `skills/dae/SKILL.md:140`; `skills/review-pr` step 6; `skills/review-pr/scripts/check-unfinished.sh:11-14`.
- **E17** (progress log as completion signal): `skills/dae/SKILL.md:157`; `skills/dae/build-dispatch.md:12`.

## Confidence + open questions

**Confidence.** Medium-high on the hop table and the trail breaks, which rest on named files and counts over 16 real completed specs. Medium on anything that depends on how a live run behaves (contracts, exit reports, shell-route writes), because no real contract or exit report was available. No committee checked this; rigor was low.

**Unverified (carried from the source):**
- Contract files in real runs: none survive, so whether builders cite S<n> in practice is not known.
- Whether shell redirects can write `asks/` files for the live type.
- Who writes `~/.cache/dae/asks` (the source says it is an undocumented convention of earlier runs).
- Whether the `dae-cleanup` plan was amended after S2 to S4 were dropped (the progress log says the planner stopped mid-amend and may be half-edited).
- Whether `validate-plan.sh` applies correctly to a diagnose report shape.
- Whether `dae-run-gaps-12-12-26.spec.md` was archived with `--force-incomplete` or before the guard existed.
- Any exit-report example: none in the live runs; the contracts and reports dirs are empty.
- Whether any hook forbids hand edits of spec status cells (gap 19).
