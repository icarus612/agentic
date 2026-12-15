# Spec: lane-notes-and-guard-fp

### Ask of record

**12-14-26** — copied verbatim from the ask file `/home/icarus64/.cache/dae/asks/lane-notes-and-guard-fp-12-14-26.md`:

```text
# Ask of record — lane notes folder + parent-tree-guard false positive

**12-14-26** — "Lets do items 3&4 save one and to for later, so long as they have preposals"

**12-14-26 — item 4a answer** — "Lane-owned folder (Recommended)" — option text: "Each lane may write its own <run-dir>/lanes/<lane-id>/ folder; later lanes can read it. Uncommitted, dies with the run."

## Item 4 as presented (source: ~/.cache/dae/asks/backlog-triage-post-landing-12-14-26.md, lines 23-24, peer reports)

1. Lanes cannot write review artifacts to the run dir. In run bop-icon-consistency (daedalus-games), lane l1 tried to Write `<run-dir>/icon-review/coverage.md`, and scope-writes denied it. run-artifacts lets a builder write only `contracts/<lane>.md` and `reports/<lane>-exit.md`, so a lane-produced, non-committed hand-off to later lanes has nowhere legal to go. User picked: a lane-owned dir.
   Note: `<run-dir>/lanes/<lane-id>.agent` already exists as the lane-to-agent binding file (written by lane-bind.sh) — the planner must pick a folder path that does not collide with it, and keep the .agent binding unwritable by lanes.
2. parent-tree-guard false positive. It fires on the orchestrator's next Bash call after a planner subagent edits `proposals/*.spec.md`. Seen twice on 12-14-26, each time on a `cd` into the worktree. The guard attributes the planner's legitimate spec edits to the orchestrator.
```

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | A Write or Edit by an agent with `agent_type` `builder` whose harness `agent_id` equals the contents of `<run-dir>/lanes/l<n>.agent` is allowed by `scope-writes.sh` (exit 0) for any file path below `<run-dir>/notes/l<n>/`, at any depth, where `<run-dir>` is the `.artifacts/` dir at the root of a linked run parent worktree. | `met` |
| S2 | `scope-writes.sh` denies (exit 2) a Write or Edit below `<run-dir>/notes/` when any of these holds: the `agent_type` is not `builder` (coder, contract-tester, planner, documenter, committee, or absent); lane `l<n>` has no binding; the binding names another `agent_id`; the builder is bound to a different lane than the `l<n>` in the path; the target is `notes/l<n>` itself with no file below it; or the folder under `notes/` is not an `l<n>` lane id. | `met` |
| S3 | `<run-dir>/lanes/<lane-id>.agent` stays unwritable by every agent: a Write or Edit on it by the bound builder or by the orchestrator is denied, and a notes target whose resolved path (after `..` or a symlink) lands outside `notes/l<n>/` is judged by the resolved path and denied. | `met` |
| S4 | `lane-artifact-shell-guard.sh` denies, for every caller, a shell write to `.artifacts/notes/l<n>/...` in each form it already denies for lane contracts: redirect, `tee`, `cp`/`mv`/`install`/`ln`/`rsync` destination, `sed -i`, `perl -i`, `truncate`, `dd of=`, a `$VAR` path naming `.artifacts/notes/`, and interpreter text or heredocs naming it. Read-only commands (`cat`, `ls`, `grep`, `head`) on those files are allowed. | `met` |
| S5 | The `run-artifacts` rule lists `notes/<lane-id>/` under the run dir's contents. It states that only the bound builder writes it, with the Write tool, and that shell writes are denied. It states that later lanes, the orchestrator and gates may read it, that it is never committed, and that it is removed with the worktree. It also states that a notes file is never listed under an exit report's `## Files touched` and never replaces exit-report evidence. | `met` |
| S6 | `builder.md` tells a builder where it may write hand-off notes (`<run-dir>/notes/<lane-id>/`, Write tool only). It also tells the builder to read the notes of lanes that its subphases depend on through `after:` edges. `build-dispatch.md` names the notes folder beside the two lane files a builder writes. | `met` |
| S7 | Regression for the false positive. A `planner` Bash call runs with its cwd outside run parent worktree W, either in the repo's main checkout or in another run's parent worktree. Its command names W and writes W's `<plans-dir>/proposals/<slug>.spec.md`. That call exits 0, and W's plans-ledger gains `ok` and `src` lines for the file's (content hash, absolute path). The orchestrator's next Bash call with its cwd inside W then exits 0. | `met` |
| S8 | The same credit holds for a `documenter` Bash call made from outside W whose command names W. A changed file under W's docs root, or a `plan.md` or `spec.md` under W's plans root, is credited, and the orchestrator's next Bash call inside W exits 0. | `met` |
| S9 | When a `planner` or `documenter` call scans a named worktree W that is not its cwd root, the scan only credits. It never makes the call exit 2 and never writes a `deny` line to W's ledger. A product file changed in W (outside the plans and docs roots) is not credited, and the orchestrator's next Bash call inside W still exits 2 naming it. | `met` |
| S10 | A credit never overrides an existing `deny` verdict for the same (content hash, path): after a `deny`, a `planner` call naming W leaves the orchestrator's next Bash call inside W at exit 2. | `met` |
| S11 | An orchestrator Bash call (no `agent_type`) with its cwd outside W, whose command names W, judges W in full at that call. A plans-dir change the orchestrator may not make, for example a `proposals/*.spec.md`, makes that call exit 2 and writes a `deny` line. A later `planner` call naming W does not clear it. | `met` |
| S12 | A `builder`, `coder`, `contract-tester` or `committee` Bash call whose command names a run parent worktree outside its cwd root does not scan that worktree: its exit code and every ledger are the same as for the same call without that path in the command. | `met` |
| S13 | W counts as named only when the command contains W's absolute path, its `~/` form or its `$HOME/` form, ending at a path boundary. `/x/.workflows/run` does not name `/x/.workflows/run2`. A command that names no run parent triggers no extra scan. Escaped quotes in the command's JSON do not break extraction, and if the command cannot be read, the hook behaves exactly as it does today. | `met` |
| S14 | Every case in `tests/scope-writes.test.sh`, `tests/lane-artifact-shell-guard.test.sh` and `tests/parent-tree-guard.test.sh` passes after the change, including case 19, which checks that the helpers shared by `scope-writes.sh` and `parent-tree-guard.sh` are byte-identical. | `met` |
| S15 | `docs/pipeline.md` and `docs/conventions.md` describe the notes folder and the guard's named-worktree scan. `docs/changelog` has a 12-14-26 entry for both changes. `docs/known-issues.md` records the scan's remaining gaps: a path built at run time, a worktree in another repo, and a planner's cwd sitting in an unrelated run's parent worktree. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-15-26 | Record: S1-S15 checked against exit reports l1-l4, code-review round 1, docs pages | S1-S15 met |
