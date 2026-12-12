# dae-spec-md — dae writes `spec.md` in the shared `spec-format`

### Ask of record

Copied verbatim on 12-12-26 from the "Ask of record (verbatim)" section of the run's progress log (`.artifacts/progress-log.md`). The orchestrator's trailing context paragraph there is not the user's words and is not copied.

**12-12-26 — direction** — I would prefer uniformity over carving out edgecases like this. How can we make the dae and other skill(s) both uniform

**12-12-26 — appended, question** — Would dae start making spec.md files?

**12-12-26 — appended, answer** — Yes (to: "Do you want `/dae` writing `spec.md` too, done as a second run after this one lands?" — the fully uniform version as described to the user: spec.md holds what's being made (Ask of record, numbered specs with a status each, rounds), the same whether it came from the pixel-art skill or /dae; plan.md holds how it gets built (phases, lanes, files, tests that prove each spec) and points at spec IDs instead of restating the ask; the review gates check against spec.md the same way they check against the plan's Ask of record today; touches plan-format, the planner, the plan review, the code and branch reviews, the archive step keeping spec.md alongside the plan, and their tests)

**12-12-26 — appended** — Yes do the new spec fix and show me the shadows in chat

**12-12-26 — appended, plan-gate answer** — yes (to: "Do you approve the plan with those two notes folded in and D1 and D9 as described, or do you want changes?" — where D1 = D1-A, spec.md lives next to the work, tracked, for pixel-art `./pixel-art/<job>/spec.md`, reversing the earlier "use .artifacts", work happens on a branch; and D9 = D9-A, a fourth terminal status `dropped` that requires a Rounds row with the reason)

## Phase syllabus

- [ ] Phase 1: Shared rules and pixel-art
  - [x] 1.1: `spec-format` owns spec.md and its location; `plan-format` and `run-artifacts` point at it   (lane 1)
  - [x] 1.2: pixel-art writes spec.md in its job dir   (lane 1, after: 1.1)
- [ ] Phase 2: Plan lifecycle carries spec.md
  - [x] 2.1: `plan-lifecycle.sh` moves, checks and guards spec.md   (lane 2)
  - [x] 2.2: push-pr and push-main archive commits carry spec.md   (lane 2, after: 2.1)
- [ ] Phase 3: Gates check against spec.md
  - [x] 3.1: `validate-plan.sh` checks the spec and plan-to-spec traceability   (lane 3)
  - [x] 3.2: review-plan, review-code, review-pr judge against spec.md   (lane 3, after: 3.1)
- [ ] Phase 4: Record sets spec statuses
  - [x] 4.1: `mark-spec.sh`   (lane 4)
  - [x] 4.2: documenter write scope and Record step cover spec.md   (lane 4, after: 4.1)
- [ ] Phase 5: Planner and dae wiring
  - [x] 5.1: planner and its modules write spec.md   (lane 5)
  - [x] 5.2: dae router and middle files hand spec.md around   (lane 5, after: 5.1)
- [ ] Phase 6: Integrate
  - [x] 6.1: AGENTS index lines   (after: 1.2, 2.2, 3.2, 4.2, 5.2)
  - [x] 6.2: Full suite, hygiene, stale-reference sweep   (after: 6.1)

## Goal & scope

Every dae plan gets a sibling `spec.md` in the `spec-format` shape. `spec.md` says WHAT is made: Ask of record, Specs `S1..` each with a status, and Rounds. `plan.md` says HOW: phases, lanes, files and tests. It cites spec IDs and never restates the ask. The plan, code and PR gates check against `spec.md`. The archive step keeps `spec.md` beside the plan in `completed/`. One location rule, stated once in `spec-format`, serves dae and `pixel-art`. It has no dae carve-out and does not weaken `branch-squash-guard`.

### Specs this plan delivers (traceability for this run; the new format does not exist until it lands)

| ID | Spec |
|----|------|
| S1 | Every planner-written plan has a sibling `spec.md` in `spec-format` shape: `proposals/<id>.spec.md`, then `<id>/spec.md`. |
| S2 | The ask lives only in `spec.md`'s Ask of record. It is copied verbatim and append-only. `plan.md` has no Ask of record. |
| S3 | Every plan detail block cites the spec IDs it proves (`Specs:`), and every spec is cited or explicitly not planned. |
| S4 | review-plan checks specs against the ask and the plan against the specs. `validate-plan.sh` enforces the schema and traceability. |
| S5 | review-code and review-pr check the work against `spec.md`. |
| S6 | Archive keeps `spec.md` beside the plan (`completed/<id>.spec.md`). promote, reopen, supersede, check and adopt carry it. |
| S7 | One location rule serves dae and pixel-art. It has no carve-out, and `branch-squash-guard.sh` is unchanged. |
| S8 | dae's `spec.md` is committed. pixel-art's is tracked beside its work, never under a gitignored or cache path. |
| S9 | Prior-run leftovers (D6 of `pixel-art-spec-12-12-26`) name `spec-format` as the owner of the Ask of record shape: `live.md`, `review-plan`, `planner.md`. |
| S10 | Every new or changed test can fail: positive controls, mutation controls, and no comparison against `main:`. |
| S11 | Edits are terse (`minimal-code-comments`, `doc-format`). |

Not planned: S12 — "show me the shadows in chat" (last Ask of record entry). This is the orchestrator's chat deliverable from the existing DeepDive job (`daedalus-games/.artifacts/pixel-art/deepdive-shadows/spec.md`). It is not repo work, so no subphase carries it.

**In scope:** the rules `spec-format`, `plan-format` and `run-artifacts`; `plan-lifecycle.sh`; the push-pr and push-main archive blocks; `validate-plan.sh` and the three gate skills; a new `mark-spec.sh`; the documenter write scope (`scope-writes.sh`, `parent-tree-guard.sh`), `documenter.md` and `document-local`; the planner and its modules; the dae router and its build/live/diagnose/sync/confluence-mode middles; the pixel-art Spec step; and the tests for all of them.

**Out of scope:**
- `branch-squash-guard.sh` (S7: it must not change).
- `resolve-scratch.sh` (see R3).
- The `report`, `prove` and `document` middles. They have no planner and no `plan.md` (D5).
- The parked `pixel-art-review` run, the existing proposals in `project-plans/proposals/` and closed plans in `completed/` (R1).
- Migrating the gitignored DeepDive spec in daedalus-games (R5).
- `~/.claude/` installed copies, which `push-main` step 7 `sync-install.sh` updates.
- `docs/`, which the Record stage writes (Skill mapping).
- `cleanup-merged` step 5 (`agent-agnostic/skills/cleanup-merged/SKILL.md` line 32). It runs `plan-lifecycle.sh locate <id>`, which still checks `completed/<id>.md` only. Under D4, `spec.md` is optional at archive, so `locate` does not require `completed/<id>.spec.md`. 2.1 makes `check` flag an orphan spec, and that already covers a spec archived without its plan.

## Verified facts

- **F1.** `spec-format.md` (42 lines) names two carriers: "a plan's Ask of record (placement per `plan-format`), and a standalone `spec.md`" (line 9). `tests/spec-format.test.sh` caps the rule at `LINE_CAP=45` (line 10). PF1 requires `plan-format` to contain `PREAMBLE` and ``before `## Phase syllabus` `` (lines 77-83).
- **F2.** `plan-format.md` line 20 makes the Ask of record a required preamble section. Line 13 calls `plan.md` "the run's spec of record". Line 14 archives "ONLY `plan.md`". Line 22 names `story.md` as the confluence-mode source.
- **F3.** `run-artifacts.md` line 11 places the ask "in `plan-format`'s Ask of record section". Line 15 lists `plan.md` as "the spec of record" and says only `plan.md` archives.
- **F4.** `plan-lifecycle.sh`:
  - `KNOWN_KINDS="story plan-review code-review pr-review sync-report"` (line 60).
  - `promote` moves only `plan.md` plus the KNOWN_KINDS siblings, and warns on any other sibling (lines 214-252).
  - `archive` allows exactly `plan.md|story.md|<kinds>.md` in the dir. It refuses unchecked subphases unless `--force-incomplete`, moves only `plan.md`, and removes the rest (lines 257-326).
  - `reopen` restores only `plan.md` (lines 368-391).
  - `supersede` on a proposal file removes only that file (lines 329-366).
  - `adopt` writes `$dest_dir/plan.md` only (lines 453-682).
  - `check` fails any plan-dir file outside the allow list (line 713), any `completed/` name whose base is not a plan-id (`check_completed_contents`), and any `proposals/` name that is not a plan-id or `<id>.<kind>` (`check_proposals_contents`).
- **F5.** The archive commit in `push-pr/SKILL.md` (`<!-- plan-archive -->`, finalize step 2b) and in `.claude/skills/push-main/SKILL.md` (step 0) has the pathspec `-- "$PLAN_DIR" "$PLANS_DIR/completed/$PLAN_SLUG.md"`. The tests `tests/push-pr-plan-archive.test.sh` and `tests/push-main-plan-lifecycle.test.sh` execute those fenced blocks against scratch repos. The push-main promote block commits `"$PLAN_DIR"` plus the vacated proposal paths found by `git diff --cached --diff-filter=D -- proposals`.
- **F6.** `validate-plan.sh` (183 lines) check 6 requires a preamble Ask of record heading at levels 3-6 with a non-empty body (lines 135-176). It reads no file other than the plan. `tests/validate-plan.test.sh` cases C1-C7 pin check 6. `tests/spec-format.test.sh` PF4 runs `validate-plan.test.sh`.
- **F7.** `review-plan/SKILL.md` step 7 (line 33) reads the ask from "the section `plan-format` requires". `review-code` and `review-pr` take "the plan path" as spec (review-code line 23; review-pr line 27). None of the three lists `spec-format` in `rules:`.
- **F8.** Write scope by role:
  - Documenter: `scope-writes.sh` (lines 362-377) and `parent-tree-guard.sh` (lines 274-282 and the deny text at 466) allow only the docs root plus a basename `plan.md` under the plans root.
  - Planner: `scope-writes.sh` allows the whole plans root (header line 40).
  - Orchestrator: only `*-review.md` and `sync-report.md`.

  So the planner can already write `spec.md`, and the documenter and orchestrator cannot.
- **F9.** `mark-syllabus.sh` is the precedent for a scripted record edit that the documenter runs at Record (header lines 1-19). It is not a wired hook, and `agent-specific/claude/settings.json` does not mention it. `agent-agnostic/AGENTS.md:188` and root `AGENTS.md:17` list it.
- **F10.** Pipeline order (`dae/build.md` lines 19-27): plan gate, promote, build, code gate, Record (the documenter ticks the syllabus), push-pr update, PR gate, finalize (archive). So spec statuses set at Record are in place before the PR gate and the archive.
- **F11.** `branch-squash-guard.sh` lines 178-197 deny every Write-tool write to a path whose repo HEAD is on the integration branch. In Mode A they also deny writes on `main`. Gitignored paths are not exempt. pixel-art's Make step writes `./pixel-art/<name>/<name>.sprite.json` (`pixel-art/SKILL.md` line 77), so a base-branch checkout already denies the art itself. The current Spec step (lines 40-49) uses `.artifacts/pixel-art/<job>/spec.md` when that path is ignored, and the XDG cache path otherwise.
- **F12.** Planner-spawning middles:
  - `build.md` (line 9).
  - `live.md` (lines 22-26 cite "`plan-format` owns that section's shape").
  - `diagnose.md` (line 9).
  - `sync.md` (line 9; `plan-reconcile` writes a reconciliation plan that `validate-plan.sh` must pass, `plan-reconcile.md` line 15).

  `report`, `prove` and `document` spawn no planner.
- **F13.** `planner.md` line 13 makes the planner write the Ask of record into the plan. `plan-live.md` line 6 appends asks into the plan's Ask of record. `plan-feature.md` line 5 makes story criteria plan constraints.
- **F14.** dae `SKILL.md` refers to the plan in these places:
  - line 126, the ask path to the planner and `plan-format`'s Ask of record;
  - line 149, the PR gate's "spec of record — the plan path";
  - line 155, the plan gate's ask input;
  - line 162, "You never write the plan file".
- **F15.** `.gitignore` ignores `.artifacts/`, unanchored. The current run dir has no lane records, so lanes l1-l5 are free.

## Stack & MAJOR versions

- Markdown skills and rules, Bash scripts, Bash tests. The repo root has no package manifest (`ls` 12-12-26). Tests run standalone as `bash tests/<name>.test.sh`, with no runner, and CI runs none (`project-plans/completed/pixel-art-spec-12-12-26.md` F7).
- Bash style: `set -uo pipefail`, no jq. Use fixed-string `grep -qF --` assertions (precedent `tests/report-middle-contract.test.sh`, `tests/spec-format.test.sh`).

## Conventions to enforce

- **Terse.** No rationale paragraphs in rules, skills or scripts (`minimal-code-comments`). Script header comments stay short and follow the `mark-syllabus.sh` header shape.
- **Edit only the source** under `agent-agnostic/` and `.claude/skills/push-main/`, never `~/.claude/`.
- **Tests must be able to fail.**
  - Each new test file opens with a positive control.
  - Each new assertion family gets a mutation control: run against a `mktemp` copy with the asserted token removed, and require a failure. Clean up with a `trap`.
  - No `git show main:` and no comparison against any branch.
  - Assert on output content, never on exit status alone (`shell-discipline`).
- **Pattern safety.** Use `grep -qF -- "<lit>"` or `grep -qF -e`. A zero match counts only next to a positive control (`verify-dont-assume`).
- **Shell writes are forbidden for the gated files.**
  - The documenter writes `spec.md` only through `mark-spec.sh` or Edit/Write under its own identity. No agent routes around `branch-squash-guard`.
  - Lane artifact files (contracts, exit reports) are Write-tool only (`run-artifacts`).
- **Duplicated guard helpers.** `scope-writes.sh` and `parent-tree-guard.sh` change only their documenter blocks, both in the same subphase (4.2). The four verbatim-shared helpers stay byte-identical (`scope-writes.sh` header lines 76-92).
- **No attribution trailers** in any commit.
- **Landing:** `push-main` (squash into `main`, then `sync-install.sh`). No PR.

## Phase 1: Shared rules and pixel-art

**1.1: `spec-format` owns spec.md and its location; `plan-format` and `run-artifacts` point at it**

- **Specs:** S1, S2, S3, S6, S7, S8, S10, S11
- **File scope:**
  - `agent-agnostic/rules/spec-format.md`
  - `agent-agnostic/rules/plan-format.md`
  - `agent-agnostic/rules/run-artifacts.md`
  - `tests/spec-format.test.sh`
- **Pattern to follow:** the current `spec-format.md` (rule template `docs/conventions.md` lines 88-100), and the pointer style of `run-artifacts.md:15` ("layout per `plan-format`").
- **Required content:**
  1. **`spec-format`, lead line.** A spec of record is one file, `spec.md`, holding the three blocks in order under `# Spec: <job>`. Drop the "a plan's Ask of record" carrier. Keep the words `plan-format`, because a dae plan's spec sits beside its `plan.md`, per `plan-format`.
  2. **`spec-format`, new `## Location` block** (D1-A):
     - `spec.md` lives in its job's own directory, beside the work it specifies.
     - It is tracked, never under a gitignored or cache path.
     - It is written on a work branch. On a base-branch checkout, `branch-squash-guard` denies the write, as it denies the work itself. Branch first, and never route around the guard.
     - The carrier names the job dir: a dae plan's dir per `plan-format`, or a skill's own output dir.
  3. **`spec-format`, statuses (D9, D10).**
     - Status is exactly one of `open`, `met`, `dropped`, `OPEN, user to pick`.
     - `dropped` is terminal. It means the spec was declined, never silently: a Rounds row names the ID and the reason. `met` and `dropped` are the only statuses a finished job may carry.
     - **Status cell rule:** the cell holds the status wrapped in one pair of backticks (`` `met` ``). Readers trim whitespace and strip one enclosing backtick pair, then compare exactly. Writers always write the backticked form. A lone or mismatched backtick is invalid.
     - Status changes and Rounds rows are written with `mark-spec.sh` (`open|met|pick|dropped`, where `pick` means `OPEN, user to pick`).
     - The SF2 literals stay. SF4 raises the cap to at most 55 only if the content needs it, and says so in the exit report.
  4. **`plan-format`**, rewritten:
     - **Naming:** the identifier also names the spec sibling.
     - **Proposal:** `proposals/<slug>-MM-DD-YY.md` plus its spec `proposals/<slug>-MM-DD-YY.spec.md`.
     - **Active:** these become `plan.md` (the plan) and `spec.md` (the spec of record).
     - **Completed:** ONLY `plan.md` and `spec.md` move, to `completed/<slug>-MM-DD-YY.md` and `completed/<slug>-MM-DD-YY.spec.md`.
     - **Superseded:** deleting the proposal deletes its spec sibling.
     - **Required sections:** the Ask of record bullet is replaced by a **Spec** bullet. Every plan has a sibling `spec.md` (`spec-format`), and the plan never restates the ask (no Ask of record heading). For a `confluence-mode.md` run, `story.md` is what the planner copies into `spec.md`.
     - **Syllabus:** loses its "Ask of record precedes it" parenthetical.
     - **Goal & scope:** says the ask lives in `spec.md` and `review-plan` diffs the two.
     - **Detail blocks:** each names `Specs:`, the spec IDs it proves. A spec no subphase delivers is named on a `Not planned: S<n> — <reason>` line in Goal & scope.
  5. **`run-artifacts`:**
     - Line 11: the ask lives in the run's `spec.md` (`spec-format`).
     - Line 15: the records include `plan.md` and its spec of record `spec.md`, and finalize archives `plan.md` and `spec.md`.
- **Acceptance criteria (`tests/spec-format.test.sh`, existing SF0-SF4 and PF3-PF5 kept, with PF1/PF2 rewritten and new cases added):**
  - **SF2+.** The SF2 literals, plus `## Location`, `branch-squash-guard`, `beside the work`, `mark-spec.sh`, `` `dropped` ``, `one pair of backticks`.
  - **PF1'.** `plan-format.md` contains `spec-format`, `<slug>-MM-DD-YY.spec.md`, `completed/<slug>-MM-DD-YY.spec.md`, `Specs:`, `Not planned:`, `review-plan`.
  - **PF2'.** `plan-format.md` contains none of: `PREAMBLE`, `level 3 through 6`, the ask placeholder, `**Ask of record**`.
  - **RA1.** `run-artifacts.md` contains `spec.md` and `spec-format`, and does not contain `` `plan-format`'s Ask of record ``.
  - **PF5+.** Mutation controls for SF2+, PF1', PF2' and RA1, each run against a temp copy and required to fail.
- **Test approach:** `bash tests/spec-format.test.sh` exits 0 with every case `ok`.
- **Test oracle:** `new contract tests`.

**1.2: pixel-art writes spec.md in its job dir**

- **Specs:** S7, S8, S10
- **File scope:** `agent-agnostic/skills/pixel-art/SKILL.md` (`## 1. Spec` and the `## 7. Look` status sentence only), `tests/pixel-art-skill.test.sh`
- **Pattern to follow:** the current `## 1. Spec` (lines 40-49) and the test's `section`/`offset_in` helpers.
- **Required content:**
  1. Every art job writes `spec.md` before any drawing or pixelating (before step 4), always. It goes at `./pixel-art/<job>/spec.md`, the dir Make and Render already use, per `spec-format` (location, Ask of record, Specs, Rounds). `<job>` is the sprite name, or a slug for a batch.
  2. If `branch-squash-guard` denies the write, stop and tell the user to branch first. Never write the file another way.
  3. Look sets each Status and adds a Rounds row with `mark-spec.sh`. A spec the user withdraws is set `dropped` with `mark-spec.sh status ... dropped <reason>`, which writes the Rounds row giving the reason (D9-A).
  4. Remove the `.artifacts/pixel-art` path, the XDG cache path, `git check-ignore` and the `.gitignore` sentence. Frontmatter stays unchanged (`rules:` already lists `spec-format`).
- **Acceptance criteria:**
  - **PA1/PA2** stay unchanged.
  - **PA3'.** `## 1. Spec` contains `./pixel-art/<job>/spec.md`, `spec-format`, `before any drawing`, `branch-squash-guard`, `branch first`. It does not contain `| ID | Spec | Status |`.
  - **PA4'.** The file contains none of `.artifacts/pixel-art`, `XDG_CACHE_HOME`, `git check-ignore`, `progress-log.md`, `spec of record`.
  - **PA5.** `## 7. Look` contains `mark-spec.sh`, `every spec`, `every frame`, `return to 5`, `` `dropped` ``, `withdraw`.
  - **PA0** mutation controls are extended to PA3' and PA5.
- **Test approach:** `bash tests/pixel-art-skill.test.sh` exits 0.
- **Test oracle:** `new contract tests`.

## Phase 2: Plan lifecycle carries spec.md

**2.1: `plan-lifecycle.sh` moves, checks and guards spec.md**

- **Specs:** S6, S10
- **File scope:** `agent-agnostic/hooks/plan-lifecycle.sh`, `tests/plan-lifecycle.test.sh`
- **Pattern to follow:** the existing KNOWN_KINDS sibling loop in `promote` (lines 234-250) and the archive completeness guard (lines 280-298). `spec` is NOT added to KNOWN_KINDS, because it survives archive.
- **Required behaviour:**
  1. **promote:** moves `proposals/<id>.spec.md` to `<id>/spec.md` when present, with no "unrecognized sibling" warning for it.
  2. **archive:**
     - Allows a `spec.md` entry.
     - When `spec.md` exists: refuses unless every Specs-table row's Status is `met` or `dropped`, read with `spec-format`'s Status cell rule. It lists the other rows on stderr. `--force-incomplete` bypasses this guard as it bypasses the syllabus guard.
     - Refuses if `completed/<id>.spec.md` exists.
     - Moves `spec.md` to `completed/<id>.spec.md` and prints `archived: <dir>/spec.md -> <dest>`.
     - A dir without `spec.md` archives as today (D4).
  3. **reopen:** also restores `completed/<id>.spec.md` to `<id>/spec.md` when present.
  4. **supersede:** on a proposal file, also removes its `<id>.spec.md` sibling.
  5. **check:**
     - Accepts `spec.md` in a plan dir, `<id>.spec.md` in `proposals/` and `<id>.spec.md` in `completed/`.
     - Flags an orphan spec (`proposals/` or `completed/` `<id>.spec.md` with no `<id>.md` beside it).
     - Counts a spec toward its plan-id's state in the multi-state check, so plan plus spec in one state is not a duplicate.
  6. **adopt:** copies the source's spec sibling verbatim to `<dest>/spec.md` when present. For a `plan.md` source that is `<dir>/spec.md`; otherwise `<dir>/<id>.spec.md`. When absent it writes nothing extra (D8).
  7. Header lines 8 and 23 stop calling `plan.md` the spec of record.
- **Acceptance criteria (new cases in `tests/plan-lifecycle.test.sh`, each paired with its negative):**
  - promote carries the spec, with no stderr warning.
  - archive with all `met` moves both files and removes the dir.
  - archive with one `open` row refuses, names the row, and leaves the tree unchanged.
  - archive with a mix of `met` and `dropped` rows succeeds.
  - Cell rule: bare `met` and `` `met` `` both count as met. `` `met `` (mismatched backtick) refuses.
  - `--force-incomplete` archives it.
  - archive without `spec.md` still succeeds.
  - archive refuses when `completed/<id>.spec.md` already exists.
  - reopen restores both files.
  - supersede of a proposal removes its spec.
  - check is OK on spec in all three places, FAILs an orphan spec in `proposals/` and in `completed/`, and does not report multi-state for plan plus spec.
  - adopt copies the spec byte-for-byte (`cmp`).
  - The existing cases all still pass.
- **Test approach:** `bash tests/plan-lifecycle.test.sh` exits 0.
- **Test oracle:** `new contract tests` (new cases) and `existing suite` (current cases).

**2.2: push-pr and push-main archive commits carry spec.md**

- **Specs:** S6, S10
- **File scope:**
  - `agent-agnostic/skills/push-pr/SKILL.md` (open-draft step 1, finalize step 2b)
  - `.claude/skills/push-main/SKILL.md` (step 0)
  - `tests/push-pr-plan-archive.test.sh`
  - `tests/push-main-plan-lifecycle.test.sh`
- **Pattern to follow:** the existing `<!-- plan-archive -->` blocks, still ONE chained call. The pathspec adds the archived spec without command substitution, e.g. `"$PLANS_DIR/completed/$PLAN_SLUG".*` (it expands only to files that exist; plan-ids make the prefix unique). The prose says ONLY `plan.md` and `spec.md` move. Open-draft step 1 lists `spec.md`.
- **Acceptance criteria:**
  - **Both tests**, using a fixture plan dir with a ticked syllabus and an all-`met` `spec.md`: after the block, HEAD contains `completed/<id>.md` and `completed/<id>.spec.md`, neither `<id>/plan.md` nor `<id>/spec.md` exists in HEAD, and `git status --porcelain -- <plans>` is empty.
  - The existing no-spec fixtures still pass.
  - **push-main:** the promote block, run on a proposal with a spec sibling, commits `<id>/spec.md` and leaves `proposals/` clean.
  - **Mutation control:** a copy of the archive block with the spec pathspec removed leaves `completed/<id>.spec.md` uncommitted, and the test reports that as a failure.
- **Test approach:** both test files exit 0. `tests/push-pr-gate-refusal.test.sh` still passes.
- **Test oracle:** `new contract tests` (spec cases) and `existing suite`.

## Phase 3: Gates check against spec.md

**3.1: `validate-plan.sh` checks the spec and plan-to-spec traceability**

- **Specs:** S3, S4, S10
- **File scope:** `agent-agnostic/skills/review-plan/scripts/validate-plan.sh`, `tests/validate-plan.test.sh`
- **Pattern to follow:** the current check 6 body-slicing awk (lines 150-176), moved onto the spec file. The script stays self-contained, with no call into `agent-agnostic/hooks/` (R4).
- **Required behaviour:**
  1. **Spec sibling:** `proposals/<id>.md` maps to `proposals/<id>.spec.md`; `<dir>/plan.md` maps to `<dir>/spec.md`; any other `<x>.md` maps to `<dir>/<x>.spec.md`. A missing spec gives one FAIL that names the expected path.
  2. **Spec Ask of record:** the existing check-6 rules (heading level 3-6 containing "ask of record", non-empty body) are applied to `spec.md`. The search region is the spec's text up to its `## Specs` heading.
  3. **Spec tables:**
     - `## Specs` has the `| ID | Spec | Status |` header and at least one row.
     - IDs match `S[0-9]+` and are unique.
     - Each Status, read with `spec-format`'s Status cell rule, is `open`, `met`, `dropped` or `OPEN, user to pick`.
     - `## Rounds` has the `| Date | Change | Result |` header.
     - A `dropped` row needs a Rounds row whose Change names its ID.
  4. **No ask in the plan:** an "ask of record" heading anywhere in `plan.md` is a FAIL ("the ask lives in spec.md").
  5. **Citations:** every detail block (the same openers check 3 harvests) has a `Specs:` line with at least one `S[0-9]+`. Every cited ID exists in the spec.
  6. **Coverage:** every spec ID is cited by some detail block or named on a `Not planned:` line (D7).
  7. The INFO line about faithfulness now names `spec.md`. The header comment is terse.
- **Acceptance criteria (`tests/validate-plan.test.sh`; C1-C7 re-pointed to spec fixtures):**
  - A valid plan plus spec gives exit 0 and no FAIL.
  - Each of these gives exactly one distinct FAIL:
    - missing spec;
    - empty spec Ask of record;
    - no Specs header;
    - a bad status (`done`);
    - a mismatched backtick (`` `met ``);
    - a `dropped` row with no Rounds row naming it (its twin, with the row, passes);
    - a duplicate ID;
    - no Rounds header;
    - an Ask of record heading in the plan;
    - a detail block without `Specs:`;
    - a cited unknown ID;
    - an uncited spec;
    - an uncited spec listed under `Not planned:`, which passes.
  - Level-6 heading in the spec is accepted (old C7).
  - Bare and backticked statuses both pass.
  - All non-check-6 cases pass unchanged.
  - Each new FAIL has a passing twin fixture, which is the mutation control.
- **Test approach:** `bash tests/validate-plan.test.sh` exits 0. `bash tests/spec-format.test.sh` PF4 still passes after merge.
- **Test oracle:** `new contract tests` (new cases) and `existing suite` (checks 1-5).

**3.2: review-plan, review-code, review-pr judge against spec.md**

- **Specs:** S4, S5, S9, S10, S11
- **File scope:**
  - `agent-agnostic/skills/review-plan/SKILL.md`
  - `agent-agnostic/skills/review-code/SKILL.md`
  - `agent-agnostic/skills/review-pr/SKILL.md`
  - new `tests/review-gates-spec.test.sh`
- **Pattern to follow:** each skill's existing step wording. Keep them terse and reference `spec-format` rather than restating it. Test shape follows `tests/report-middle-contract.test.sh`.
- **Required content:**
  1. **All three:** add `spec-format` to `rules:`. Inputs say the plan's sibling `spec.md` is read with it, at whatever lifecycle path is handed. Never re-derive the path.
  2. **review-plan step 7** becomes "Diff against the spec":
     - (a) `spec.md`'s Specs against its Ask of record, using the existing three buckets: missing, extra, inverted.
     - (b) The plan against the Specs: each spec has a proving subphase whose test approach can fail, or a `Not planned:` reason.
     - Divergences are blocking `plan-wrong` unless the plan records them as decided.
     - The step references `spec-format` for the shape (S9 repoint). Step 2 names the new `validate-plan.sh` spec checks.
  3. **review-code step 3:** for every spec, the subphases citing it shipped and their tests prove it. A spec with no evidence is a finding, routed `impl-wrong` or `plan-wrong`.
  4. **review-pr Spec input:** the plan path implies its `spec.md`. Step 2/3: every Specs row is on the checklist. A `met` Status is verified against the diff, and a `met` with no evidence is blocking. A row whose Status is `met` or `dropped` is satisfied; a `dropped` row is checked only for its Rounds row naming the ID and reason, never flagged as unmet. A row neither `met` nor `dropped` at the PR gate is a finding (the archive refuses it).
- **Acceptance criteria (`tests/review-gates-spec.test.sh`):**
  - **G0.** Positive control.
  - **G1.** Each of the three files has `spec-format` inside its frontmatter `rules:` line.
  - **G2.** review-plan's step 7 contains `spec.md`, `spec-format`, `Not planned:`, `inverted`, and does not contain "the section `plan-format` requires".
  - **G3.** review-code contains `spec.md` and `Specs`.
  - **G4.** review-pr contains `spec.md`, `met` and `` `dropped` ``, and does not contain "A row not `met` at the PR gate".
  - **G5.** Mutation control per G1, G2 and G4 (a copy with `dropped` removed fails G4).
- **Test approach:** `bash tests/review-gates-spec.test.sh` exits 0.
- **Test oracle:** `new contract tests`.

## Phase 4: Record sets spec statuses

**4.1: `mark-spec.sh`**

- **Specs:** S2, S6, S10
- **File scope:** new `agent-agnostic/hooks/mark-spec.sh`, new `tests/mark-spec.test.sh`
- **Pattern to follow:** `mark-syllabus.sh` (usage line, `err`, exactly one match, `mktemp` and `mv`, print the new line).
- **Required behaviour:**
  - `mark-spec.sh status <spec> <id> <open|met|pick>` rewrites only that row's Status cell (`pick` gives `OPEN, user to pick`). It always writes the backticked form, and reads the old cell with `spec-format`'s Status cell rule. The ID and Spec cells stay byte-identical.
  - `mark-spec.sh status <spec> <id> dropped <reason>` needs a non-empty reason. It sets `` `dropped` `` and appends the Rounds row `| <MM-DD-YY> | <id> dropped: <reason> | dropped |` in the same write, so a drop is never silent.
  - `mark-spec.sh round <spec> <change> <result>` appends `| <MM-DD-YY> | <change> | <result> |` as the last row of the `## Rounds` table.
  - Exit 1 with no file change on any of these: usage error, missing file, an ID with 0 or more than 1 rows, an invalid state, no Rounds table, or a `|` in the change or result text.
- **Acceptance criteria (`tests/mark-spec.test.sh`):**
  - **M0.** Positive control on a fixture.
  - **M1.** Each state: only that one line differs (`diff` line count), and the new cell is backticked. A bare-status fixture is rewritten correctly.
  - **M1b.** `dropped` without a reason exits 1 and leaves the file unchanged. `dropped` with a reason changes the row and adds exactly one Rounds row naming the ID.
  - **M2.** The round row is appended after the last Rounds row and before any following heading.
  - **M3.** Each error case: exit 1 and `cmp` shows the fixture unchanged.
  - **M4.** A mutation control: a fixture whose Status column is removed makes `status` fail.
- **Test approach:** `bash tests/mark-spec.test.sh` exits 0. `bash -n` is clean.
- **Test oracle:** `new contract tests`.

**4.2: documenter write scope and Record step cover spec.md**

- **Specs:** S5, S6, S10
- **File scope:**
  - `agent-agnostic/hooks/scope-writes.sh` (documenter block and its header line)
  - `agent-agnostic/hooks/parent-tree-guard.sh` (documenter block, its header line, deny text)
  - `tests/scope-writes.test.sh`
  - `tests/parent-tree-guard.test.sh`
  - `agent-agnostic/agents/documenter.md` (line 10)
  - `agent-agnostic/skills/document-local/SKILL.md` (step 2 and the reconciliation input line)
  - `tests/mark-spec.test.sh` (documenter cases appended)
- **Pattern to follow:** the existing `plan.md` basename allowance in both guards, and step 2's `mark-syllabus.sh` sentence.
- **Required content:**
  1. Both guards allow a basename `spec.md` under the plans root for the documenter, exactly as `plan.md` is allowed. The orchestrator rule is unchanged.
  2. `documenter.md`: writes the docs root, plus the active plan's `plan.md` and `spec.md`.
  3. `document-local` step 2, after the ticks:
     - For each spec, run `mark-spec.sh status`: `met` when every subphase citing it is `[x]`/`[done]` and the code gate passed, otherwise `open`.
     - A `Not planned:` spec is set `met` when there is evidence it was done outside the build. Otherwise it is set `dropped`, with the plan's `Not planned:` reason.
     - A spec whose only citing subphases are all `[dropped]` is set `dropped`, with the reason from the exit report.
     - Then add one `mark-spec.sh round` row for this Record pass.
     - The reconciliation-driven mode does the same from the sync report's spec rows.
- **Acceptance criteria:**
  - `scope-writes.test.sh` new cases:
    - documenter Write to `<plans>/<id>/spec.md` is allowed;
    - documenter Write to `<plans>/<id>/notes.md` is denied;
    - orchestrator (no `agent_type`) Write to `<plans>/<id>/spec.md` is denied.
  - `parent-tree-guard.test.sh` new cases: documenter Bash change to `spec.md` under plans is clean; orchestrator Bash change to the same is an offender.
  - `tests/mark-spec.test.sh` DL cases:
    - `documenter.md` contains `spec.md`;
    - `document-local` step 2 contains `mark-spec.sh status` and `mark-spec.sh round`;
    - a mutation control on each.
  - All existing cases in both guard tests, `tests/mark-syllabus-guard-e2e.test.sh`, `tests/l6-role-escalation-e2e.test.sh` and `tests/none-mode-marker.test.sh` pass.
- **Test approach:** the five test files named above exit 0.
- **Test oracle:** `new contract tests` and `existing suite`.

## Phase 5: Planner and dae wiring

**5.1: planner and its modules write spec.md**

- **Specs:** S1, S2, S3, S9, S10, S11
- **File scope:**
  - `agent-agnostic/agents/planner.md`
  - `agent-agnostic/agents/planner/plan-feature.md`
  - `agent-agnostic/agents/planner/plan-live.md`
  - `agent-agnostic/agents/planner/plan-diagnosis.md`
  - `agent-agnostic/agents/planner/plan-reconcile.md`
  - new `tests/dae-spec-wiring.test.sh`
- **Pattern to follow:** `planner.md` line 13's current paragraph, shortened. Modules keep their bullet style.
- **Required content:**
  1. **`planner.md`:**
     - The planner produces two durable files, the plan and its sibling spec `proposals/<id>.spec.md` (`spec-format`).
     - It copies the ask file VERBATIM, dated, into the spec's Ask of record, and derives Specs rows `S1..` with Status `open`, one testable requirement each.
     - The plan cites spec IDs (`Specs:`) and never restates the ask.
     - A NEW or CHANGED ask appends to the spec's Ask of record. A changed spec edits its row and adds a Rounds row holding the old value.
     - Gate corrections amend the plan, and a mis-derived spec row gets a Rounds row.
     - "You write ... only the plan file" becomes "the plan and its spec". `artifacts[]` = [plan path, spec path].
     - `spec-format` is named as the owner of the Ask of record shape (S9).
  2. **`plan-live`:** each `asks/<n>.md` is appended to the spec's Ask of record and adds its spec rows. The new phase's detail blocks cite those IDs.
  3. **`plan-feature`:** story acceptance criteria become spec rows verbatim.
  4. **`plan-diagnosis`:**
     - The issue verbatim is the Ask of record.
     - The specs are the observable fixed behaviour.
     - The candidates cite spec IDs.
  5. **`plan-reconcile`:**
     - A reconciliation plan has its own spec.
     - The classification also covers the source plan's spec rows when it has a `spec.md`.
- **Acceptance criteria (`tests/dae-spec-wiring.test.sh`, cases PL*):**
  - `planner.md` contains `spec-format`, `.spec.md`, `Specs:`, `VERBATIM`, and does not contain "Ask of record** section `plan-format` defines".
  - Each listed module contains `spec.md`. `plan-live.md` does not contain "plan's Ask of record".
  - A positive control and a mutation control per assertion family.
- **Test approach:** `bash tests/dae-spec-wiring.test.sh` exits 0.
- **Test oracle:** `new contract tests`.

**5.2: dae router and middle files hand spec.md around**

- **Specs:** S1, S4, S5, S6, S9, S10, S11
- **File scope:**
  - `agent-agnostic/skills/dae/SKILL.md` (lines 126, 149, 155, 162 and the amendment bullet)
  - `agent-agnostic/skills/dae/build.md`
  - `agent-agnostic/skills/dae/live.md` (lines 20-26)
  - `agent-agnostic/skills/dae/diagnose.md` (lines 9, 19)
  - `agent-agnostic/skills/dae/sync.md` (lines 9, 15)
  - `agent-agnostic/skills/dae/confluence-mode.md` (line 18)
  - `tests/dae-spec-wiring.test.sh` (cases DW*)
- **Pattern to follow:** current sentences, edited in place. Reference, never restate (the router's "ONE place" discipline).
- **Required content:**
  1. **`SKILL.md`:**
     - The planner copies the ask path's content into `spec.md`'s Ask of record.
     - The PR gate's spec of record is `spec.md` plus the plan.
     - The plan gate diffs against `spec.md`.
     - The invariant reads: you never write the plan or its spec. The documenter sets spec statuses at Record with `mark-spec.sh`.
     - Amendments re-run `validate-plan.sh` with the spec.
  2. **`build.md`:**
     - The ask goes into the spec (line 9).
     - adopt carries a spec sibling, and a missing one fails `validate-plan.sh` and routes `plan-wrong` (line 17, D8).
     - promote moves the spec too.
     - Record sets spec statuses (line 25).
     - "The plan is the spec of record" becomes "`spec.md` is the spec of record, the plan its build" (line 32).
  3. **`live.md`:** asks are copied into `spec.md`'s Ask of record, and `spec-format` owns its shape (S9 repoint).
  4. **`diagnose.md`:** the planner writes the report plus `spec.md`. The code gate takes both.
  5. **`sync.md`:** the PR gate spec is the spec, the plan and the sync report.
  6. **`confluence-mode.md`:** `story.md` is the source the planner copies into `spec.md`.
- **Acceptance criteria (DW cases):**
  - `live.md` contains `spec-format` and does not contain "`plan-format` owns that section's shape".
  - `SKILL.md` contains `spec.md` and `mark-spec.sh`.
  - `build.md` contains `spec.md`, and its Notes do not say "The plan is the spec of record".
  - `diagnose.md`, `sync.md` and `confluence-mode.md` each contain `spec.md`.
  - A mutation control per file family.
- **Test approach:** `bash tests/dae-spec-wiring.test.sh` exits 0. `bash tests/report-middle-contract.test.sh` and `bash tests/resolve-type.test.sh` still pass.
- **Test oracle:** `new contract tests` and `existing suite`.

## Phase 6: Integrate

**6.1: AGENTS index lines**

- **Specs:** S6, S11
- **File scope:**
  - `AGENTS.md` (line 17 hooks list)
  - `agent-agnostic/AGENTS.md` (line 67 `spec-format` row, line 188 hooks list, line 194 `plan-lifecycle.sh` line if it names archive contents)
- **Pattern to follow:** neighbouring entries. Add `mark-spec.sh` (scripted spec statuses) beside `mark-syllabus.sh`. The `spec-format` row adds "and where `spec.md` lives".
- **Acceptance criteria:**
  - Both files contain `mark-spec.sh`.
  - Exactly one `` | `spec-format` | `` row remains, and it still follows the `plan-format` row. `tests/spec-format.test.sh` PF3 is the check.
- **Test oracle:** `existing suite`.

**6.2: Full suite, hygiene, stale-reference sweep**

- **Specs:** S7, S9, S10, S11
- **File scope:** none written.
- **Acceptance criteria:**
  - Every `tests/*.test.sh` passes, or matches its result at `9a3613a` for a test this plan does not touch. Record the pre-run baseline in the progress log first.
  - `agent-agnostic/hooks/check-diff-hygiene.sh --base main --repo-dir <parent worktree>` exits 0.
  - The `main` references here are run checks done once in the parent worktree. They are never a test pattern. No `tests/*.test.sh` may compare against `main` or any branch (S10).
  - `git diff --name-only main...HEAD` does not list `agent-agnostic/hooks/branch-squash-guard.sh` (S7).
  - Sweep, each with a positive control run at `9a3613a` that must hit:
    - `git grep -n -e "plan's Ask of record" -e "plan's own Ask of record" -e "owns that section's shape" -e "the section \`plan-format\` requires" -- agent-agnostic .claude` prints nothing.
    - `git grep -n -e ".artifacts/pixel-art" -e "XDG_CACHE_HOME" -- agent-agnostic/skills/pixel-art` prints nothing.
  - `plan-lifecycle.sh check project-plans` prints OK.
  - `validate-plan.sh` passes on a scratch plan plus spec written per the new `plan-format`, and fails on this plan (it has no spec sibling), which is the positive control.
- **Test oracle:** `existing suite`.

## Risks, open questions, decision points

### Decision points (the human picks; the plan is written for the recommended options)

**Settled at the plan gate, 12-12-26** (user's answer "yes", Ask of record):
- **D1 = A**, user-confirmed, including the reversal of the earlier "use .artifacts".
- **D9 = A**, user-confirmed, including the extension to four statuses.
- **D2-D8 and D10** approved at their recommended defaults.

- **D1 — where `spec.md` lives, with one rule for dae and pixel-art.**
  - **Choosing A or B REVERSES an earlier user instruction.** The prior run's ask said pixel-art should "use .artifacts" (`project-plans/completed/pixel-art-spec-12-12-26.md`, Ask of record, first entry). Only C keeps it. The human must confirm the reversal at this gate. It is not implied by approving the plan.
  - **The guard is not a reason to pick A.** `branch-squash-guard` denies writes by branch alone (F11). On a base-branch checkout it denies the old `.artifacts/` path, the sprite file and a tracked `spec.md` alike. No option except D makes that case work. A only makes the failure early and consistent: the first write in a job is the spec, and the guard's message already says "branch first".
  - **A (recommended): in the job's own dir, beside its work, tracked, written on a work branch.** dae's job dir is the plan dir (`proposals/<id>.spec.md`, then `<id>/spec.md`, then `completed/<id>.spec.md`). pixel-art's is `./pixel-art/<job>/`, where its sprite and renders already go.
    - For: no path rungs, and no git-ignore check or cache fallback. It is the same rule and the same committed-ness as dae (D2). It works outside a repo.
    - Against: it reverses "use .artifacts" (above).
  - **B: the plans dir for both.** pixel-art jobs get a spec-only `<plans-dir>/<job>-MM-DD-YY/` and archive at Export.
    - For: the most literally uniform.
    - Against: pixel-art gains a lifecycle and `plan-lifecycle.sh` must accept plan-less spec dirs. It does not work outside a repo without a fallback rung.
  - **C: gitignored `.artifacts/` for both**, on a work branch. dae's archive copies `<run-dir>/spec.md` into `completed/`.
    - For: it keeps the earlier "use .artifacts".
    - Against: dae's ask and spec drop out of the PR diff and git's tamper record until archive. That contradicts the approved "archive keeps spec.md alongside the plan" and `spec-format`'s tamper-record line.
  - **D: the XDG cache for pixel-art always.**
    - For: it sidesteps the guard.
    - Against: it is not the same rule as dae's. This is the carve-out the ask rejects.
- **D2 — whether dae's `spec.md` is committed.**
  - Recommended: committed, like `plan.md`. This follows the approved shape ("archive step keeping spec.md alongside the plan"), keeps git history as the tamper record (`spec-format`), and keeps the spec visible to review-pr's diff.
  - pixel-art stays consistent under D1-A: tracked beside its work, never gitignored or cached.
- **D3 — who writes dae's `spec.md`.**
  - Recommended: the planner. It already owns the verbatim copy, the amendment loop and the plans-root write scope (F8).
  - Alternative: the router at intake. This needs a new orchestrator write allowance and splits WHAT from HOW across two authors before the gate.
- **D4 — archiving a plan dir without `spec.md`.**
  - Recommended: archive it as today, and carry `spec.md` only when present. `validate-plan.sh` already makes the spec mandatory for every new plan. This also lets this very run, the parked `pixel-art-review` run, and the three existing proposals archive.
  - Alternative: refuse. That is stricter, but it strands those runs.
- **D5 — which types get `spec.md`.**
  - Recommended: every type whose planner writes a `plan.md` (build types, live, diagnose, and sync's reconciliation plan).
  - Not report, prove or document: they have no planner and already fix the ask verbatim in their own output.
- **D6 — who sets statuses and Rounds in dae.**
  - Recommended: the documenter at Record, via the new `mark-spec.sh`. This mirrors `mark-syllabus.sh` and only widens the documenter allow-list by `spec.md`.
  - Alternative: the gates write statuses. They run in the orchestrator role, so this would widen the orchestrator write scope that F8 keeps to review files.
- **D7 — the coverage rule.**
  - Recommended: every spec is cited by a detail block's `Specs:` line, or named on a `Not planned:` line with a reason.
  - Alternative: "mentioned anywhere in the plan". That is looser and passes stray matches.
- **D8 — adopted plans.**
  - Recommended: `adopt` copies a spec sibling when present. A missing one fails `validate-plan.sh` at adoption and routes the existing `plan-wrong` cold amend, and the planner writes it.
  - Alternative: `adopt` refuses outright.

- **D9 — how a declined spec reaches archive** (plan gate round 1, blocking finding). Without a rule, a `Not planned:` spec that was not done can only archive with `--force-incomplete`.
  - **A (recommended): a terminal status `dropped` in `spec-format`.**
    - The status set becomes `open | met | dropped | OPEN, user to pick`.
    - Archive accepts `met` and `dropped`.
    - `dropped` needs a Rounds row naming the ID and reason. `mark-spec.sh` writes both in one call, and `validate-plan.sh` checks it, so a drop is never silent.
    - One rule for dae and pixel-art: a pixel-art spec the user withdraws is `dropped` the same way.
    - This extends the three statuses the prior run's ask fixed, and the human should confirm that.
  - **B: an archive exemption for rows named on `Not planned:`.**
    - No new status.
    - Against: archive must parse `plan.md` to judge `spec.md`. `Not planned:` is a plan-only concept, so pixel-art (no plan) has no way to decline a spec. That is a dae carve-out, which the ask rejects.
- **D10 — the Status cell syntax** (plan gate round 1, open question 2).
  - **Recommended: one rule in `spec-format`.** Readers trim and strip one enclosing pair of backticks. Writers always write `` `<status>` ``. A lone or mismatched backtick is invalid.
    - All three parsers apply it: `validate-plan.sh`, `plan-lifecycle.sh` archive and `mark-spec.sh`.
    - Each has a fixture where bare and backticked agree and a mismatched one fails.
    - It matches the existing template and the DeepDive spec, which both write backticks.
  - **Alternative: backticks required.** Stricter, but it fails hand-written bare statuses for no gain.

### Risks

- **R1.** These have an inline Ask of record and no spec: the existing proposals (`agent-identity-write-scope-09-26-26`, `deep-analysis-skill-08-18-26`, `none-mode-parent-08-28-26`), the parked `pixel-art-review` run, and this plan itself. They will fail the new `validate-plan.sh` at their next gate, which routes a planner amend. D4 keeps them archivable. This plan was written in the old format because the new one does not exist until it lands; its gate uses the installed (old) `validate-plan.sh`.
- **R2.** `~/.claude` keeps the old copies until `push-main` runs `sync-install.sh`, so this run's own gates and archive run the old scripts.
- **R3 (pre-existing, not fixed here).** `resolve-scratch.sh`'s in-repo rung (`<main-checkout>/.artifacts/reports/`) meets the same F11 denial when a `ship: chat` report run writes with the Write tool on a base-branch checkout. Worth its own run.
- **R4.** The Specs table is parsed in three places: `validate-plan.sh`, `plan-lifecycle.sh` archive and `mark-spec.sh`. They share one Status cell rule, defined in `spec-format` (D10). This is kept deliberately to avoid a skills-to-hooks path dependency. Each has its own tests, and a format change must touch all three.
- **R5.** The DeepDive spec at `daedalus-games/.artifacts/pixel-art/deepdive-shadows/spec.md` stays where it is (another repo, gitignored). The next DeepDive job writes `./pixel-art/<job>/spec.md` on a branch.
- **R6.** `tests/spec-format.test.sh` PF4 runs `tests/validate-plan.test.sh`, which lane 3 rewrites. A lane-1 child runs the old copy. Only 6.2's integrated run counts.

### Open questions

- None. D1-D10 were settled at the plan gate on 12-12-26 (see Decision points).

## Skill mapping

- **Lanes 1-5:** the `builder` agent, one per lane (branches `feature/dae-spec-md-l1`..`-l5`). Each dispatches `coder` for the skill, rule and script edits and `contract-tester` for the tests. Phase 6 is serialized in the parent after every lane merges.
- **Gates:** `review-plan` (validate-plan plus a claims audit), `review-code`, `review-pr` at rigor low.
- **Record:** the `documenter` agent with `document-local`. It updates `docs/conventions.md` (lines 134-137, 200-226: records and lifecycle), `docs/pipeline.md` (lines 125, 172), `docs/architecture.md` (line 136) and `docs/changelog`. Then it ticks this syllabus.
- **Landing:** `push-main`, including step 0 archive (old installed `plan-lifecycle.sh`; no spec, per D4) and step 7 `sync-install.sh`.
- **Chat deliverable (S12):** the orchestrator shows the DeepDive shadows in chat. Not a builder task.
