# Spec: agentic plans must name the code that holds each promise

### Ask of record

Copied word for word from the spec of `rule-file-lock-12-30-26`. Only the entries that concern this piece are copied.

**12-31-26 — chat, while the plan was being amended for round 3** — Also i want it to be clear for both this run and future runs where we build out agentic, hooks over rules you keep saying "rule" but rules are just fancy suggestions for Claude code. We should be using hooks whenever possible and only rules as a backup or fail safe.

**12-31-26 — wizard answer, the planner's F1** — Should a script refuse future agentic plans that don't say what enforces each promise (yes, its own tiny PR next, before the next plan, recommended / yes, but in a later PR, with the one about showing you rule changes / no script): "Yes, its own tiny PR next (Recommended)"

**01-01-27 — wizard answer, read-back of hooks over rules** — Does a block in your Claude settings count as just as good as a hook (yes, blocks count, simplest, a hook still checks afterwards and puts back anything that got changed, recommended / no, I want a hook too): "Yes, blocks count (Recommended)"

**01-01-27 — chat, the general form of hooks over rules** — specifically "code over context" anything hooks/code enforced over written things you have the power to not do.

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | A script refuses an agentic plan that does not say, for each of its promises, which code holds it: a hook, a block in the settings, a script that refuses or GitHub's own protection. It refuses before work on the plan starts. | `open` |
| S2 | A promise that only written text holds must be marked as such, with the reason no code can hold it. Without the mark and the reason the plan is refused. | `open` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 01-01-27 | Saved from rule-file-lock-12-30-26 ask 12-31-26. | saved, not planned; next after rule-file-lock-12-30-26 |
