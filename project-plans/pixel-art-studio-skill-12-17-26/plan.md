# pixel-art-studio-skill — teach `/pixel-art` the studio and the colour tools

## Phase syllabus

- [ ] Phase 1: Skill text and its contract test
  - [ ] 1.1: Update `SKILL.md` and extend `tests/pixel-art-skill.test.sh`
- [ ] Phase 2: Verify
  - [ ] 2.1: Repo checks and stale-text sweep   (after: 1.1)

Serial, one lane: both subphases touch the same two files (`SKILL.md` and its contract test), so there is nothing to split.

## Goal & scope

The `pixelart` tool (private repo `icarus612/pixel-art-builder`, `dev` at `5782b79`) shipped a studio (plain `pixelart`, a project list, the editor and a terminal running `agy` or `claude`) and colour tools (the `ramps` mode, `exact` shades, Import, Clean, Swap, Fork and variants). The `/pixel-art` skill still describes the tool as it was before. This run updates the skill text so an agent using it, including one running inside the studio's terminal, does the right thing. The ask is in `spec.md` (S1-S10).

This run takes the saved unfinished item "pixel-art skill learns ramps and variants" from `/home/icarus64/repos/pixel-art-builder/project-plans/proposals/unfinished-items.md` (line 4). Its words are copied into `spec.md` above the run's ask.

**In scope**

- `agent-agnostic/skills/pixel-art/SKILL.md`: a new unnumbered `## Studio` section, plus small edits to steps 3, 4 and 6 and the intro.
- `tests/pixel-art-skill.test.sh`: new fixed-string assertions for the new text, and the line cap per D2 (and the pinned frontmatter per D3).

**Out of scope**

- The hue-shift button (a separate later run).
- Any change to `pixel-art-builder`, including removing its unfinished-items line 4 (see D4).
- `daedalus-games` script changes (pixel-art-builder unfinished item line 3).
- The installed copy under `~/.claude/skills/pixel-art/`: `sync-install.sh` updates it after merge (rule `source-push-sync`).
- Root `AGENTS.md:12`, `agent-agnostic/AGENTS.md:107` and `docs/architecture.md:82-87`: each is still accurate after this change (they name the skill, the tool repo and the install, not its steps; read 12-17-26). The Record stage adds the changelog entry.
- An Antigravity copy of the skill: none exists. `agent-specific/antigravity/skills/` holds only `agy-parallel-waves`, `godot-safe-signals`, `go-table-tests`, `python-data-structs` and `ts-async-errors`; `sync-install.sh --agy` installs the same `agent-agnostic/skills/pixel-art/` (`sync-install.sh:167`).
- Teaching the skill to read exported redo-request files outside the studio (`pixel-art-builder/docs/editor.md` "Follow-ups"). The studio's `request.md` already carries its own instructions.

## Stack & MAJOR versions

Markdown and bash only. No manifest applies.

- The skill is `domain: universal` markdown (`SKILL.md:4`).
- The contract test is bash, run as `bash tests/pixel-art-skill.test.sh` (standalone, no runner; `completed/pixel-art-spec-12-12-26.md` F7).
- The documented tool is `pixelart` from `pixel-art-builder` `dev` at `5782b79` (`git -C /home/icarus64/repos/pixel-art-builder log -1 dev`). Facts below cite its source and docs at that commit.

## Verified facts

- **F1.** The skill is 144 lines with nine numbered steps `## 0. Install` to `## 8. Export` (`wc -l`, `grep '^## [0-9]'`). It opens with the no-unrequested-art line (`SKILL.md:12`).
- **F2.** The contract test pins: frontmatter lines 1-8 byte for byte (`WANT_FM`), the nine numbered headings in order (`grep '^## [0-9]'`, so an unnumbered `## ` heading does not break it), strings in Spec, Brief and Look, and `lines <= 175` (`tests/pixel-art-skill.test.sh`, PA1, PA2, PA7). Its `section()` helper ends a section at the next numbered heading only. Baseline 12-17-26: `passed=32 failed=0`; `neutral-wording` 69/0, `agent-headers` 53/0, `agy-port` 744/0.
- **F3.** `neutral-wording.test.sh` scans every `agent-agnostic/skills/**/*.md` for tool-only words (`AskUserQuestion`, `SendMessage`, `Agent tool`, `subagent_type`, …). The program names `claude` and `agy` are not on its list.
- **F4.** Quantize: `--mode roles|fixed|ramps` and `--snap` (ramps only, else usage error); `roles` stays the default; the roles error for fewer than 3 hues suggests `--mode ramps` (`cmd/pixelart/main.go:41,264-265`; `docs/editor.md` "Import").
- **F5.** The `ramps` mode: `"mode": "ramps"` with `"ramps": [...]`, 1 up to the colour limit, no roles, no required accents, no contrast rule; drawn art keeps `roles`, imported art uses `ramps` (`docs/editor.md` "Colour groups"; `internal/sprite/sprite.go:29`).
- **F6.** `exact` shades: `"exact": {"dark": "#2f7d4f"}`, names `darker|dark|light|lighter` (never `base`), `#rrggbb` only; an exact shade is used as written, the others are generated (`docs/editor.md`; `internal/sprite/sprite.go:54`). Editing the base of a group with exact shades moves the whole group.
- **F7.** Variants: the first variant moves the character into `<character>/original/`; every variant is a sibling folder with the same file names; flat files that appear beside `original/` (written by "a generator, the agent") are listed as "not in original yet"; a variant name that already exists adds only the missing animations (`docs/editor.md` "Characters and variants", "Names").
- **F8.** Default outputs ignore the art folder and `original/`: `quantize` writes `./pixel-art/<name>/<name>.sprite.json` (`cmd/pixelart/main.go:330-333`), `render` writes `./pixel-art/<name>/` (`main.go:218-220`).
- **F9.** Studio: `pixelart [--agy|--claude] [--port N] [--no-open] [--stop]`; `agy` is the default; plain `pixelart` opens a window, so use `pixelart --help` to check an install (`docs/README.md` "Install", "Commands"; `main.go:37,67`). The agent runs in the project folder, with the studio binary's folder first on `PATH` (`docs/studio.md` "The editor and the terminal").
- **F10.** Project marker `<project>/.pixelart/project.json` is `{"app": "pixelart", "version": 1, "art": "pixel-art"}`, `art` being `pixel-art` or `.` (`docs/studio.md` "The project marker").
- **F11.** The line sent to the agent is `Studio request <id>: read .pixelart/requests/<id>/request.md and do what it says.` (`internal/request/store.go:122`). Redraw's `request.md` says: not a new art job, no `spec.md`, validate or render; do not edit the sprite file; write `<folder>/block.json`; run `pixelart reply <folder>`; on exit 1 fix and rerun; else `--fail "reason"`. Ask's `request.md` says: "You may edit that saved sprite file, following the pixel-art skill", then reply (`internal/request/instructions.go:66-106`).
- **F12.** **New art request** puts `/pixel-art ` into the agent's input unsent (`docs/studio.md`).
- **F13.** Clean, Swap, Fork, Make variant and Change these files are editor buttons that write files (`docs/editor.md` "Where each button writes").

## Conventions to enforce

- Rule `no-unrequested-art`: the skill keeps its opening line (S9). A Redraw or Ask press is an ask for that sprite and note only.
- Plain, short wording; one idea per sentence; no repo jargon. Memory: "Speak plainly, always".
- Rule `tech-agnostic` and `neutral-wording.test.sh`: no tool-only words in the universal skill. Naming the programs `agy` and `claude` is fine (F3).
- Rule `minimal-code-comments` for the test: no comment blocks, test names carry meaning (the file's existing style).
- Rule `verify-dont-assume`: every command, flag, field and path written into the skill must match F4-F13. New facts need a source in pixel-art-builder at `5782b79`.
- Frontmatter keys and order unchanged (`agent-headers.test.sh`).
- Keep the nine numbered step headings and their order (PA1).

## Phase 1: Skill text and its contract test

### 1.1: Update `SKILL.md` and extend `tests/pixel-art-skill.test.sh`

- **File scope:** `agent-agnostic/skills/pixel-art/SKILL.md`, `tests/pixel-art-skill.test.sh`.
- **Specs:** S1, S2, S3, S4, S5, S6, S7, S8, S9, S10
- **Test oracle:** `new contract tests`
- **Pattern to follow:** the existing step text and its fixed-string checks (`check_has`, `check_sec` with `section`, `check_lacks`) in `tests/pixel-art-skill.test.sh`, including a mutation control for each new helper.
- **Changes, by place in `SKILL.md`:**
  - Frontmatter `description`: append "Also handles pixelart studio requests (Redraw, Ask agent)." (D3, S10).
  - Intro (after line 14): one line that `./pixel-art/` below means the project's art folder, which is the `art` value of `.pixelart/project.json` when that file exists (`pixel-art` or `.`) (S8, F10).
  - New unnumbered `## Studio` section, placed after the intro and before `## 0. Install`:
    - Plain `pixelart` (`--agy` default, `--claude`) opens the studio window: never run it to check the install (S5, F9).
    - In the studio you run in the project folder. **New art request** fills in `/pixel-art `; the user finishes the line (F12).
    - A line `Studio request <id>: read .pixelart/requests/<id>/request.md and do what it says.` is a studio request. Read that file and follow it (S6, F11).
    - Redraw: write only `block.json` in that folder; never edit the sprite file; no spec, validate or render; run the reply command `request.md` gives (it may be a quoted program path, `instructions.go` `ShellQuote`), fix and rerun on exit 1, or its `--fail "reason"` form. Never hard-code a bare `pixelart reply` (S6).
    - Ask agent (D1 decided A): follow the whole skill. Add the note as a dated Ask of record entry to the job's `spec.md` (create it if missing), edit the saved sprite, validate, render and check, then run the reply command `request.md` gives (S7).
    - A Redraw or Ask press covers only the sprite and note it names. Clean, Swap, Fork and Make variant are the user's buttons; never do their work unasked (S9, F13).
  - `## 0. Install`: `command -v pixelart` stays; add "check with `pixelart --help`, never bare `pixelart`" (S5).
  - `## 3. Palette by role`: line 68 "Below 7, use fixed mode" gains "or `ramps` for imported art"; after the fixed-mode bullet, a `ramps` mode bullet (S1, F5) and an `exact` bullet: keep every `exact` entry you were not asked to change; editing a base with exact shades moves the whole group (S2, F6).
  - `## 4. Make`: the quantize usage line gains `ramps` and `[--snap]`; the sentence after it says a supplied image with few hues (where `roles` fails) uses `--mode ramps`, with `--snap` to snap to clean shades; `--palette` still implies fixed (S3, F4). Add a `ramps` JSON example of one ramp with one `exact` entry only if it fits the line cap (D2). Variants paragraph: if `<character>/original/` exists, write the new sprite into it; variants are sibling folders with the same file names; never write or recolour another variant unless asked; the user makes the variant copy with Swap or Fork in the editor (S4, F7). Pass `--out` when the target is not `./pixel-art/<name>/` (S8, F8).
  - `## 6. Render`: say the default out ignores the sprite's own folder, so pass `--out <the sprite's folder>` for a sprite elsewhere, such as under `original/` (S8, F8).
- **Test changes:** add checks. The intro art-folder line (S8) sits before `## Studio`, outside any slice `section()` can make, so its `.pixelart/project.json` check is file-wide `check_has`. Every other new check is a `check_sec` scoped to `## Studio` or the numbered step named above: `--mode ramps`, `"mode": "ramps"`, `exact`, `--snap`, `original/`, `.pixelart/project.json`, `request.md`, `block.json`, `pixelart reply`, `--fail`, `pixelart --help`, `--agy`, `--claude`, the S9 button names; a check that the Pixelate text and the line-68 bullet both name `ramps`; the first-line no-unrequested-art text stays (S9). PA7 cap raised from 175 to 200 (D2). `WANT_FM` updated to the new description (D3).
- **Acceptance criteria:**
  - Every new check fails on a mutated copy that drops its token (one mutation control per new helper, as PA0 does).
  - `bash tests/pixel-art-skill.test.sh` exits 0.
  - Nine numbered headings unchanged. Frontmatter unchanged except one sentence appended to `description` (D3): "Also handles pixelart studio requests (Redraw, Ask agent)."
  - Every command, flag, field and path in the new text appears in F4-F13.
  - `wc -l SKILL.md` is within the cap.
- **Test approach:** run `bash tests/pixel-art-skill.test.sh`; then delete one new phrase in a scratch copy and confirm the matching check fails.

## Phase 2: Verify

### 2.1: Repo checks and stale-text sweep

- **File scope:** none written; read-only checks over `agent-agnostic/skills/pixel-art/SKILL.md` and `tests/`.
- **Specs:** S10
- **Test oracle:** `existing suite`
- **Pattern to follow:** the affected-only runs named in F2.
- **Acceptance criteria:**
  - `bash tests/pixel-art-skill.test.sh`, `bash tests/neutral-wording.test.sh`, `bash tests/agent-headers.test.sh` and `bash tests/agy-port.test.sh` all exit 0, recorded as `ran:` lines.
  - `grep -n -- 'fixed' agent-agnostic/skills/pixel-art/SKILL.md`: every hit that tells a reader which mode to use also names `ramps` for imported art, or is about exact palettes, presets or `--palette`. Positive control first: the same grep on `git show main:agent-agnostic/skills/pixel-art/SKILL.md` hits lines 68, 70, 99, 107 and 110.
  - `git grep -n "pixel-art\|pixelart"` outside `project-plans/` names nothing that the new text makes wrong (root `AGENTS.md`, `agent-agnostic/AGENTS.md`, `docs/architecture.md`, `docs/antigravity-known-items.md`, `agent-specific/antigravity/rules/antigravity-runtime.md`).
  - `check-diff-hygiene.sh` passes over the lane diff.
- **Test approach:** run the four tests and the greps; record each result.

## Risks, open questions, decision points

**Decision points (all settled at the plan gate 12-17-26; the user picked A on each, see `spec.md` Ask of record):**

- **D1. How an Ask agent request treats `spec.md` (S7).** Ask's `request.md` says "following the pixel-art skill", and the skill's step 1 says every art job writes `spec.md` first. Redraw is exempt by its own `request.md`; Ask is not.
  - A (recommended): Ask follows the skill. Append the note as a dated Ask of record entry to `./pixel-art/<job>/spec.md` (create it if missing), edit the sprite, validate, render, check, then `pixelart reply`. Keeps one rule for all art. **Decided 12-17-26: A.**
  - B: Ask works like Redraw: edit, validate, render, reply; no `spec.md`. Faster, but a second exception to step 1.
- **D2. Line cap (S10).** The additions come to about 35 lines, which takes the file past the test's cap of 175 (now 144).
  - A (recommended): raise PA7 to 200 and keep the new text short. **Decided 12-17-26: A.**
  - B: keep 175 and drop the `ramps` JSON example and some wording.
- **D3. Frontmatter description.** A studio Redraw arrives as a plain line, not `/pixel-art`, so the skill may not load for it; the `request.md` itself carries the full Redraw instructions (F11), so it works either way.
  - A (recommended): add one sentence to `description`: "Also handles pixelart studio requests (Redraw, Ask agent)." Update `WANT_FM` in the test to match. **Decided 12-17-26: A.**
  - B: leave the description unchanged.
- **D4. The pixel-art-builder unfinished item line 4.** The taking-entries step would remove it once this run ships, but that file is in pixel-art-builder, which this run may not change.
  - A (recommended): the next pixel-art-builder run (the hue-shift button) removes it in its own saving step, naming this plan. **Decided 12-17-26: A.**
  - B: a tiny separate pixel-art-builder PR removes it after this merges.

**Risks and assumptions not verified:**

- **R1.** A real Redraw has not been run end to end on real `agy` or `claude` (`pixel-art-builder/docs/known-issues.md` "A real Redraw"). The skill text cannot prove it; see Post-landing checks.
- **R2.** Unverified: whether `agy`'s sandbox lets `pixelart reply` write `reply.json` inside `.pixelart/requests/`. The studio is `agy` by default. A failure there is a known-issues entry, not a skill change.
- **R3.** The fact base is `pixel-art-builder` `dev` at `5782b79`. The hue-shift run may change the editor later; this skill text then follows in that run.

## Skill mapping

| Work | Who |
|---|---|
| 1.1, 2.1 | one `builder` (lane 1), with `coder` and `contract-tester` |
| Changelog entry | `documenter` with `document-local` |
| Gates and publishing | `review-plan`, `review-code`, `review-pr`, `push-pr` |

## Post-landing checks

- Run `agent-agnostic/hooks/sync-install.sh <old>..<new>` and also with `--agy`, then `diff` each installed `skills/pixel-art/SKILL.md` against the repo. Failure: rerun the sync; a persistent diff is a known-issues entry.
- With the user's OK, because it opens a window: in the installed studio, select a block on a scratch sprite, write a real note and press Redraw, once with `agy` and once with `claude`. The agent should write only `block.json`, `pixelart reply` should pass, and the block should land on the canvas. Failure in `agy`'s sandbox (R2): a known-issues entry. A skill text problem: a new ask.
