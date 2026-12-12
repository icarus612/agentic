---
name: spec-format
description: Format of a spec of record: verbatim Ask of record, testable Specs table, Rounds table.
domain: universal
---

# Spec format

A spec of record is made of up to three blocks, defined here once; any file carrying one of these blocks uses this format. Carriers: a plan's Ask of record (placement per `plan-format`), and a standalone `spec.md`, which holds all three blocks in this order, under `# Spec: <job>`.

## Ask of record

- Opening marker: a markdown heading, level 3 through 6 (`### ` through `###### `), whose heading text contains the case-insensitive phrase "ask of record"; nothing else opens the block.
- Beneath it, one or more DATED entries holding the ask's VERBATIM text — never paraphrased, never summarized.
- Append-only: new asks are appended below existing entries; an earlier entry is never edited, reworded, or removed. Every ask, correction or answer is copied the moment it arrives.
- Where the file is committed, git history is the tamper record.

```markdown
### Ask of record

**09-01-26** — <verbatim original ask text, exactly as given>

**09-01-26 — appended, mid-build, <short label>** — <verbatim text of the follow-up ask>
```

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | <one testable requirement> | `open` |

- IDs are `S1`, `S2`, ...; one testable requirement per row, worded so a result can pass or fail.
- Status is exactly one of `open`, `met`, `OPEN, user to pick`.
- A changed ask edits the row; the old value stays visible in Rounds; a spec is never dropped silently.
- If unsure how to read a spec, ask the user; do not guess.

## Rounds

| Date | Change | Result |
|------|--------|--------|

One row per round of work checked against the specs.
