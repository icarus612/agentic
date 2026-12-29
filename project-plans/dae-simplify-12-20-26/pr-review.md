# pr-review

## Round 1 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 11
base: 08cd7894467bd75bc17d0e1b5bb63dbf979fe568
head: 786bdde5e6e9496c92e6a06829e11b871d67fc9c
```

Reviewed: the whole diff `origin/main...feature/dae-simplify` (35 files), PR #34, against `spec.md` and `plan.md`. Rigor med, 3 members. Severity profile: none.

### Checks

- **Spec rows.** All 63 rows are `met` (18) or `dropped` (45). S29, S30, S32, S41 and S50 to S63 each have evidence in the diff. All 16 subphases are ticked. Behaviour that needs the installed change is a post-landing check, not proven here.
- **Scope.** `verify-run-scope.sh`: "OK: all 35 changed files claimed by 7 exit report(s) or harness-owned".
- **Saved items.** Ran this worktree's copy of `check-unfinished.sh`, not the installed one. Last line: "OK: 45 dropped, 43 saved, 2 declined". The declined rows are S44 and S49.
- **Plan changes after approval.** Both have a dated user answer: deleting the two size checks (`spec.md:232`) and the saved-items check fix, 4.5 (`spec.md:238`). The two P1 closures were added before approval, also on a dated answer.
- **Hook edits.** Only `plan-lifecycle.sh` (the `questions` record kind) and `validate-report.sh` (`--kind plan-review`) changed under `hooks/`, as authorized (`spec.md:220`). No settings file changed.
- **Attribution.** None in any commit message on the branch, or in the PR title or body.
- **Tests.** Nothing was run in this round. Cited: `tests/check-unfinished.test.sh @ cc0372a -> pass (25)`, an ancestor of HEAD; `cc0372a..HEAD` changes only docs and plan files. Earlier records: the integration pass at 9860332 (16 files) and the affected files at be085e5 (4 files). The PR has no CI checks.

### Findings

- [non-blocking] The write guard refuses Write and Edit on the live-run ask file. `agent-agnostic/skills/dae/SKILL.md:135` tells the main session to copy answers into `<run-dir>/asks/<n>.md`, but the orchestrator branch of `agent-agnostic/hooks/scope-writes.sh:291-320` does not allow that path. Read from the code, not run. `live.md` on main already used this path, so the gap is older than this PR. It is in `docs/known-issues.md` and in the post-landing checks.
- [non-blocking] The plan check does not say where the read-back is. `agent-agnostic/skills/review-plan/SKILL.md:46` says "the spec's read-back"; `agent-agnostic/agents/planner.md:20` puts it in the questions file, which `review-plan` never names. A reviewer who looks only in `spec.md` could wrongly answer "no", and that answer blocks. Fix: name the questions file there.
- [non-blocking] A saved item leaves out one user answer. `project-plans/proposals/unfinished-items.md:18` says coders see "only older tests" but not what "older" means. The user's answer is at `spec.md:206`: "tests from current base branch (we branch off dev not main most of the time)". The item is saved and the words stay in the archived spec, so nothing is lost.
- [non-blocking] Some lists miss the new kinds. `docs/pipeline.md:340` lists `--kind review|exit|race` without `plan-review`. `docs/pipeline.md:355-356` lists what `supersede` removes without the questions file (`plan-lifecycle.sh:484` removes it). `docs/conventions.md:141-142` and `:215-216`, and `agent-agnostic/skills/push-pr/SKILL.md:37`, list plan records without it.
- [non-blocking] `docs/changelog:15` calls `tests/cleanup-merged-contract.test.sh` new. It existed and was extended. The line also leaves out the changed `tests/check-unfinished.test.sh` and `tests/plan-lifecycle.test.sh`.
- [non-blocking] The "capped" list at `docs/known-issues.md:603` is incomplete. It misses `README.md:63` and `agent-agnostic/skills/dae/build.md:17`. Neither contradicts the round rule.
- [non-blocking] `docs/known-issues.md:611` says the post-landing checks cover the three open questions. They cover two. No check in `plan.md:569-583` runs a plan review at rigor med or high, so the committee question at `:605` is not covered.
- [non-blocking] Two planner questions marked "Not yet asked" live only in `questions.md:241` (L12) and `:277` (L15). Finalize removes that file from the tree. They matter for piece 4 and plan C. They are the planner's questions, not the user's asks, so they are not unfinished items.
- [non-blocking] Two small wording gaps in `agent-agnostic/agents/planner.md`. Line 33 says the planner writes "only the plan and its spec", but line 19 has it write the questions file. Line 20 does not say who writes the "Confirmed by the user" line.
- [non-blocking] Two leftovers carried from code review, both already in `docs/known-issues.md`: the dead `always_total` lines (`tests/agent-headers.test.sh:45,65,73`), and `check-unfinished.sh:51` stopping only at `## Specs`.
- [non-blocking] The PR body still ends "Building starts next. Draft only." It does not mention the size-check removal or the saved-items check fix. The finalize step must refresh it, because the squash message comes from it.

### Open questions

- At rigor med or high, how do committee members' `### Four questions` lines reach the one round that `validate-report.sh --kind plan-review` checks? `committee.md` does not say. A missing section fails the check, so it cannot pass silently. Already in `docs/known-issues.md:605`.
- In a sync run with only a ticket, what does the plan check compare for "the spec's read-back being confirmed" (`review-plan/SKILL.md:46`)? `run-artifacts` allows such a run with no plan. Not tried.
- After a `disapprove`, who deletes `proposals/<plan-id>.questions.md`? `dae/SKILL.md:130` names only the proposal file, and `plan-lifecycle.sh check` does not flag a leftover. The same is already true of the plan-review file. Not tried.

None of these bars the verdict.

### Unfinished items

- none missing. The 43 saved rows and the asks added during the run are in `project-plans/proposals/unfinished-items.md`; the one missing detail (what "older tests" means) is a finding above.
