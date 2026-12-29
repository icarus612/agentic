---
name: plan-format
description: How plans are named, structured, and moved through their lifecycle — dated feature-slug markdown files with a required subphase syllabus, lane/dependency annotations, required sections, self-contained, proposals → per-plan directory → completed.
domain: universal
trigger: always_on
---

# Plan format
Implementation plans are self-contained markdown files, named and moved through the lifecycle laid out below, in the plans dir (see `artifact-locations`).

- **Naming.** A plan is identified by `<feature-slug>-MM-DD-YY` — slug first, then date (e.g. `user-auth-07-06-26`). One plan per feature/change; revisions update the same plan rather than spawning versioned copies. That identifier names the proposal file, then the plan's directory, then its archived file, and likewise its spec sibling — it never changes across the lifecycle.
- **Where a plan lives, and its lifecycle.** The plans dir root holds NO loose plan files: only the two standing dirs `proposals/` and `completed/`, and one directory per plan.
  - **Proposal.** An unapproved plan is the file `<plans-dir>/proposals/<slug>-MM-DD-YY.md` plus its spec `<plans-dir>/proposals/<slug>-MM-DD-YY.spec.md`. Records produced before approval — the gate's `<slug>-MM-DD-YY.plan-review.md`, a `confluence-mode.md` run's `<slug>-MM-DD-YY.story.md`, the planner's `<slug>-MM-DD-YY.questions.md` (open and answered questions, its read-back; `questions.md` in the plan dir) — sit beside it as siblings until it is promoted. `proposals/` also holds one standing file, `unfinished-items.md`: a list of asked-for work that has no plan yet, one line per item, never promoted.
  - **Active.** On the user's approval at the plan gate the plan gets its own directory `<plans-dir>/<slug>-MM-DD-YY/`, and the proposal file becomes that dir's **`plan.md`** (the plan, whatever shape the workflow produced (a phased plan; a diagnose run's ranked candidate report)) and its spec sibling becomes **`spec.md`** (the spec of record, per `spec-format`). Its other proposal siblings move in with it under bare kind names. Every later committed record of the run is written into that same dir; see `run-artifacts` for the kinds.
  - **Completed.** Once the PR gate passes, `push-pr --stage finalize` archives the plan ON THE RUN'S BRANCH, before the PR goes ready: ONLY `plan.md` and `spec.md` move, to `<plans-dir>/completed/<slug>-MM-DD-YY.md` and `<plans-dir>/completed/<slug>-MM-DD-YY.spec.md` — reclaiming the proposal's name so `completed/` stays a flat, scannable list of what shipped. The rest of the dir is removed; the repo's history keeps the records. The squash merge carries the archive with the work, so nothing is ever committed to the base after a merge. An archived plan is closed: follow-up changes are new work — their own run and PR, or a plan-less fix branch cut from the current branch with just the change and a changelog entry.
  - **Superseded or abandoned.** A plan that never shipped NEVER enters `completed/` — `completed/` means shipped, and nothing else. It is DELETED: its proposal file and spec sibling, or its whole plan dir, is removed. There is no archive of abandoned plans, because the repo's history already is one. The obligation that replaces the file is a **supersession note in the successor**: whatever plan takes over MUST state, in its Goal & scope section, which plan it supersedes and why. A plan deleted with nothing naming it is work whose reasoning is lost; a plan kept "just in case" is the clutter this layout exists to remove.
  - The two standing dirs are never deleted, even when empty.
  - **The moves are performed by `plan-lifecycle.sh`** (`promote | archive | supersede | reopen | locate | check`; install `~/.claude/hooks/`, or the project's `.claude/hooks/` copy), never by hand. `archive` refuses a plan that did not ship — that refusal, not anyone's good intentions, is what keeps an abandoned plan out of `completed/`. `supersede` is the route that refusal names, and it refuses in turn unless a named successor actually exists and mentions the plan being superseded, so the note is enforced rather than merely requested.
- **Phases & subphases.** Work is broken into ordered phases, and EVERY phase decomposes into numbered subphases `<phase>.<subphase>` (`4.3` = phase 4, subphase 3) — a phase with no subphase entries is a format violation; a single-item phase still gets a `N.1`. The **subphase is the unit of work, of dispatch, and of check-off**: it's what a builder agent is handed and what gets ticked in the syllabus.
- **Required sections.**
  - **Spec** — every plan has a sibling `spec.md` in the format defined by `spec-format`; the plan never restates the ask (no Ask of record heading). For a `confluence-mode.md` run, the run's `story.md` is what the planner copies into `spec.md`.
  - **Guard-hook warning** (optional, written only when a subphase edits a hook script) — sits after the `# ` title line and before `## Phase syllabus`, so the syllabus stays the first `## ` section. A `> [!WARNING]` alert listing each such subphase ID with the hook paths it edits. A hook script is any file wired as a harness hook command, any file under a `hooks/` dir, or the harness settings file's `hooks` or `permissions` blocks. Every hook-editing subphase must be listed, and every listed ID must exist in the syllabus.
  - **Phase syllabus** — FIRST `## ` section: TITLE ONLY at both levels. One bullet per phase acting as a grouping header, with one nested checkbox per subphase — every subphase in the plan appears here (the checkboxes that matter are the subphase entries; phases are just headers). No task detail — the meat of each subphase lives in its phase section below. Subphase entries carry OPTIONAL annotations, written only when they carry information:
    - `(after: <ids>)` — this subphase depends on the listed subphase IDs. No annotation = independent.
    - `(lane <n>)` — parallel-lane membership, when the plan declares lanes for concurrent builders. Lanes are NUMBERED (`lane 1`, `lane 2`, …) — the number is the lane's identity for the whole run: the dispatcher names that lane's branch `<type>/<name>-l<n>`, its worktree, its contract, and its exit report from it. No lanes = one lane, single-builder execution.

    The syllabus exists so anyone can see at a glance which work is complete — subphases are checked off (`- [x]`) as they finish, or annotated in place as `- [done]`/`- [dropped]` when one closes without shipping as planned — and so an orchestrator can dispatch from it: lanes and `after:` edges are the schedule.
  - **Goal & scope** — what's in, and explicitly what's out. This is the plan's own restatement of scope; the ask itself lives in `spec.md`, and `review-plan` is what diffs the two. A spec no subphase delivers is named on a `Not planned: S<n> — <reason>` line here.
  - Stack & MAJOR versions — with the manifest/lockfile each was verified from.
  - Conventions to enforce — hard constraints, not suggestions.
  - Phased subphases — one section per phase, matching its syllabus title; one detail block per subphase, numbered `<phase>.<subphase>`, each naming the files touched (its **file scope**), `Specs:` (the spec IDs it proves), the existing pattern/example to follow, acceptance criteria, and the test approach. Every syllabus checkbox has exactly one matching detail block.
  - Risks, open questions, decision points — with options where a human must choose.
  - Skill mapping — which agent skills execute which parts.
  - **Post-landing checks** (optional) — `## Post-landing checks`: plain bullets, no checkboxes, no spec status. Each names what to run after merge and install, and what a failure becomes (a known-issues entry or a new ask). Live checks that need the installed change live here, never in the syllabus.
- **Parallel lanes.** When the plan declares lanes: subphases in different lanes with no `after:` edge between them MUST have disjoint file scopes (they may run concurrently in the same worktree), and shared touchpoints (package manifests, barrel exports, route registries, migration indexes — examples only) get their own serialized integration subphase rather than being touched from two lanes.
- **Format is fixed, shape is proportional.** The structure above holds whether the plan has 2 subphases or 20. Phase count, subphase count, lanes, and annotations all come from the actual work: a small or genuinely serial ask plans as one lane with no annotations, and nothing forces it to invent phases or fake parallelism.

A multi-lane syllabus:

```markdown
## Phase syllabus
- [ ] Phase 1: Database schema
  - [ ] 1.1: Add user + session tables        (lane 1)
  - [ ] 1.2: Migration + seed data            (lane 1, after: 1.1)
- [ ] Phase 2: API endpoints
  - [ ] 2.1: Auth routes                      (lane 2, after: 1.1)
  - [ ] 2.2: Profile routes                   (lane 2, after: 1.1)
- [ ] Phase 3: Frontend components
  - [ ] 3.1: Login form                       (lane 3)
  - [ ] 3.2: Profile page shell               (lane 3)
- [ ] Phase 4: Integration
  - [ ] 4.1: Wire frontend to API             (after: 2.1, 2.2, 3.1, 3.2)
```

An equally compliant minimal, single-lane syllabus:

```markdown
## Phase syllabus
- [ ] Phase 1: Settings page updates
  - [ ] 1.1: Add notification toggles section
  - [ ] 1.2: Persist toggle state
- [ ] Phase 2: Verify
  - [ ] 2.1: Component tests + e2e pass
```

- **Living document.** The plan is not write-once: skills that record completed work (e.g. the documenting skill) update the syllabus — `- [x]` per finished subphase, `- [dropped]` for abandoned ones — and annotate dropped or changed subphases in the phase sections, so the syllabus always reflects reality. An archived plan's syllabus must already reflect that reality by the time `archive` runs, since that subcommand reads it to decide whether the plan shipped.
- **Self-contained.** Readable without the conversation that produced it; cite the source of every load-bearing fact.
- **NEVER include time estimates.** No durations, effort estimates, story points, or delivery dates anywhere in a plan — agents always get them wrong. Order and dependencies express sequencing; nothing expresses time.

This rule is format and placement only — how to arrive at the plan's content is the planning skill's job.
