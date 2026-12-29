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
