---
name: document-local
description: Write all docs into the root /docs single source of truth, mirror project structure, and optionally record a changelog via git commit. Part of the dae workflow — the record stage of every run, invoked by the dae workflow's `documenter` agent whether or not a publish target is configured; publishing the docs tree beyond the repo is a CI job on merge, never this skill.
domain: universal
rules: [verify-dont-assume, push-policy, artifact-locations, doc-format]
model: sonnet
model-fallback: [gemini-pro]
---

# document-local

You are the documentation phase of the workflow. After the work passes the `review-code` gate, you capture what was built so the next agent or human doesn't have to re-discover it. The **root `/docs` directory is the SINGLE SOURCE OF TRUTH** for all documentation: everything you write goes there; in-project doc locations are symlinks pointing back into `/docs`. You optionally record a changelog entry. You never push.

## When to use

- After the `review-code` skill has accepted the changes and the loop has settled.
- When the user explicitly asks to document, write docs, or update the changelog.
- As the record stage the dae workflow's `documenter` agent invokes once implementation is complete (or a map-/reconciliation-driven run invokes with its exemption stated).
- When the dae document workflow hands you a fresh explore map (by path) to bootstrap or refresh docs with no code change — a **map-driven** run.
- When the dae sync workflow hands you a plan and a reconciliation report comparing already-shipped work against that plan/ticket — a **reconciliation-driven** run, standing in for a fresh `review-code` pass.

When documenting a **change**, don't start cold: documentation must reflect what was actually built and reviewed, not a plan — if the `review-code` gate hasn't happened IN THIS SESSION and the caller hasn't stated an exemption, say so and defer. Two exceptions, both explicitly asserted by the caller (never inferred): a **map-driven** run, where a deep explore map arrives via args and writing or refreshing docs from it is the whole point; and a **reconciliation-driven** run (the dae sync workflow), where the work shipped earlier — possibly outside any tracked run — so a fresh `review-code` pass in this session doesn't apply. There, the sync workflow's own reconciliation report stands in as the gate. A caller that doesn't explicitly name one of these two exemptions gets the default change-driven behavior.

## Inputs

You run inline as a continuation of the `documenter` agent's own turn, not as a separate fork — everything you need arrives via the invocation args. Expect one of three shapes:

- **Change-driven** (from the dae workflow's `documenter` agent, or a direct invocation after review): the plan path (`<plans-dir>/<slug>-MM-DD-YY/plan.md`), the run dir (`<workflows-dir>/<name>/.artifacts/`, so you can read `reports/<lane-id>-exit.md` for every lane that merged), and a summary of what was built and the `review-code` outcome.
- **Map-driven** (from the dae document workflow): the path to the `explore` skill's map file on disk (stack with MAJOR versions, structure, dependency graph, patterns, conventions), standing in for plan and diff — read it from that path.
- **Reconciliation-driven** (from the dae sync workflow): the plan dir's `plan.md` and `spec.md`, and its `sync-report.md` (same dir) — its classification of each plan-syllabus item as done/partial/dropped/diverged, backed by the actual diff against the base branch. The reconciliation mode sets spec statuses the same way, from the sync report's spec rows. This stands in for the change-driven build/review-code summary; do not require a fresh `review-code` pass for this shape.

All three shapes also carry whether to record a changelog (commit, `docs/changelog`, both, or none). If a required input is missing, note it in your report instead of guessing — do not perform your own exploration to fill the gap; that is the document workflow's mapping stage.

## How it works

1. **Re-read the source-of-truth layout.** Open `docs/AGENTS.md` (or root `AGENTS.md`) and the existing `/docs` tree to learn the conventions already in use: naming, headings, how monorepo apps are split. Match the existing style instead of inventing one.

2. **Confirm what changed, then mark the plan.** Check the plan (the plan dir's `plan.md`), the `review-code` outcome, and the actual diff (`git diff`, `git status`). Document the real, final state of the code, never an aspiration. If something in the plan was dropped or changed during the build loop, document what shipped. Then update the plan itself with `mark-syllabus.sh <plan> <id> <x|done|dropped>` per subphase, plus a direct edit for phase-section annotations — **this is the one place in the whole run the syllabus is ticked**; no builder and no orchestrator writes it at any earlier stage, precisely so the write happens under an identity (yours) the write-scope hooks can recognize. Source each tick from the run dir's own exit reports, not from re-deriving completion off the diff after the fact: read every `<run-dir>/reports/<lane-id>-exit.md` for a lane that merged, and use its fenced header's `subphases:` line and body as the authority for what that lane finished, shipped differently, or dropped — a report immediately checked against the real diff at merge-back (`verify-scope.sh`), and so more trustworthy than a second-hand reconstruction. Also read `## Docs to move` in every merged lane's exit report and do each move as step 5 says. A `subphases:` line naming literal syllabus IDs (e.g. `6.1, 6.2, 6.3`) maps directly to syllabus checkboxes: check off (`- [x]`) each one finished as planned, mark `- [dropped]` one abandoned, and annotate in the phase section one shipped differently. A `subphases:` line naming the LANE instead of syllabus IDs (a gate-kickback rework lane fixing a defect the code gate found, e.g. `l6 (impl-wrong kickback...)`) corresponds to no new syllabus item — annotate the relevant phase section with what it fixed, and tick nothing new for it. Cross-check against the actual diff and the `review-code` outcome for sanity, but an exit report's own claim is authoritative over a diff re-read after the fact. In a map-driven run there is no plan, diff, or exit report — the explore map file is your ground truth; reconcile the existing `/docs` tree against it and add, update, or delete accordingly. In a **reconciliation-driven** run there is no fresh diff, exit report, or build summary from this session — use the reconciliation report as the record of what's done, partial, dropped, or diverged, and check off/annotate the plan syllabus exactly per that classification (`- [x]` for done, `- [dropped]` for dropped, a short annotation in the phase section for partial/diverged items noting how reality differs from the plan). Then, for each spec in the plan dir's `spec.md`, run `mark-spec.sh status <spec> <id> <met|open>`: `met` when every subphase citing it (the `Specs:` lines in `plan.md`) is `[x]`/`[done]` and the code gate passed, else `open`. A `Not planned:` spec is set `met` when there is evidence it was done outside the build, otherwise `dropped` with the plan's `Not planned:` reason (`mark-spec.sh status <spec> <id> dropped <reason>`). A spec whose only citing subphases are all `[dropped]` is `dropped` with the reason from the exit report. If the user clearly said no, the reason starts with `declined: "<their exact words from the Ask of record>"`; otherwise give the plain reason. `mark-spec.sh` copies the reason unchanged but refuses a `|` and changes backslash codes, so quote one line of the user's words that has neither. A `Not planned:` spec whose evidence is the run's own PR or gates cannot be proven yet at Record; leave it `open`. **Post-gate pass:** if your caller sends you again after the PR gate passed, with the passing `pr-review.md` path, touch only those rows and the Rounds table: set a row `met` with `mark-spec.sh status` only when the plan's `Not planned:` line for it names the PR or the gates as its evidence and that round's verdict is `ready` (or `tentative` with `next: proceed`), otherwise leave it `open`; add exactly one `mark-spec.sh round` row, then stop: write no docs, set no other row, and skip the steps below. On a normal Record pass, add one `mark-spec.sh round <spec> <change> <result>` row for this Record pass. Get these ticks right: `plan-lifecycle.sh archive`'s completeness guard reads exactly this syllabus state and refuses to archive a plan with any subphase still `- [ ]`, or with every subphase `- [dropped]` and none `- [x]`/`- [done]` — so an accurate syllabus here is what makes the plan archivable at all, not a cosmetic record-keeping step. After the statuses and the Rounds row, run `~/.claude/skills/review-pr/scripts/check-unfinished.sh <plan-dir> <docs-root>/known-issues.md`. Return its `FAIL:` lines in the report, and any other asked-for item the exit reports show as unfinished. Do not write under `proposals/`; the guards refuse it. In a run with no plan, or when told to save an item in `known-issues.md`, first check that it is not there already, then add the entry, ending with `Saved from: <plan-id> <ID>` (a run with no plan writes `Saved from: <branch>, asked <MM-DD-YY>`; no script reads that one). If only a report or proof may change, state the open part there instead.

3. **Mirror the project structure inside `/docs`.** The docs tree reflects the source tree:
   - Single project: write into `/docs` directly (e.g. `docs/README.md`, `docs/architecture.md`, topic files).
   - Monorepo: mirror the layout — an app at `apps/[project]` is documented under `docs/apps/[project]/`, a shared package at `packages/[pkg]` under `docs/packages/[pkg]/`. Keep root-level/global docs at the top of `/docs`.
   Create only the structure the code justifies; don't scaffold empty folders.

4. **Write or update the docs.** Put content where it belongs — overview/architecture, setup, usage, public API/interfaces, conventions, and any decisions worth keeping. Update existing pages in place rather than appending duplicates. Keep it concise, accurate, and current with the actual tech stack and its MAJOR versions (no idioms from a version the project doesn't use). Delete docs for code that was removed.
   The caller may hand you a status page link or a removal order; the line in `<docs-root>/README.md` is labelled "Agent work page". Given a link, add it once, only when the line is missing. When the caller says the pushed value is no or unset, remove that line if it is there. With neither instruction, leave it alone. Read no setting yourself.

5. **Wire up symlinks, do not duplicate.** In-project doc directories and project READMEs are **symlinks into `/docs`** — never real copies. The canonical content lives in `/docs`:
   - An in-project docs folder like `apps/[project]/docs` is a symlink to `docs/apps/[project]`.
   - A project README like `apps/[project]/README.md` is a symlink to its counterpart under `/docs` (e.g. `docs/apps/[project]/README.md`).
   Verify existing symlinks still resolve. If one is missing, create it (e.g. `ln -s`) pointing at the canonical `/docs` file; if a real file sits where a symlink should be, move its content into `/docs` and replace it with the symlink. The same goes for a real changelog outside `/docs`: move it into its mirrored docs folder and link it. Edit the file under `/docs`, never the symlink's location directly.
   For each `- <path> -> <note path>` line under `## Docs to move` in a merged lane's exit report: put the note's text in the mirrored docs file, remove the real file if there is one, and leave a link at the old path. If that docs file already exists with other text, merge the two, lose nothing, and name the merge in the report. In a `docs` folder next to code that already holds real files, link the moved page only; otherwise link the folder. Name each move in the report.

6. **Optional changelog.** If the user wants a changelog (or the conventions call for one), record the change in one or more of:
   - **git commit** — `git add` the relevant files then `git commit` with a clear message. **NEVER push.** If on the default branch and the workflow created a feature branch, commit there; otherwise follow the project's branching convention.
   - **`docs/changelog`** — append a dated entry describing what changed and why. This also covers a project's own changelog in its mirrored docs folder.
   - **both** — commit and a `docs/changelog` entry.
   Use the preference given in the invocation args or established by the conventions; you run inline within `documenter`'s own turn and cannot ask the user mid-run, so if it isn't established, default to none and flag the open changelog question in your final report for the caller to raise with the user.

7. **Verify.** Confirm `/docs` reflects reality, symlinks resolve, and any changelog/commit landed. Run the project's docs/format checks if they exist.

## Hand-off / next

The document phase is the last content step of the workflow. Report a concise summary of what was documented (paths under `/docs`), which plan syllabus items were checked off or annotated, any symlinks created or repaired, and whether a changelog entry or commit was made. Hand control back to your caller — the `documenter` agent when dispatched through the dae workflow, or the user for a direct invocation. If while documenting you find the code and docs can't be reconciled (the implementation is wrong or incomplete), stop and loop back — typically to the `review-code` gate or a redispatched `builder` lane — rather than papering over it in prose.

Return contract: your final report IS the hand-off — return exactly what was written and committed (docs paths, symlinks, changelog/commit outcome) to the caller (the `documenter` agent, or the main conversation for a direct invocation); any loop-back is a recommendation in that report, not a phase you invoke yourself.

## Notes

- `/docs` is canonical. If you ever write the same content in two places, one of them must become a symlink.
- Never push to a remote. git add + git commit only.
- Mirror, don't flatten: the docs structure should map cleanly onto the source structure so readers navigate by analogy.
- Keep docs honest about versions and conventions — stale docs are worse than none. Update what exists; remove what no longer applies.
- Be terse and useful. Document decisions and interfaces, not every line of code.
