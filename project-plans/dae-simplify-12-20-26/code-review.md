# code-review

## Round 1 — 12-29-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 5
```

Reviewed `c2ec985..3e81691` at rigor med (committee of 3; member claims, re-verification trace and consolidated artifact under the run dir's `committees/review-code/`).

Tests: cited the integration record at 9860332 (16 files, sealed runner, all pass) and each lane exit report's green `ran:` lines for the other plan-named tests. `git diff --name-only 9860332..3e81691` touches only plan-dir record files, so nothing was re-run for the gate. Members ran, one file each through the sealed runner: `tests/neutral-wording.test.sh` @ 3e81691 -> pass (69); `tests/agent-headers.test.sh` @ 3e81691 -> fail (52 pass, 1 fail; see finding 4).

Verified met: S29, S30, S32, S41, S50, S52, S53, S54, S55, S56, S57, S58, S59, S60, S61, S62. `--kind plan-review` in `validate-report.sh` is correct and the default kind runs the old code unchanged. `plan-lifecycle.sh` handles `questions` in promote, check, archive and supersede, with refusal cases beside each acceptance. ALWAYS_MAX 66498 equals the measured total (the overflow exactly). No type, alias or flag changed; nothing under `~/.claude` touched; comments minimal.

### Findings

- [blocking] agent-agnostic/agents/planner.md:18 — S51 and plan 1.1 (`plan.md:119`) require "2 to 3 options, each saying what happens". The bullet says only "Give 2 to 3 options." Nothing in planner.md says an option must state what happens. `grep -n "what happens"` over planner.md finds nothing; the same grep finds the phrase in plan.md and spec.md. `tests/planner-asks.test.sh` checks only "2 to 3 options", so the gap passed. Fix: add the clause, and a test line for it. Lane 1, subphase 1.1.
- [non-blocking] agent-agnostic/agents/planner.md:13 — the bullet says a NEW or CHANGED ask "(not a gate correction)" appends to the Ask of record, then says a plan-gate correction "is appended verbatim to the Ask of record". The two read as opposite. Drop the parenthetical. Lane 1, subphase 1.1.
- [non-blocking] tests/planner-asks.test.sh — several `has` checks (`needs-input`, `Revision loop`, `current guess`) already matched the old planner.md, so they cannot fail on this change. The `gone` checks with the `name: planner` control are real. Prefer phrases only the new text has.
- [non-blocking] agent-agnostic/skills/review-plan/SKILL.md:46 — "A wrong answer (no, no, yes, yes)" reads as one fixed pattern. Say that any one line with the wrong value (no to the first two, yes to the last two) is blocking.
- [non-blocking] tests/agent-headers.test.sh:8 — `ALWAYS_MAX=66000` fails with total 66498. It already failed at the base (66259, per `plan.md:524`); this run adds 239 bytes. The test is not one the plan names, so the green record does not cover it. Tell the user; raising it is the user's call, as it was for neutral-wording.
- [non-blocking] agent-agnostic/AGENTS.md:232,243 — the pipeline diagram still calls the gates "capped". The cap is now the round rule. Outside every lane scope; loosely true.

### Open questions

- agent-agnostic/skills/dae/SKILL.md:135 — the orchestrator copies each answer into the run's ask file. Does `scope-writes.sh` allow that write for the main session on every path named (build middle-file ask file, ask-of-record path, `<run-dir>/asks/<n>.md`)? If not tested, the missing test case is "orchestrator appends a wizard answer to the ask file".
- agent-agnostic/skills/review-plan/SKILL.md step 7 — at rigor med or high, how do committee members' `### Four questions` lines reach the single round that `validate-report.sh --kind plan-review` checks? The committee consolidation text did not change.
- agent-agnostic/skills/dae/SKILL.md (Keep the progress page) — publishing and deleting the page needs the installed change; is a post-landing check for it wanted?

## Round 2 — 12-29-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

Reviewed `3e81691..c0a894e` and whether round 1's findings are closed, at rigor med (committee of 3; member claims, re-verification trace and consolidated artifact under the run dir's `committees/review-code/`).

Tests: cited the integration record at 9860332 (16 files) and the four affected-file records at be085e5 (neutral-wording 68, agent-headers 52, planner-asks 39, review-plan-four-checks 20, all pass). `git diff --name-only be085e5..c0a894e` touches only plans-dir files, so nothing was run. The count drops (69 to 68; 52 pass plus 1 fail to 52 pass) equal the one deleted check in each file.

Closed from round 1: the blocking S51 finding (`planner.md:18` now says "each saying what happens", with a test line); the `planner.md:13` gate-correction wording (one sentence now, with a `gone` check); the weak `has` checks in `tests/planner-asks.test.sh` (one kept by design, reason in `reports/l1-exit.md:25`, which holds); `review-plan/SKILL.md:46` (any one wrong line is blocking; test updated); `tests/agent-headers.test.sh:8` (deleted by the user's 12-29-26 decision "Delete both now (Recommended)", recorded verbatim in `spec.md`). The `neutral-wording.test.sh` deletion is clean: `fm_trigger` is still used and `RULE_MAX` stays in both files. Plan 2.1's amendment matches the code. The checksum lock is saved in `unfinished-items.md` and is not part of this run.

### Findings

- [non-blocking] tests/agent-headers.test.sh:45,65,73 — the embedded Python still sets `always_total`, adds to it and emits an `ALWAYS total` row, but no shell line reads it now. Plan 2.1's acceptance (`plan.md:217`) is met, since no check remains; these lines are dead leftover. Drop the three lines, or leave them for the checksum-lock piece. Lane 2, subphase 2.1.
- [non-blocking] agent-agnostic/AGENTS.md:232,243 — "capped" does not contradict the 3.2 round rule: a gate still comes to the user after at most 3 rounds. It is loose, since the rule also stops sooner when blocking problems do not go down. The same loose word is at `agent-agnostic/skills/dae/SKILL.md:148` ("capped like the other gates") and `agent-agnostic/agents/committee.md:55` ("capped revision loop"). For the documenter: name the round rule at all four places.

### Open questions

- agent-agnostic/skills/dae/SKILL.md:135 — round 1's question stands: does `scope-writes.sh` allow the orchestrator's ask-file append on every named path? Nothing in this range touches it. Carry as a post-landing check.
- agent-agnostic/skills/review-plan/SKILL.md step 7 — round 1's question stands: how do committee members' `### Four questions` lines reach the single round that `validate-report.sh --kind plan-review` checks? The committee text did not change in this range.
- agent-agnostic/skills/dae/SKILL.md (Keep the progress page) — round 1's question stands: is a post-landing check wanted for publishing and deleting the page?
