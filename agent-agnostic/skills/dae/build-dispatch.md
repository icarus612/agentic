# build-dispatch — lane dispatch, child-branch merge-back, crash-resume

Shared by `build.md` (plan syllabus) and `diagnose.md` (approved candidates). Two dispatch tiers, never conflated: **you dispatch lanes to builders** (this file); **each builder internally dispatches packets** to its own `coder`/`contract-tester` sub-agents (its definition owns that — not your business).

## Lanes and isolation

A **lane** is a chain of subphases whose only `(after:)` edges are internal (the plan's numbered `(lane <n>)` annotations name them; an unannotated plan is one lane). Every builder gets its own **child worktree**: its phase 0 runs `workflow-setup.sh --parent <parent-branch> --type <branch-type> --name <name>-l<n>` and its own `init-workspace` (worktrees share git history, not toolchains; per-lane init runs concurrently as part of the lane). The **lane id `l<n>` comes straight from the plan's lane number** — no separate id, no mapping: lane 1's branch is `<branch-type>/<name>-l1`, and the same id names its worktree dir, contract, and exit report. This is unconditional — single-lane runs get a child worktree (`l1`) too. With physical isolation, the concurrency cap is a resource knob, not a collision guard: default 5 builders in flight, raise deliberately when the machine allows.

A builder lane's **product-write scope** is inferred structurally, never marked: its child worktree's own `<parent>-l<n>` naming, plus its sibling parent's marker, is enough to identify it as a builder — no file is ever written inside a child worktree for this purpose, matching `run-artifacts`' "a builder's child worktree never gets a run dir." The lane's two run-dir files (contract, exit report) are different: they are bound by identity, not structure — `lane-bind-on-launch.sh` records the launched builder's agent id in `<run-dir>/lanes/<lane-id>.agent`, and `scope-writes.sh` lets only that agent's Write/Edit touch exactly its own `contracts/l<n>.md` and `reports/l<n>-exit.md`. See `scope-writes.sh`'s header comment for the resolution mechanics; this file only needs the property, not the implementation.
## Event-driven scheduling (no waves)

The syllabus's `(after:)` edges ARE the schedule — read once from the plan's static structure; they never change over the run. **Maintain the frontier from the progress log's lane table, never from the plan's own checkboxes**: a lane is dispatchable the moment every subphase it depends on (outside itself) belongs to a lane the progress log already records as merged. The plan's syllabus checkboxes stay UNTICKED for the whole build now — no orchestrator write to `plan.md` survives DP-2's narrowed write scope (see `SKILL.md`'s Invariants); the `documenter` agent ticks them once, at Record, reading every lane's exit report. Reading the syllabus mid-run as a completion signal would wrongly read every dependent lane as forever blocked. Dispatch every dispatchable lane immediately — builders in one batch message when several unblock together — and then, on EACH builder report:

1. **Verify the lane**: check the exit report file exists and passes `validate-report.sh --kind exit`, then `verify-scope.sh <child-worktree> <parent-branch> --report <run-dir>/reports/<lane-id>-exit.md` — the reported files must match the lane's real diff. Piping `git diff --name-only` (or any list derived from the lane's own diff) into `verify-scope.sh` as the reported list compares the diff with itself, so it can never fail; that is forbidden, and the report file is the only input. A missing/invalid exit report or UNREPORTED files stop the schedule; resolve before merging. A DIRTY child worktree is a stop of exactly the same kind: `verify-scope.sh` also fails with `UNCOMMITTED: <path>` when the lane's work isn't committed. The router never commits on a builder's behalf — doing so would forge the ownership record `verify-scope.sh` and `verify-run-scope.sh` exist to keep honest. The remedy is to redispatch the lane with `--reuse` (the crash-resume path already described below, at "Builder dies mid-lane") plus an explicit instruction to commit its work. For the race variant of the base-sync lane only (see "Base-sync lane" below), verify with `base-race-check.sh lane-merge <child-worktree> --parent <parent-branch> --base origin/<base> --report <run-dir>/reports/<lane-id>-exit.md` instead of `verify-scope.sh`; its `FAIL:` lines stop the schedule exactly as `UNREPORTED:` does.
2. **Merge the child branch into the parent** (from the parent worktree: `git merge <child-branch>`). A merge conflict IS a mechanical scope violation — two lanes touched the same file; stop, surface it, don't force-resolve silently.
3. **Update the progress log** — update `<run-dir>/progress-log.md` through `progress-log.sh --set`/`--append` with the lane event (merged/failed, exit report path) and each subphase's outcome exactly as the report states it (finished as planned / done differently / dropped) — this is what the frontier check above and a crash-resume now read; the plan file itself is never touched here. Do not run `mark-syllabus.sh` at this event — that write belongs to the `documenter` agent at Record (see `build.md`/`live.md`/`diagnose.md`'s Record stage), reading the exit report directly rather than a paraphrase of it; a per-lane tick here is exactly the write that used to collide with `parent-tree-guard.sh` once DP-2 narrowed the orchestrator's own scope to gate reports only.
4. **Push the parent branch**: `push-pr --stage update` — the only push mechanism at this event, per D4; no direct `git push` from the router, no helper script. It holds no confirmation (D1) and opens no PR. This step runs ONLY after a verified merge and progress-log update for the lane — it never fires past a stopped or conflicted merge (step 2's scope-violation stop applies transitively: no merge, no push). If no PR exists yet (because `open-draft` was declined or impossible earlier), `update` still opens none: a declined or failed open is retried only by re-running `open-draft` after a new confirmation. The stage returns one of three outcomes — succeeded, failed or declined, or publishing impossible for this run (see `push-pr`'s contract) — which the next step, cleanup, branches on.
5. **Clean up the lane, branching on the push outcome** (amendment A1 — cleanup happens only AFTER the push, never before: the child worktree and branch are the only place a lane's work exists outside the parent's local history, so nothing ephemeral is deleted until that work is on the remote):
   - **Succeeded** → clean up immediately, in this order:
     1. Read `<run-dir>/lanes/<lane-id>.agent` and stop that agent (builders run in the background and may still be working after hand-back).
     2. Run `git worktree remove <child-path>`, `git worktree prune`, and delete the child branch.
     3. Run `git -C <parent> status --porcelain`: a non-empty result stops the schedule and its paths are surfaced as an unclaimed write, the way step 1 treats UNREPORTED files.
   - **Failed or declined** → do NOT clean up. Keep the child worktree and branch; record a deferred cleanup in the progress log naming the lane id, its worktree path, and its branch. Carry straight on to the frontier re-scan — the schedule is not blocked (D5's non-blocking rule is unchanged; only the cleanup waits, never the dispatch).
   - **Publishing impossible for this run** (no remote, or no PR tooling — the contract's detect-once case) → this is NOT a failed push: there is nothing to wait for, so clean up normally. A local-only run must not accumulate every lane's worktree.
   - **Retry deferred cleanups**: after any later `update` or `finalize` push succeeds, clean up every lane still carrying a deferred cleanup, not just the current one — one successful push makes all of them safe at once. If the run ends with deferred cleanups still outstanding, surface them to the user with their worktree paths and branch names; never delete them silently, and never let them go unmentioned — the same treatment `## Failure paths`'s "Lane still alive at teardown" entry below already gives unfinished work; reference it rather than inventing a second convention.
6. **Re-scan the frontier and dispatch immediately** — a dependent lane launches the moment its dependency shows merged in the progress log, never waiting on the slowest unrelated lane.

At run end the parent is the only worktree/branch pair remaining IF every lane's push succeeded along the way — already published (pushed, PR opened as draft, since plan approval and kept current by every lane-merge push above); the ship stage's `finalize` step completes that publication (flips draft → ready) and leaves the parent standing; `cleanup-merged` removes it once the PR merges. A lane whose push failed or was declined leaves a deferred cleanup: its child worktree and branch stay standing too, surfaced to the user per `## Failure paths` below.

## Base-sync lane

The lane brings the base in with a plain `git merge origin/<base>`, run in the lane's own worktree.

A docs file is changed only if git lists it as in conflict, and that edit is finished before the merge commit, because the write guards close again there. A conflict under the plans folder stays blocked for the lane; it reports it in its exit report.

The normal variant's exit report lists every file the lane adds to the parent, incoming base files included, and says which of them were conflict resolutions. The race variant is unchanged (below).

A docs line or count that the merge made wrong in a file that is not in conflict (for example, a number of test files) stays blocked for the lane. The lane names it in its exit report.

After merge-back and before the integration gates, the orchestrator sends the `documenter` to the parent worktree with that list, then commits the result as a record commit.

On the race path that commit would invalidate the passed review. If the lane reports such a line there, take the full path instead.

### Race variant

When `review-race` returns clean (`SKILL.md`'s PR gate bullet owns the trigger), the base-sync lane is dispatched as usual with its file scope narrowed to the changelog paths the race round listed. Its exit report claims only the changelog resolutions; the incoming base files arrive through the merge and are checked by `base-race-check.sh lane-merge` (step 1), not claimed.

In both variants the base-sync lane's changed-file set for `test-scope` is the incoming base's changed files plus its conflict-resolution files; its dispatch prompt lists them.

## Test command

Before the first dispatch, resolve the affected-only test command once per run, in `test-scope` order: the stack rule's native affected-only command, else a project selector named in the project's instruction file, else ask the user once through the question wizard with three options: name a selector command now; run only the test files the changed-file set itself contains; run the full suite for this run only. Record the result with `progress-log.sh --set <run-dir> "Test command" "<command or answer>"`. On resume, read it back from the progress log and never re-ask.

## Builder dispatch prompt

Each builder gets: the plan path, its lane's subphase/candidate IDs, its **lane id** (`l<n>`, from the plan's lane number), its file scope (the union of its detail blocks' file lists), the parent branch and branch type (for its phase 0), the run dir `<workflows-dir>/<name>/.artifacts/` as an ABSOLUTE path — it sits in the PARENT worktree, not the builder's child, so a relative path would resolve wrong from inside the child (its contract goes to `contracts/<lane-id>.md`, its exit report to `reports/<lane-id>-exit.md` — per the `run-artifacts` rule), on rework the gate's report path (the findings FILE, never a paraphrase), and, when the resolver emitted a `PATIENCE` value, that patience budget — the max rework rounds per packet and the max chunk-level e2e diagnose-and-redispatch rounds — a patience budget, not a verification width; when no `PATIENCE` line was emitted, no budget is passed and the builder's loops stay unbounded, as today — the test gate — the test command recorded in the progress log (see "Test command" below), run over the lane's changed-file set per `test-scope` — and the hard rules — stay inside the file scope, never edit the plan/report file, write the exit report file (validated by `validate-report.sh --kind exit`) before returning the envelope that points at it.

**Lane binding.** Every dispatch prompt — first dispatch, crash-resume respawn, and rework — carries these two lines, each on its own line, literally:

```
lane-id: l<n>
run-dir: <absolute run dir>
```

The builder writes its two lane files with the **Write tool** (never the shell — `lane-artifact-shell-guard.sh` denies shell writes to them) at these absolute paths: `<run-dir>/contracts/l<n>.md` and `<run-dir>/reports/l<n>-exit.md`. Its hand-off notes go in `<run-dir>/notes/l<n>/` (Write tool, shell writes denied).

**You launch builders yourself, in the background** (the orchestrator's own agent spawn, in the background). On such a launch the PostToolUse hook `lane-bind-on-launch.sh` reads the two own-line fields and binds the new agent id to the lane automatically. If the hook failed to bind (exit 2 from `lane-bind-on-launch.sh`, no `<run-dir>/lanes/l<n>.agent`), bind manually from the main session: `lane-bind.sh <run-dir> l<n> <agentId>`. A launch missing the own-line `lane-id:`/`run-dir:` is denied by `builder-launch-guard.sh`; fix it by relaunching with the two lines, not by manual binding. Record the bound agent id in the progress log's lane row.

## Failure paths

- **Builder reports a blocker / scope gap / plan defect:** stop that lane; route it (blocker → user; plan defect → `plan-wrong` kickback per the router). Its worktree stays for the resumed attempt.
- **Builder dies mid-lane:** respawn fresh with the same dispatch prompt (including the `lane-id:`/`run-dir:` lines, so the new launch rebinds automatically) plus `--reuse` (its phase 0 reuses the surviving child worktree/branch). The progress log's lane table is the resume state — machine-checkable per-lane outcomes, loose loop, bounded respawns (2 per lane, then escalate to the user). The plan's own syllabus is NOT a resume signal mid-build: it stays unticked until Record.
- **Lane still alive at teardown** (dropped subphases, declined work): surface it to the user with its worktree/branch named — never silently delete unfinished work.
