# pixel-art-spec — make the `pixel-art` skill spec-based

### Ask of record

Copied verbatim on 12-12-26 from the "Ask of record (verbatim)" section of the run's progress log.

**12-12-26 — ask** — Does the pixel art builder not create a specs kf plan file? It should have a hard copy to check against for the required specs... handoffs and phases should happen just like with dev. Everything should be fucking specbased use .artifacts

**12-12-26 — appended, clarification** — It doesnt have to be a techinical plan, its more about capturing and recording specs and the ask

**12-12-26 — appended, approval of the draft below** — Yes

Draft the user approved with "Yes" (assistant's words, for context): "New first step, Spec: every art job writes a `spec.md` before any drawing. It goes in `.artifacts/pixel-art/<job>/` at the repo root, or in the cache folder outside a repo. The asks are copied word for word and appended, never edited. Each spec is a testable row with a status. A Rounds log records each render. Unclear specs get asked about, not guessed. Look step: after every render, check every spec against the actual frame pixels and update the statuses. Show you the result only once every spec I can check is met. Any fix gets rechecked against all the specs, so fixing one spec can't silently break another, the way the 3 px height did." Plus: the brief step records each brief item as a spec; inside a dae worktree the plan is the spec of record instead; worked example: ~/repos/money-makers/daedalus-games/.artifacts/pixel-art/deepdive-shadows/spec.md

**12-12-26 — appended, plan gate answer** — Yes (to: approve with the two reviewer notes added and the recommended options for D1-D4)

**12-12-26 — appended, code gate answer** — Yes

**12-12-26 — appended, PR gate finding 2 question** — What? Explain 2 better? The spec stuff should be in the pixel art skill not dae? Or are we talking about overlapping skills both use?

**12-12-26 — appended, direction** — I would prefer uniformity over carving out edgecases like this. How can we make the dae and other skill(s) both uniform

**12-12-26 — appended, question** — Would dae start making spec.md files?

**12-12-26 — appended, answer** — Yes (to: "Do you want `/dae` writing `spec.md` too, done as a second run after this one lands?" — this run: shared `spec-format` rule, pixel-art always writes spec.md with no dae exception, fix the test that can't fail once on main; a SEPARATE later run: dae writes spec.md in the same format and its gates check against it)

**12-12-26 — appended, plan re-gate answer** — Yes (to: approve the updated plan with the reviewer notes folded in and the recommended options for D5-D7)

## Phase syllabus

- [ ] Phase 1: Spec-based skill procedure
  - [x] 1.1: Add the Spec step, wire Brief and Look to it, renumber; contract test
- [ ] Phase 2: Verify
  - [x] 2.1: Repo checks and stale-reference sweep   (after: 1.1)
- [ ] Phase 3: Shared `spec-format` rule
  - [x] 3.1: Write the `spec-format` rule   (lane 2)
  - [x] 3.2: Point `plan-format` at `spec-format`; register the rule   (lane 2, after: 3.1)
- [ ] Phase 4: `pixel-art` uses `spec-format`
  - [x] 4.1: Remove the dae exception, point to `spec-format`; fix the contract test   (lane 3)
- [ ] Phase 5: Integrate and record
  - [x] 5.1: Repo checks   (after: 3.2, 4.1)
  - [x] 5.2: Record the docs   (after: 5.1)

## Goal & scope

Make `/pixel-art` spec-based: every art job keeps a durable `spec.md` that records the ask verbatim and lists testable specs with a status, and every render is checked against every spec before the user sees it. This is the approved draft in the Ask of record.

**In scope**

- `agent-agnostic/skills/pixel-art/SKILL.md`: a new step `1. Spec` placed after `0. Install` and before Brief; Brief records each brief item as a spec; Look checks every spec against every rendered frame; steps renumbered.
- A new contract test `tests/pixel-art-skill.test.sh` that pins the new structure. Precedent: `tests/report-middle-contract.test.sh` already contract-tests skill markdown with fixed-string assertions.

**Out of scope**

- The `pixel-art-builder` Go tool (`icarus612/pixel-art-builder`): no new subcommand, no spec checking inside the tool.
- The parked `pixel-art-review` run (`.workflows/pixel-art-review`). Not touched. See R2.
- The installed copy `~/.claude/skills/pixel-art/SKILL.md`. `push-main` step 7 (`sync-install.sh`) updates it. The install currently matches the source byte for byte (`diff`, 12-12-26).
- `docs/`, root `AGENTS.md`, `agent-agnostic/AGENTS.md`, the skill's frontmatter `description`. Checked and none needs a change (facts F5 to F7); D3 decided no change.
- The global `artifact-locations` rule (D2 decided: no change).
- Phases, handoffs or dae-style stages inside the skill (S1).

**Amendment 12-12-26, after PR gate round 1 (phases 3 to 5).** The user chose uniformity over a dae carve-out (Ask of record, entries "direction" and "answer"). This run now also:

- Adds one universal rule, `spec-format` (`agent-agnostic/rules/spec-format.md`). It defines once the three blocks of a spec of record: the Ask of record block, the Specs table and the Rounds log.
- Changes `plan-format` so its Ask of record bullet points to `spec-format` for the block's format. The placement rules stay in `plan-format`: preamble, before the syllabus, never a `## ` heading.
- Changes `pixel-art` so it always writes its own `spec.md` and has no dae-worktree exception. The location is repo `.artifacts/` if git ignores it, otherwise the cache path. The Spec step points to `spec-format` for the format instead of restating it.
- Fixes `tests/pixel-art-skill.test.sh` per PR gate finding 3, and adds `tests/spec-format.test.sh`.
- Keeps `docs/changelog` and the `docs/architecture.md` line that 1.1 added (PR gate finding 1; the user keeps them). This supersedes the earlier "no docs change" scope line and fact F8 for this run.

**Out of scope for the amendment, and held for a separate later run:** making `/dae` write `spec.md` and having its gates check against it. This run does not change dae plans, the `planner` agent or its modules, the review gates (`review-plan`, `review-code`, `review-pr`), `validate-plan.sh`, `plan-lifecycle.sh`, or any `agent-agnostic/skills/dae/*` file. See D6 for the dae files that cite `plan-format` as the owner of the Ask of record shape.

## Verified facts

- **F1.** The current skill has 8 steps: `0. Install`, `1. Brief`, `2. Palette by role`, `3. Make`, `4. Validate`, `5. Render`, `6. Look`, `7. Export`. Look ends "Edit the sprite file and return to 4." That is the only numeric cross-reference between steps (`agent-agnostic/skills/pixel-art/SKILL.md` lines 14-132). The file is 132 lines (`wc -l`).
- **F2.** `.artifacts/` is ignored by an unanchored entry in this repo's tracked `.gitignore` (line 6). `git check-ignore -v .artifacts/pixel-art/x/spec.md` matches it. The worked example's repo also ignores it (`daedalus-games/.gitignore:42`).
- **F3.** Inside a dae run's parent worktree, `.artifacts/` at the worktree root is the run dir, and it holds `progress-log.md` (rule `run-artifacts`; observed at `.workflows/pixel-art-spec/.artifacts/progress-log.md`). So `git rev-parse --show-toplevel` in a dae worktree resolves `.artifacts/pixel-art/...` into the run dir. That is why the ask makes the plan the spec of record there.
- **F4.** The worked example `daedalus-games/.artifacts/pixel-art/deepdive-shadows/spec.md` has `# Spec: <title>`, `### Ask of record` with `**MM-DD-YY** —` / `**MM-DD-YY — appended** —` entries, `## Specs` as `| ID | Spec | Status |` with IDs `S1`.., and `## Rounds` as `| Date | Change | Result |`. It also uses the statuses `met in preview` and `in progress`. The ask limits statuses to `open | met | OPEN, user to pick`, so the skill uses only those three.
- **F5.** `docs/architecture.md` lines 72-78 say "stage 0 checks for it and installs it" and "The procedure and install line live in `SKILL.md`; this page does not repeat them." Both stay true because Install stays step 0. No other doc describes the steps: `git grep -n -i "pixel-art\|pixel art\|pixelart"` outside the skill hits only `AGENTS.md:12`, `agent-agnostic/AGENTS.md:101`, `docs/architecture.md`, `docs/known-issues.md:222,227` (an unrelated hook issue) and `project-plans/completed/`.
- **F6.** Root `AGENTS.md:12` and `agent-agnostic/AGENTS.md:101` are one-line index entries. Neither lists steps.
- **F7.** No test or lint covers the pixel-art skill. No test iterates over all skill files or checks frontmatter: `grep -ln "frontmatter"` over `tests/ scripts/ agent-agnostic/hooks/` hits only `claude-install-drift.sh` and `sync-install.sh` (install sync, not lint). Tests run standalone as `bash tests/<name>.test.sh`. There is no runner, and CI (`.github/workflows/publish-docs.yml`) runs no tests.
- **F8.** The changelog for this repo is the git commit message (`docs/README.md` line 56-59, commit history). There is no `CHANGELOG` file. *(Superseded 12-12-26: 1.1's Record added `docs/changelog`, and the user keeps it, per PR gate finding 1.)*
- **F9.** Skill layout convention: `docs/conventions.md` lines 37-56. This skill already uses its own numbered `## N. <Step>` headings. Keep that.
- **F10.** Universal rules live in `agent-agnostic/rules/<name>.md`. There are 13 today (`ls agent-agnostic/rules/`). The repo registers a rule in three places:
  - the rules table in `agent-agnostic/AGENTS.md` (lines 56-68, one `| \`<name>\` | <holds> |` row per rule);
  - the "The 13 universal rules" list in `docs/conventions.md` line 102;
  - the install mapping in `agent-agnostic/hooks/sync-install.sh` line 129, which maps `agent-agnostic/rules/*` to `~/.claude/rules/` by glob, so it needs no code change.

  `claude-install-drift.sh` line 25 also maps rules by glob. Rule frontmatter follows `docs/conventions.md` lines 88-100: `name`, `description`, `domain`. `plan-format.md` and `run-artifacts.md` carry it.
- **F11.** `~/.claude/CLAUDE.md` is the user's private global file. It is not in this repo and not synced by `sync-install.sh`. It `@`-imports 11 rules, but `minimal-code-comments` and `optional-inputs-are-not-dead-code` are not imported and still load. Both appear in session context as loaded from `~/.claude/rules/`. So files in `~/.claude/rules/` load without an import. See D5.
- **F12.** `plan-format.md` line 20 defines the Ask of record in one bullet:
  - placement: the first content, in the preamble, before `## Phase syllabus`, never a `## ` heading;
  - format: an opening heading at level 3 through 6 containing "ask of record", then dated verbatim append-only entries, plus an example block (lines 22-28);
  - role: it replaces the old pointer form, `review-plan` diffs against it, and `confluence-mode` story.md is the source.
- **F13.** Other files cite `plan-format` as the home of the Ask of record:
  - `agent-agnostic/rules/run-artifacts.md:11` ("`plan-format`'s Ask of record section"), which is still true after the change;
  - `agent-agnostic/skills/dae/live.md:24` ("`plan-format` owns that section's shape");
  - `agent-agnostic/skills/review-plan/SKILL.md:33`;
  - `agent-agnostic/agents/planner.md`.

  `validate-plan.sh` lines 153 and 175 check the marker heading and that the section is not empty. It does not read `plan-format.md`.
- **F14.** No test reads any rule file: `grep -rln "rules/" tests/` prints nothing. `tests/report-middle-contract.test.sh` is the precedent for contract-testing markdown with fixed-string assertions.
- **F15.** The current `SKILL.md` (as built by 1.1) is 162 lines. Its `## 1. Spec` holds a three-way location order with the dae check first, a skeleton block, and four format bullets. `tests/pixel-art-skill.test.sh` line 116 compares frontmatter against `main:`, which can no longer fail once the change lands. Its checks for `ask`, `met` and `spec` are loose substrings (PR gate finding 3).
- **F16.** Lane `l1` is used: `.artifacts/contracts/l1.md`, `.artifacts/reports/l1-exit.md` and `.artifacts/lanes/l1.agent` exist. Exit reports are the run's ownership ledger (`run-artifacts`), so new lanes take new numbers and l1's records are not overwritten.

## Stack & MAJOR versions

- Markdown skill files and Bash contract tests only. The agentic root has no package manifest. The only `go.mod` lives in the external tool repo, which is out of scope (`project-plans/completed/pixel-art-slim-11-30-26.md`, "Stack").
- Bash: tests use `set -uo pipefail` and `grep -qF` fixed-string helpers (`tests/report-middle-contract.test.sh` lines 41-60).

## Conventions to enforce

- **Terse.** Keep prose minimal (`minimal-code-comments`, `doc-format`). Match the existing skill's register: short imperative lines, no rationale paragraphs. The whole `SKILL.md` stays at or under 175 lines (132 today).
- **Edit only the source.** Change `agent-agnostic/skills/pixel-art/SKILL.md`, never `~/.claude/skills/pixel-art/`.
- **Frontmatter unchanged.** Keep `name`, `description`, `domain: universal`, `rules`, `model` and `model-fallback` exactly as they are (D3 decided: no change). *(Amended 12-12-26: 4.1 adds `spec-format` to `rules:` only, per D7.)*
- **Rule file hygiene.** A rule is short and frontmatter-light (`docs/conventions.md` lines 88-100). `spec-format` targets 45 lines or fewer. The cap may be raised if needed, but a required literal is never cut to fit (plan-review round 2, note 2).
- **Test file hygiene.** Follow the `report-middle-contract.test.sh` shape: a `has` helper, a positive control as case 00, and content assertions rather than exit status alone (`verify-dont-assume`, `shell-discipline`). Comments are short. A test file that is a quarter comments violates the rules, and `check-diff-hygiene.sh` enforces this.
- **Pattern safety.** Use `grep -qF -e "<pattern>"` or `grep -qF -- "<pattern>"` as the precedent does. Never rely on a bare zero result.
- **No attribution trailers** in any commit (`no-attribution-trailers`).
- **Landing:** `push-main` (squash into `main`, then `sync-install.sh <range>`). No PR, no remote branch.

## Phase 1: Spec-based skill procedure

**1.1: Add the Spec step, wire Brief and Look to it, renumber; contract test**

- **File scope:** `agent-agnostic/skills/pixel-art/SKILL.md` (the coder) and new `tests/pixel-art-skill.test.sh` (the contract-tester).
- **Pattern to follow:** the existing `## N. <Step>` sections of `SKILL.md`. The spec file layout follows the worked example (F4), with statuses limited to the ask's three. The test follows `tests/report-middle-contract.test.sh`.
- **Required content (the contract):**
  1. **Step order.** The `## ` step headings appear in exactly this order and with no others: `## 0. Install`, `## 1. Spec`, `## 2. Brief`, `## 3. Palette by role`, `## 4. Make`, `## 5. Validate`, `## 6. Render`, `## 7. Look`, `## 8. Export`. The text of Install, Palette, Make, Validate, Render and Export is unchanged apart from renumbering.
  2. **Spec: when.** Every art job writes `spec.md` before any drawing or pixelating (before step 4).
  3. **Spec: where, checked in this fixed order (the first match wins).** Repo-root is `git rev-parse --show-toplevel`.
     1. **dae worktree:** `<repo-root>/.artifacts/progress-log.md` exists (D4). The run's plan is the spec of record, and no `spec.md` is written.
     2. **git repo:** `<repo-root>/.artifacts/pixel-art/<job>/spec.md`, but only if `git check-ignore` confirms the path is ignored.
     3. **Otherwise:** `${XDG_CACHE_HOME:-$HOME/.cache}/dae/pixel-art/<job>/spec.md`. This covers being outside a repo, and also a repo that does not ignore the path. In that second case, tell the user why in one line (D1).
     - `<job>` is the sprite name, or a slug for a batch job over many sprites.
  4. **Spec: dae runs.** The step states both the dae signal and the consequence: no `spec.md`, the plan is the spec of record. It does not use any other detection method.
  5. **Spec: the file has three parts**, shown as one short skeleton block:
     - `### Ask of record`: dated verbatim entries. Every ask, correction or answer about the art is copied the moment it arrives. Entries are append-only and never paraphrased, edited or deleted.
     - `## Specs`, a table `| ID | Spec | Status |`. One testable requirement per row, worded so a frame can pass or fail it. Status is `open`, `met` or `OPEN, user to pick`. A new ask that changes a spec edits that row, and the old value stays visible in Rounds. A spec is never dropped silently.
     - `## Rounds`, a table `| Date | Change | Result |` with one row per render.
  6. **Spec: unsure means ask.** If the agent is unsure how to read a spec, it asks the user. It does not guess.
  7. **Brief.** Each brief item (subject, size, frame count, held item, color budget) is recorded as a row in `## Specs`. The existing budget text stays.
  8. **Look.**
     - After every render, check every spec against every frame, measured from the rendered PNG pixels, not from intent or the sprite file.
     - Set each status and add a Rounds row.
     - Show the user only when every checkable spec is `met`.
     - Any change made for one spec is rechecked against all specs.
     - The existing judgment of silhouette, contrast, shading and animation stays. The loop-back now reads "return to 5" (Validate).
  9. **Size.** The file is at most 175 lines. No rationale paragraphs; the "why" lives in the commit message.
- **Acceptance criteria (each one is a test case):**
  - **AC1.** The `## [0-9]` headings, in file order, are exactly the nine in item 1.
  - **AC2.** These fixed strings each appear: `.artifacts/pixel-art/<job>/spec.md`, `${XDG_CACHE_HOME:-$HOME/.cache}/dae/pixel-art/<job>/spec.md`, `git check-ignore`, `### Ask of record`, `## Specs`, `| ID | Spec | Status |`, `## Rounds`, `| Date | Change | Result |`, `OPEN, user to pick`.
  - **AC3.** Inside the `## 1. Spec` section: the words `before` (any drawing), `verbatim`, `append`, and an instruction to ask the user when unsure. Also the dae-run sentence naming the plan as the spec of record, with the detection signal from item 4.
  - **AC3a.** Inside `## 1. Spec`, the location checks appear in this order by byte offset: `.artifacts/progress-log.md`, then `git check-ignore`, then `${XDG_CACHE_HOME:-$HOME/.cache}/dae/pixel-art/<job>/spec.md`. The not-ignored case sends the job to the cache path, and the step tells the user why.
  - **AC4.** Inside the `## 2. Brief` section: the word `spec`.
  - **AC5.** Inside the `## 7. Look` section: `every spec`, `every frame`, `PNG`, `Rounds`, `met`, a recheck-all-specs instruction, and `return to 5`. The string `return to 4` appears nowhere in the file.
  - **AC6.** The frontmatter block (lines 1-8) is byte-identical to `main`'s: `git show main:agent-agnostic/skills/pixel-art/SKILL.md | sed -n 1,8p`.
  - **AC7.** `wc -l` is at most 175.
  - **AC8.** Case 00 is a positive control, matching the precedent: a present string is found and an absent string is missed.
- **Test approach:** run `bash tests/pixel-art-skill.test.sh`. It exits 0 with all cases passing. A section is the text from its `## N.` heading up to the next `## ` heading. Assertions are fixed strings matched inside that section.
- **Test oracle:** `new contract tests`.

## Phase 2: Verify

**2.1: Repo checks and stale-reference sweep**

- **File scope:** none written. Read-only checks.
- **Pattern to follow:** the sweep in `pixel-art-slim-11-30-26` 3.2 (`project-plans/completed/`).
- **Acceptance criteria:**
  - `bash tests/pixel-art-skill.test.sh` passes. Every other `tests/*.test.sh` gives the same result as on `main`; nothing new fails.
  - `agent-agnostic/hooks/check-diff-hygiene.sh --base main --repo-dir <parent worktree>` exits 0.
  - Stale step-number sweep: `git grep -n -e "return to 4" -e "6. Look" -e "7. Export" -- agent-agnostic docs AGENTS.md` prints nothing outside `project-plans/`. Positive control: the same grep on `main` hits `agent-agnostic/skills/pixel-art/SKILL.md`.
  - F5 and F6 still hold. `docs/architecture.md` lines 72-78 and both AGENTS.md lines need no edit (D3 decided: no change).
  - Read the result with the worked example (F4) side by side. A `spec.md` written by following step 1 alone has the same three sections and table headers.
- **Test oracle:** `existing suite`.

## Phase 3: Shared `spec-format` rule

**3.1: Write the `spec-format` rule**

- **File scope:** new `agent-agnostic/rules/spec-format.md` (the coder) and new `tests/spec-format.test.sh` (the contract-tester, rule cases).
- **Pattern to follow:** the rule template in `docs/conventions.md` lines 88-100, and the shape of `agent-agnostic/rules/plan-format.md`: frontmatter, `# Title`, one lead line, then bullets. The Ask of record wording is moved from `plan-format.md` line 20 and kept as written (F12). The Specs and Rounds wording comes from the 1.1 `SKILL.md` Spec bullets, made generic.
- **Required content (the contract):**
  1. **Frontmatter**, exactly these three keys:
     - `name: spec-format`
     - a one-line `description:`
     - `domain: universal`
  2. **Title and lead.** Title `# Spec format`. A lead line: a spec of record is made of up to three blocks, defined here once, and any file that carries one of these blocks uses this format. The rule does not say which workflows write a spec file beyond "a plan's Ask of record (placement per `plan-format`)" and "a standalone `spec.md`, which holds all three blocks in this order, under `# Spec: <job>`".
  3. **Ask of record block**, using `plan-format`'s wording:
     - The opening marker is a heading at level 3 through 6 (`### ` to `###### `) whose text contains the case-insensitive phrase "ask of record". Nothing else opens the block.
     - Under it go one or more dated entries holding the ask's VERBATIM text, never paraphrased and never summarized.
     - Entries are append-only. An earlier entry is never edited, reworded or removed.
     - Every ask, correction or answer is copied in the moment it arrives.
     - Where the file is committed, its git history is the tamper record.
     - Include the example block moved from `plan-format.md` lines 22-28, unchanged.
  4. **Specs block**: `## Specs`, a table `| ID | Spec | Status |`, with IDs `S1`, `S2` and so on.
     - Each row holds one testable requirement, worded so a result can pass or fail it.
     - Status is exactly one of `open`, `met` or `OPEN, user to pick`.
     - A new ask that changes a spec edits that row, and the old value stays visible in Rounds. A spec is never dropped silently.
     - If unsure how to read a spec, ask the user; do not guess.
  5. **Rounds block**: `## Rounds`, a table `| Date | Change | Result |`, with one row per round of work checked against the specs.
  6. **Size.** Target: 45 lines or fewer, with no rationale paragraphs. The cap may be raised if the required content needs it. Never cut or reword a required literal (SF1-SF3) to fit.
- **Acceptance criteria (test cases in `tests/spec-format.test.sh`):**
  - **SF0.** Positive control: a present string is found and an absent string is missed.
  - **SF1.** Lines 1-5 are exactly `---`, `name: spec-format`, a line starting `description: `, `domain: universal`, `---`.
  - **SF2.** These literals each appear: `# Spec format`, `level 3 through 6`, `ask of record`, `VERBATIM`, `never paraphrased`, `append`, `## Specs`, `| ID | Spec | Status |`, `` `open` ``, `` `met` ``, `` `OPEN, user to pick` ``, `## Rounds`, `| Date | Change | Result |`, `# Spec: <job>`, `plan-format`.
  - **SF3.** The example block's literal `<verbatim original ask text, exactly as given>` appears in `spec-format.md`.
  - **SF4.** `wc -l` is at most 45, unless the builder raises the cap in its exit report with the reason (all SF1-SF3 literals present). The test's cap constant matches the agreed value.
- **Test approach:** `bash tests/spec-format.test.sh` exits 0, following `tests/report-middle-contract.test.sh` (a `has` helper and fixed strings). A mutation control proves the checks can fail: SF1 and SF2 are run once against a temp copy with `domain: universal` and `| ID | Spec | Status |` removed, and that run must report failures.
- **Test oracle:** `new contract tests`.

**3.2: Point `plan-format` at `spec-format`; register the rule**

- **File scope:** `agent-agnostic/rules/plan-format.md` (the Ask of record bullet, line 20, and the example block, lines 22-28, only), `agent-agnostic/AGENTS.md` (one new row in the rules table, lines 56-68), and `tests/spec-format.test.sh` (cases appended by the contract-tester).
- **Pattern to follow:** a pointer sentence like `run-artifacts.md:15` ("layout per `plan-format`"). The new AGENTS.md row matches its neighbours: `` | `spec-format` | <one line> | ``, placed directly after the `plan-format` row.
- **Required content (the contract):**
  1. In `plan-format.md`, the Ask of record bullet keeps its placement sentences: "the very first content in the file, before `## Phase syllabus`", "PREAMBLE", and the reason it is never a `## ` heading. It also keeps its role sentences: it replaces the old pointer, it is what `review-plan` diffs against, and the `confluence-mode.md` story.md source.
  2. The marker and entry sentences and the example block are replaced by one pointer: the block's format (marker heading, dated verbatim append-only entries) is defined by `spec-format`.
  3. Nothing else in `plan-format.md` changes.
  4. The new `agent-agnostic/AGENTS.md` row summarises `spec-format` as the shared format of a spec of record: the Ask of record block, the Specs table and the Rounds log.
- **Acceptance criteria (appended to `tests/spec-format.test.sh`):**
  - **PF1.** `plan-format.md` contains `spec-format`, `PREAMBLE`, ``before `## Phase syllabus` `` and `review-plan`.
  - **PF2.** `plan-format.md` no longer contains `<verbatim original ask text, exactly as given>` or `level 3 through 6`.
  - **PF3.** `agent-agnostic/AGENTS.md` has exactly one line starting `` | `spec-format` | ``, and it comes after the line starting `` | `plan-format` | ``.
  - **PF4.** `bash tests/validate-plan.test.sh` still passes. Plan validation does not read `plan-format.md` (F13), so this is a regression guard only.
  - **PF5.** Mutation control (plan-review round 2, note 1). PF1-PF3 are run once against temp copies:
    - a `plan-format.md` copy with `spec-format` removed, which fails PF1;
    - a copy with `<verbatim original ask text, exactly as given>` put back, which fails PF2;
    - an `AGENTS.md` copy with the `` | `spec-format` | `` row removed, which fails PF3.

    Each run must report its failure. Temp copies are made with `mktemp` and removed by a trap; the real files are never mutated.
- **Test approach:** `bash tests/spec-format.test.sh` exits 0, and so does `bash tests/validate-plan.test.sh`.
- **Test oracle:** `new contract tests` (PF1-PF3, PF5); `existing suite` (PF4).

## Phase 4: `pixel-art` uses `spec-format`

**4.1: Remove the dae exception, point to `spec-format`; fix the contract test**

- **File scope:** `agent-agnostic/skills/pixel-art/SKILL.md` (the coder) and `tests/pixel-art-skill.test.sh` (the contract-tester; a rewrite of the assertions finding 3 names).
- **Pattern to follow:** the 1.1 `SKILL.md`, with the `## 1. Spec` section shortened. The other steps' text is unchanged except where items 4 and 5 below say otherwise. The test keeps its current helpers (`has`, `section`, `offset_in`).
- **Required content (the contract):**
  1. **Frontmatter.** Lines 1-8 are the current ones except `rules:`, which becomes `rules: [verify-dont-assume, model-policy, spec-format]` (D7). The `description` is unchanged (D3).
  2. **Spec: when.** Every art job writes `spec.md` before any drawing or pixelating (before step 4). It always writes its own `spec.md`, inside a dae worktree too.
  3. **Spec: where**, checked in this fixed order, first match wins:
     1. `<repo-root>/.artifacts/pixel-art/<job>/spec.md`, where repo-root is `git rev-parse --show-toplevel`, but only if `git check-ignore` confirms the path is ignored.
     2. Otherwise `${XDG_CACHE_HOME:-$HOME/.cache}/dae/pixel-art/<job>/spec.md`. When in a repo that does not ignore the path, tell the user why in one line.
     - Never edit `.gitignore`. `<job>` is the sprite name, or a slug for a batch.
  4. **Spec: format.** One line saying the file follows `spec-format`: Ask of record, Specs and Rounds. The skeleton block and the four format bullets are removed, because the rule now holds them.
  5. **Brief and Look** keep writing to `spec.md`: Brief adds each brief item as a row in `## Specs`; Look sets each Status and adds a Rounds row per render. The Look checks from 1.1 stay: every spec against every frame from the PNG pixels; recheck all specs after any change; show the user only when every checkable spec is `met`; `return to 5`.
  6. **No dae carve-out.** `SKILL.md` no longer contains `progress-log.md` or `spec of record`.
  7. **Size.** At most 175 lines; it is expected to shrink.
- **Acceptance criteria (tests/pixel-art-skill.test.sh, rewritten per finding 3):**
  - **PA0.** The positive control stays. A mutation control is added: the frontmatter check and one section check are each run against a temp copy with the asserted token removed, and both must report failure.
  - **PA1.** The step headings are the nine of 1.1, in order. Unchanged.
  - **PA2.** Lines 1-8 equal an expected block written literally in the test. There is no `git show main:` and no reference to any branch, anywhere in the test.
  - **PA3.** Inside `## 1. Spec`:
    - it contains `spec-format`, `before any drawing`, `git check-ignore`, `.artifacts/pixel-art/<job>/spec.md` and the cache path literal;
    - `git check-ignore` comes before the cache path by offset;
    - it contains `tell the user`;
    - it does not contain `| ID | Spec | Status |` (no restated format).
  - **PA4.** The whole file contains neither `progress-log.md` nor `spec of record`.
  - **PA5.** `## 2. Brief` contains `` `## Specs` ``.
  - **PA6.** `## 7. Look` contains `every spec`, `every frame`, `PNG`, `Rounds row`, `` `met` `` (backticked), `recheck all specs` and `return to 5`. The file does not contain `return to 4`.
  - **PA7.** `wc -l` is at most 175.
  - No assertion uses a bare common word: `ask`, `met` and `spec` are gone as standalone checks.
- **Test approach:** `bash tests/pixel-art-skill.test.sh` exits 0. Each PA check uses a token that a plausible regression would remove, and the PA0 mutation control proves the checks can fail.
- **Test oracle:** `new contract tests`.

## Phase 5: Integrate and record

**5.1: Repo checks**

- **File scope:** none written. Read-only checks.
- **Pattern to follow:** 2.1.
- **Acceptance criteria:**
  - `bash tests/pixel-art-skill.test.sh`, `bash tests/spec-format.test.sh` and `bash tests/validate-plan.test.sh` pass. Every other `tests/*.test.sh` gives the same result as on `main`.
  - `validate-plan.sh` on this plan reports OK.
  - `agent-agnostic/hooks/check-diff-hygiene.sh --base main --repo-dir <parent worktree>` exits 0.
  - The dae carve-out is gone: `git grep -n -e "progress-log.md" -e "spec of record" -- agent-agnostic/skills/pixel-art` prints nothing. Positive control: the same grep at the pre-amendment commit `14a2b76` (`git grep -n -e "progress-log.md" 14a2b76 -- agent-agnostic/skills/pixel-art`) hits `SKILL.md:44` (verified 12-12-26).
  - The Ask of record format is not stated in two places: `git grep -n -F "<verbatim original ask text, exactly as given>" -- agent-agnostic` hits only `agent-agnostic/rules/spec-format.md`.
  - The new rule is registered in every repo touchpoint from F10: the `agent-agnostic/AGENTS.md` row (PF3), and `docs/conventions.md` (by 5.2). `sync-install.sh` needs no change; confirm that `--check` lists `rules/spec-format.md` as a pending sync before landing, or as in sync after.
- **Test oracle:** `existing suite`.

**5.2: Record the docs**

- **Executor:** `documenter` at Record, which owns the docs root. This is not a builder subphase.
- **File scope:** `docs/conventions.md` (line 102: "The 13 universal rules" becomes 14, and `spec-format` goes into the list in alphabetical order), and `docs/changelog` (a new bullet under `## 12-12-26`: the `spec-format` rule, the `plan-format` pointer, and pixel-art always writing `spec.md` with no dae exception). `docs/architecture.md` keeps the line 1.1 added (finding 1, kept by the user); no other change there.
- **Acceptance criteria:**
  - `grep -n "14 universal rules" docs/conventions.md` prints one line, and `spec-format` appears in that list.
  - `docs/changelog` has the new bullet.
  - No other docs page restates the spec format.
- **Test oracle:** `existing suite` (5.1's checks re-run after Record).

## Lanes

Phases 1-2 (built): serial, one lane (`l1`). The skill edit and its contract test covered a single file pair.

Amendment (phases 3-5): two lanes, numbered 2 and 3 so they do not reuse `l1`'s contract, exit report or binding (F16).

| Lane | Subphases | File scope |
|---|---|---|
| 2 | 3.1, 3.2 | `agent-agnostic/rules/spec-format.md` (new), `agent-agnostic/rules/plan-format.md`, `agent-agnostic/AGENTS.md`, `tests/spec-format.test.sh` (new) |
| 3 | 4.1 | `agent-agnostic/skills/pixel-art/SKILL.md`, `tests/pixel-art-skill.test.sh` |
| (serial) | 5.1 | read-only |
| (Record) | 5.2 | `docs/conventions.md`, `docs/changelog` (documenter only) |

Lanes 2 and 3 have no `after:` edge between them, and their file scopes are disjoint. The shared registration touchpoints are `agent-agnostic/AGENTS.md` (lane 2 only) and `docs/` (5.2 only).

## Risks, open questions, decision points

**D1-D4: decided 12-12-26.** The user chose option (a) for each at the plan gate (Ask of record, "plan gate answer").
- **D1 (decided, a).** If the repo does not ignore the spec path, write `spec.md` to the cache path instead and tell the user why in one line. The skill never edits `.gitignore`. Rejected: (b) stop and ask the user; (c) write it in the repo anyway.
- **D2 (decided, a).** The `artifact-locations` rule does not change. The `.artifacts/pixel-art/` location is stated in the skill only. Rejected: (b) adding an eighth bullet to the rule.
- **D3 (decided, a).** The frontmatter `description` and the AGENTS.md index rows do not change, so AC6 holds as written. Rejected: (b) adding a mention to the `agent-agnostic/AGENTS.md:101` row.
- **D4 (decided, a).** The skill is in a dae worktree when `<repo-root>/.artifacts/progress-log.md` exists (F3). That check comes first in the fixed location order in 1.1, item 3. Rejected: (b) checking whether the path lies under `CLAUDE_WORKFLOWS_DIR`.

**S1 (scope, deliberate narrowing).** The first ask said "handoffs and phases should happen just like with dev". The user narrowed this in the clarification ("It doesnt have to be a techinical plan, its more about capturing and recording specs and the ask") and in the approved draft. So the skill gets no phases, handoffs or dae-style stages. It gets only the spec record: the Ask of record, the Specs table and the Rounds table, plus the spec checks in Brief and Look.

**A1 (assumption, unverified).** "Measured from the PNG pixels" means the agent reads pixel values from the rendered `<name>-f<NN>.png` files with whatever it has, such as a short script, rather than eyeballing the `@<N>x` copy. The skill names the PNGs as the source and does not prescribe a tool, since the `pixelart` CLI has no per-spec check (out of scope).

**R1. Prose bloat.** The Spec step is the largest addition. The 175-line cap (AC7) and the skeleton block keep it terse.

**R2. Overlap with the parked `pixel-art-review` run.** Its accepted design adds a review checkpoint and rework loop after every render, which is the same place as the new Look step (`.workflows/pixel-art-review/.artifacts/progress-log.md`, "Recommendation given"). It is not edited here. When that run resumes it must re-plan against the renumbered steps and the Spec step.

**Amendment decisions: D5-D7 decided 12-12-26.** The user chose option (a) for each at the plan re-gate (Ask of record, "plan re-gate answer").
- **D4: superseded 12-12-26.** The user chose uniformity over the dae carve-out (Ask of record, "direction" and "answer"). 4.1 removes the dae-worktree check, so `pixel-art` always writes its own `spec.md`. F3 still describes the run dir but no longer drives the skill.
- **D5 (decided, a). Import `spec-format` in `~/.claude/CLAUDE.md`?** No import.
  - (a) **Chosen:** no. Rules in `~/.claude/rules/` load without an import (F11), and that file is outside this repo and is not synced.
  - (b) Rejected: the user adds `@~/.claude/rules/spec-format.md` by hand next to the `plan-format` import, for symmetry.
- **D6. dae files that name `plan-format` as the owner of the Ask of record shape** (F13): `skills/dae/live.md:24`, `skills/review-plan/SKILL.md:33` and `agents/planner.md`. **(decided, a)**: they are left unchanged here.
  - (a) **Chosen:** leave them. `plan-format` now points to `spec-format`, so they stay correct through that pointer, and the ask places dae changes in the separate later run, which should update them.
  - (b) Rejected: change the three references to `spec-format` here. This breaks the "no dae changes" boundary.
- **D7 (decided, a). Add `spec-format` to `pixel-art`'s `rules:` frontmatter** (4.1, item 1). Yes.
  - (a) **Chosen:** yes. Skills name the rules they depend on (`AGENTS.md` lines 79-80), and the Spec step now defers to that rule. This supersedes the 1.1 "Frontmatter unchanged" convention for this one key. `description` stays unchanged (D3).
  - (b) Rejected: rely on the rule being always on.

**R3. Two lanes in one worktree.** Lanes 2 and 3 have disjoint file scopes (see Lanes). The only link is the name `spec-format`: 4.1's `SKILL.md` refers to the rule that 3.1 creates. Neither lane's test reads the other's files, so there is no ordering edge. 5.1 checks the integrated result.

**R4. Moved wording drifts.** 3.1 moves `plan-format`'s Ask of record sentences and keeps their wording. SF3 and PF2 together check that the example block is in exactly one place.

## Skill mapping

| Part | Executor |
|---|---|
| 1.1 | `builder`: a `coder` for `SKILL.md` and a `contract-tester` for `tests/pixel-art-skill.test.sh`, written from this detail block alone |
| 2.1 | the builder's own e2e verification; then `review-code` |
| Record | `documenter` (`document-local`): ticks the syllabus. No docs page changes are expected (F5); the changelog is the commit message (F8) |
| 3.1, 3.2 | `builder` lane 2: a `coder` for the rule files and the AGENTS.md row, and a `contract-tester` for `tests/spec-format.test.sh` from the 3.1/3.2 blocks alone |
| 4.1 | `builder` lane 3: a `coder` for `SKILL.md` and a `contract-tester` rewriting `tests/pixel-art-skill.test.sh` from the 4.1 block alone |
| 5.1 | the builders' e2e verification after both merge-backs; then `review-code`, then the `review-pr` re-run |
| 5.2 | `documenter` (`document-local`) at Record; it also ticks 3.1-5.2 |
| Landing | `push-main`, then `sync-install.sh <pushed range>`, which updates `~/.claude/skills/pixel-art/SKILL.md` and installs `~/.claude/rules/spec-format.md` and the changed `plan-format.md` |
