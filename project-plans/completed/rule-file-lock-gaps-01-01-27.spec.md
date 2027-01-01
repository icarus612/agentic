# Spec: three gaps in the lock on `~/.claude`

### Ask of record

**01-01-27 — wizard answer, mark PR #38 ready** — Mark PR #38, the lock on ~/.claude, as ready to merge? Shown as open gaps: (1) the hooks README, a hand edit of its installed copy is not put back; (2) an install that broke off, the next install overwrites a hand edit made in between, without a copy; (3) a single file of your own in the rules, hooks or agents folder is overwritten if agentic later ships a file with the same name. Options: Approve / Fix the gaps first / Keep it a draft. Answer: "Approve"

**01-01-27 — chat, right after that** — Actually fix the gaps (im merging 39 first)

**01-01-27 — wizard answer, the guard-hook edits of the gaps plan** — Authorize the guard-hook edits in subphases 1.1, 2.1, 2.2 (1.1 the settings file in agentic, only PR 39's one allow line; 2.1 the lock script; 2.2 the lock script and the install script): "authorize"

**01-01-27 — wizard answer, the gaps plan** — Do you approve the short plan for the three gaps (PR 39 comes in first; the hooks README is put back; after an install that broke off, changes made in between are copied first, the settings file included; a file of yours with the same name as a new agentic file: agentic's takes the name, yours is kept as a copy, and you're told, the same where a skill or agent folder goes; two rare cases stay open and are written into the known issues): "approve"

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | An installed file whose source is a link, today the hooks README, is treated like every other installed file: changed or deleted, it comes back from the installed commit, a changed copy is kept, and the user is told. | `met` |
| S2 | After an install that broke off, the next install keeps a copy of each agentic file that was edited by hand in between, `settings.json` included, and tells the user. | `met` |
| S3 | When agentic ships a name the user already uses for a single file in `rules/`, `hooks/` or `agents/`, or for a plain file or link where a skill or agent folder goes, the install keeps a copy of the user's one and tells the user. | `met` |
| S4 | PR 39 is taken into this branch first, and nothing of either side is lost or doubled. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 01-01-27 | S1 to S4 derived from the ask. "A plain file or link where a folder goes" in S3 comes from the main session's reading of gap 3, not from the user's words. | planned |
| 01-01-27 | S2 made clearer after plan gate round 1: `settings.json` is named. Old value: "After an install that broke off, the next install keeps a copy of each agentic file that was edited by hand in between, and tells the user." | plan revised |
| 01-01-27 | S2 made simpler after plan gate round 2: the whole `settings.json` counts. Old value: "`settings.json` with changed safety parts included". | plan revised |
| 01-01-27 | Record. Built in lanes 9 to 11; code review round 1 tentative, proceed, 0 blocking, 7 non-blocking: two fixed, the rest written down. S1 to S3 rest on the lane 10 and 11 tests, S4 on the lane 9 checks. | S1 to S4 met; live checks are post-landing |
