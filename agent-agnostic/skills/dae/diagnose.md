# diagnose — the root-cause workflow (`--type diagnose`)

For issues whose cause is UNKNOWN: investigate, rank candidate causes, gate on the human's pick, then fix only what was picked. The ranked report IS the plan. Setup and ship are the router's shared stages; gates follow the router's caps and kickback routing.

## Stages

**1. Setup** (shared — router). Branch type `bug/`. Additionally capture, conversationally, BEFORE setup completes: the **issue** precisely (freeform description/stack trace VERBATIM, a plan path, or a Jira key — fetch the ticket via the Atlassian MCP yourself; at least one source required, never invented) and the **suspect work** (`--against`/`-a`, an array of anchors — branches, ranges, SHAs, PRs, tickets, plan paths; repeatable flag and comma-separated both accepted, order preserved, more than one anchor narrows the hunt; or ask for a branch/PR/range/merge locator — never guess it from the issue text). Resolution is `resolve-anchor.sh`'s (install `~/.claude/hooks/`, or the project's `.claude/hooks/` copy), all-or-nothing — one unresolvable anchor fails the whole parse; the resolved `anchors:` block is written to the plan front-matter and the progress log so a resumed or amended run reasons about exactly the same set.

**2. Plan ‖ init.** Spawn the **`planner`** agent with type `diagnose` (module `plan-diagnosis`), the issue verbatim, the resolved suspect anchor array, the parent worktree path, and the `--explore` override if any (this workflow's default is DEEP). The planner diffs, investigates — fanning out its own investigation subagents — and writes the ranked diagnosis report and its sibling `spec.md` to `proposals/`; its envelope points at it. `init-workspace` runs in parallel, joined before the gate.

Bracket the spawn — `workflow-setup.sh --set-role planner --root <parent-worktree>` before,
`workflow-setup.sh --set-role orchestrator --root <parent-worktree>` the instant it returns — per
the router's shared **Planner role flip** step (`SKILL.md`).

**3. Pick-the-causes gate (human).** Follow the router's shared **Open a proposal for human review** step (`SKILL.md`) — reference it, never restate its create-then-open mechanic — to open the diagnosis report, then present the ranked candidate table. This gate's ask differs from a plan gate's: the user picks which candidate(s) to pursue — one, several, or none. Corrections or a re-rank request → SendMessage the warm planner. After the pick (including **none** — a valid outcome), run `plan-lifecycle.sh promote <proposal-path> --commit` and proceed against the printed `plan.md` path: even on a none-picked run, promote the report anyway so the run has a `plan.md` to ship and archive. Then run the router's shared **Open the draft PR** step. Per D3, this holds even on a none-picked run — the draft PR opens and later finalizes for uniformity across workflows, not as a tolerated exception. On none-picked, the report is the deliverable; skip to Record/Ship so the report is preserved, and do not invent work.

**4. Fix.** Each approved candidate is a builder task: its report entry is the spec, its cited files the file scope. Group approved candidates into lanes by disjoint file scope and dispatch per `build-dispatch.md` (the report stands in for the plan). If the report uses checkbox syllabus form, those checkboxes are not yours to touch at merge-back, same as a build run's plan syllabus — see `build-dispatch.md`'s frontier note; the tick happens once, at Record, below. After the last merge: integration pass in the parent — full suite plus confirming the report's reproduction no longer triggers.

**5. Code gate (human).** `review-code` with the diagnosis report path and `spec.md` (the spec of record) and the build summary; route its reason-code verdict per the router.

**6–7. Record, Ship** (shared — router). Record dispatches the **`documenter`** agent, passing the diagnosis report path (the plan of record) and the run dir, which refreshes the local docs tree through `document-local`, always — and, if the report uses checkbox syllabus form, ticks it there from every lane's exit report, exactly as `build.md`'s Record does. The ticket is not touched there: `cleanup-merged` transitions it at closeout. Ship commits and pushes via `push-pr --stage update`, runs the PR gate against the **diagnosis report** (plus the Jira key when one sourced the issue) — the picked candidates are the acceptance criteria, and nothing outside their cited file scopes may have changed — then `push-pr --stage finalize`. On a no-fix (none-picked) run, this sequence still runs in full: record still commits and pushes the report, and the draft PR opened at the pick-the-causes gate — finalized here — is what makes the report visible and preserved; a declined push leaves the report path in your summary.

## Notes

- Cheapest evidence first: the planner diffs before it explores, explores before anyone fixes.
- If investigation stalls — no candidate at confident likelihood — say so plainly with what evidence is missing; never ship a low-confidence fix to tidy the report.
- If the real work turns out to be a feature or redesign, stop and recommend a build-workflow run instead.
