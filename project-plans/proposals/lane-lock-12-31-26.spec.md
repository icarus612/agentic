# Spec: keep a builder in its own lane

### Ask of record

Copied word for word from the spec of `rule-file-lock-12-30-26`. Only the entries that concern this piece are copied.

**12-31-26 — wizard answers after plan review round 1** — Agents have three GitHub tools that can change files straight on main with no PR, what should happen to them (block them for main and dev, recommended / turn them off completely / leave them on), typed answer: i dont want agents pushing to other agents branches. how do we lock a builder agent to its parent? Should agentic's main also be protected on GitHub itself (yes, set it up with me, exact settings shown first, nothing changes until you OK them, recommended / I'll do it myself / no): "Yes, set it up with me (Recommended)". Should the lock undo "turn all hooks off" and "always start with every permission prompt skipped", even if you turned them on yourself: "Yes, undo both (Recommended)". What if your settings file gets broken and can't be read (only tell me, recommended / put agentic's copy back), typed answer: what?

**12-31-26 — wizard answers, the planner's E1 and E2** — Your Claude settings file gets damaged, what should the lock do (leave it and tell me, nothing of yours is lost, recommended / put in a fresh copy from agentic and tell me, your own choices are gone from it, the damaged file is kept on the side), typed answer: can  you not take the origional (the nothing was lost version) and add the settings from there? like both a and b basically...? Locking a builder to its own work folder: make that its own small PR, right after this one: "Own small PR, right after (Recommended)"

**12-31-26 — chat, while the plan was being amended for round 3** — Also i want it to be clear for both this run and future runs where we build out agentic, hooks over rules you keep saying "rule" but rules are just fancy suggestions for Claude code. We should be using hooks whenever possible and only rules as a backup or fail safe.

**01-01-27 — wizard answer, read-back of hooks over rules** — Does a block in your Claude settings count as just as good as a hook (yes, blocks count, simplest, a hook still checks afterwards and puts back anything that got changed, recommended / no, I want a hook too): "Yes, blocks count (Recommended)"

**01-01-27 — chat, the general form of hooks over rules** — specifically "code over context" anything hooks/code enforced over written things you have the power to not do.

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | A builder can change files and commit only in its own lane, not in another lane, another run or the run's parent. | `open` |
| S2 | The same limit holds for the coder and tester a builder starts. | `open` |
| S3 | The merge of a lane into the parent branch is done by the main session, and keeps working. | `open` |
| S4 | Code over context: each protection here is held by code, meaning a hook, a block in the settings, a script that refuses or GitHub's own protection. Written text is only a backup. Where no code holds it, the plan marks it as text only, with the reason. | `open` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-31-26 | Saved from rule-file-lock-12-30-26 S13, split into three rows. | saved, not planned |
| 12-31-26 | The user agreed to a separate PR: "Own small PR, right after (Recommended)". No row changed. | next after rule-file-lock-12-30-26 |
| 12-31-26 | S4 added from the user's "hooks over rules", which covers future agentic runs. | saved, not planned |
| 01-01-27 | S4 changed from the user's "code over context". Old value: "Each protection here is held by a hook, a deny entry or a refusing script, with rule files only as a backup. Where only text can hold it, the plan says so with the reason." | next after enforcement-table-01-01-27 |
