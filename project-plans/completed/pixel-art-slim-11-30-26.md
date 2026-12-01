# pixel-art-slim — slim the agentic `pixel-art` skill onto pixel-art-builder

### Ask of record

**11-30-26** — copied verbatim from the run's progress log (`.artifacts/progress-log.md`), sections "Ask of record (verbatim)" and "Recommendation given (context for the ask)":

> **Ask of record (verbatim)**
>
> **11-29-26 — context (accepted split sequence, step 3)** — Split as a private (for now) repo [step (3) of the accepted sequence: "LATER, separate run in agentic — slim the skill there"]
>
> **11-30-26 — releases** — I dont need to tag releases its an internal tool
>
> **11-30-26 — ask** — Do it
> (answering the orchestrator offer: "Trim the agentic copy of the skill: SKILL.md installs pixelart@main from the new repo, and the Go code there is deleted. This is one small run, landed straight to agentic's main as usual. Want me to start step 1 when #4 is merged?")
>
> **Recommendation given (context for the ask)**
>
> Run request: Slim the agentic pixel-art skill now that the Go tool lives in icarus612/pixel-art-builder (private; module github.com/icarus612/pixel-art-builder, binary pixelart; install `GOPRIVATE=github.com/icarus612/* go install github.com/icarus612/pixel-art-builder/cmd/pixelart@main`; no version tags, main is release). Delete agent-agnostic/skills/pixel-art/{go.mod,cmd,internal} and any other Go code; SKILL.md stage 0 becomes a presence/install check of `pixelart` (install from @main if missing; stop and tell the user if Go is missing or the private module cannot be fetched); keep every other stage unchanged except paths referencing the in-skill tree. Revisit workflow-diff-check.sh / smart-test.sh nested-module support and their tests: keep (generic) unless verified to exist only for this skill. Update docs (architecture.md, pipeline.md, known-issues.md, AGENTS.md index line). Land via push-main + sync-install (propagates deletions to ~/.claude/skills/pixel-art). Out of scope: stage-1 review loop / `pixelart review` server. Note: pixel-art-builder PR #4 (dev→main docs) still open at run start; code on main is already the current tool.

## Phase syllabus

- [ ] Phase 1: Slim the skill
  - [x] 1.1: Delete the in-skill Go module                        (lane 1)
  - [x] 1.2: Rewrite stage 0 as a presence/install check           (lane 1, after: 1.1)
- [ ] Phase 2: Index entries
  - [x] 2.1: Point the two AGENTS.md index entries at pixel-art-builder   (lane 2)
- [ ] Phase 3: Verify
  - [x] 3.1: Confirm the nested-Go-module hook support stays (no code change)
  - [x] 3.2: Whole-run sweep and suite run                         (after: 1.2, 2.1, 3.1)
- [ ] Phase 4: Record (documenter-only)
  - [x] 4.1: Update docs/architecture.md, docs/pipeline.md, docs/known-issues.md   (after: 3.2)

## Goal & scope

The `pixelart` Go tool now lives in the private repo `icarus612/pixel-art-builder`. The agentic copy of the `pixel-art` skill still carries the whole Go module and builds it from source in stage 0. This run removes that copy and makes stage 0 install the tool from the tool repo's `main` branch when it is missing.

**In scope**

- Delete every Go file and the preset data under `agent-agnostic/skills/pixel-art/` (`go.mod`, `cmd/`, `internal/`), leaving only `SKILL.md`.
- Rewrite `SKILL.md` stage 0 (and the one intro sentence that says where the tool comes from). Stages 1-7 stay byte-identical.
- Update the two `AGENTS.md` index entries (payload files, so a builder lane edits them, not the documenter; see 2.1).
- Decide, with evidence, the fate of the nested-Go-module support in `smart-test.sh` and `workflow-diff-check.sh`. The decision is **keep**; see 3.1.
- Docs updates at Record (documenter only).
- Landing via `push-main`, then `sync-install.sh <range>`, which removes the deleted files from `~/.claude/skills/pixel-art/`.

**Out of scope**

- The stage-1 review loop and the `pixelart review` server (separate run; its parked proposal `pixel-art-review-11-29-26.md` is not edited here). It is not present in this worktree's `project-plans/proposals/` or the main checkout's (listed both, 11-30-26), so nothing here can collide with it.
- Any change to the tool repo `pixel-art-builder` (read-only reference).
- The `lane-artifact-shell-guard.sh` known issue (unrelated; stays as is).
- Version tags. There are none; `@main` is the release (ask of record, 11-30-26).

**Verified preconditions (11-30-26)**

- The tool repo's `origin/main` is `daf7a84` ("Merge pull request #4 from icarus612/dev"); PR #4 is MERGED (`gh pr list`, merged 2026-12-01T04:19:47Z). Its `go.mod` reads `module github.com/icarus612/pixel-art-builder`, `go 1.22`. (The LOCAL `main` in `/home/icarus64/repos/pixel-art-builder` is stale at `a583cf4` with `module pixelart`; only `origin/main` counts, and that is what `go install …@main` resolves.)
- Nothing is lost by the deletion: all 30 files under the skill's `cmd/` and `internal/` (28 `.go`, 2 `.hex`) are byte-identical to `origin/main` of the tool repo once the module path `github.com/icarus612/pixel-art-builder` is rewritten to `pixelart`. Positive control: the same `diff` without the rewrite reports `main.go` as different.
- The install line works and builds the current tool: with `GOBIN` pointed at a scratch dir, `go install github.com/icarus612/pixel-art-builder/cmd/pixelart@main` downloaded `v0.0.0-20261201044742-daf7a8445e6d` (= `daf7a84`), and the binary's `pixelart help` lists exactly the commands stages 2-7 use (`validate`, `render`, `quantize`, `check`, `ramp`, `accent`, `palettes`) with the same flags. **But** see Risk R1: the bare line failed in the agent shell; it only succeeded with an SSH URL rewrite.
- Stages 1-7 of `SKILL.md` never reference the in-skill tree; only stage 0 (lines 14-22: `go build -C <skill base dir> …`, `<skill base dir>`) does. Read in full, 11-30-26.

## Stack & MAJOR versions

- Repo content: Markdown skills/rules, Bash hooks and Bash contract tests (`tests/*.test.sh`). No package manifest at the agentic root; the only `go.mod` in the repo is `agent-agnostic/skills/pixel-art/go.mod` (`find . -name go.mod`, 11-30-26), which this run deletes.
- Go toolchain on this machine: `go1.27.4 linux/amd64` (`/snap/bin/go`). The tool requires Go 1.22 or newer (`pixel-art-builder` `origin/main:go.mod`, and its `docs/README.md` "Install").
- `go env`: `GOBIN=/home/icarus64/go/bin`, `GOPATH=/home/icarus64/go`, a pre-existing `GOPRIVATE=github.com/dev-daedalus/hype-faker`. `/home/icarus64/go/bin` is NOT on the agent shell's `PATH` (positive control: `/snap/bin` is found by the same search). `command -v pixelart` fails today.

## Conventions to enforce

- **Source, push, sync** (`.claude/rules/source-push-sync.md`): edit only in this repo; land via `push-main` (squash into `main`, no PRs); run `agent-agnostic/hooks/sync-install.sh <pushed-range>` right after the push. The RANGE form is required: it is the mode that propagates deletions (`sync-install.sh` header lines 56-59; whole-directory replace at lines 201/221).
- **No repo-layout references inside a skill** (root `AGENTS.md`, "Nothing inside a skill or rule may reference this repo's layout"). The new stage 0 names the external Go module path and the binary only.
- **Shell discipline** (`shell-discipline` rule): the commands stage 0 tells an agent to run are one command per call; no `cd … && git`.
- **Write scopes** (`agent-agnostic/hooks/scope-writes.sh` lines 44-56): builders may not write the docs root; the `documenter` may write only the docs root and `plan.md`. Hence `AGENTS.md` (payload, outside `docs/`) is a builder subphase (2.1), and `docs/*.md` is documenter-only (4.1).
- **Minimal code comments**, **optional inputs are not dead code**, **verify-dont-assume** (positive control for every "none found"), **no time estimates** — always-on rules.
- **Plain wording** in `SKILL.md`, matching its current terse style (short imperative lines, fenced commands).
- **Stage guidance kept**: stages 1-7 of `SKILL.md` are not edited (ask of record: "keep every other stage unchanged except paths referencing the in-skill tree"; none of them reference it).

## Phase 1: Slim the skill

**1.1: Delete the in-skill Go module**

- **File scope:** delete `agent-agnostic/skills/pixel-art/go.mod`, `agent-agnostic/skills/pixel-art/cmd/` (2 files), `agent-agnostic/skills/pixel-art/internal/` (28 files incl. `internal/palette/presets/gb4.hex`, `pico8.hex`). Keep `agent-agnostic/skills/pixel-art/SKILL.md`. Stage paths by name (`git rm -r` on the three paths), never `git add -A`.
- **Pattern:** plain deletion; nothing imports these files from outside the skill dir (`grep -rn -i pixel` over `agent-agnostic/hooks`, `tests`, `agent-specific` returned nothing; positive control: the same grep hits files inside the skill dir).
- **Acceptance criteria:**
  - `find agent-agnostic/skills/pixel-art -type f` prints exactly `agent-agnostic/skills/pixel-art/SKILL.md`.
  - `find . -name go.mod -not -path './.git/*'` prints nothing. Positive control: run the same command before the deletion and see it print the skill's `go.mod`.
  - `find . -name '*.go' -not -path './.git/*'` prints nothing (same positive control).
  - `git diff --stat main` lists only deletions under `agent-agnostic/skills/pixel-art/` for this subphase.
- **Test oracle:** `equivalence check` — before deleting, re-run the per-file comparison against the tool repo (`git -C /home/icarus64/repos/pixel-art-builder fetch origin` first, then for each of the 30 files: `git show origin/main:<path>` with the module path rewritten to `pixelart`, `diff -q` against the skill copy; expect zero differences, and the positive control on `cmd/pixelart/main.go` without the rewrite must report a difference). A difference means the tool repo lacks something the skill had: stop and report, do not delete.

**1.2: Rewrite stage 0 as a presence/install check**

- **File scope:** `agent-agnostic/skills/pixel-art/SKILL.md` — line 12 (intro sentence) and the `## 0. Build` section (lines 14-22) only.
- **Pattern:** the current section's shape (heading, one short lead line, fenced command, a closing line that defines what `pixelart` means below). The install line and the private-module note come from `/home/icarus64/repos/pixel-art-builder/docs/README.md` "Install".
- **Required content** (wording may be tightened, substance may not change; D1-D3 may alter the marked parts):
  - Heading becomes `## 0. Install` (or similar; the stage number stays 0).
  - Intro line 12 names where the tool comes from, e.g. "A Go tool, `pixelart`, from the private repo `icarus612/pixel-art-builder`, validates and renders; …". The rest of line 12 (base colours count, shades are free) is unchanged.
  - Presence check, first: if `command -v pixelart` finds it, use it.
  - Otherwise check the Go install dir, because it is often not on `PATH` (verified on this machine): the binary is `$(go env GOBIN)/pixelart`, or `$(go env GOPATH)/bin/pixelart` when `GOBIN` is empty. [D1]
  - If neither exists, install with exactly:
    `GOPRIVATE=github.com/icarus612/* go install github.com/icarus612/pixel-art-builder/cmd/pixelart@main`
    and say `@main` is the release (there are no version tags).
  - Stop and tell the user when: `go` is missing (or older than 1.22); or the install fails because the private module cannot be fetched. The stop message names the likely fix: git credentials for github.com over HTTPS (e.g. `gh auth setup-git`), or an SSH rewrite (`git config --global url."git@github.com:".insteadOf https://github.com/`). The skill never changes the user's git config itself. [D2]
  - Final line keeps the convention "Below, `pixelart` means that binary." (with whichever path was resolved).
  - Optional: one line saying how to update (rerun the install line). [D3]
  - No reference to `<skill base dir>`, `go build`, `XDG_CACHE_HOME`, or `~/.cache/pixel-art` remains.
  - Frontmatter (lines 1-8) unchanged. `description:` is unchanged (it says nothing about building).
- **Acceptance criteria:**
  - `grep -n -e 'go build' -e 'skill base dir' -e 'XDG_CACHE_HOME' -e '.cache/pixel-art' SKILL.md` prints nothing. Positive control: the same grep on the `main` version (`git show main:agent-agnostic/skills/pixel-art/SKILL.md`) prints lines 19 and 22.
  - `grep -F 'GOPRIVATE=github.com/icarus612/* go install github.com/icarus612/pixel-art-builder/cmd/pixelart@main' SKILL.md` prints one line.
  - Stages 1-7 are byte-identical to `main`: the text from the `## 1. Brief` line to end of file, extracted from both versions, `diff`s clean. Positive control: the same extraction on a copy with one byte changed in stage 3 must differ.
  - Frontmatter lines 1-8 `diff` clean against `main`.
- **Test oracle:** `equivalence check` — stages 1-7 and frontmatter against `main` as above; the install line against the tool repo's `docs/README.md` "Install" (same module path and `@main`; plus the `GOPRIVATE` note). A smoke run of the resolved stage 0 is in 3.2.

## Phase 2: Index entries

**2.1: Point the two AGENTS.md index entries at pixel-art-builder**

- **File scope:** `AGENTS.md` (line 12, the `pixel-art (/pixel-art, user-invoked, not dae),` fragment of the tree) and `agent-agnostic/AGENTS.md` (line 101, the `pixel-art` row of "Entry points").
- **Why a builder, not the documenter:** both are payload files outside the docs root (`docs/README.md` "Why `/docs` is separate from the payload"), and `scope-writes.sh` lets the documenter write only the docs root and `plan.md`. The previous run did the same (completed plan `pixel-art-skill-11-29-26.md`, subphase 3.2, lane 4).
- **Pattern:** keep each entry's existing shape and column width. Root `AGENTS.md`: e.g. `pixel-art (/pixel-art, user-invoked, not dae; tool: pixel-art-builder),` — keep the tree's alignment. `agent-agnostic/AGENTS.md` row: keep the current description and append one sentence, e.g. "Installs the `pixelart` tool from the private repo `icarus612/pixel-art-builder` (`@main`) on first use."
- **Acceptance criteria:**
  - `grep -n 'pixel-art-builder' AGENTS.md agent-agnostic/AGENTS.md` prints one line in each file.
  - `git diff main -- AGENTS.md agent-agnostic/AGENTS.md` touches only those two lines (one changed line per file).
  - Neither file claims the skill contains Go code.
- **Test oracle:** `equivalence check` — the diff against `main` is exactly the two lines named above.

## Phase 3: Verify

**3.1: Confirm the nested-Go-module hook support stays (no code change)**

- **File scope:** none (read-only). `agent-agnostic/hooks/smart-test.sh` (`run_go_tests`, the nearest-`go.mod` walk), `agent-agnostic/hooks/workflow-diff-check.sh` (`nearest_go_mod` and the per-module loop), `tests/smart-test-go-nested-module.test.sh`, `tests/workflow-diff-check-go-modules.test.sh` all stay unchanged.
- **Decision: keep. Evidence (gathered 11-30-26):**
  1. **The code is generic.** Both hooks walk up from the changed file to the nearest `go.mod`, bounded at the repo root (diff of commit `9964887`). Neither names a path, a module, or the skill: `grep -rn -i pixel agent-agnostic/hooks tests agent-specific` returns nothing (exit 1); positive control: the same grep finds files in `agent-agnostic/skills/pixel-art/`.
  2. **The tests do not depend on the skill.** Both suites build synthetic modules in `mktemp -d` scratch dirs (`module example.com/nested`, fixture repos via `git init`). Run on this worktree 11-30-26: `smart-test-go-nested-module.test.sh` passed 6/0, `workflow-diff-check-go-modules.test.sh` passed 8/0. They keep passing after the skill's `go.mod` is gone, since they never read the repo's tree.
  3. **The hooks run in every project, not only agentic.** `smart-test.sh` and `workflow-diff-check.sh` are wired globally in `agent-specific/claude/settings.json` (lines 197, 254) and installed to `~/.claude/hooks/` (installed copies are byte-identical to the repo, `cmp`, 11-30-26). Any consuming project with a Go module below its root, or several modules and no root `go.mod`, hit "cannot find main module" before the change; that bug class is not specific to this skill.
  4. **Consistency with an older, pre-existing hook.** `smart-lint.sh` already lints Go per discovered `go.mod` ("Monorepo-aware Go linting", lines 372-379), added in `711f1c8`, before the pixel-art skill existed. Removing nested-module support from the test hooks would make lint and test disagree on the same repos.
  - Conclusion: the support is not provably skill-only; per the ask it stays. The skill was only the first nested module to exercise it.
- **Acceptance criteria:** `git diff main -- agent-agnostic/hooks/smart-test.sh agent-agnostic/hooks/workflow-diff-check.sh tests/smart-test-go-nested-module.test.sh tests/workflow-diff-check-go-modules.test.sh` is empty at the end of the run. Both suites pass after 1.1 (run in 3.2).
- **Test oracle:** `existing suite` — the two nested-module suites.

**3.2: Whole-run sweep and suite run**

- **File scope:** none (read-only), except scratch files under the run dir or the session scratchpad.
- **Checks:**
  - Re-run every acceptance command from 1.1, 1.2, 2.1, 3.1.
  - Run every `tests/*.test.sh` and compare with the same suites on `main`: no suite may newly fail. (The two Go suites skip cleanly only if `go` is missing; on this machine it is present, so they must PASS, not SKIP.)
  - Repo-wide stale-reference sweep: `grep -rn -e 'skills/pixel-art/' -e 'go build -C' -e '.cache/pixel-art' --exclude-dir=.git --exclude-dir=.artifacts .` — hits are allowed only in `project-plans/completed/` (history), this plan, and the `docs/` lines 4.1 will rewrite. Positive control: the same grep on `main` hits `docs/architecture.md` and `docs/pipeline.md`.
  - Smoke-run the new stage 0 as written, with `GOBIN` set to a scratch dir so the user's real bin dir is untouched: follow the presence check, run the exact install line, then run `"$GOBIN/pixelart" palettes` and expect `gb4` and `pico8`. If the bare install line fails on credentials in the agent shell (R1), record that, then rerun with a one-shot SSH rewrite (`GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url.git@github.com:.insteadOf GIT_CONFIG_VALUE_0=https://github.com/`) to prove the module itself installs. Both outcomes go in the exit report.
- **Acceptance criteria:** all of the above hold; the exit report lists each command with its output.
- **Test oracle:** `existing suite` plus the smoke run.
- **As shipped:** the bare install line failed in the agent shell on HTTPS credentials (risk R1, expected). A one-shot SSH rewrite installed the module and `pixelart palettes` worked.

## Phase 4: Record (documenter-only)

**4.1: Update docs/architecture.md, docs/pipeline.md, docs/known-issues.md**

- **Executor:** the `documenter` agent at Record, via `document-local`. Not a builder subphase.
- **File scope:** `docs/architecture.md`, `docs/pipeline.md`, `docs/known-issues.md`.
- **Changes:**
  - `docs/architecture.md` lines 49-51 (tree comment "plus pixel-art, a standalone user-invoked Go skill") and the paragraph at lines 72-78: the skill is now a `SKILL.md` only; its `pixelart` tool lives in the private repo `icarus612/pixel-art-builder` and is installed from `@main` on first use. Drop the "nested module `pixelart` with its own `go.mod`" claim. The tool's feature list can shrink to one clause or point at the tool repo.
  - `docs/pipeline.md` lines 221-225: keep the description of the nearest-`go.mod` behaviour (it is still true, see 3.1) but replace the example `agent-agnostic/skills/pixel-art` with a generic one (e.g. "a module in a subdirectory of a repo with no root `go.mod`"), since that path no longer exists.
  - `docs/known-issues.md` "Installed Stop hook fails on nested Go modules until sync" (line 200 on): delete it. Its own Status says "remove this entry then", and the condition holds: the installed `smart-test.sh` and `workflow-diff-check.sh` are byte-identical to the repo (`cmp`, 11-30-26). Leave the `lane-artifact-shell-guard.sh` entry alone.
  - No changelog file exists in this repo's docs root (`ls docs`, 11-30-26); the commit message is the change record.
- **Acceptance criteria:** the 3.2 stale-reference grep, re-run after Record, hits only `project-plans/completed/` and this plan. `docs/architecture.md` and `docs/pipeline.md` name `pixel-art-builder` where they describe the skill. The known-issues heading is gone (`grep -n 'Installed Stop hook' docs/known-issues.md` empty; positive control: same grep on `main` hits line 200).
- **Test oracle:** `equivalence check` — the docs' claims against the repo state after 1.1-2.1.

## Risks, open questions, decision points

**R1 — the bare install line fails without HTTPS git credentials (observed).** Run 11-30-26 in the agent shell: `GOPRIVATE=github.com/icarus612/* go install github.com/icarus612/pixel-art-builder/cmd/pixelart@main` failed with `fatal: could not read Username for 'https://github.com': terminal prompts disabled`. The tool repo's own remote is SSH (`git@github.com:icarus612/pixel-art-builder.git`). The same install succeeded with a one-shot SSH rewrite via `GIT_CONFIG_*` env. **Unverified:** whether the user's interactive shell has an HTTPS credential helper (reading the global git config was denied to the planner). Stage 0's stop-and-tell path covers this; D2 decides how much the skill does about it.

**R2 — `GOBIN` not on `PATH` (observed).** `/home/icarus64/go/bin` is not on the agent shell's `PATH`, so after a successful install `pixelart` by name may still not be found. Handled by 1.2's resolve-the-path step (D1).

**R3 — no auto-update.** The old stage 0 rebuilt from source every time, so the skill always ran the code next to it. A presence check runs whatever is installed, even if `main` has moved on. D3.

**R4 — install mutates the user's machine.** `go install` writes into `GOBIN`. That is the ask's intent; the 3.2 smoke run uses a scratch `GOBIN` so verification itself does not.

**R5 — leftover cache binary.** The old build path wrote `${XDG_CACHE_HOME:-$HOME/.cache}/pixel-art/pixelart`. It does not exist on this machine (`ls`, 11-30-26), so there is nothing to clean up; other machines may hold a stale copy that nothing uses any more. No action planned.

**R6 — the parked review-loop proposal may assume the in-skill Go tree.** Not edited here (out of scope); flagged so the separate run re-plans against pixel-art-builder.

**D1 — how stage 0 finds the binary.**
- (a) **Recommended:** `command -v pixelart`, else `$(go env GOBIN)/pixelart`, else `$(go env GOPATH)/bin/pixelart`; use the first that exists. Works whether or not the Go bin dir is on `PATH`.
- (b) `PATH` only; if missing after install, tell the user to add the Go bin dir to `PATH`. Simpler text, but on this machine it would stop every time.

**D2 — what to do when the private fetch fails.**
- (a) **Recommended:** stop and tell the user, naming both fixes (`gh auth setup-git`, or the global SSH `insteadOf` rewrite). Matches the ask ("stop and tell the user if … the private module cannot be fetched") and never touches the user's config.
- (b) Retry once automatically with the one-shot SSH rewrite (`GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url.git@github.com:.insteadOf GIT_CONFIG_VALUE_0=https://github.com/` prefixed to the same install line), stopping only if that also fails. Proven to work here and changes no config, but it is a less obvious command in the skill and goes beyond the ask's exact install line.

**D3 — updating the tool.**
- (a) **Recommended:** install only when missing (the ask's "presence/install check"), plus one line: "To update, rerun the install line."
- (b) Always run the install line (like the old "run every time"). Always current, but every invocation needs network and credentials and is slower.
- (c) Install only when missing, with no update note.

**Q1 — Root `AGENTS.md` wording.** The current fragment is already true after the change ("user-invoked, not dae"). The ask asks for it to point at pixel-art-builder, so 2.1 adds the name; if the user prefers that only `agent-agnostic/AGENTS.md` change, 2.1 shrinks to one file.

## Skill mapping

| Part | Executor |
|---|---|
| 1.1, 1.2 (lane 1) | `builder` → `coder` (deletion + `SKILL.md` edit); `contract-tester` writes the equivalence checks from 1.1/1.2's criteria |
| 2.1 (lane 2) | `builder` → `coder`; equivalence check as above |
| 3.1, 3.2 | the build stage's verification, then `review-code` |
| 4.1 | `documenter` agent → `document-local` (Record) |
| Landing | `push-main` (squash into `main`, ask before push), then `sync-install.sh <pushed-range>` — the range form, so the deleted files leave `~/.claude/skills/pixel-art/` (today it still holds `cmd/`, `go.mod`, `internal/`). After sync, `ls ~/.claude/skills/pixel-art` must print only `SKILL.md`. |
